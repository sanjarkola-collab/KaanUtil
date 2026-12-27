function Disable-KaanOsTelemetry {
    <#
    .SYNOPSIS
        Windows telemetri ayarini mevcut tweak sahibine uygular veya geri alir.
    .DESCRIPTION
        Telemetrinin tek sahibi config/tweaks.json icindeki WPFTweaksTelemetry
        girdisidir. Bu fonksiyon ikinci bir registry veya servis listesi tutmaz.
        Geri alma, JSON'daki OriginalValue, OriginalType ve UndoScript degerlerini
        kullanir. AllowTelemetry icin sabit bir eski deger (ornegin 3) yazilmaz.

        Windows Pro/Home, AllowTelemetry=0 degerini 1 (Gerekli) gibi uygular.
        0 yalniz Enterprise, Education ve Server surumlerinde gecerlidir.
        Cekirdek seviyesinde bir veri toplayici kapatmaz.
    .PARAMETER Undo
        Ayari JSON'daki orijinal degerlere dondurur.
    .PARAMETER DryRun
        Sistemi degistirmez. $sync.DryRun da ayni anlama gelir.
    .OUTPUTS
        [bool]
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [switch]$Undo,
        [switch]$DryRun
    )

    $tweakKey = 'WPFTweaksTelemetry'
    $syncRef = $null
    if (Get-Variable -Name sync -ErrorAction SilentlyContinue) {
        $syncRef = $sync
    }

    $isDryRun = $DryRun.IsPresent -or ($null -ne $syncRef -and $syncRef.DryRun -eq $true)
    $tweakEntry = $null
    if ($null -ne $syncRef -and $null -ne $syncRef.configs -and $null -ne $syncRef.configs.tweaks) {
        $tweakEntry = $syncRef.configs.tweaks.$tweakKey
    }

    if ($null -eq $tweakEntry) {
        $candidatePaths = @(
            (Join-Path $PSScriptRoot "..\..\config\tweaks.json"),
            (Join-Path (Get-Location).Path "config\tweaks.json")
        )
        if ($null -ne $syncRef -and -not [string]::IsNullOrWhiteSpace($syncRef.KaanRoot)) {
            $candidatePaths = @((Join-Path $syncRef.KaanRoot "config\tweaks.json")) + $candidatePaths
        }
        foreach ($p in $candidatePaths) {
            if (Test-Path -LiteralPath $p -PathType Leaf) {
                try {
                    $jsonContent = Get-Content -LiteralPath $p -Raw -Encoding UTF8 | ConvertFrom-Json
                    if ($null -ne $jsonContent -and $null -ne $jsonContent.$tweakKey) {
                        $tweakEntry = $jsonContent.$tweakKey
                        if ($null -eq $syncRef) {
                            $syncRef = [hashtable]::Synchronized(@{})
                            Set-Variable -Name 'sync' -Scope Global -Value ($syncRef)
                        }
                        if ($null -eq $syncRef.configs) {
                            $syncRef.configs = [PSCustomObject]@{}
                        }
                        $syncRef.configs | Add-Member -NotePropertyName 'tweaks' -NotePropertyValue $jsonContent -Force
                        break
                    }
                } catch {
                    # A corrupt tweaks.json used to surface only as "ayar bulunamadi" below
                    Write-KaanUiLog -Level 'WARN' -Component 'Telemetry' -Message "Yapilandirma okunamadi ($p): $($_.Exception.Message)"
                }
            }
        }
    }

    if ($null -eq $tweakEntry) {
        Write-KaanUiLog -Level 'ERROR' -Component 'Telemetry' -Message "Telemetri ayari bulunamadi ($tweakKey). Yapilandirma yuklenmeden sistem degistirilmez."
        return $false
    }

    $editionCategory = 'Unknown'
    if (Get-Command -Name 'Get-KaanSystemProfile' -ErrorAction SilentlyContinue) {
        try {
            $sysProf = Get-KaanSystemProfile
            if ($null -ne $sysProf -and $null -ne $sysProf.OS -and $null -ne $sysProf.OS.PSObject.Properties['EditionCategory']) {
                $editionCategory = [string]$sysProf.OS.EditionCategory
            }
        } catch {
            $editionCategory = 'Unknown'
        }
    }
    $targetTelemetryVal = if ($editionCategory -in @('Enterprise', 'Education', 'LTSC')) { '0' } else { '1 (Gerekli - Home/Pro siniri; 0 yalniz Enterprise/Education/LTSC icindir)' }

    $verb = if ($Undo) { 'geri alinacak' } else { 'uygulanacak' }
    if ($isDryRun) {
        Write-KaanUiLog -Level 'INFO' -Component 'Telemetry' -Message "[DryRun] $tweakKey $verb; sistem degistirilmedi. Edisyon ($editionCategory) -> AllowTelemetry=$targetTelemetryVal."
        return $true
    }

    Write-KaanUiLog -Level 'INFO' -Component 'Telemetry' -Message "$tweakKey $verb. Edisyon ($editionCategory) -> AllowTelemetry=$targetTelemetryVal."

    $errorsBefore = 0
    $errorCounter = Get-Variable -Name WinUtilJobErrorCount -Scope Global -ErrorAction SilentlyContinue
    if ($errorCounter) { $errorsBefore = [int]$errorCounter.Value }

    # Varsayilan KeepServiceStartup=$true, OriginalType'dan sapan servise dokunmaz.
    Invoke-WinUtilTweaks -CheckBox $tweakKey -undo ([bool]$Undo) -KeepServiceStartup $false

    $errorsAfter = $errorsBefore
    $errorCounter = Get-Variable -Name WinUtilJobErrorCount -Scope Global -ErrorAction SilentlyContinue
    if ($errorCounter) { $errorsAfter = [int]$errorCounter.Value }
    if ($errorsAfter -gt $errorsBefore) {
        Write-KaanUiLog -Level 'ERROR' -Component 'Telemetry' -Message "$tweakKey hata ile bitti ($($errorsAfter - $errorsBefore))."
        return $false
    }

    return $true
}
