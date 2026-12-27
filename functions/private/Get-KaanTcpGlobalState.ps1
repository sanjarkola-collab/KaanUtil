function Get-KaanTcpGlobalState {
    <#
    .SYNOPSIS
        'netsh int tcp show global' ciktisindan istenen ayarlarin mevcut degerlerini okur.
    .DESCRIPTION
        Set-KaanTcpGlobalTuning icinde IC ICE tanimliydi. Ic ice fonksiyonlar
        disaridan golgelenemedigi icin uygulama yolu (deger hedeften FARKLI iken
        ne oluyor) yonetici hakki olmadan test edilemiyordu. Ayri fonksiyon olarak
        hem test edilebilir hem de tek sorumluluk tasir.

        Etiketler netsh TCP ciktisinda yerellestirilmez; yine de eslesmeyen ayar
        sonuc tablosuna HIC eklenmez, boylece cagiran "okunamadi" durumunu
        "deger su" durumundan ayirt edebilir.
    .PARAMETER Settings
        Key/Label ciftleri iceren nesne dizisi.
    .OUTPUTS
        [hashtable] Key -> kucuk harfli deger. Okuma basarisizsa $null.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [Parameter(Mandatory = $true)]$Settings
    )

    $netsh = Join-Path $env:SystemRoot "System32\netsh.exe"
    if (-not (Test-Path -LiteralPath $netsh -PathType Leaf)) {
        Write-KaanUiLog -Level "ERROR" -Component "Network" -Message "netsh.exe bulunamadi: $netsh"
        return $null
    }

    $global:LASTEXITCODE = 0
    try {
        $raw = & $netsh int tcp show global 2>&1 | Out-String
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "Network" -Message "TCP kuresel durumu okunamadi: $($_.Exception.Message)"
        return $null
    }
    if ($LASTEXITCODE -ne 0) {
        Write-KaanUiLog -Level "ERROR" -Component "Network" -Message "netsh int tcp show global cikis kodu $LASTEXITCODE dondurdu."
        return $null
    }

    $current = @{}
    foreach ($s in @($Settings)) {
        $pattern = '(?im)^\s*' + [regex]::Escape($s.Label) + '\s*:\s*(\S+)\s*$'
        $m = [regex]::Match($raw, $pattern)
        if ($m.Success) { $current[$s.Key] = $m.Groups[1].Value.ToLowerInvariant() }
    }
    return $current
}
