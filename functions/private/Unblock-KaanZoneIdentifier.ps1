function Unblock-KaanZoneIdentifier {
    <#
    .SYNOPSIS
        Scans local writable script directories for Zone.Identifier alternate data streams and unblocks them.
    .DESCRIPTION
        Files downloaded from the internet via browser or ZIP carry a Zone.Identifier NTFS ADS
        that causes Windows PowerShell 5.1 under RemoteSigned policy to prompt or block execution.
        Skips UNC paths, non-local drives, and read-only locations safely.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [string]$Path,
        [switch]$DryRun
    )

    if ([string]::IsNullOrWhiteSpace($Path) -and $null -ne $sync -and -not [string]::IsNullOrWhiteSpace([string]$sync.KaanRoot)) {
        $Path = [string]$sync.KaanRoot
    }

    $blockedPaths = [System.Collections.Generic.List[string]]::new()
    $unblockedPaths = [System.Collections.Generic.List[string]]::new()
    $isLocal = $false
    $isWritable = $false

    if ([string]::IsNullOrWhiteSpace($Path)) {
        return [PSCustomObject]@{
            Path           = $Path
            IsLocal        = $false
            IsWritable     = $false
            BlockedCount   = 0
            UnblockedCount = 0
            BlockedPaths   = @()
            UnblockedPaths = @()
        }
    }

    try {
        if ($Path.StartsWith('\\', [System.StringComparison]::Ordinal) -or $Path.StartsWith('//', [System.StringComparison]::Ordinal)) {
            $isUnc = $true
        } else {
            $fullPath = [System.IO.Path]::GetFullPath($Path)
            $isUnc = $fullPath.StartsWith('\\', [System.StringComparison]::Ordinal)
            if (-not $isUnc) {
                try {
                    $uri = [System.Uri]::new($fullPath)
                    if ($uri.IsUnc) { $isUnc = $true }
                } catch {
                    $isUnc = $false
                }
            }

            if (-not $isUnc) {
                $root = [System.IO.Path]::GetPathRoot($fullPath)
                if (-not [string]::IsNullOrWhiteSpace($root) -and $root.Length -ge 2 -and $root[1] -eq ':') {
                    $drive = [System.IO.DriveInfo]::new($root)
                    $isLocal = ($drive.DriveType -eq [System.IO.DriveType]::Fixed -or $drive.DriveType -eq [System.IO.DriveType]::Removable)
                }
            }
        }
    } catch {
        $isLocal = $false
    }

    $dirExists = $false
    if ($isLocal) {
        try {
            $dirExists = [bool](Test-Path -LiteralPath $Path -PathType Container -ErrorAction SilentlyContinue)
        } catch {
            $dirExists = $false
        }
    }

    if (-not $isLocal -or -not $dirExists) {
        return [PSCustomObject]@{
            Path           = $Path
            IsLocal        = $false
            IsWritable     = $false
            BlockedCount   = 0
            UnblockedCount = 0
            BlockedPaths   = @()
            UnblockedPaths = @()
        }
    }

    if (-not $DryRun) {
        try {
            $probePath = Join-Path $Path (".kaan_write_probe_{0}.tmp" -f [Guid]::NewGuid().ToString('N').Substring(0, 8))
            [System.IO.File]::WriteAllText($probePath, '', [System.Text.UTF8Encoding]::new($false))
            Remove-Item -LiteralPath $probePath -Force -ErrorAction SilentlyContinue
            $isWritable = $true
        } catch {
            $isWritable = $false
        }
    } else {
        $isWritable = $false
    }

    $targetExtensions = @('.ps1', '.psm1', '.psd1', '.cmd')
    try {
        $files = Get-ChildItem -LiteralPath $Path -Recurse -File -ErrorAction SilentlyContinue |
            Where-Object { $targetExtensions -contains $_.Extension.ToLowerInvariant() }

        foreach ($file in @($files)) {
            $stream = Get-Item -LiteralPath $file.FullName -Stream 'Zone.Identifier' -ErrorAction SilentlyContinue
            if ($null -ne $stream) {
                $blockedPaths.Add($file.FullName)
                if (-not $DryRun -and $isWritable) {
                    Unblock-File -LiteralPath $file.FullName -ErrorAction SilentlyContinue
                    $remaining = Get-Item -LiteralPath $file.FullName -Stream 'Zone.Identifier' -ErrorAction SilentlyContinue
                    if ($null -eq $remaining) {
                        $unblockedPaths.Add($file.FullName)
                    }
                }
            }
        }
    } catch {
        Write-Verbose "Zone.Identifier taramasi tamamlanamadi: $($_.Exception.Message)"
    }

    return [PSCustomObject]@{
        Path           = $Path
        IsLocal        = $isLocal
        IsWritable     = $isWritable
        BlockedCount   = $blockedPaths.Count
        UnblockedCount = $unblockedPaths.Count
        BlockedPaths   = $blockedPaths.ToArray()
        UnblockedPaths = $unblockedPaths.ToArray()
    }
}
