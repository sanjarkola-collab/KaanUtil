function Test-KaanDownloadIntegrity {
    <#
    .SYNOPSIS
        Indirilen bir dosyanin butunlugunu SHA-256 ve/veya Authenticode imzasi ile dogrular.
    .DESCRIPTION
        KATMAN 7 (tedarik zinciri butunlugu).

        Neden iki mekanizma:
          - SHA-256 sabitleme, SURUMU DONDURULMUS varliklar icin kesin cozumdur
            (or. belirli bir GitHub Release dosyasi).
          - Sysinternals / Microsoft CDN gibi SUREKLI GUNCELLENEN adresler icin
            sabit hash pratik degildir; her yeni surumde dogrulama yanlis alarm
            verir ve zamanla devre disi birakilir. Orada dogru kontrol yayinci
            imzasidir (Authenticode).

        Her cagride hesaplanan SHA-256 GUNLUGE yazilir; hicbir beklenti verilmese
        bile denetim izi olusur.

        Dogrulama BASARISIZSA dosya SILINIR: calistirilmasi muhtemel bir ikilinin
        diskte kalmasi, cagiranin donus degerini kontrol etmeyi unutmasi halinde
        gercek bir risk olusturur.
    .PARAMETER Path
        Dogrulanacak dosya.
    .PARAMETER ExpectedSha256
        Beklenen SHA-256 ozeti (buyuk/kucuk harf onemsiz). Verilmezse yalniz kaydedilir.
    .PARAMETER RequireSignature
        Gecerli bir Authenticode imzasi zorunlu kilinir.
    .PARAMETER ExpectedSigner
        Imza sertifikasinin kurulus (O=) degeri; tam eslesme, buyuk/kucuk harf onemsiz
        (or. "Microsoft Corporation").
    .PARAMETER MinimumBytes
        Beklenen en kucuk dosya boyutu. Hata sayfasi/bos indirmeleri yakalar.
    .OUTPUTS
        [bool] Tum istenen kontroller gectiyse $true.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [string]$ExpectedSha256,
        [switch]$RequireSignature,
        [string]$ExpectedSigner,
        [long]$MinimumBytes = 0,
        [string]$Component = "Integrity"
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        Write-KaanUiLog -Level "ERROR" -Component $Component -Message "Butunluk dogrulanamadi, dosya yok: $Path"
        return $false
    }

    $fileName = Split-Path $Path -Leaf
    $failed = $false

    # ---- Boyut ----
    $size = (Get-Item -LiteralPath $Path).Length
    if ($MinimumBytes -gt 0 -and $size -lt $MinimumBytes) {
        Write-KaanUiLog -Level "ERROR" -Component $Component -Message "$fileName beklenenden kucuk ($size bayt < $MinimumBytes); indirme hatali olabilir."
        $failed = $true
    }

    # ---- SHA-256 ----
    $actual = $null
    try {
        $actual = (Get-FileHash -LiteralPath $Path -Algorithm SHA256 -ErrorAction Stop).Hash
        Write-KaanUiLog -Level "INFO" -Component $Component -Message "$fileName SHA-256: $actual ($size bayt)"
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component $Component -Message "$fileName SHA-256 hesaplanamadi: $($_.Exception.Message)"
        $failed = $true
    }

    if (-not [string]::IsNullOrWhiteSpace($ExpectedSha256)) {
        $expected = [regex]::Replace($ExpectedSha256.Trim(), '^sha256:', '', ([System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant))
        if ($null -eq $actual -or $actual -ne $expected.ToUpperInvariant()) {
            Write-KaanUiLog -Level "ERROR" -Component $Component -Message "$fileName SHA-256 ESLESMEDI. Beklenen: $expected  Bulunan: $actual"
            $failed = $true
        } else {
            Write-KaanUiLog -Level "SUCCESS" -Component $Component -Message "$fileName SHA-256 dogrulandi."
        }
    }

    # ---- Authenticode ----
    if ($RequireSignature -or -not [string]::IsNullOrWhiteSpace($ExpectedSigner)) {
        try {
            $sig = Get-AuthenticodeSignature -LiteralPath $Path -ErrorAction Stop
            if ($sig.Status -ne 'Valid') {
                Write-KaanUiLog -Level "ERROR" -Component $Component -Message "$fileName imza durumu GECERSIZ: $($sig.Status)"
                $failed = $true
            } else {
                $subject = if ($null -ne $sig.SignerCertificate) { [string]$sig.SignerCertificate.Subject } else { '' }
                Write-KaanUiLog -Level "INFO" -Component $Component -Message "$fileName imza sahibi: $subject"
                # The certificate's organization (O=) must be the expected one exactly. A substring
                # of the whole subject accepted any valid certificate whose name merely contained
                # it, such as "O=Microsoft Fan Club LLC". The CN varies (Sysmon64.exe: "Microsoft
                # Windows Publisher"), the organization does not.
                $organization = $null
                if ($null -ne $sig.SignerCertificate) {
                    $distinguishedName = $sig.SignerCertificate.SubjectName.Decode([System.Security.Cryptography.X509Certificates.X500DistinguishedNameFlags]::UseNewLines)
                    foreach ($rdn in ($distinguishedName -split "`r?`n")) {
                        if ($rdn.StartsWith('O=', [StringComparison]::OrdinalIgnoreCase)) { $organization = $rdn.Substring(2).Trim().Trim('"') }
                    }
                }
                if (-not [string]::IsNullOrWhiteSpace($ExpectedSigner) -and -not [string]::Equals($organization, $ExpectedSigner, [StringComparison]::OrdinalIgnoreCase)) {
                    Write-KaanUiLog -Level "ERROR" -Component $Component -Message "$fileName imza sahibi beklenenle ESLESMEDI ('$ExpectedSigner' bekleniyordu)."
                    $failed = $true
                } else {
                    Write-KaanUiLog -Level "SUCCESS" -Component $Component -Message "$fileName Authenticode imzasi dogrulandi."
                }
            }
        } catch {
            Write-KaanUiLog -Level "ERROR" -Component $Component -Message "$fileName imzasi okunamadi: $($_.Exception.Message)"
            $failed = $true
        }
    }

    if ($failed) {
        # Dogrulanmamis ikili diskte BIRAKILMAZ.
        try {
            Remove-Item -LiteralPath $Path -Force -ErrorAction Stop
            Write-KaanUiLog -Level "WARN" -Component $Component -Message "$fileName dogrulamayi gecemedi ve SILINDI."
        } catch {
            Write-KaanUiLog -Level "ERROR" -Component $Component -Message "$fileName dogrulamayi gecemedi ve silinemedi: $($_.Exception.Message)"
        }
        return $false
    }

    return $true
}
