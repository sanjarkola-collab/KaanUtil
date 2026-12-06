function Invoke-KaanAppxCleanup {
    <#
    .SYNOPSIS
        Windows UWP Bloatware uygulamalarını ve provisioned paketlerini güvenli şekilde kaldırır.
    #>
    [CmdletBinding()]
    param(
        [string[]]$PackageIds,
        [string[]]$Category,
        [switch]$AllBloatware,
        [switch]$IncludeProtected,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    if ($Category -and $Category.Count -gt 0 -and $sync.configs.appx_allowlist -and $sync.configs.appx_allowlist.SafeCategories) {
        $catPackages = [System.Collections.Generic.List[string]]::new()
        foreach ($cat in $Category) {
            $catProp = $sync.configs.appx_allowlist.SafeCategories.PSObject.Properties[$cat]
            if ($null -ne $catProp) {
                foreach ($pkgId in @($catProp.Value)) {
                    if (-not [string]::IsNullOrWhiteSpace([string]$pkgId) -and -not $catPackages.Contains([string]$pkgId)) {
                        $catPackages.Add([string]$pkgId)
                    }
                }
            }
        }
        if ($catPackages.Count -gt 0) {
            $PackageIds = @($catPackages)
        }
    } elseif ($AllBloatware -or ($null -eq $PackageIds -or $PackageIds.Count -eq 0)) {
        if ($sync.configs.appx) {
            $PackageIds = @($sync.configs.appx.PSObject.Properties | ForEach-Object { $_.Value.PackageId })
        }
    }

    $hasProtectCheck = $null -ne (Get-Command -Name 'Test-KaanAppxProtected' -ErrorAction SilentlyContinue)
    $filteredPackages = [System.Collections.Generic.List[string]]::new()
    foreach ($pkg in @($PackageIds)) {
        if ([string]::IsNullOrWhiteSpace($pkg)) { continue }
        if (-not $IncludeProtected -and $hasProtectCheck -and (Test-KaanAppxProtected -PackageIdOrKey $pkg)) {
            Write-Host "    [KORUNDU] Izin listesi geregi atlandi: $pkg" -ForegroundColor DarkYellow
            continue
        }
        $filteredPackages.Add($pkg)
    }
    $PackageIds = @($filteredPackages)

    Write-Host "`n[APPX] Bloatware temizleme islemi baslatiliyor ($($PackageIds.Count) Paket)..." -ForegroundColor Cyan

    if (-not $isDryRun -and $PackageIds.Count -gt 0 -and (Get-Command -Name 'Import-KaanAppxCompatModule' -ErrorAction SilentlyContinue)) {
        Import-KaanAppxCompatModule
    }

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
            if ($PSVersionTable.PSEdition -eq 'Core' -and
                $null -eq (Get-Command -Name 'Get-AppxProvisionedPackage' -CommandType Function -ErrorAction SilentlyContinue) -and
                (Get-Command -Name 'Remove-WinUtilProvisionedAPPX' -ErrorAction SilentlyContinue)) {
                Remove-WinUtilProvisionedAPPX -PackageList @($pkg)
            } else {
                Get-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -like "*$pkg*" } | Remove-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue
            }
            
            Write-Host "    [OK] Basariyla kaldirildi: $pkg" -ForegroundColor Green
        } catch {
            Write-Host "    [UYARI] Kaldirilamadi: $pkg - $($_.Exception.Message)" -ForegroundColor DarkYellow
        }
    }

    Write-Host "[APPX] Bloatware temizligi tamamlandi." -ForegroundColor Green
}
