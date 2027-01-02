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

    # The official installer runs from a file in its own process, the way Install-KaanUpstreamTool
    # runs upstream scripts. The previous version turned the download into a scriptblock (iex in
    # effect), which broke two ways: KaanUtil is elevated and the installer refuses an elevated
    # session without -RunAsAdmin; and run through iex it refuses with 'break' instead of 'exit',
    # which climbs to the nearest loop of whatever called it and skips the rest silently.
    # Downloaded and then run elevated: in %TEMP% the user's non-elevated processes could replace
    # the installer before it starts; only SYSTEM and Administrators write the staging folder
    $stagingDirectory = Get-KaanSecureStagingDirectory -Name 'staging' -Component "Package"
    if ([string]::IsNullOrWhiteSpace($stagingDirectory)) {
        Write-WinUtilLog -Component "Package" -Level "WARN" -Message "Scoop kurulmadi: guvenli calisma dizini hazirlanamadi."
        return
    }
    $installerPath = Join-Path $stagingDirectory ("KaanScoopInstall_{0}.ps1" -f [Guid]::NewGuid().ToString('N').Substring(0, 8))
    try {
        Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser -Force -ErrorAction SilentlyContinue
        if (Get-Command -Name 'Set-KaanTlsSecurityProtocol' -ErrorAction SilentlyContinue) {
            Set-KaanTlsSecurityProtocol
        } else {
            $tlsProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor [System.Net.SecurityProtocolType]::Tls12
            if ([System.Enum]::GetNames([System.Net.SecurityProtocolType]) -contains 'Tls13') {
                $tlsProtocol = $tlsProtocol -bor [System.Net.SecurityProtocolType]::Tls13
            }
            [System.Net.ServicePointManager]::SecurityProtocol = $tlsProtocol
        }
        Invoke-WebRequest -Uri "https://get.scoop.sh" -UseBasicParsing -TimeoutSec 60 -OutFile $installerPath -ErrorAction Stop

        $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
        $isElevated = ([Security.Principal.WindowsPrincipal]$identity).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
        # Quoted by hand: Windows PowerShell's Start-Process does not quote array elements, and
        # %TEMP% can contain spaces
        $argumentLine = "-NoProfile -ExecutionPolicy Bypass -File `"$installerPath`""
        if ($isElevated) { $argumentLine += " -RunAsAdmin" }

        $installProcess = $null
        try {
            $installProcess = Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe') -ArgumentList $argumentLine -Wait -PassThru -NoNewWindow
            if ($null -eq $installProcess -or $installProcess.ExitCode -ne 0) {
                $rc = if ($null -eq $installProcess) { 'null' } else { $installProcess.ExitCode }
                throw "The Scoop installer exited with code $rc."
            }
        } finally {
            if ($installProcess -is [System.IDisposable]) { $installProcess.Dispose() }
        }
    } catch {
        Write-WinUtilLog -Component "Package" -Level "ERROR" -Message "Scoop bootstrap failed: $($_.Exception.Message)"
        throw
    } finally {
        if (Test-Path -LiteralPath $installerPath -PathType Leaf) {
            Remove-Item -LiteralPath $installerPath -Force -ErrorAction SilentlyContinue
        }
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
    try {
        & $scoopCmd bucket add extras 2>$null
    } catch {
        Write-WinUtilLog -Level "WARN" -Component "Package" -Message "Scoop 'extras' deposu eklenemedi; extras'taki uygulamalar kurulamayabilir: $($_.Exception.Message)"
    }

    Write-WinUtilLog -Component "Package" -Message "Scoop installed successfully."
}