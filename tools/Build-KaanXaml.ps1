<#
.SYNOPSIS
    Assembles xaml\parts\*.xaml deterministically into xaml\inputXML.xaml and validates XML & namescopes.
#>
[CmdletBinding()]
param(
    [string]$PartsDir = (Join-Path (Split-Path -Parent $PSScriptRoot) 'xaml\parts'),
    [string]$OutputPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'xaml\inputXML.xaml')
)

$ErrorActionPreference = 'Stop'
$utf8NoBom = [System.Text.UTF8Encoding]::new($false)

if (-not [IO.Directory]::Exists($PartsDir)) {
    throw "XAML parts dizini bulunamadi: $PartsDir"
}

$partFiles = @(Get-ChildItem -LiteralPath $PartsDir -File -Filter '*.xamlfrag' | Sort-Object Name)
if ($partFiles.Count -eq 0) {
    throw "XAML parts dizininde .xaml parcasi yok: $PartsDir"
}

$sb = New-Object System.Text.StringBuilder
foreach ($pf in $partFiles) {
    $text = [IO.File]::ReadAllText($pf.FullName, $utf8NoBom).TrimStart([char]0xFEFF)
    $text = $text -replace "`r?`n", "`r`n"
    [void]$sb.Append($text)
    if (-not $text.EndsWith("`r`n")) {
        [void]$sb.Append("`r`n")
    }
}

$assembled = $sb.ToString()
try {
    $xmlDoc = [xml]$assembled
} catch {
    throw "Birlesik XAML ayristirilamadi: $($_.Exception.Message)"
}

# Verify Name uniqueness in root Window scope
$seen = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
foreach ($node in $xmlDoc.SelectNodes("//*[@Name]")) {
    # Skip nodes inside ControlTemplate/DataTemplate
    $p = $node.ParentNode
    $inTemplate = $false
    while ($null -ne $p) {
        if ($p.LocalName -in @('ControlTemplate', 'DataTemplate', 'ItemsPanelTemplate')) { $inTemplate = $true; break }
        $p = $p.ParentNode
    }
    if ($inTemplate) { continue }
    $nm = $node.GetAttribute('Name')
    if (-not [string]::IsNullOrWhiteSpace($nm) -and -not $seen.Add($nm)) {
        throw "XAML icinde tekrarlanan Name: $nm"
    }
}

$existingMatches = $false
if ([IO.File]::Exists($OutputPath)) {
    $existingBytes = [IO.File]::ReadAllBytes($OutputPath)
    $assembledBytes = $utf8NoBom.GetBytes($assembled)
    if ($existingBytes.Length -eq $assembledBytes.Length) {
        $existingMatches = $true
        for ($i = 0; $i -lt $existingBytes.Length; $i++) {
            if ($existingBytes[$i] -ne $assembledBytes[$i]) {
                $existingMatches = $false
                break
            }
        }
    }
}
if (-not $existingMatches) {
    $tmpPath = "$OutputPath.tmp"
    [IO.File]::WriteAllText($tmpPath, $assembled, $utf8NoBom)
    if ([IO.File]::Exists($OutputPath)) {
        [IO.File]::Replace($tmpPath, $OutputPath, [NullString]::Value)
    } else {
        [IO.File]::Move($tmpPath, $OutputPath)
    }
}

Write-Host ("[Build-KaanXaml] {0} parca -> {1} ({2:N1} KB, {3} Name)" -f $partFiles.Count, $OutputPath, ($assembled.Length / 1KB), $seen.Count) -ForegroundColor Green
exit 0
