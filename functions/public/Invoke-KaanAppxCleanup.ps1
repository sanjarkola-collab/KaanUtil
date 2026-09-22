function Invoke-KaanAppxCleanup {
    <#
    .SYNOPSIS
        Windows UWP Bloatware uygulamalarını ve provisioned paketlerini güvenli şekilde kaldırır.
    #>
    [CmdletBinding()]
    param(
        [string[]]$PackageIds,
        [switch]$AllBloatware,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    if ($AllBloatware -or ($null -eq $PackageIds -or $PackageIds.Count -eq 0)) {
        if ($sync.configs.appx) {
            $PackageIds = @($sync.configs.appx.PSObject.Properties | ForEach-Object { $_.Value.PackageId })
        }
    }

    Write-Host "`n[APPX] Bloatware temizleme islemi baslatiliyor ($($PackageIds.Count) Paket)..." -ForegroundColor Cyan

    foreach ($pkg in $PackageIds) {
        if ($isDryRun) {
            Write-Host " [DryRun] AppX kaldirilacak: $pkg" -ForegroundColor Yellow
            continue
        }

        try {
            Write-Host " -> Kaldiriliyor: $pkg" -ForegroundColor White
            
            # 1. Mevcut kullanıcılar için kaldır
            Get-AppxPackage -Name "*$pkg*" -AllUsers -ErrorAction SilentlyContinue | Remove-AppxPackage -AllUsers -ErrorAction SilentlyContinue
            
            # 2. Yeni kullanıcılar için provisioned paketini sil
            Get-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -like "*$pkg*" } | Remove-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue
            
            Write-Host "    [OK] Basariyla kaldirildi: $pkg" -ForegroundColor Green
        } catch {
            Write-Host "    [UYARI] Kaldirilamadi: $pkg - $($_.Exception.Message)" -ForegroundColor DarkYellow
        }
    }

    Write-Host "[APPX] Bloatware temizligi tamamlandi." -ForegroundColor Green
}
