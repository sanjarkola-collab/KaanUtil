function Resolve-KaanBundledScript {
    <#
    .SYNOPSIS
        Returns an on-disk path for a helper script that ships with KaanUtil.

    .DESCRIPTION
        Prefers the copy in the KaanUtil folder ($sync.KaanRoot): tools\DriverManager.ps1 or
        assets\KaanProfile.ps1. When the compiled script runs without the source tree, the
        base64 copy that Compile.ps1 embedded in $sync.KaanEmbeddedScripts is decoded to
        %LOCALAPPDATA%\KaanUtil\bin\<Name>, saved as UTF-8 with BOM so Windows PowerShell 5.1
        reads its Turkish text correctly. An identical file already there is reused as is.

        DryRun writes nothing outside %TEMP%: the embedded copy is decoded to
        %TEMP%\KaanUtil\bin instead, so a DryRun launch of the helper still has a file to run.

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
        $decoded = [Convert]::FromBase64String($encoded)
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

    $baseDirectory = if (-not $isDryRun -and -not [string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) {
        $env:LOCALAPPDATA
    } else {
        [IO.Path]::GetTempPath()
    }
    $targetDirectory = [IO.Path]::Combine($baseDirectory, 'KaanUtil\bin')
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
        & $writeBundleLog "INFO" "[DryRun] Gomulu $canonicalName yalnizca gecici klasore cikariliyor (sistem degismez): $targetPath"
    }

    try {
        [void][IO.Directory]::CreateDirectory($targetDirectory)
        [IO.File]::WriteAllBytes($targetPath, $content)
    } catch {
        & $writeBundleLog "WARN" "$canonicalName diske yazilamadi ($targetPath): $($_.Exception.Message)"
        return $null
    }

    if (-not [string]::Equals((& $getSha256 ([IO.File]::ReadAllBytes($targetPath))), $expectedHash, [StringComparison]::Ordinal)) {
        & $writeBundleLog "WARN" "$canonicalName yazildi ama icerik dogrulanamadi: $targetPath"
        return $null
    }

    & $writeBundleLog "INFO" "Gomulu $canonicalName cikarildi: $targetPath"
    return $targetPath
}
