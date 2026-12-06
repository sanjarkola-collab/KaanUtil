function Test-KaanAppxProtected {
    <#
    .SYNOPSIS
        Checks whether an AppX package ID or WPFAppx key is protected by the allowlist.
    .PARAMETER PackageIdOrKey
        An AppX PackageId (e.g. Microsoft.WindowsStore) or WPFAppx* config key.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$PackageIdOrKey
    )

    if ([string]::IsNullOrWhiteSpace($PackageIdOrKey)) {
        return $false
    }

    $candidate = $PackageIdOrKey.Trim()
    $appxConfig = if ($null -ne $sync -and $null -ne $sync.configs -and $null -ne $sync.configs.appx) {
        $sync.configs.appx
    } else {
        $null
    }

    if ($null -ne $appxConfig -and $null -ne $appxConfig.PSObject.Properties[$candidate]) {
        $entry = $appxConfig.$candidate
        if ($null -ne $entry.PSObject.Properties['Protected'] -and $entry.Protected -eq $true) {
            return $true
        }
        if (-not [string]::IsNullOrWhiteSpace([string]$entry.PackageId)) {
            $candidate = [string]$entry.PackageId
        }
    }

    $allowlist = if ($null -ne $sync -and $null -ne $sync.configs -and $null -ne $sync.configs.appx_allowlist) {
        $sync.configs.appx_allowlist
    } else {
        $null
    }

    $protectedList = if ($null -ne $allowlist -and $null -ne $allowlist.ProtectedPackages) {
        @($allowlist.ProtectedPackages)
    } else {
        @(
            'Microsoft.WindowsStore',
            'Microsoft.StorePurchaseApp',
            'Microsoft.DesktopAppInstaller',
            'Microsoft.SecHealthUI',
            'Microsoft.VCLibs',
            'Microsoft.UI.Xaml',
            'Microsoft.NET.Native',
            'Microsoft.Services.Store.Engagement',
            'Microsoft.Windows.ShellExperienceHost',
            'Microsoft.Windows.StartMenuExperienceHost',
            'Microsoft.XboxIdentityProvider',
            'Microsoft.XboxGamingOverlay',
            'Microsoft.Xbox.TCUI',
            'Microsoft.WindowsCalculator',
            'Microsoft.WindowsCamera',
            'Microsoft.Windows.Photos',
            'Microsoft.WindowsNotepad',
            'Microsoft.ScreenSketch',
            'Microsoft.Paint'
        )
    }

    foreach ($pkg in $protectedList) {
        if ([string]::IsNullOrWhiteSpace([string]$pkg)) { continue }
        $p = ([string]$pkg).Trim()
        if ([string]::Equals($candidate, $p, [System.StringComparison]::OrdinalIgnoreCase) -or
            $candidate.StartsWith("$p.", [System.StringComparison]::OrdinalIgnoreCase) -or
            $candidate.StartsWith("${p}_", [System.StringComparison]::OrdinalIgnoreCase)) {
            return $true
        }
    }

    return $false
}
