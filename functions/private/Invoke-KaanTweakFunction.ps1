function Invoke-KaanTweakFunction {
    <#
    .SYNOPSIS
        Runs a config-named function ('function' / 'UndoFunction') and honours DryRun.
    .DESCRIPTION
        Many of these functions (feature buttons such as Invoke-WPFFixesNetwork) declare no
        -DryRun. A simple function silently swallows an unknown -DryRun and runs for real, and
        an advanced one throws, so -DryRun is passed only when the function declares it; in
        DryRun a function without it is logged and not called.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [Parameter(Mandatory)]
        [string]$Name,
        [string]$Label,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    if ([string]::IsNullOrWhiteSpace($Label)) { $Label = $Name }

    $command = Get-Command -Name $Name -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -eq $command) {
        Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "Yapilandirmadaki fonksiyon bulunamadi: $Name ($Label)"
        return $false
    }

    $supportsDryRun = ($null -ne $command.Parameters -and $command.Parameters.ContainsKey("DryRun"))
    if ($isDryRun -and -not $supportsDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "Tweaks" -Message "[DryRun] $Name cagrilacak ($Label); fonksiyon DryRun desteklemedigi icin calistirilmadi."
        return $true
    }

    try {
        $functionResult = if ($supportsDryRun) { & $Name -DryRun:$isDryRun } else { & $Name }
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "Fonksiyon calistirilamadi ($Label): $($_.Exception.Message)"
        return $false
    }

    if (Test-KaanActionFailed $functionResult) {
        Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "Fonksiyon basarisiz sonuc bildirdi: $Label"
        return $false
    }
    Write-KaanUiLog -Level "SUCCESS" -Component "Tweaks" -Message "Fonksiyon tamamlandi: $Label"
    return $true
}
