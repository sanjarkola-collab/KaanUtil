function Install-WinUtilProgramScoop {
    <#
    .SYNOPSIS
        Installs, upgrades or uninstalls packages with Scoop and reports each outcome
    #>
    param (
        [Parameter(Mandatory=$true)]
        [ValidateSet("Install", "Uninstall", "Upgrade")]
        [string]$Action,

        [Parameter(Mandatory=$true)]
        [string[]]$Programs,

        [int]$ProgressBase = 0,

        [int]$ProgressSpan = 0
    )

    $verb = switch ($Action) {
        "Install"   { "install" }
        "Uninstall" { "uninstall" }
        "Upgrade"   { "update" }
    }

    $scoopCmd = Get-Command scoop.cmd, scoop.ps1, scoop -ErrorAction SilentlyContinue | Select-Object -First 1
    $packages = @($Programs | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    $total = $packages.Count
    $index = 0

    foreach ($program in $packages) {
        $index++
        if ($ProgressSpan -gt 0 -and $total -gt 0) {
            $percent = $ProgressBase + [int]((($index - 1) / $total) * $ProgressSpan)
            Step-WinUtilJob -Status "$Action $program ($index/$total)" -Percent $percent
        }

        if (-not $scoopCmd) {
            Write-WinUtilLog -Component "Scoop" -Level "ERROR" -Message "Cannot $verb $program`: Scoop is not available on PATH."
            continue
        }

        Write-WinUtilLog -Component "Scoop" -Message "Running: scoop $verb $program"
        try {
            $output = & $scoopCmd.Source $verb $program 2>&1
            $exitCode = $LASTEXITCODE
            $outStr = ($output | Out-String).Trim()
            if ($exitCode -eq 0) {
                Write-WinUtilLog -Component "Scoop" -Message "$Action successful for $program."
            } else {
                Write-WinUtilLog -Component "Scoop" -Level "WARN" -Message "Scoop $verb $program exited with code $exitCode`: $outStr"
            }
        } catch {
            Write-WinUtilLog -Component "Scoop" -Level "ERROR" -Message "Failed to execute scoop $verb $program`: $($_.Exception.Message)"
        }
    }
}