function Resolve-KaanBundledScript {
    <#
    .SYNOPSIS
        Returns an on-disk path for a helper script that ships with KaanUtil.

    .DESCRIPTION
        Prefers the copy in the KaanUtil folder ($sync.KaanRoot): tools\DriverManager.ps1 or
        assets\KaanProfile.ps1. When the compiled script runs without the source tree, the
        base64 copy that Compile.ps1 embedded in $sync.KaanEmbeddedScripts is decoded to
        %ProgramData%\KaanToolbox\bin\<Name> (hardened: only SYSTEM and Administrators write
        there), saved as UTF-8 with BOM so Windows PowerShell 5.1 reads its Turkish text
        correctly. An identical file already there is reused as is. Nothing is extracted when
        that folder cannot be hardened.

        DryRun uses the same folder: a DryRun still starts the helper elevated (DriverManager
        -Mode DryRun), so its copy must be just as safe from the user's own processes.

        Returns $null (with a warning) when neither copy is available.

    .PARAMETER Name
        DriverManager.ps1 or KaanProfile.ps1.

    .PARAMETER Root
        Overrides $sync.KaanRoot. Intended for tests.

    .PARAMETER DryRun
        Decode to %TEMP% rather than %LOCALAPPDATA%. $sync.DryRun has the same effect.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [ValidateSet('DriverManager.ps1', 'KaanProfile.ps1')]
        [string]$Name,

        [string]$Root,

        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    $writeBundleLog = {
        param([string]$Level, [string]$Text)
        if (Get-Command -Name Write-KaanUiLog -CommandType Function -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level $Level -Component "BundledScript" -Message $Text
        } elseif ($Level -eq "WARN" -or $Level -eq "ERROR") {
            Write-Warning $Text
        } else {
            Write-Verbose $Text
        }
    }

    $bundles = [ordered]@{
        'DriverManager.ps1' = 'tools\DriverManager.ps1'
        'KaanProfile.ps1'   = 'assets\KaanProfile.ps1'
    }
    $canonicalName = $null
    foreach ($bundleName in $bundles.Keys) {
        if ([string]::Equals($bundleName, $Name, [StringComparison]::OrdinalIgnoreCase)) {
            $canonicalName = $bundleName
            break
        }
    }

    if ([string]::IsNullOrWhiteSpace($Root) -and $null -ne $sync -and -not [string]::IsNullOrWhiteSpace([string]$sync.KaanRoot)) {
        $Root = [string]$sync.KaanRoot
    }
    if (-not [string]::IsNullOrWhiteSpace($Root)) {
        $localPath = [IO.Path]::GetFullPath([IO.Path]::Combine($Root, $bundles[$canonicalName]))
        if ([IO.File]::Exists($localPath)) {
            return $localPath
        }
    }

    $encoded = $null
    if ($null -ne $sync -and $null -ne $sync.KaanEmbeddedScripts) {
        $encoded = [string]$sync.KaanEmbeddedScripts[$canonicalName]
    }
    if ([string]::IsNullOrWhiteSpace($encoded)) {
        & $writeBundleLog "WARN" "$canonicalName bulunamadi: KaanUtil klasorunde yok ve derlenmis pakete gomulmemis."
        return $null
    }

    try {
        if ($encoded.StartsWith('RAW:', [StringComparison]::Ordinal)) {
            $rawBody = $encoded.Substring(4)
            $rawBody = $rawBody.Replace("'<<KAAN_HS_AT>>", "'@")
            $rawBody = $rawBody.Replace('<<KAAN_HS_AT_ESC>>', '<<KAAN_HS_AT>>')
            $decoded = [Text.UTF8Encoding]::new($false).GetBytes($rawBody)
        } elseif ($encoded.StartsWith('GZIP:', [StringComparison]::Ordinal)) {
            $gzRaw = [Convert]::FromBase64String($encoded.Substring(5))
            $msIn = New-Object System.IO.MemoryStream(,$gzRaw)
            $msOut = New-Object System.IO.MemoryStream
            try {
                $gzReader = New-Object System.IO.Compression.GZipStream($msIn, [System.IO.Compression.CompressionMode]::Decompress)
                try {
                    $gzReader.CopyTo($msOut)
                } finally {
                    $gzReader.Dispose()
                }
                $decoded = $msOut.ToArray()
            } finally {
                $msOut.Dispose()
                $msIn.Dispose()
            }
        } else {
            $decoded = [Convert]::FromBase64String($encoded)
        }
    } catch {
        & $writeBundleLog "WARN" "$canonicalName gomulu kopyasi cozulemedi: $($_.Exception.Message)"
        return $null
    }

    $hasBom = $decoded.Length -ge 3 -and $decoded[0] -eq 0xEF -and $decoded[1] -eq 0xBB -and $decoded[2] -eq 0xBF
    if ($hasBom) {
        $content = $decoded
    } else {
        $content = New-Object byte[] ($decoded.Length + 3)
        $content[0] = 0xEF
        $content[1] = 0xBB
        $content[2] = 0xBF
        [Array]::Copy($decoded, 0, $content, 3, $decoded.Length)
    }

    $getSha256 = {
        param([byte[]]$Bytes)
        $hasher = [System.Security.Cryptography.SHA256]::Create()
        try {
            return [BitConverter]::ToString($hasher.ComputeHash($Bytes)).Replace('-', '')
        } finally {
            $hasher.Dispose()
        }
    }

    # The copy is started in a new elevated process, in a DryRun too (DriverManager -Mode DryRun).
    # Under %LOCALAPPDATA% or %TEMP% the user's non-elevated processes could swap it between the
    # hash check and that start; the hardened folder only SYSTEM and Administrators can write.
    $targetDirectory = Get-KaanSecureStagingDirectory -Name 'bin' -Component "Bundle"
    if ([string]::IsNullOrWhiteSpace($targetDirectory)) {
        & $writeBundleLog "ERROR" "$canonicalName cikarilmadi: guvenli dizin hazirlanamadi."
        return $null
    }
    $targetPath = [IO.Path]::Combine($targetDirectory, $canonicalName)
    $expectedHash = & $getSha256 $content

    if ([IO.File]::Exists($targetPath)) {
        try {
            if ([string]::Equals((& $getSha256 ([IO.File]::ReadAllBytes($targetPath))), $expectedHash, [StringComparison]::Ordinal)) {
                return $targetPath
            }
        } catch {
            & $writeBundleLog "WARN" "Onceki $canonicalName kopyasi okunamadi, yeniden yaziliyor: $($_.Exception.Message)"
        }
    }

    if ($isDryRun) {
        & $writeBundleLog "INFO" "[DryRun] Gomulu $canonicalName yalnizca KaanUtil'in guvenli calisma klasorune cikariliyor (sistem ayari degismez): $targetPath"
    }

    try {
        [void][IO.Directory]::CreateDirectory($targetDirectory)
        [IO.File]::WriteAllBytes($targetPath, $content)
    } catch {
        & $writeBundleLog "WARN" "$canonicalName diske yazilamadi ($targetPath): $($_.Exception.Message)"
        return $null
    }

    # A fresh .ps1 is often held by an AV scan; the read-back threw then, past the $null contract
    try {
        $writtenHash = & $getSha256 ([IO.File]::ReadAllBytes($targetPath))
    } catch {
        & $writeBundleLog "WARN" "$canonicalName yazildi ama dogrulama icin okunamadi ($targetPath): $($_.Exception.Message)"
        return $null
    }
    if (-not [string]::Equals($writtenHash, $expectedHash, [StringComparison]::Ordinal)) {
        & $writeBundleLog "WARN" "$canonicalName yazildi ama icerik dogrulanamadi: $targetPath"
        return $null
    }

    & $writeBundleLog "INFO" "Gomulu $canonicalName cikarildi: $targetPath"
    return $targetPath
}
