function Show-KaanBanner {
    <#
    .SYNOPSIS
        Kaan Windows Toolbox için zengin terminal başlığını ve sistem durumunu çizer.
    #>
    [CmdletBinding()]
    param(
        [string]$SubTitle = "Ultra Performance & SecureCore Hardening"
    )

    Clear-Host
    Write-Host @"
 ███████╗███████╗ ██████╗██╗   ██╗██████╗ ███████╗ ██████╗ ██████╗ ██████╗ ███████╗
 ██╔════╝██╔════╝██╔════╝██║   ██║██╔══██╗██╔════╝██╔════╝██╔═══██╗██╔══██╗██╔════╝
 ███████╗█████╗  ██║     ██║   ██║██████╔╝█████╗  ██║     ██║   ██║██████╔╝█████╗  
 ╚════██║██╔══╝  ██║     ██║   ██║██╔══██╗██╔══╝  ██║     ██║   ██║██╔══██╗██╔══╝  
 ███████║███████╗╚██████╗╚██████╔╝██║  ██║███████╗╚██████╗╚██████╔╝██║  ██║███████╗
 ╚══════╝╚══════╝ ╚═════╝ ╚═════╝ ╚═╝  ╚═╝╚══════╝ ╚═════╝ ╚═════╝ ╚═╝  ╚═╝╚══════╝
"@ -ForegroundColor Cyan

    Write-Host "===================================================================================" -ForegroundColor DarkCyan
    Write-Host "  KAAN WINDOWS TOOLBOX & SECURITY SUITE (v1.0) - $SubTitle" -ForegroundColor Yellow
    Write-Host "===================================================================================" -ForegroundColor DarkCyan
    
    $isAdmin = Test-KaanAdminElevation
    $adminStatus = if ($isAdmin) { "YÖNETİCİ (Admin)" } else { "STANDART (Kısıtlı)" }
    $adminColor = if ($isAdmin) { "Green" } else { "Red" }
    
    Write-Host "  Kullanıcı: " -NoNewline -ForegroundColor Gray
    Write-Host $env:USERNAME -NoNewline -ForegroundColor White
    Write-Host " | Bilgisayar: " -NoNewline -ForegroundColor Gray
    Write-Host $env:COMPUTERNAME -NoNewline -ForegroundColor White
    Write-Host " | Yetki: " -NoNewline -ForegroundColor Gray
    Write-Host $adminStatus -NoNewline -ForegroundColor $adminColor
    Write-Host " | DryRun: " -NoNewline -ForegroundColor Gray
    Write-Host $(if ($sync.DryRun) { "AKTİF (Simülasyon)" } else { "KAPALI (Gerçek İşlem)" }) -ForegroundColor $(if ($sync.DryRun) { "Yellow" } else { "Green" })
    Write-Host "-----------------------------------------------------------------------------------" -ForegroundColor DarkGray
}
