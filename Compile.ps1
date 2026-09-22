param (
    [switch]$Run
)

$OFS = "`r`n"
$utf8Bom = New-Object System.Text.UTF8Encoding($true)

# Variable to sync between runspaces
$sync = [Hashtable]::Synchronized(@{})
$sync.configs = @{}

$script = (Get-Content -Path scripts\start.ps1 -Raw -Encoding utf8) -replace '#{replaceme}', (Get-Date -Format 'yy.MM.dd')
$isLocalCompile = -not [string]::Equals($env:GITHUB_ACTIONS, "true", [StringComparison]::OrdinalIgnoreCase)
$script = $script -replace '#{islocalcompile}', $isLocalCompile.ToString().ToLowerInvariant()
$script += "`r`n"

$script += Get-ChildItem -Path functions -Recurse -File | ForEach-Object {
    Get-Content -Path $_.FullName -Raw -Encoding utf8
}

Get-ChildItem config -Filter "*.json" | ForEach-Object {
    $obj = Get-Content -Path $_.FullName -Raw -Encoding utf8 | ConvertFrom-Json

    if ($_.Name -eq "applications.json") {
        $fixed = [ordered]@{}
        foreach ($p in $obj.PSObject.Properties) {
            $fixed["WPFInstall$($p.Name)"] = $p.Value
        }
        $obj = [pscustomobject]$fixed
    }

    $json = $obj | ConvertTo-Json -Depth 10

    $sync.configs[$_.BaseName] = $obj
    $script += "`r`n`$sync.configs.$($_.BaseName) = @'`r`n$json`r`n'@ | ConvertFrom-Json`r`n"
}

$xaml = Get-Content -Path xaml\inputXML.xaml -Raw -Encoding utf8
$script += "`r`n`$inputXML = @'`r`n$xaml`r`n'@`r`n"

$autoXmlPath = "tools\autounattend.xml"
if (Test-Path $autoXmlPath) {
    $autounattendXml = Get-Content -Path $autoXmlPath -Raw -Encoding utf8
    $script += "`r`n`$WinUtilAutounattendXml = @'`r`n$autounattendXml`r`n'@`r`n"
}

$script += "`r`n" + (Get-Content -Path scripts\main.ps1 -Raw -Encoding utf8)

# Write to root winutil.ps1
[System.IO.File]::WriteAllText((Join-Path $PSScriptRoot "winutil.ps1"), $script, $utf8Bom)

# Write to output directory
$outputDir = Join-Path $PSScriptRoot "output"
if (-not (Test-Path $outputDir)) { New-Item -ItemType Directory -Path $outputDir -Force | Out-Null }
[System.IO.File]::WriteAllText((Join-Path $outputDir "winutil.ps1"), $script, $utf8Bom)
[System.IO.File]::WriteAllText((Join-Path $outputDir "KaanUtil.ps1"), $script, $utf8Bom)

Write-Host "[Compile] Successfully compiled winutil.ps1 and output/KaanUtil.ps1 with UTF-8 BOM." -ForegroundColor Green

if ($Run) {
    .\winutil.ps1
}
