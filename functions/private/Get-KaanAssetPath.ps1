function Get-KaanAssetPath {
    <#
    .SYNOPSIS
        Resolves a file shipped with KaanUtil (assets, tools, config) to a full path.

    .DESCRIPTION
        The root is $sync.KaanRoot, which scripts/start.ps1 sets once at launch (the repository
        folder that holds config\ and assets\). $PSScriptRoot is never used: the interface and
        worker runspaces rebuild every function from its text, and there it is empty.

        With -Verify the file must be listed in assets/offline/manifest.json and its SHA-256
        must match the pinned value. The manifest is the copy Compile.ps1 embedded
        ($sync.KaanOfflineManifest); when that is missing the file on disk is read instead.

        Returns $null and logs a warning when the root is unknown, the file is missing, it is
        not in the manifest, or its size or hash does not match. Offline-capable features call
        this first and fall back to the network only after a $null.

    .PARAMETER RelativePath
        Path relative to the KaanUtil root, for example 'assets\offline\stevenblack-hosts.zip'.
        A bare file name that is not present at the root is looked up under assets\offline.

    .PARAMETER Verify
        Require a manifest entry and a matching SHA-256 before returning the path.

    .PARAMETER Root
        Overrides $sync.KaanRoot. Intended for tests.

    .EXAMPLE
        $zip = Get-KaanAssetPath -RelativePath 'assets\offline\goodbyedpi-0.2.3rc3-turkey.zip' -Verify
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$RelativePath,

        [switch]$Verify,

        [string]$Root
    )

    $writeAssetWarning = {
        param([string]$Text)
        if (Get-Command -Name Write-KaanUiLog -CommandType Function -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level "WARN" -Component "OfflineAsset" -Message $Text
        } else {
            Write-Warning $Text
        }
    }

    if ([string]::IsNullOrWhiteSpace($Root)) {
        if ($null -ne $sync -and -not [string]::IsNullOrWhiteSpace([string]$sync.KaanRoot)) {
            $Root = [string]$sync.KaanRoot
        }
    }
    if ([string]::IsNullOrWhiteSpace($Root)) {
        & $writeAssetWarning "KaanUtil kok dizini bilinmiyor (`$sync.KaanRoot bos); yerel dosya aranamadi: $RelativePath"
        return $null
    }

    if ([string]::IsNullOrWhiteSpace($RelativePath) -or [IO.Path]::IsPathRooted($RelativePath)) {
        & $writeAssetWarning "Gecersiz yerel dosya yolu (goreli olmali): '$RelativePath'"
        return $null
    }

    $normalized = $RelativePath.Trim().Replace('/', '\').TrimStart('\')
    $segments = @($normalized.Split('\') | Where-Object { $_ -ne '' })
    if ($segments.Count -eq 0 -or @($segments | Where-Object { $_ -eq '..' -or $_ -eq '.' }).Count -gt 0) {
        & $writeAssetWarning "Gecersiz yerel dosya yolu: '$RelativePath'"
        return $null
    }
    $normalized = $segments -join '\'

    $offlinePrefix = 'assets\offline\'
    $fullPath = [IO.Path]::GetFullPath([IO.Path]::Combine($Root, $normalized))
    if ($segments.Count -eq 1 -and -not [IO.File]::Exists($fullPath)) {
        $offlineCandidate = [IO.Path]::GetFullPath([IO.Path]::Combine($Root, $offlinePrefix + $normalized))
        if ([IO.File]::Exists($offlineCandidate)) {
            $normalized = $offlinePrefix + $normalized
            $fullPath = $offlineCandidate
        }
    }

    if (-not [IO.File]::Exists($fullPath)) {
        & $writeAssetWarning "Yerel dosya bulunamadi: $fullPath"
        return $null
    }

    if (-not $Verify) {
        return $fullPath
    }

    if (-not $normalized.StartsWith($offlinePrefix, [StringComparison]::OrdinalIgnoreCase)) {
        & $writeAssetWarning "Dogrulama istendi ama dosya assets\offline altinda degil (manifest disi): $normalized"
        return $null
    }

    $manifest = $null
    if ($null -ne $sync -and $null -ne $sync.KaanOfflineManifest) {
        $manifest = $sync.KaanOfflineManifest
    }
    if ($manifest -is [string]) {
        try {
            $manifest = ConvertFrom-Json -InputObject $manifest -ErrorAction Stop
        } catch {
            $manifest = $null
        }
    }
    if ($null -eq $manifest) {
        $manifestPath = [IO.Path]::Combine($Root, 'assets\offline\manifest.json')
        if ([IO.File]::Exists($manifestPath)) {
            try {
                $manifest = ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($manifestPath, [Text.Encoding]::UTF8)) -ErrorAction Stop
            } catch {
                & $writeAssetWarning "Cevrimdisi manifest okunamadi ($manifestPath): $($_.Exception.Message)"
                return $null
            }
        }
    }
    if ($null -eq $manifest -or $null -eq $manifest.PSObject.Properties['assets']) {
        & $writeAssetWarning "Cevrimdisi manifest yok; $normalized dogrulanamadi."
        return $null
    }

    $entryName = $normalized.Substring($offlinePrefix.Length)
    $entry = $null
    foreach ($candidate in @($manifest.assets)) {
        if ($null -eq $candidate -or $null -eq $candidate.PSObject.Properties['file']) {
            continue
        }
        if ([string]::Equals(([string]$candidate.file).Replace('/', '\'), $entryName, [StringComparison]::OrdinalIgnoreCase)) {
            $entry = $candidate
            break
        }
    }
    if ($null -eq $entry) {
        & $writeAssetWarning "Dosya cevrimdisi manifestte listelenmiyor: $entryName"
        return $null
    }

    $expectedHash = if ($null -ne $entry.PSObject.Properties['sha256']) { ([string]$entry.sha256).Trim() } else { '' }
    if ($expectedHash -cnotmatch '^[0-9A-Fa-f]{64}$') {
        & $writeAssetWarning "Manifestte gecerli bir SHA-256 yok: $entryName"
        return $null
    }

    if ($null -ne $entry.PSObject.Properties['size'] -and $null -ne $entry.size) {
        $actualSize = (New-Object System.IO.FileInfo -ArgumentList $fullPath).Length
        if ($actualSize -ne [long]$entry.size) {
            & $writeAssetWarning "Boyut uyusmuyor: $entryName (beklenen $($entry.size), bulunan $actualSize bayt). Dosya kullanilmayacak."
            return $null
        }
    }

    $actualHash = $null
    $stream = $null
    $hasher = [System.Security.Cryptography.SHA256]::Create()
    try {
        $stream = [IO.File]::Open($fullPath, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::Read)
        $actualHash = [BitConverter]::ToString($hasher.ComputeHash($stream)).Replace('-', '')
    } catch {
        & $writeAssetWarning "SHA-256 hesaplanamadi ($fullPath): $($_.Exception.Message)"
        return $null
    } finally {
        if ($null -ne $stream) { $stream.Dispose() }
        $hasher.Dispose()
    }

    if (-not [string]::Equals($actualHash, $expectedHash, [StringComparison]::OrdinalIgnoreCase)) {
        & $writeAssetWarning "SHA-256 uyusmuyor: $entryName (beklenen $expectedHash, bulunan $actualHash). Dosya kullanilmayacak."
        return $null
    }

    return $fullPath
}
