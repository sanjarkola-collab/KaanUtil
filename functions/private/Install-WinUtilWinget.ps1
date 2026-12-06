function Install-WinUtilWinget {
    <#

    .SYNOPSIS
        Installs WinGet if not already installed.

    .DESCRIPTION
        installs winGet if needed
    #>
    param(
        [switch]$Force
    )

    # The repair action needs Repair-WinGetPackageManager to run even when winget is detected,
    # which is the case a broken installation presents
    if (-not $Force -and (Test-WinUtilPackageManager -winget) -eq "installed") {
        return
    }

    if ($null -ne $sync -and $sync.Offline -eq $true) {
        $offlineMsg = "Cevrimdisi kip etkin: WinGet indirilemiyor veya onarilamiyor."
        if (Get-Command -Name 'Write-WinUtilLog' -ErrorAction SilentlyContinue) {
            Write-WinUtilLog -Level "ERROR" -Component "Package" -Message $offlineMsg
        }
        throw [System.InvalidOperationException]::new($offlineMsg)
    }

    if ($Force) {
        Write-Host "WinGet kurulumu onariliyor..." -ForegroundColor Yellow
    } else {
        Write-Host "WinGet kurulu degil. Kurulum baslatiliyor..." -ForegroundColor Yellow
    }

    if (Get-Command -Name 'Set-KaanTlsSecurityProtocol' -ErrorAction SilentlyContinue) {
        Set-KaanTlsSecurityProtocol
    } else {
        $tlsProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor [System.Net.SecurityProtocolType]::Tls12
        if ([System.Enum]::GetNames([System.Net.SecurityProtocolType]) -contains 'Tls13') {
            $tlsProtocol = $tlsProtocol -bor [System.Net.SecurityProtocolType]::Tls13
        }
        [System.Net.ServicePointManager]::SecurityProtocol = $tlsProtocol
    }

    $installed = $false
    try {
        Install-PackageProvider -Name NuGet -MinimumVersion 2.8.5.201 -Force -Confirm:$false -ErrorAction Stop | Out-Null
        try {
            Install-Module -Name Microsoft.WinGet.Client -Scope AllUsers -Force -AllowClobber -Confirm:$false -ErrorAction Stop
        } catch {
            Install-Module -Name Microsoft.WinGet.Client -Scope CurrentUser -Force -AllowClobber -Confirm:$false -ErrorAction Stop
        }
        Import-Module -Name Microsoft.WinGet.Client -Force -ErrorAction Stop
        try {
            Repair-WinGetPackageManager -AllUsers -ErrorAction Stop
        } catch {
            Repair-WinGetPackageManager -ErrorAction Stop
        }
        $installed = $true
    } catch {
        if (Get-Command -Name 'Write-WinUtilLog' -ErrorAction SilentlyContinue) {
            Write-WinUtilLog -Level "WARN" -Component "Package" -Message "Microsoft.WinGet.Client ile kurulum basarisiz oldu, dogrudan AppX paketi deneniyor: $($_.Exception.Message)"
        }
    }

    if (-not $installed) {
        $stagingDir = if (Get-Command -Name 'Get-KaanSecureStagingDirectory' -ErrorAction SilentlyContinue) {
            Get-KaanSecureStagingDirectory -Name 'staging' -Component 'Package'
        } else {
            $null
        }
        $bundleDir = if (-not [string]::IsNullOrWhiteSpace($stagingDir)) { $stagingDir } else { [System.IO.Path]::GetTempPath() }
        if (-not (Test-Path -LiteralPath $bundleDir -PathType Container)) {
            $null = New-Item -Path $bundleDir -ItemType Directory -Force
        }
        $bundlePath = Join-Path $bundleDir ("Microsoft.DesktopAppInstaller_{0}.msixbundle" -f [Guid]::NewGuid().ToString('N').Substring(0, 8))
        try {
            Invoke-WebRequest -Uri 'https://aka.ms/getwinget' -OutFile $bundlePath -UseBasicParsing -TimeoutSec 120 -ErrorAction Stop
            Add-AppxPackage -Path $bundlePath -ErrorAction Stop
        } finally {
            if (Test-Path -LiteralPath $bundlePath -PathType Leaf) {
                Remove-Item -LiteralPath $bundlePath -Force -ErrorAction SilentlyContinue
            }
        }
    }

    # Refresh PATH in current process for fresh PCs
    $existing = $env:PATH -split ';' | Where-Object { $_ }
    $persisted = @(
        [System.Environment]::GetEnvironmentVariable("Path", "Machine")
        [System.Environment]::GetEnvironmentVariable("Path", "User")
    ) -join ';' -split ';' | Where-Object { $_ }
    if (-not [string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) {
        $windowsApps = Join-Path $env:LOCALAPPDATA "Microsoft\WindowsApps"
        if (Test-Path -LiteralPath $windowsApps -PathType Container) {
            $persisted = @($persisted) + @($windowsApps)
        }
    }
    $missing = $persisted | Where-Object { $_ -and $existing -notcontains $_ } | Select-Object -Unique
    if ($missing) {
        $env:PATH = (@($existing) + @($missing)) -join ';'
    }
}
