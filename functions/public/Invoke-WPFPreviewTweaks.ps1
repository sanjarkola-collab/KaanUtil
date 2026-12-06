function Invoke-WPFPreviewTweaks {
    <#
    .SYNOPSIS
        Runs a background read-only scan of selected tweaks and displays a diff preview dialog.
    #>
    [CmdletBinding()]
    param()

    $syncRef = if (Test-Path 'variable:sync') { $sync } elseif (Test-Path 'variable:global:sync') { $global:sync } else { $null }
    $rawTweaks = if ($null -eq $syncRef) {
        $null
    } elseif ($syncRef -is [System.Collections.IDictionary]) {
        $syncRef['selectedTweaks']
    } elseif ($null -ne $syncRef.PSObject.Properties['selectedTweaks']) {
        $syncRef.selectedTweaks
    } else {
        $null
    }
    $selected = @(if ($null -ne $rawTweaks) { $rawTweaks } else { @() })

    if ($selected.Count -eq 0) {
        if (Get-Command -Name 'Show-WinUtilMessage' -ErrorAction SilentlyContinue) {
            Show-WinUtilMessage -Message "Onizleme icin en az bir tweak secin." -Title "KaanUtil - Onizleme" -Button "OK" -Icon "Warning" | Out-Null
        }
        return
    }

    Start-WinUtilJob -Name "Preview tweaks" -Description "Scanning live tweak state" -Parameters @{
        Tweaks = @($selected)
    } -ScriptBlock {
        param($Tweaks)

        Step-WinUtilJob -Status "Sistem durumu taraniyor..." -Percent 25
        $preview = Get-KaanTweakDiffPreview -TweakKeys $Tweaks
        Step-WinUtilJob -Status "Onizleme hazir" -Percent 100

        if (Get-Command -Name 'Write-WinUtilLog' -ErrorAction SilentlyContinue) {
            Write-WinUtilLog -Component "Preview" -Message $preview.SummaryText
        }

        # Use themed scrollable custom dialog when live WPF Window is active; keep Show-WinUtilMessage for mocks/headless
        $isLiveWindow = ($null -ne $sync -and $sync['Form'] -is [System.Windows.Window] -and $sync['Form'].IsVisible)
        if ($isLiveWindow -and (Get-Command -Name 'Show-KaanCustomDialog' -ErrorAction SilentlyContinue)) {
            Invoke-WPFUIThread -Parameters @{ Msg = $preview.SummaryText } -ScriptBlock {
                param($Msg)
                Show-KaanCustomDialog -Title "KaanUtil - Degisiklik Onizlemesi" -Message $Msg -Width 640 -Height 460 -EnableScroll | Out-Null
            }
        } else {
            Show-WinUtilMessage -Message $preview.SummaryText -Title "KaanUtil - Degisiklik Onizlemesi" -Button "OK" -Icon "Information" | Out-Null
        }
    }
}
