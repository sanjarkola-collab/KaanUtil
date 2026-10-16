function Get-KaanSecureStagingDirectory {
    <#
    .SYNOPSIS
        A hardened folder under ProgramData\KaanToolbox for files the elevated app writes and then runs.
    .DESCRIPTION
        KaanUtil runs elevated, but %TEMP% and %LOCALAPPDATA% belong to the same user's
        non-elevated processes. A script written there, hash-checked and then started in a new
        elevated process could be swapped between the check and the start by any of them: code
        running at medium integrity gets administrator rights without a UAC prompt (DriverManager.ps1,
        upstream tool scripts, the Scoop installer).

        Set-KaanSecureDirectory leaves only SYSTEM and Administrators able to write the folder and
        refuses one a standard user created first or turned into a junction. When it cannot harden
        the folder this returns $null and the caller does not run anything.
    .PARAMETER Name
        bin for files kept between runs (extracted bundled scripts), staging for one-off downloads,
        PackageCache for the installers and manifests winget installs from.
    .PARAMETER Unique
        Return a new subfolder of its own (a GUID name), for a download that is removed after use.
        It inherits the hardened folder's permissions, and two jobs never share one.
    .OUTPUTS
        [string] The folder, or $null.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [ValidateSet('bin', 'staging', 'PackageCache')]
        [string]$Name = 'staging',

        [switch]$Unique,

        [string]$Component = "Security"
    )

    $programData = if (-not [string]::IsNullOrWhiteSpace($env:ProgramData)) { $env:ProgramData } else { 'C:\ProgramData' }
    $path = [IO.Path]::Combine($programData, 'KaanToolbox', $Name)
    if ((Set-KaanSecureDirectory -Path $path -Component $Component) -ne $true) {
        Write-KaanUiLog -Level "ERROR" -Component $Component -Message "Calistirilacak dosyalar icin guvenli dizin hazirlanamadi; kullanicinin yazabildigi bir dizinden yonetici olarak calistirilmaz: $path"
        return $null
    }
    if ($Unique) {
        $path = Join-Path $path ([Guid]::NewGuid().ToString('N'))
        try {
            New-Item -ItemType Directory -Path $path -Force -ErrorAction Stop | Out-Null
        } catch {
            Write-KaanUiLog -Level "ERROR" -Component $Component -Message "Guvenli calisma alt dizini acilamadi ($path): $($_.Exception.Message)"
            return $null
        }
    }
    return $path
}
