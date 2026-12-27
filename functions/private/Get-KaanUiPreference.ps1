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
        [string[]]$ValidThemes = @("Auto", "Dark", "Light", "Midnight", "Catppuccin", "Nord", "Emerald", "Obsidian", "Sepia")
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
        $raw = [System.IO.File]::ReadAllText($Path, [System.Text.Encoding]::UTF8)
        if ([string]::IsNullOrWhiteSpace($raw)) { return $result }
        $parsed = $raw | ConvertFrom-Json -ErrorAction Stop
        if ($null -eq $parsed) { return $result }

        $themeProp = $parsed.PSObject.Properties["theme"]
        if ($null -ne $themeProp -and -not [string]::IsNullOrWhiteSpace([string]$themeProp.Value)) {
            $candidate = ([string]$themeProp.Value).Trim()
            $matched = $ValidThemes | Where-Object { [string]::Equals($_, $candidate, [System.StringComparison]::OrdinalIgnoreCase) } | Select-Object -First 1
            if ($matched) {
                $result.Theme = [string]$matched
            }
        }

        $scaleProp = $parsed.PSObject.Properties["fontScale"]
        if ($null -ne $scaleProp -and $null -ne $scaleProp.Value) {
            $scaleVal = 0.0
            if ([double]::TryParse([string]$scaleProp.Value, [System.Globalization.NumberStyles]::Float, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$scaleVal)) {
                if ($scaleVal -ge 0.75 -and $scaleVal -le 2.0) {
                    $result.FontScale = [math]::Round($scaleVal, 2)
                }
            }
        }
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
        Skipped automatically during DryRun unless an explicit -Path is supplied.
    #>
    [CmdletBinding()]
    param(
        [string]$Theme,
        [double]$FontScale = 0.0,
        [string]$Path
    )

    $explicitPath = -not [string]::IsNullOrWhiteSpace($Path)
    if (-not $explicitPath) {
        if ($null -ne $sync -and ($sync -is [System.Collections.IDictionary]) -and $sync["DryRun"] -eq $true) {
            return $false
        }
        if (-not [string]::IsNullOrWhiteSpace($env:KAANUTIL_UI_PREFS_PATH)) {
            $Path = $env:KAANUTIL_UI_PREFS_PATH
        } elseif (-not [string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) {
            $Path = Join-Path (Join-Path $env:LOCALAPPDATA "KaanUtil") "ui-preferences.json"
        } else {
            return $false
        }
    }

    try {
        $existing = Get-KaanUiPreference -Path $Path
        $nextTheme = if (-not [string]::IsNullOrWhiteSpace($Theme)) { $Theme.Trim() } elseif ($existing.Theme) { $existing.Theme } else { "Dark" }
        $nextScale = if ($FontScale -ge 0.75 -and $FontScale -le 2.0) {
            [math]::Round($FontScale, 2)
        } elseif ($null -ne $existing.FontScale) {
            [double]$existing.FontScale
        } else {
            1.0
        }

        $dir = Split-Path -Parent $Path
        if (-not [string]::IsNullOrWhiteSpace($dir) -and -not (Test-Path -LiteralPath $dir -PathType Container)) {
            $null = New-Item -ItemType Directory -Path $dir -Force -ErrorAction Stop
        }

        $payload = [ordered]@{
            version   = 1
            theme     = $nextTheme
            fontScale = $nextScale
            updatedAt = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ", [System.Globalization.CultureInfo]::InvariantCulture)
        }
        $jsonText = ($payload | ConvertTo-Json -Depth 3) + "`r`n"
        $tmpPath = "$Path.tmp.$([guid]::NewGuid().ToString('N'))"
        try {
            [System.IO.File]::WriteAllText($tmpPath, $jsonText, [System.Text.UTF8Encoding]::new($false))
            if (Test-Path -LiteralPath $Path -PathType Leaf) {
                [System.IO.File]::Replace($tmpPath, $Path, [NullString]::Value)
            } else {
                [System.IO.File]::Move($tmpPath, $Path)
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
