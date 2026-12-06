function Get-KaanTrustedWingetPath {
    <#
    .SYNOPSIS
        Microsoft Desktop App Installer paketindeki imzali winget.exe yolunu dondurur.
    #>
    [CmdletBinding()]
    param()

    try {
        if (Get-Command -Name 'Import-KaanAppxCompatModule' -ErrorAction SilentlyContinue) {
            Import-KaanAppxCompatModule
        }
        $package = Get-AppxPackage -Name "Microsoft.DesktopAppInstaller" -ErrorAction Stop |
            Sort-Object Version -Descending |
            Select-Object -First 1
        if (-not $package -or [string]::IsNullOrWhiteSpace([string]$package.InstallLocation)) { return $null }

        $candidate = Join-Path $package.InstallLocation "winget.exe"
        if (-not (Test-Path -LiteralPath $candidate -PathType Leaf)) { return $null }
        $resolved = (Resolve-Path -LiteralPath $candidate -ErrorAction Stop).Path
        $windowsAppsRoot = (Join-Path ([Environment]::GetFolderPath([Environment+SpecialFolder]::ProgramFiles)) "WindowsApps") + [IO.Path]::DirectorySeparatorChar
        if (-not $resolved.StartsWith($windowsAppsRoot, [StringComparison]::OrdinalIgnoreCase)) { return $null }

        $signature = Microsoft.PowerShell.Security\Get-AuthenticodeSignature -LiteralPath $resolved -ErrorAction Stop
        $publisher = if ($signature.SignerCertificate) { [string]$signature.SignerCertificate.Subject } else { "" }
        if ($signature.Status -ne "Valid" -or $publisher -notmatch "Microsoft") { return $null }
        return $resolved
    } catch {
        return $null
    }
}
