function Clear-KaanTempFiles {
    <#
    .SYNOPSIS
        Deletes old items from the temp folders (the one implementation behind WPFTweaksDeleteTempFiles).
    .DESCRIPTION
        Covers %TEMP%, Windows\Temp, Windows\Prefetch and SoftwareDistribution\Download. Two
        guards, both from measured damage: nothing newer than 24 hours is removed (running
        agents, IDEs and package managers keep live session data there), and nothing under
        Get-KaanTrustedToolRoots is touched. Reparse points are never followed.
    .OUTPUTS
        [bool]
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "Tweaks" -Message "[DryRun] Gecici dosyalar temizlenecek (%TEMP%, Windows\Temp, Prefetch, SoftwareDistribution\Download; 24 saatten eski ogeler)."
        return $true
    }

    # A hard-coded "C:\Windows" would clean the wrong installation on dual-boot machines or
    # when the system drive is not C:.
    $tempPaths = @(
        $env:TEMP,
        (Join-Path $env:SystemRoot "Temp"),
        (Join-Path $env:SystemRoot "Prefetch"),
        (Join-Path $env:SystemRoot "SoftwareDistribution\Download")
    )
    $trustedToolRoots = Get-KaanTrustedToolRoots
    $ageCutoff = (Get-Date).AddHours(-24)
    $removed = 0
    $skipped = 0

    foreach ($tp in $tempPaths) {
        if ([string]::IsNullOrWhiteSpace($tp) -or -not (Test-Path -LiteralPath $tp)) { continue }
        try {
            $entries = @(Get-ChildItem -LiteralPath $tp -Force -ErrorAction SilentlyContinue)
            foreach ($entry in $entries) {
                if (Test-KaanTrustedToolPath -Path $entry.FullName -TrustedRoots $trustedToolRoots) {
                    $skipped++
                    continue
                }
                # PowerShell 7 Windows Compatibility sessions keep active Appx/WinPS proxy modules
                # under %TEMP%\remoteIpMoProxy_*; deleting them breaks Get-AppxPackage mid-session.
                if ($entry.PSIsContainer -and $entry.Name.StartsWith('remoteIpMoProxy_', [System.StringComparison]::OrdinalIgnoreCase)) {
                    $skipped++
                    continue
                }
                # A junction inside %TEMP% can point anywhere; -Recurse would follow it.
                if ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) {
                    $skipped++
                    continue
                }

                # LastWriteTime of a folder does not change when files inside it change, so the
                # newest of both stamps decides.
                $newestStamp = @($entry.LastWriteTime, $entry.CreationTime | Sort-Object -Descending)[0]
                if ($newestStamp -gt $ageCutoff) {
                    $skipped++
                    continue
                }

                # An old folder can hold a file written minutes ago; deleting it with the folder
                # would crash the process that owns it.
                if ($entry.PSIsContainer) {
                    $freshChild = $null
                    try {
                        $freshChild = Get-ChildItem -LiteralPath $entry.FullName -Recurse -Force -File -ErrorAction SilentlyContinue |
                            Where-Object { $_.LastWriteTime -gt $ageCutoff -or $_.CreationTime -gt $ageCutoff } |
                            Select-Object -First 1
                    } catch {
                        # A folder whose content cannot be read is left alone.
                        $freshChild = $entry
                    }
                    if ($null -ne $freshChild) {
                        $skipped++
                        continue
                    }
                }

                Remove-Item -LiteralPath $entry.FullName -Recurse -Force -ErrorAction SilentlyContinue
                if (-not (Test-Path -LiteralPath $entry.FullName)) { $removed++ }
            }
        } catch {
            Write-KaanUiLog -Level "WARN" -Component "Tweaks" -Message "Gecici dosya temizligi basarisiz ($tp): $($_.Exception.Message)"
        }
    }

    Write-KaanUiLog -Level "SUCCESS" -Component "Tweaks" -Message "Gecici dosyalar temizlendi: $removed oge silindi, $skipped oge korundu (24 saatten yeni, baglanti veya mesru arac dizini)."
    return $true
}
