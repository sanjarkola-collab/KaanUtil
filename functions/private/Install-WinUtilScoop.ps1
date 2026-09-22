function Install-WinUtilScoop {
    <#
    .SYNOPSIS
        Installs Scoop if it is not already present
    #>

    $scoopCmd = Get-Command scoop.cmd, scoop.ps1, scoop -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($scoopCmd) {
        return
    }

    Write-WinUtilLog -Component "Package" -Message "Scoop is not installed, installing it now."
    Step-WinUtilJob -Status "Installing Scoop" -State "Indeterminate"

    try {
        Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser -Force -ErrorAction SilentlyContinue
        [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor [System.Net.SecurityProtocolType]::Tls12
        $installScript = Invoke-RestMethod -Uri "https://get.scoop.sh" -UseBasicParsing -TimeoutSec 60
        Invoke-Command -ScriptBlock ([scriptblock]::Create($installScript))
    } catch {
        Write-WinUtilLog -Component "Package" -Level "WARN" -Message "Scoop bootstrap exception: $($_.Exception.Message)"
    }

    # Refresh PATH in current runspace
    $existing = $env:PATH -split ';' | Where-Object { $_ }
    $persisted = @(
        [System.Environment]::GetEnvironmentVariable("Path", "Machine")
        [System.Environment]::GetEnvironmentVariable("Path", "User")
    ) -join ';' -split ';' | Where-Object { $_ }

    $missing = $persisted | Where-Object { $existing -notcontains $_ }
    if ($missing) {
        $env:PATH = (@($existing) + @($missing)) -join ';'
    }

    $scoopCmd = Get-Command scoop.cmd, scoop.ps1, scoop -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $scoopCmd) {
        # Check standard Scoop install location
        $scoopSh = Join-Path $env:USERPROFILE "scoop\shims"
        if (Test-Path -LiteralPath $scoopSh) {
            $env:PATH = "$scoopSh;$env:PATH"
        }
    }

    $scoopCmd = Get-Command scoop.cmd, scoop.ps1, scoop -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $scoopCmd) {
        throw "Scoop was installed but scoop is still not on PATH."
    }

    # Add extras bucket
    try { & $scoopCmd bucket add extras 2>$null } catch {}

    Write-WinUtilLog -Component "Package" -Message "Scoop installed successfully."
}