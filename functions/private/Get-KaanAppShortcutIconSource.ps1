function Get-KaanAppShortcutIconSource {
    <#
    .SYNOPSIS
        Installed application shortcut (.lnk) & App Paths icon resolver for app cards.
    .DESCRIPTION
        Indexes Start Menu (User & Common Programs), Desktop, Pinned Taskbar,
        and Registry App Paths. Uses strict brand token filtering and stop-word
        pruning to eliminate false-positive cross-app icon mismatches (e.g.
        preventing 'Visual Studio Code' from matching 'Claude Code' or 'Cursor',
        and preventing 'GitHub Desktop' from matching 'GitKraken' or 'Git').
        Extracted icons are cached in $sync to avoid rescanning.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [AllowNull()][AllowEmptyString()][string]$Name,
        [AllowNull()][AllowEmptyString()][string]$Key,
        [AllowNull()][AllowEmptyString()][string]$Winget,
        [string[]]$ShortcutRoots
    )

    if ([string]::IsNullOrWhiteSpace($Name) -and [string]::IsNullOrWhiteSpace($Key) -and [string]::IsNullOrWhiteSpace($Winget)) {
        return $null
    }

    try {
        Add-Type -AssemblyName PresentationCore -ErrorAction SilentlyContinue | Out-Null
        Add-Type -AssemblyName WindowsBase -ErrorAction SilentlyContinue | Out-Null
        Add-Type -AssemblyName System.Drawing -ErrorAction SilentlyContinue | Out-Null
    } catch {
        Write-KaanUiLog -Level "DEBUG" -Component "AppIcon" -Message "WPF/ikon derlemeleri yuklenemedi: $($_.Exception.Message)"
        return $null
    }

    if ($null -eq $script:KaanAppResolvedIconCache) {
        $script:KaanAppResolvedIconCache = @{}
    }
    $resolvedCacheKey = "$Name|$Key|$Winget|" + ($ShortcutRoots -join ';')
    if ($script:KaanAppResolvedIconCache.ContainsKey($resolvedCacheKey)) {
        return $script:KaanAppResolvedIconCache[$resolvedCacheKey]
    }

    $cacheKey = 'KaanAppShortcutIconIndex'
    if ($null -eq $script:KaanAppShortcutIconIndex -or ($null -ne $ShortcutRoots -and $ShortcutRoots.Count -gt 0)) {
        $index = [System.Collections.Generic.List[object]]::new()
        $shell = $null
        try { $shell = New-Object -ComObject WScript.Shell } catch { $shell = $null }

        # 1. Start Menu Programs (recursive up to depth 3)
        $recurseRoots = @(
            [Environment]::GetFolderPath('Programs'),
            [Environment]::GetFolderPath('CommonPrograms'),
            (Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs')
        )
        if ($null -ne $ShortcutRoots) {
            $recurseRoots = @($recurseRoots + $ShortcutRoots)
        }
        $recurseRoots = @($recurseRoots | Where-Object { -not [string]::IsNullOrWhiteSpace($_) -and (Test-Path -LiteralPath $_) } | Select-Object -Unique)

        foreach ($r in $recurseRoots) {
            foreach ($lnk in @(Get-ChildItem -LiteralPath $r -Filter '*.lnk' -Recurse -Depth 3 -ErrorAction SilentlyContinue)) {
                $target = $null
                $iconLocation = $null
                if ($null -ne $shell) {
                    try {
                        $shortcut = $shell.CreateShortcut($lnk.FullName)
                        $target = $shortcut.TargetPath
                        $iconLocation = $shortcut.IconLocation
                    } catch {
                        $target = $null
                        $iconLocation = $null
                    }
                }
                $tokens = @(($lnk.BaseName + ' ' + [IO.Path]::GetFileNameWithoutExtension([string]$target)).ToLowerInvariant() -split '[^a-z0-9]+' | Where-Object { $_.Length -ge 2 })
                $tokenSet = [System.Collections.Generic.HashSet[string]]::new([string[]]@($tokens), [System.StringComparer]::OrdinalIgnoreCase)
                $index.Add([pscustomobject]@{
                    Name         = $lnk.BaseName
                    FullName     = $lnk.FullName
                    TargetPath   = $target
                    IconLocation = $iconLocation
                    Tokens       = $tokens
                    TokenSet     = $tokenSet
                }) | Out-Null
            }
        }

        # 2. Desktop & Pinned Taskbar (flat, non-recursive for instant performance)
        $flatRoots = @(
            [Environment]::GetFolderPath('Desktop'),
            [Environment]::GetFolderPath('CommonDesktopDirectory'),
            (Join-Path $env:APPDATA 'Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar')
        ) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) -and (Test-Path -LiteralPath $_) } | Select-Object -Unique

        foreach ($r in $flatRoots) {
            foreach ($lnk in @(Get-ChildItem -LiteralPath $r -Filter '*.lnk' -ErrorAction SilentlyContinue)) {
                $target = $null
                $iconLocation = $null
                if ($null -ne $shell) {
                    try {
                        $shortcut = $shell.CreateShortcut($lnk.FullName)
                        $target = $shortcut.TargetPath
                        $iconLocation = $shortcut.IconLocation
                    } catch {
                        $target = $null
                        $iconLocation = $null
                    }
                }
                $tokens = @(($lnk.BaseName + ' ' + [IO.Path]::GetFileNameWithoutExtension([string]$target)).ToLowerInvariant() -split '[^a-z0-9]+' | Where-Object { $_.Length -ge 2 })
                $tokenSet = [System.Collections.Generic.HashSet[string]]::new([string[]]@($tokens), [System.StringComparer]::OrdinalIgnoreCase)
                $index.Add([pscustomobject]@{
                    Name         = $lnk.BaseName
                    FullName     = $lnk.FullName
                    TargetPath   = $target
                    IconLocation = $iconLocation
                    Tokens       = $tokens
                    TokenSet     = $tokenSet
                }) | Out-Null
            }
        }

        # 3. Registry App Paths (HKLM & HKCU)
        foreach ($hive in @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths', 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths')) {
            if (Test-Path -LiteralPath $hive) {
                foreach ($k in @(Get-ChildItem -LiteralPath $hive -ErrorAction SilentlyContinue)) {
                    try {
                        $val = (Get-ItemProperty -LiteralPath $k.PSPath -ErrorAction SilentlyContinue).'(default)'
                        if ($val -and (Test-Path -LiteralPath $val -PathType Leaf)) {
                            $base = [IO.Path]::GetFileNameWithoutExtension($k.PSChildName)
                            $tokens = @(($base + ' ' + [IO.Path]::GetFileNameWithoutExtension($val)).ToLowerInvariant() -split '[^a-z0-9]+' | Where-Object { $_.Length -ge 2 })
                            $tokenSet = [System.Collections.Generic.HashSet[string]]::new([string[]]@($tokens), [System.StringComparer]::OrdinalIgnoreCase)
                            $index.Add([pscustomobject]@{
                                Name         = $k.PSChildName
                                FullName     = $val
                                TargetPath   = $val
                                IconLocation = $val
                                Tokens       = $tokens
                                TokenSet     = $tokenSet
                            }) | Out-Null
                        }
                    } catch {
                        Write-Verbose ("AppIcon kayit okunamadi: " + $_.Exception.Message)
                    }
                }
            }
        }

        $script:KaanAppShortcutIconIndex = $index
        if ($null -ne (Get-Variable -Name sync -Scope Global -ErrorAction SilentlyContinue).Value) {
            try { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)[$cacheKey] = $index } catch { Write-Verbose ("AppIcon onbellek yazilamadi: " + $_.Exception.Message) }
        }
    }

    $stopWords = [System.Collections.Generic.HashSet[string]]::new([string[]]@(
        'code', 'git', 'studio', 'desktop', 'app', 'apps', 'editor', 'reader', 'community',
        'pro', 'free', 'client', 'browser', 'manager', 'terminal', 'sdk', 'cli', 'tool',
        'tools', 'fast', 'ultra', 'lts', 'prompt', 'engine', 'diff', 'gui', 'version',
        'edition', 'x64', 'x86', '64bit', '32bit', 'v2', 'v3', 'v4', 'v5', 'basic',
        'web', 'net', 'online', 'suite', 'viewer', 'player', 'pack', 'package', 'open',
        'source', 'official', 'setup', 'installer'
    ), [System.StringComparer]::OrdinalIgnoreCase)

    $lookupName = if (-not [string]::IsNullOrWhiteSpace($Name)) { $Name } else { ($Key -replace '^WPFInstall', '') }
    $nameTokens = @($lookupName.ToLowerInvariant() -split '[^a-z0-9]+' | Where-Object { $_.Length -ge 2 })
    $brandTokens = @($nameTokens | Where-Object { -not $stopWords.Contains($_) })

    if ($brandTokens.Count -eq 0 -and $nameTokens.Count -eq 0) { return $null }

    $best = $null
    $bestScore = 0

    foreach ($entry in @($script:KaanAppShortcutIconIndex)) {
        $score = 0
        $entryTokenSet = $entry.TokenSet
        if ($null -eq $entryTokenSet) {
            $entryTokenSet = [System.Collections.Generic.HashSet[string]]::new([string[]]@($entry.Tokens), [System.StringComparer]::OrdinalIgnoreCase)
        }

        if ($brandTokens.Count -gt 0) {
            $hasBrand = $false
            foreach ($bt in $brandTokens) {
                if ($entryTokenSet.Contains($bt)) {
                    $hasBrand = $true
                    $score += 20
                }
            }
            if (-not $hasBrand) { continue }
        } else {
            $matched = $false
            foreach ($nt in $nameTokens) {
                if ($entryTokenSet.Contains($nt)) {
                    $matched = $true
                    $score += 15
                }
            }
            if (-not $matched) { continue }
        }

        # Exact Name match gets a strong boost
        $entryBase = [IO.Path]::GetFileNameWithoutExtension($entry.Name)
        if ([string]::Equals($entry.Name, $lookupName, [StringComparison]::OrdinalIgnoreCase) -or
            [string]::Equals($entryBase, $lookupName, [StringComparison]::OrdinalIgnoreCase)) {
            $score += 50
        }

        if ($score -gt $bestScore) {
            $bestScore = $score
            $best = $entry
        }
    }

    if ($null -eq $best -or $bestScore -le 0) {
        $script:KaanAppResolvedIconCache[$resolvedCacheKey] = $null
        return $null
    }

    $iconCandidate = $null
    if (-not [string]::IsNullOrWhiteSpace($best.IconLocation)) {
        $iconCandidate = ([string]$best.IconLocation -split ',')[0].Trim('"')
    }
    if ([string]::IsNullOrWhiteSpace($iconCandidate) -or -not (Test-Path -LiteralPath $iconCandidate -PathType Leaf)) {
        $iconCandidate = $best.TargetPath
    }
    if ([string]::IsNullOrWhiteSpace($iconCandidate) -or -not (Test-Path -LiteralPath $iconCandidate -PathType Leaf)) {
        $iconCandidate = $best.FullName
    }

    try {
        $icon = [System.Drawing.Icon]::ExtractAssociatedIcon($iconCandidate)
        if ($null -eq $icon) {
            $script:KaanAppResolvedIconCache[$resolvedCacheKey] = $null
            return $null
        }
        $source = [System.Windows.Interop.Imaging]::CreateBitmapSourceFromHIcon(
            $icon.Handle,
            [System.Windows.Int32Rect]::Empty,
            [System.Windows.Media.Imaging.BitmapSizeOptions]::FromWidthAndHeight(32, 32))
        if ($source.CanFreeze) { $source.Freeze() }
        $icon.Dispose()
        $script:KaanAppResolvedIconCache[$resolvedCacheKey] = $source
        return $source
    } catch {
        Write-KaanUiLog -Level "DEBUG" -Component "AppIcon" -Message "Ikon cikarilamadi: $iconCandidate - $($_.Exception.Message)"
        $script:KaanAppResolvedIconCache[$resolvedCacheKey] = $null
        return $null
    }
}
