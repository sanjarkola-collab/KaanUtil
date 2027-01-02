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
            [pscustomobject]@{ Package = $program; Manager = 'Scoop'; Action = $Action; ExitCode = -1; Outcome = 'Failed'; Detail = 'Scoop is not available on PATH' }
            continue
        }

        $targetArg = if ($Action -eq 'Upgrade' -and [string]::Equals($program, 'all', [StringComparison]::OrdinalIgnoreCase)) { '*' } else { $program }
        Write-WinUtilLog -Component "Scoop" -Message "Running: scoop $verb $targetArg"
        try {
            $global:LASTEXITCODE = $null
            $output = & $scoopCmd.Source $verb $targetArg 2>&1
            $exitCode = if ($null -eq $global:LASTEXITCODE) { -1 } else { [int]$global:LASTEXITCODE }
            $outStr = ($output | Out-String).Trim()
            if ($exitCode -eq 0) {
                Write-WinUtilLog -Component "Scoop" -Message "$Action successful for $program."
                [pscustomobject]@{ Package = $program; Manager = 'Scoop'; Action = $Action; ExitCode = 0; Outcome = 'Succeeded'; Detail = 'exit code 0' }
            } else {
                Write-WinUtilLog -Component "Scoop" -Level "WARN" -Message "Scoop $verb $targetArg exited with code $exitCode`: $outStr"
                [pscustomobject]@{ Package = $program; Manager = 'Scoop'; Action = $Action; ExitCode = $exitCode; Outcome = 'Failed'; Detail = $outStr }
            }
        } catch {
            Write-WinUtilLog -Component "Scoop" -Level "ERROR" -Message "Failed to execute scoop $verb $targetArg`: $($_.Exception.Message)"
            [pscustomobject]@{ Package = $program; Manager = 'Scoop'; Action = $Action; ExitCode = -1; Outcome = 'Failed'; Detail = $_.Exception.Message }
        }
    }
}