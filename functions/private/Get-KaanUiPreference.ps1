function Get-KaanUiPreference {
    <#
    .SYNOPSIS
        Loads persisted KaanUtil UI preferences (theme and font scale) from %LOCALAPPDATA%\KaanUtil\ui-preferences.json.
    .DESCRIPTION
        Reads user interface preferences outside $winutildir so preferences.ini is never created.
        Missing, empty, or corrupt files fall back safely without throwing.
    #>
    [CmdletBinding()]
    param(
        [string]$Path,
        [string[]]$ValidThemes = @("Auto", "Dark", "Light", "Midnight", "Catppuccin", "Nord", "Emerald", "Obsidian", "Sepia"),
        [switch]$ThrowOnIoError
    )

    if ([string]::IsNullOrWhiteSpace($Path)) {
        if (-not [string]::IsNullOrWhiteSpace($env:KAANUTIL_UI_PREFS_PATH)) {
            $Path = $env:KAANUTIL_UI_PREFS_PATH
        } elseif (-not [string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) {
            $Path = Join-Path (Join-Path $env:LOCALAPPDATA "KaanUtil") "ui-preferences.json"
        }
    }

    $result = [pscustomobject]@{
        Theme     = $null
        FontScale = $null
    }

    if ([string]::IsNullOrWhiteSpace($Path) -or -not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        return $result
    }

    try {
        $raw = $null
        for ($attempt = 1; $attempt -le 5; $attempt++) {
            try {
                $raw = [System.IO.File]::ReadAllText($Path, [System.Text.Encoding]::UTF8)
                break
            } catch [System.IO.IOException], [System.UnauthorizedAccessException] {
                if ($attempt -ge 5) { throw }
                Start-Sleep -Milliseconds (25 * $attempt)
            }
        }
        if ([string]::IsNullOrWhiteSpace($raw)) { return $result }
        $parsed = $raw | ConvertFrom-Json -ErrorAction Stop
        if ($null -eq $parsed) { return $result }

        $allowedThemes = @($ValidThemes | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
        $themeProp = $parsed.PSObject.Properties["theme"]
        if ($null -ne $themeProp -and $null -ne $themeProp.Value -and -not [string]::IsNullOrWhiteSpace([string]$themeProp.Value)) {
            $candidate = ([string]$themeProp.Value).Trim()
            $matched = $allowedThemes | Where-Object { [string]::Equals($_, $candidate, [System.StringComparison]::OrdinalIgnoreCase) } | Select-Object -First 1
            if ($null -ne $matched) {
                $result.Theme = [string]$matched
            }
        }

        $scaleProp = $parsed.PSObject.Properties["fontScale"]
        if ($null -ne $scaleProp -and $null -ne $scaleProp.Value) {
            $scaleVal = 0.0
            $parsedOk = $false
            $rawScale = $scaleProp.Value
            if ($rawScale -is [double] -or $rawScale -is [float] -or $rawScale -is [decimal] -or $rawScale -is [int] -or $rawScale -is [long]) {
                $scaleVal = [System.Convert]::ToDouble($rawScale, [System.Globalization.CultureInfo]::InvariantCulture)
                $parsedOk = $true
            } elseif ($rawScale -is [string]) {
                $trimmedScale = $rawScale.Trim()
                if (-not [string]::IsNullOrWhiteSpace($trimmedScale) -and -not $trimmedScale.Contains(',')) {
                    $parsedOk = [double]::TryParse($trimmedScale, [System.Globalization.NumberStyles]::Float, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$scaleVal)
                }
            }
            if ($parsedOk -and -not [double]::IsNaN($scaleVal) -and -not [double]::IsInfinity($scaleVal) -and $scaleVal -ge 0.75 -and $scaleVal -le 2.0) {
                $result.FontScale = [math]::Round($scaleVal, 2)
            }
        }
    } catch [System.IO.IOException], [System.UnauthorizedAccessException] {
        Write-Verbose "KaanUtil UI preferences could not be read from '$Path': $($_.Exception.Message)"
        if ($ThrowOnIoError) { throw }
    } catch {
        Write-Verbose "KaanUtil UI preferences could not be read from '$Path': $($_.Exception.Message)"
    }

    return $result
}

function Save-KaanUiPreference {
    <#
    .SYNOPSIS
        Persists KaanUtil UI preferences (theme and/or font scale) to %LOCALAPPDATA%\KaanUtil\ui-preferences.json.
    .DESCRIPTION
        Merges updates into existing preferences without creating preferences.ini inside $winutildir.
        Validates theme names and font scale bounds with InvariantCulture semantics, uses atomic temp-file
        replacement with bounded retry for concurrent saves/AV locks, and skips writes during DryRun or
        startup preference restoration unless an explicit -Path is supplied.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [string]$Theme,
        [double]$FontScale = 0.0,
        [string]$Path,
        [string[]]$ValidThemes = @("Auto", "Dark", "Light", "Midnight", "Catppuccin", "Nord", "Emerald", "Obsidian", "Sepia")
    )

    $explicitPath = -not [string]::IsNullOrWhiteSpace($Path)
    if (-not $explicitPath) {
        $syncVar = Get-Variable -Name 'sync' -ErrorAction SilentlyContinue
        $syncVal = if ($null -ne $syncVar) { $syncVar.Value } else { $null }
        if ($null -ne $syncVal -and ($syncVal -is [System.Collections.IDictionary])) {
            if ($syncVal.Contains("DryRun") -and $syncVal["DryRun"] -eq $true) {
                return $false
            }
            if ($syncVal.Contains("preferences") -and $syncVal["preferences"] -is [System.Collections.IDictionary] -and
                $syncVal["preferences"].Contains("restoringUiPreferences") -and $syncVal["preferences"]["restoringUiPreferences"] -eq $true) {
                return $false
            }
        }
        if (-not [string]::IsNullOrWhiteSpace($env:KAANUTIL_UI_PREFS_PATH)) {
            $Path = $env:KAANUTIL_UI_PREFS_PATH
        } elseif (-not [string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) {
            $Path = Join-Path (Join-Path $env:LOCALAPPDATA "KaanUtil") "ui-preferences.json"
        } else {
            return $false
        }
    }

    $hasThemeArg = $PSBoundParameters.ContainsKey("Theme")
    $hasScaleArg = $PSBoundParameters.ContainsKey("FontScale")
    if (-not $hasThemeArg -and -not $hasScaleArg) {
        Write-Verbose "KaanUtil UI preference save skipped because neither -Theme nor -FontScale was provided."
        return $false
    }

    $allowedThemes = @($ValidThemes | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    $validatedTheme = $null
    if ($hasThemeArg) {
        if ([string]::IsNullOrWhiteSpace($Theme)) {
            Write-Verbose "KaanUtil UI preference rejected empty theme."
            return $false
        }
        $candidateTheme = $Theme.Trim()
        $matchedTheme = $allowedThemes | Where-Object { [string]::Equals($_, $candidateTheme, [System.StringComparison]::OrdinalIgnoreCase) } | Select-Object -First 1
        if ($null -eq $matchedTheme) {
            Write-Verbose "KaanUtil UI preference rejected invalid theme '$candidateTheme'."
            return $false
        }
        $validatedTheme = [string]$matchedTheme
    }

    $hasValidScale = $false
    $validatedScale = 1.0
    if ($hasScaleArg) {
        if ([double]::IsNaN($FontScale) -or [double]::IsInfinity($FontScale) -or $FontScale -lt 0.75 -or $FontScale -gt 2.0) {
            Write-Verbose "KaanUtil UI preference rejected out-of-range fontScale '$FontScale'."
            return $false
        }
        $validatedScale = [math]::Round($FontScale, 2)
        $hasValidScale = $true
    }

    try {
        $existing = Get-KaanUiPreference -Path $Path -ValidThemes $allowedThemes -ThrowOnIoError
        $nextTheme = if ($null -ne $validatedTheme) { $validatedTheme } elseif (-not [string]::IsNullOrWhiteSpace([string]$existing.Theme)) { [string]$existing.Theme } else { "Dark" }
        $nextScale = if ($hasValidScale) {
            $validatedScale
        } elseif ($null -ne $existing.FontScale) {
            [math]::Round([double]$existing.FontScale, 2)
        } else {
            1.0
        }

        $dir = Split-Path -Parent $Path
        if (-not [string]::IsNullOrWhiteSpace($dir) -and -not (Test-Path -LiteralPath $dir -PathType Container)) {
            $null = New-Item -ItemType Directory -Path $dir -Force -ErrorAction Stop
        }

        $updatedAt = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ", [System.Globalization.CultureInfo]::InvariantCulture)
        $scaleToken = $nextScale.ToString("0.##", [System.Globalization.CultureInfo]::InvariantCulture)
        $themeJson = $nextTheme | ConvertTo-Json -Compress
        $updatedJson = $updatedAt | ConvertTo-Json -Compress
        $jsonText = "{`r`n  `"version`": 1,`r`n  `"theme`": $themeJson,`r`n  `"fontScale`": $scaleToken,`r`n  `"updatedAt`": $updatedJson`r`n}`r`n"

        $tmpPath = "$Path.tmp.$([guid]::NewGuid().ToString('N'))"
        try {
            [System.IO.File]::WriteAllText($tmpPath, $jsonText, [System.Text.UTF8Encoding]::new($false))
            $maxAttempts = 5
            for ($attempt = 1; $attempt -le $maxAttempts; $attempt++) {
                try {
                    if (Test-Path -LiteralPath $Path -PathType Leaf) {
                        [System.IO.File]::Replace($tmpPath, $Path, [NullString]::Value, $true)
                    } else {
                        [System.IO.File]::Move($tmpPath, $Path)
                    }
                    break
                } catch [System.IO.IOException], [System.UnauthorizedAccessException] {
                    if ($attempt -ge $maxAttempts) { throw }
                    Start-Sleep -Milliseconds (25 * $attempt)
                }
            }
        } finally {
            if (Test-Path -LiteralPath $tmpPath -PathType Leaf) {
                Remove-Item -LiteralPath $tmpPath -Force -ErrorAction SilentlyContinue
            }
        }
        return $true
    } catch {
        Write-Verbose "KaanUtil UI preferences could not be saved to '$Path': $($_.Exception.Message)"
        return $false
    }
}
