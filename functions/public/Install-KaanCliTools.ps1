function Install-KaanCliTools {
    <#
    .SYNOPSIS
        Terminal geliştiricileri ve sistem yöneticileri için gerekli modern CLI/TUI araçlarını toplu kurar.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-Host "`n[CLI-TOOLS] Modern CLI / TUI Guc Araclari Paketi Kuruluyor..." -ForegroundColor Cyan

    # Liste Get-KaanCliToolIds'te tek yerde tutulur; Show-KaanCliToolsMenu de ayni
    # kaynagi kullanir, boylece menude gorulen kume ile burada kurulan kume ayrisamaz.
    $cliTools = @(Get-KaanCliToolIds)

    foreach ($toolId in $cliTools) {
        Install-KaanApplication -PackageId $toolId -DryRun:$isDryRun
    }

    Write-Host "[CLI-TOOLS] Tum modern CLI araclari basariyla kuruldu!" -ForegroundColor Green
}
