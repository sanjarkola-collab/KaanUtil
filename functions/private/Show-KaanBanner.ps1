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

    if ([Environment]::UserInteractive -and -not [Console]::IsOutputRedirected) {
        try {
            Clear-Host
        } catch {
            Write-Verbose ("Clear-Host atlandi (yonlendirilmis veya etkilesimsiz konsol): " + $_.Exception.Message)
        }
    }
    Write-Host @"
 ██╗  ██╗ █████╗  █████╗ ███╗   ██╗██╗   ██╗████████╗██╗██╗
 ██║ ██╔╝██╔══██╗██╔══██╗████╗  ██║██║   ██║╚══██╔══╝██║██║
 █████╔╝ ███████║███████║██╔██╗ ██║██║   ██║   ██║   ██║██║
 ██╔═██╗ ██╔══██║██╔══██║██║╚██╗██║██║   ██║   ██║   ██║██║
 ██║  ██╗██║  ██║██║  ██║██║ ╚████║╚██████╔╝   ██║   ██║███████╗
 ╚═╝  ╚═╝╚═╝  ╚═╝╚═╝  ╚═╝╚═╝  ╚═══╝ ╚═════╝    ╚═╝   ╚═╝╚══════╝
"@ -ForegroundColor Cyan

    $syncRef = if (Test-Path 'variable:sync') { $sync } elseif (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) } else { $null }

    $syncVersion = if ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary])) {
        $syncRef['version']
    } elseif ($null -ne $syncRef -and $null -ne $syncRef.PSObject.Properties['version']) {
        $syncRef.version
    } else {
        $null
    }

    $version = if ($null -ne $syncVersion -and -not [string]::IsNullOrWhiteSpace([string]$syncVersion) -and -not ([string]$syncVersion).StartsWith("#", [System.StringComparison]::Ordinal)) {
        " $([string]$syncVersion)"
    } else {
        ""
    }

    Write-Host "===================================================================================" -ForegroundColor DarkCyan
    Write-Host "  KAANUTIL PRO$version - $SubTitle" -ForegroundColor Yellow
    Write-Host "===================================================================================" -ForegroundColor DarkCyan

    $isAdmin = Test-KaanAdminElevation
    $adminStatus = if ($isAdmin) { "YÖNETİCİ (Admin)" } else { "STANDART (Kısıtlı)" }
    $adminColor = if ($isAdmin) { "Green" } else { "Red" }

    $syncDryRun = if ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary])) {
        $syncRef['DryRun']
    } elseif ($null -ne $syncRef -and $null -ne $syncRef.PSObject.Properties['DryRun']) {
        $syncRef.DryRun
    } else {
        $null
    }
    $isDryRun = ($syncDryRun -eq $true)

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
