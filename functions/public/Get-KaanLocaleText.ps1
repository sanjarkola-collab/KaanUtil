function Get-KaanLocaleText {
    <#
    .SYNOPSIS
        Retrieves a localized string dynamically based on the current active UI language.
    .PARAMETER Key
        Dot-separated path to the localization string (e.g., 'buttons.Apply', 'labels.StatusReady').
    .PARAMETER DefaultValue
        Optional fallback string to return if key is not found in active locale.
    .PARAMETER Args
        Optional formatting arguments to pass to [string]::Format.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$Key,

        [Parameter(Mandatory = $false, Position = 1)]
        [string]$DefaultValue = "",

        [Parameter(Mandatory = $false, ValueFromRemainingArguments = $true)]
        [object[]]$FormatArgs
    )

    $currentLang = "tr-TR"
    if ($sync -and $sync.Language) {
        $currentLang = [string]$sync.Language
    } elseif ($env:KAANUTIL_LANG) {
        $currentLang = $env:KAANUTIL_LANG
    }

    $localeData = $null

    # 1. The dictionaries Compile.ps1 embeds ($sync.configs.locales.<language>)
    $embeddedLocales = if ($sync -and $sync.configs -and $sync.configs.locales) { $sync.configs.locales } else { $null }
    if ($null -ne $embeddedLocales -and $embeddedLocales.PSObject.Properties[$currentLang]) {
        $localeData = $embeddedLocales.$currentLang
    }

    # 2. Try reading from filesystem if uncompiled
    if (-not $localeData) {
        $localesDir = if ($sync -and $sync.KaanRoot) {
            Join-Path $sync.KaanRoot "config\locales"
        } elseif ($PSScriptRoot) {
            Join-Path (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent) "config\locales"
        } else {
            Join-Path (Get-Location).Path "config\locales"
        }
        $localeFile = Join-Path $localesDir "$currentLang.json"
        if (Test-Path -LiteralPath $localeFile) {
            try {
                $localeData = Get-Content -LiteralPath $localeFile -Raw -Encoding UTF8 | ConvertFrom-Json
            } catch {
                $localeData = $null
            }
        }
    }

    # If still not found, fallback to Turkish or English default
    # The Turkish fallback read a 'locales' sync member nothing ever set, so in the compiled
    # script a missing language never fell back and every lookup returned the raw key
    if (-not $localeData -and $currentLang -ne "tr-TR") {
        if ($null -ne $embeddedLocales -and $embeddedLocales.PSObject.Properties["tr-TR"]) {
            $localeData = $embeddedLocales."tr-TR"
        }
    }

    $resultText = $null
    if ($localeData) {
        $parts = $Key.Split('.')
        $currentObj = $localeData
        foreach ($part in $parts) {
            if ($null -eq $currentObj) { break }
            if ($currentObj -is [System.Collections.IDictionary] -and $currentObj.Contains($part)) {
                $currentObj = $currentObj[$part]
            } elseif ($currentObj.PSObject -and $currentObj.PSObject.Properties[$part]) {
                $currentObj = $currentObj.$part
            } else {
                $currentObj = $null
                break
            }
        }
        if ($currentObj -is [string]) {
            $resultText = $currentObj
        }
    }

    if ([string]::IsNullOrWhiteSpace($resultText)) {
        $resultText = if (-not [string]::IsNullOrWhiteSpace($DefaultValue)) { $DefaultValue } else { $Key }
    }

    if ($FormatArgs -and $FormatArgs.Count -gt 0) {
        try {
            $resultText = [string]::Format($resultText, $FormatArgs)
        } catch {
            Write-Verbose ("Locale format hatasi ($Key): " + $_.Exception.Message)
        }
    }

    return $resultText
}
