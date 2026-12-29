function Get-KaanLocalizedString {
    <#
    .SYNOPSIS
        Nokta-ayracli anahtarla aktif yerellestirme sozlugunden ($sync.Locale veya -Locale) metin cozumler.
    .DESCRIPTION
        Ornek: Get-KaanLocalizedString -Key 'dialogs.confirmApply' -Default 'Onay?'
        Anahtar eksikse veya sozluk yuklu degilse -Default (bos degilse) veya -Key dondurulur.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$Key,

        [string]$Default = '',

        [object[]]$FormatArgs = @(),

        [object]$Locale = $null
    )

    $fallback = if (-not [string]::IsNullOrEmpty($Default)) { $Default } else { $Key }
    $source = $Locale
    if ($null -eq $source) {
        $syncRef = if (Test-Path -LiteralPath 'variable:sync' -ErrorAction SilentlyContinue) {
            Get-Variable -Name 'sync' -ValueOnly -ErrorAction Ignore
        } elseif (Test-Path -LiteralPath 'variable:global:sync' -ErrorAction SilentlyContinue) {
            Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction Ignore
        } else {
            $null
        }
        if ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary]) -and $syncRef.Contains('Locale')) {
            $source = $syncRef['Locale']
        }
    }

    if ($null -eq $source) {
        return $fallback
    }

    $current = $source
    foreach ($segment in ($Key -split '\.')) {
        if ([string]::IsNullOrWhiteSpace($segment) -or $null -eq $current) {
            $current = $null
            break
        }
        if ($current -is [System.Collections.IDictionary]) {
            if ($current.Contains($segment)) {
                $current = $current[$segment]
            } else {
                $current = $null
                break
            }
        } else {
            $prop = $current.PSObject.Properties[$segment]
            if ($null -ne $prop) {
                $current = $prop.Value
            } else {
                $current = $null
                break
            }
        }
    }

    $text = if ($null -ne $current -and ($current -is [string])) {
        $current
    } else {
        $fallback
    }

    if ($null -ne $FormatArgs -and $FormatArgs.Count -gt 0) {
        try {
            return [string]::Format([System.Globalization.CultureInfo]::InvariantCulture, $text, $FormatArgs)
        } catch {
            return $text
        }
    }

    return $text
}
