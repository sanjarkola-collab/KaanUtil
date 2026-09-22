function Install-KaanCatalogApplication {
    <#
    .SYNOPSIS
        applications.json KATALOG ANAHTARINDAN yola cikarak bir uygulamayi kurar.
    .DESCRIPTION
        Install-KaanApplication -PackageId parametresini dogrudan
        "winget install --id" komutuna gecirir; yani GERCEK winget kimligi
        (or. "Tonec.InternetDownloadManager") bekler. Toplu kurulum betikleri ise
        elinde katalog anahtari ("internetdownloadmanager") tutar.

        Bu yardimci aradaki cevrimi tek yerde yapar:
          katalog anahtari -> applications.json -> winget kimligi -> kurulum

        Onceki durum: Invoke-KaanCrysisAppsBatch, Install-KaanApplication'i hem
        VAR OLMAYAN -AppName parametresiyle hem de winget kimligi yerine katalog
        anahtariyla cagiriyordu. [CmdletBinding()] bilinmeyen parametreyi
        istisna ile reddettigi icin 10 kurulum adiminin TAMAMI her calismada
        basarisiz oluyordu.
    .PARAMETER Key
        applications.json icindeki giris anahtari (or. "brave", "qbittorrent").
    .OUTPUTS
        [bool]
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Key,

        [switch]$DryRun
    )

    $entry = $null
    if ($null -ne $sync -and $null -ne $sync.configs) {
        if ($null -ne $sync.configs.applicationsHashtable -and $sync.configs.applicationsHashtable.ContainsKey($Key)) {
            $entry = $sync.configs.applicationsHashtable[$Key]
        } elseif ($null -ne $sync.configs.applications) {
            $property = $sync.configs.applications.PSObject.Properties[$Key]
            if ($property) { $entry = $property.Value }
        }
    }

    if ($null -eq $entry) {
        Write-KaanUiLog -Level "ERROR" -Component "Apps" -Message "Uygulama katalogunda bulunamadi: $Key"
        return $false
    }

    # "na" veya bos winget alani = bu giris winget ile kurulamaz.
    $wingetId = [string]$entry.winget
    if ([string]::IsNullOrWhiteSpace($wingetId) -or $wingetId -eq "na") {
        Write-KaanUiLog -Level "WARN" -Component "Apps" -Message "'$Key' icin winget kimligi tanimli degil; kurulum atlandi."
        return $false
    }

    # Bazi girisler "A;B" bicimiyle birden fazla kimlik tasir; sonuncusu kullanilir
    # (Add-KaanISOPostInstallPayload ile ayni sozlesme).
    $wingetId = ($wingetId -split ";")[-1].Trim()

    $displayName = if (-not [string]::IsNullOrWhiteSpace([string]$entry.content)) { [string]$entry.content } else { $Key }
    return (Install-KaanApplication -PackageId $wingetId -Name $displayName -DryRun:$DryRun)
}
