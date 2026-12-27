function Install-KaanOfficeC2R {
    <#
    .SYNOPSIS
        Microsoft Office'i RESMI Office CDN uzerinden Click-to-Run ile kurar.
    .DESCRIPTION
        Kurulum paketi office.com'un kendi kullandigi resmi ucnoktadan indirilir:
            https://c2rsetup.officeapps.live.com/c2r/download.aspx

        Calistirilmadan ONCE Authenticode imzasi dogrulanir; imza gecerli degilse
        veya yayinci Microsoft degilse dosya calistirilmaz ve silinir. Bu, indirilen
        bir ikili dosyayi kor gozle calistirmayi engelleyen tek korumadir.

        Bu fonksiyon YALNIZ dagitim yapar. Lisans aktivasyonu icin Microsoft'un
        kendi mekanizmalari kullanilir (Microsoft 365 aboneligi veya urun anahtari);
        KaanUtil aktivasyon atlatma araci calistirmaz.
    .PARAMETER Product
        Kurulacak Office surumu (resmi ProductreleaseID degerleri).
    .PARAMETER Architecture
        x64 veya x86.
    .PARAMETER Language
        Kurulum dili etiketi (orn. tr-tr, en-us).
    .PARAMETER DryRun
        Hicbir sey indirmez veya calistirmaz; yalniz yapilacaklari raporlar.
    .OUTPUTS
        [bool] Basari durumu.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [ValidateSet(
            "O365ProPlusRetail",
            "O365BusinessRetail",
            "O365HomePremRetail",
            "ProPlus2021Retail",
            "ProPlus2024Retail"
        )]
        [string]$Product = "O365ProPlusRetail",

        [ValidateSet("x64", "x86")]
        [string]$Architecture = "x64",

        [ValidatePattern('(?-i)^[a-zA-Z]{2}-[a-zA-Z]{2}$')]
        [string]$Language = "tr-tr",

        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    $downloadUri = "https://c2rsetup.officeapps.live.com/c2r/download.aspx?ProductreleaseID={0}&platform={1}&language={2}&version=O16GA" -f `
        $Product, $Architecture, $Language

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "Office" -Message "[DryRun] Resmi Office CDN'inden indirilecek: $Product / $Architecture / $Language"
        Write-KaanUiLog -Level "INFO" -Component "Office" -Message "[DryRun] Kaynak: $downloadUri"
        return $true
    }

    if (-not (Test-KaanAdminElevation)) {
        Write-KaanUiLog -Level "ERROR" -Component "Office" -Message "Office kurulumu yonetici yetkisi gerektirir."
        return $false
    }

    # The signature is checked and the setup then started elevated: under %LOCALAPPDATA% the user's
    # non-elevated processes could replace it, or put DLLs beside it, in between. Only SYSTEM and
    # Administrators write the staging folder; it is removed once the setup has run.
    $workDir = Get-KaanSecureStagingDirectory -Name 'staging' -Unique -Component "Office"
    if ([string]::IsNullOrWhiteSpace($workDir)) {
        Write-KaanUiLog -Level "ERROR" -Component "Office" -Message "Office indirilmedi: guvenli calisma dizini hazirlanamadi."
        return $false
    }
    $setupPath = Join-Path $workDir ("OfficeSetup_{0}_{1}.exe" -f $Product, $Architecture)
    try {

    Write-KaanUiLog -Level "INFO" -Component "Office" -Message "Resmi Office CDN'inden indiriliyor ($Product / $Architecture / $Language)..."
    try {
        $previousProgress = $ProgressPreference
        $ProgressPreference = 'SilentlyContinue'
        try {
            Invoke-WebRequest -Uri $downloadUri -OutFile $setupPath -UseBasicParsing -TimeoutSec 180 -ErrorAction Stop
        } finally {
            $ProgressPreference = $previousProgress
        }
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "Office" -Message "Office kurulum paketi indirilemedi: $($_.Exception.Message)"
        return $false
    }

    # KATMAN 7: Office kurulum paketi yonetici haklariyla calistirilir.
    # Surum surekli degistigi icin sabit hash yerine Microsoft imzasi dogrulanir.
    if ((Test-Path -LiteralPath $setupPath -PathType Leaf) -and
        -not (Test-KaanDownloadIntegrity -Path $setupPath -RequireSignature -ExpectedSigner 'Microsoft Corporation' -MinimumBytes 100KB -Component "Office")) {
        Write-KaanUiLog -Level "ERROR" -Component "Office" -Message "Office kurulum paketi butunluk dogrulamasindan GECEMEDI; kurulum iptal edildi."
        return $false
    }

    if (-not (Test-Path -LiteralPath $setupPath -PathType Leaf) -or (Get-Item -LiteralPath $setupPath).Length -lt 100KB) {
        Write-KaanUiLog -Level "ERROR" -Component "Office" -Message "Indirilen dosya gecersiz veya eksik: $setupPath"
        Remove-Item -LiteralPath $setupPath -Force -ErrorAction SilentlyContinue
        return $false
    }

    # Imza dogrulamasi: indirilen ikili dosya kor gozle CALISTIRILMAZ.
    $signature = Get-AuthenticodeSignature -LiteralPath $setupPath
    $subject = if ($signature.SignerCertificate) { [string]$signature.SignerCertificate.Subject } else { "" }
    if ($signature.Status -ne 'Valid' -or $subject -notmatch 'O=Microsoft Corporation') {
        Write-KaanUiLog -Level "ERROR" -Component "Office" -Message "Imza dogrulanamadi (Durum: $($signature.Status), Yayinci: $subject). Dosya calistirilmadi ve silindi."
        Remove-Item -LiteralPath $setupPath -Force -ErrorAction SilentlyContinue
        return $false
    }
    Write-KaanUiLog -Level "SUCCESS" -Component "Office" -Message "Microsoft imzasi dogrulandi: $subject"

    Write-KaanUiLog -Level "INFO" -Component "Office" -Message "Office kurulumu baslatiliyor. Microsoft yukleyicisi kendi penceresinde ilerleyecek..."
    try {
        $process = Start-Process -FilePath $setupPath -PassThru -Wait -ErrorAction Stop
        if ($process.ExitCode -ne 0) {
            Write-KaanUiLog -Level "ERROR" -Component "Office" -Message "Office yukleyicisi $($process.ExitCode) cikis koduyla sonlandi."
            return $false
        }
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "Office" -Message "Office yukleyicisi calistirilamadi: $($_.Exception.Message)"
        return $false
    }

    Write-KaanUiLog -Level "SUCCESS" -Component "Office" -Message "Office kurulumu tamamlandi. Lisans, Microsoft 365 hesabiniz veya urun anahtariniz ile etkinlestirilir."
    return $true
    } finally {
        Remove-Item -LiteralPath $workDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}


function Get-KaanOfficeStatus {
    <#
    .SYNOPSIS
        Kurulu Office Click-to-Run surumunu ve lisans durumunu SALT OKUNUR raporlar.
    .DESCRIPTION
        Aktivasyon YAPMAZ. Yalnizca Windows'un kendi lisans deposunu (SoftwareLicensingProduct)
        okuyup mevcut durumu bildirir; kullanicinin lisansinin gercekten gecerli olup
        olmadigini gormesini saglar.
    .OUTPUTS
        [pscustomobject]
    #>
    [CmdletBinding()]
    param()

    $installed = $null
    $version = $null
    try {
        $c2rKey = "HKLM:\SOFTWARE\Microsoft\Office\ClickToRun\Configuration"
        if (Test-Path -LiteralPath $c2rKey) {
            $cfg = Get-ItemProperty -LiteralPath $c2rKey -ErrorAction Stop
            $installed = [string]$cfg.ProductReleaseIds
            $version = [string]$cfg.VersionToReport
        }
    } catch {
        Write-KaanUiLog -Level "WARN" -Component "Office" -Message "Office C2R yapilandirmasi okunamadi: $($_.Exception.Message)"
    }

    $licenses = @()
    try {
        $licenses = @(
            Get-CimInstance -ClassName SoftwareLicensingProduct -ErrorAction Stop |
                Where-Object { $_.Name -like "Office*" -and $_.PartialProductKey } |
                ForEach-Object {
                    [pscustomobject]@{
                        Name        = $_.Name
                        Description = $_.Description
                        Status      = switch ([int]$_.LicenseStatus) {
                            0 { "Lisanssiz" }
                            1 { "Lisansli" }
                            2 { "Ilk deneme suresi" }
                            3 { "Ek deneme suresi" }
                            4 { "Bildirim durumu" }
                            5 { "Bildirim - lisans dogrulanmadi" }
                            default { "Bilinmiyor ($($_.LicenseStatus))" }
                        }
                    }
                }
        )
    } catch {
        Write-KaanUiLog -Level "WARN" -Component "Office" -Message "Office lisans durumu okunamadi: $($_.Exception.Message)"
    }

    if ([string]::IsNullOrWhiteSpace($installed)) {
        Write-KaanUiLog -Level "INFO" -Component "Office" -Message "Kurulu bir Office Click-to-Run surumu bulunamadi."
    } else {
        Write-KaanUiLog -Level "INFO" -Component "Office" -Message "Kurulu Office: $installed (surum $version)"
    }
    foreach ($license in $licenses) {
        Write-KaanUiLog -Level "INFO" -Component "Office" -Message ("Lisans: {0} -> {1}" -f $license.Name, $license.Status)
    }
    if ($licenses.Count -eq 0 -and -not [string]::IsNullOrWhiteSpace($installed)) {
        Write-KaanUiLog -Level "WARN" -Component "Office" -Message "Office kurulu ancak kayitli bir urun anahtari bulunamadi (abonelik tabanli lisans olabilir)."
    }

    return [pscustomobject]@{
        ProductReleaseIds = $installed
        Version           = $version
        Licenses          = $licenses
        EvaluatedAt       = Get-Date
    }
}
