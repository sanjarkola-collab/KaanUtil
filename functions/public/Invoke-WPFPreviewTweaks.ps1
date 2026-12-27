function Invoke-WPFPreviewTweaks {
    <#
    .SYNOPSIS
        Runs a background read-only scan of selected tweaks and displays a diff preview dialog.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param()

    $syncRef = if (Test-Path 'variable:sync') { $sync } elseif (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) } else { $null }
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
            Show-WinUtilMessage -Message "Önizleme için en az bir ayar seçin." -Title "KaanUtil - Önizleme" -Button "OK" -Icon "Warning" | Out-Null
        }
        return
    }

    Start-WinUtilJob -Name "Preview tweaks" -Description "Scanning live tweak state" -Parameters @{
        Tweaks = @($selected)
    } -ScriptBlock {
        param($Tweaks)

        Step-WinUtilJob -Status "Sistem durumu taranıyor..." -Percent 25
        $preview = Get-KaanTweakDiffPreview -TweakKeys $Tweaks
        Step-WinUtilJob -Status "Önizleme hazır" -Percent 100

        if (Get-Command -Name 'Write-WinUtilLog' -ErrorAction SilentlyContinue) {
            Write-WinUtilLog -Component "Preview" -Message $preview.SummaryText
        }

        # Use themed scrollable custom dialog when live WPF Window is active; keep Show-WinUtilMessage for mocks/headless
        $isLiveWindow = ($null -ne $sync -and $sync['Form'] -is [System.Windows.Window] -and $sync['Form'].IsVisible)
        if ($isLiveWindow -and (Get-Command -Name 'Show-KaanCustomDialog' -ErrorAction SilentlyContinue)) {
            Invoke-WPFUIThread -Parameters @{ Msg = $preview.SummaryText } -ScriptBlock {
                param($Msg)
                Show-KaanCustomDialog -Title "KaanUtil - Değişiklik Önizlemesi" -Message $Msg -Width 640 -Height 460 -EnableScroll | Out-Null
            }
        } else {
            Show-WinUtilMessage -Message $preview.SummaryText -Title "KaanUtil - Değişiklik Önizlemesi" -Button "OK" -Icon "Information" | Out-Null
        }
    }
}
