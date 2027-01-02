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

$partFiles = @(Get-ChildItem -LiteralPath $PartsDir -File -Filter '*.xamlfrag' | ForEach-Object { $_ })
[Array]::Sort($partFiles, [Comparison[System.IO.FileInfo]]{ param($a, $b) [StringComparer]::OrdinalIgnoreCase.Compare($a.Name, $b.Name) })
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

# Verify Name and x:Name uniqueness in root Window scope
$nsMgr = New-Object System.Xml.XmlNamespaceManager($xmlDoc.NameTable)
$nsMgr.AddNamespace('x', 'http://schemas.microsoft.com/winfx/2006/xaml')
$seen = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
foreach ($node in $xmlDoc.SelectNodes('//*[@Name or @x:Name]', $nsMgr)) {
    # Skip nodes inside ControlTemplate/DataTemplate/HierarchicalDataTemplate/ItemsPanelTemplate
    $p = $node.ParentNode
    $inTemplate = $false
    while ($null -ne $p) {
        if ($p.LocalName -in @('ControlTemplate', 'DataTemplate', 'HierarchicalDataTemplate', 'ItemsPanelTemplate')) { $inTemplate = $true; break }
        $p = $p.ParentNode
    }
    if ($inTemplate) { continue }
    $nm = $node.GetAttribute('Name')
    if ([string]::IsNullOrWhiteSpace($nm)) { $nm = $node.GetAttribute('Name', 'http://schemas.microsoft.com/winfx/2006/xaml') }
    if (-not [string]::IsNullOrWhiteSpace($nm) -and -not $seen.Add($nm)) {
        throw "XAML icinde tekrarlanan Name/x:Name: $nm"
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
    $tmpPath = "$OutputPath.$([guid]::NewGuid().ToString('N')).tmp"
    try {
        [IO.File]::WriteAllText($tmpPath, $assembled, $utf8NoBom)
        if ([IO.File]::Exists($OutputPath)) {
            try {
                [IO.File]::Replace($tmpPath, $OutputPath, [NullString]::Value)
            } catch [System.IO.IOException] {
                $bakPath = "$OutputPath.$([guid]::NewGuid().ToString('N')).bak"
                [IO.File]::Move($OutputPath, $bakPath)
                try {
                    [IO.File]::Move($tmpPath, $OutputPath)
                } catch {
                    [IO.File]::Move($bakPath, $OutputPath)
                    throw
                }
                if ([IO.File]::Exists($bakPath)) { [IO.File]::Delete($bakPath) }
            }
        } else {
            [IO.File]::Move($tmpPath, $OutputPath)
        }
    } finally {
        if ([IO.File]::Exists($tmpPath)) {
            try { [IO.File]::Delete($tmpPath) } catch { $null = $_ }
        }
    }
}

Write-Host ("[Build-KaanXaml] {0} parca -> {1} ({2:N1} KB, {3} Name)" -f $partFiles.Count, $OutputPath, ($assembled.Length / 1KB), $seen.Count) -ForegroundColor Green
exit 0
