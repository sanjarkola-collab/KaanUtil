function Reset-KaanPagefile {
    <#
    .SYNOPSIS
        Windows Sanal Bellek (Pagefile) Ayarlarini Orijinal Varsayilanina Dondurur
    .DESCRIPTION
        Tam geri alma simetrisi geregi Set-KaanPagefile'in tam karsiti. Set-KaanPagefile
        ilk calismada Pagefile_original.json'a onceki durumu yazar; bu kayit varsa AYNEN geri
        yuklenir: otomatik yonetim acik idiyse acilir, kapaliysa onceki sayfa dosyalari ayni ad ve
        boyutlarla yeniden olusturulur (hic sayfa dosyasi yoktuysa hicbiri olusturulmaz). Basarili geri yuklemeden sonra kayit silinir, bir sonraki
        Set-KaanPagefile o anki durumu yeniden yedekler. Kayit yoksa Windows otomatik yonetimine
        donulur.
    .PARAMETER DryRun
        Sistemde gercek mutasyon yapmadan islemi simule eder.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param([switch]$DryRun)

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "Pagefile" -Message "[DryRun] Sayfa dosyasi Windows otomatik yonetimine dondurulecek."
        return $true
    }

    try {
        $backupDir = if (Get-Command -Name 'Get-KaanUnifiedBackupRoot' -ErrorAction SilentlyContinue) {
            Get-KaanUnifiedBackupRoot
        } elseif ($sync -and $sync.winutildir) {
            Join-Path $sync.winutildir "backups"
        } elseif (-not [string]::IsNullOrWhiteSpace($env:LocalAppData)) {
            Join-Path $env:LocalAppData "winutil\backups"
        } else {
            "$env:ProgramData\KaanToolbox\backups"
        }
        $stateFile = Join-Path $backupDir "Pagefile_original.json"
        if (-not (Test-Path -LiteralPath $stateFile -PathType Leaf) -and (Get-Command -Name 'Get-KaanLegacyBackupRoot' -ErrorAction SilentlyContinue)) {
            $legacyDir = Get-KaanLegacyBackupRoot
            if (-not [string]::IsNullOrWhiteSpace($legacyDir) -and $legacyDir -ne $backupDir) {
                $legacyStateFile = Join-Path $legacyDir "Pagefile_original.json"
                if (Test-Path -LiteralPath $legacyStateFile -PathType Leaf) {
                    $stateFile = $legacyStateFile
                }
            }
        }

        $compSys = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop
        if ($null -eq $compSys) { throw "Win32_ComputerSystem okunamadi." }

        $original = $null
        if (Test-Path -LiteralPath $stateFile -PathType Leaf) {
            try {
                $original = Get-Content -LiteralPath $stateFile -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
            } catch {
                Write-KaanUiLog -Level "WARN" -Component "Pagefile" -Message "Pagefile yedegi okunamadi ($stateFile); Windows otomatik yonetimine donuluyor: $($_.Exception.Message)"
            }
        } else {
            Write-KaanUiLog -Level "INFO" -Component "Pagefile" -Message "Onceki sayfa dosyasi yedegi yok; Windows otomatik yonetimine donuluyor."
        }
        # Automatic management off with no page file at all is a state of its own: falling back to
        # automatic management would create a page file that never existed
        $restoreManual = $null -ne $original -and $original.AutomaticManagedPagefile -eq $false

        # Ozel ayarlanmis PageFileSetting nesnelerini temizle
        $settings = Get-CimInstance -ClassName Win32_PageFileSetting -ErrorAction SilentlyContinue
        foreach ($s in @($settings)) {
            try { Remove-CimInstance -InputObject $s -ErrorAction Stop } catch {
                Write-KaanUiLog -Level "WARN" -Component "Pagefile" -Message "Sayfa dosyasi kaydi kaldirilamadi ($($s.Name)): $($_.Exception.Message)"
            }
        }

        if ($restoreManual) {
            # Onceki elle ayarlanmis durum: otomatik yonetim kapali, ayni dosyalar ayni boyutlarla
            if ($compSys.AutomaticManagedPagefile) {
                $compSys.AutomaticManagedPagefile = $false
                Set-CimInstance -InputObject $compSys -ErrorAction Stop
            }
            foreach ($pf in @($original.OriginalPageFiles | Where-Object { $_.Name })) {
                New-CimInstance -ClassName Win32_PageFileSetting -Property @{
                    Name        = [string]$pf.Name
                    InitialSize = [uint32]$pf.InitialSize
                    MaximumSize = [uint32]$pf.MaximumSize
                } -ErrorAction Stop | Out-Null
            }
            $restoredText = (@($original.OriginalPageFiles | Where-Object { $_.Name }) | ForEach-Object { "$($_.Name) $($_.InitialSize)-$($_.MaximumSize) MB" }) -join ', '
            if ([string]::IsNullOrEmpty($restoredText)) { $restoredText = "sayfa dosyasi yok (otomatik yonetim kapali)" }
            Write-KaanUiLog -Level "SUCCESS" -Component "Pagefile" -Message "Onceki sayfa dosyasi ayari geri yuklendi: $restoredText. Yeniden baslatma sonrasi etkinlesir."
        } else {
            # Otomatik sayfa dosyasi yonetimini yeniden etkinlestir
            $compSys.AutomaticManagedPagefile = $true
            Set-CimInstance -InputObject $compSys -ErrorAction Stop
            Write-KaanUiLog -Level "SUCCESS" -Component "Pagefile" -Message "Sayfa dosyasi Windows otomatik yonetimine geri alindi (AutomaticManagedPagefile = true)."
        }

        # Geri yuklendi: bir sonraki Set-KaanPagefile o anki durumu yeniden yedeklesin
        if ($null -ne $original) {
            Remove-Item -LiteralPath $stateFile -Force -ErrorAction SilentlyContinue
        }
        return $true
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "Pagefile" -Message "Pagefile geri alinamadi: $($_.Exception.Message)"
        return $false
    }
}
