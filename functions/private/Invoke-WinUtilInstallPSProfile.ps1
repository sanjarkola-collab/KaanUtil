function Get-WinUtilPowerShell7Path {
    $commands = @(Get-Command pwsh -CommandType Application -ErrorAction SilentlyContinue)
    if ($commands.Count -gt 0) {
        foreach ($cmd in $commands) {
            $src = if ($cmd.Source) { $cmd.Source } else { $cmd.Path }
            if ($src -and (Test-Path -LiteralPath $src)) { return $src }
        }
    }

    foreach ($candidate in @(
            "$env:ProgramFiles\PowerShell\7\pwsh.exe",
            "$env:LOCALAPPDATA\Microsoft\WindowsApps\pwsh.exe")) {
        if (Test-Path -LiteralPath $candidate) { return $candidate }
    }

    return $null
}

function Invoke-WinUtilInstallPSProfile {
    <#
    .SYNOPSIS
        Installs the CTT PowerShell profile
    #>
    [CmdletBinding()]
    param (
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    if ($isDryRun) {
        Write-WinUtilLog -Component "Feature" -Message "[DryRun] PowerShell 7 profil kurulumu simule edildi."
        return $true
    }

    $pwshPath = Get-WinUtilPowerShell7Path
    if (-not $pwshPath) {
        Step-WinUtilJob -Status "Installing PowerShell 7" -State "Indeterminate"
        Write-WinUtilLog -Component "Feature" -Message "PowerShell 7 not found, installing it first."

        Install-WinUtilWinget
        Install-WinUtilProgramWinget -Action Install -Programs @("Microsoft.PowerShell") | Out-Null

        # WinGet updates the persisted PATH, not this already-running process. Resolve the
        # standard install locations as well as the current PATH before deciding it failed.
        $pwshPath = Get-WinUtilPowerShell7Path
        if (-not $pwshPath) {
            throw "PowerShell 7 could not be installed, so the profile cannot be set up."
        }
    }

    Step-WinUtilJob -Status "Running the profile setup" -State "Indeterminate"

    $setupUrl = "https://github.com/ChrisTitusTech/powershell-profile/raw/main/setup.ps1"
    # Stop in the child, so a setup failure is a nonzero exit rather than a logged error and a
    # exit code of zero
    $output = & $pwshPath -NoProfile -NonInteractive -Command "`$ErrorActionPreference = 'Stop'; irm '$setupUrl' | iex" 2>&1
    $exitCode = $LASTEXITCODE

    $failures = 0
    foreach ($line in @($output)) {
        if ($line -is [System.Management.Automation.ErrorRecord]) {
            $failures++
            Write-WinUtilErrorRecord -ErrorRecord $line -Component "Feature" -Context "PowerShell profile setup"
        } elseif (-not [string]::IsNullOrWhiteSpace($line)) {
            Write-WinUtilLog -Component "Feature" -Message ([string]$line).Trim()
        }
    }

    if ($exitCode -ne 0) {
        throw "The profile setup script exited with code $exitCode."
    }

    if ($failures -gt 0) {
        throw "The profile setup script reported $failures error(s); see the log."
    }

    Write-WinUtilLog -Component "Feature" -Message "CTT PowerShell profile installed. Open a new PowerShell 7 session to use it."
}
