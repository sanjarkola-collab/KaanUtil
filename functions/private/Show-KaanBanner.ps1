function Show-KaanBanner {
    <#
    .SYNOPSIS
        KaanUtil terminal menüleri için başlığı ve oturum durumunu çizer.
    .DESCRIPTION
        Sürüm $sync.version'dan okunur (derleme sırasında yazılır; derlenmemiş kaynakta gösterilmez); sabit bir sürüm numarası
        gösterilmez. DryRun satırı $sync.DryRun'ın gerçek değerini gösterir.
    #>
    [CmdletBinding()]
    param(
        [string]$SubTitle = "Windows Optimizasyon & Güvenlik Paketi"
    )

    Clear-Host
    Write-Host @"
 ██╗  ██╗ █████╗  █████╗ ███╗   ██╗██╗   ██╗████████╗██╗██╗
 ██║ ██╔╝██╔══██╗██╔══██╗████╗  ██║██║   ██║╚══██╔══╝██║██║
 █████╔╝ ███████║███████║██╔██╗ ██║██║   ██║   ██║   ██║██║
 ██╔═██╗ ██╔══██║██╔══██║██║╚██╗██║██║   ██║   ██║   ██║██║
 ██║  ██╗██║  ██║██║  ██║██║ ╚████║╚██████╔╝   ██║   ██║███████╗
 ╚═╝  ╚═╝╚═╝  ╚═╝╚═╝  ╚═╝╚═╝  ╚═══╝ ╚═════╝    ╚═╝   ╚═╝╚══════╝
"@ -ForegroundColor Cyan

    $version = if ($null -ne $sync -and -not [string]::IsNullOrWhiteSpace([string]$sync.version) -and -not ([string]$sync.version).StartsWith("#", [System.StringComparison]::Ordinal)) {
        " $([string]$sync.version)"
    } else {
        ""
    }

    Write-Host "===================================================================================" -ForegroundColor DarkCyan
    Write-Host "  KAANUTIL PRO$version - $SubTitle" -ForegroundColor Yellow
    Write-Host "===================================================================================" -ForegroundColor DarkCyan

    $isAdmin = Test-KaanAdminElevation
    $adminStatus = if ($isAdmin) { "YÖNETİCİ (Admin)" } else { "STANDART (Kısıtlı)" }
    $adminColor = if ($isAdmin) { "Green" } else { "Red" }
    $isDryRun = $null -ne $sync -and $sync.DryRun -eq $true

    Write-Host "  Kullanıcı: " -NoNewline -ForegroundColor Gray
    Write-Host $env:USERNAME -NoNewline -ForegroundColor White
    Write-Host " | Bilgisayar: " -NoNewline -ForegroundColor Gray
    Write-Host $env:COMPUTERNAME -NoNewline -ForegroundColor White
    Write-Host " | Yetki: " -NoNewline -ForegroundColor Gray
    Write-Host $adminStatus -NoNewline -ForegroundColor $adminColor
    Write-Host " | DryRun: " -NoNewline -ForegroundColor Gray
    Write-Host $(if ($isDryRun) { "AKTİF (Simülasyon)" } else { "KAPALI (Gerçek İşlem)" }) -ForegroundColor $(if ($isDryRun) { "Yellow" } else { "Green" })
    Write-Host "-----------------------------------------------------------------------------------" -ForegroundColor DarkGray
}
