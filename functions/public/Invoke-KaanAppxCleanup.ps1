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

    $isDryRun = $DryRun -or ($null -ne $sync -and ($sync -is [System.Collections.IDictionary]) -and $sync['DryRun'] -eq $true)
    $hasConfigs = ($null -ne $sync -and ($sync -is [System.Collections.IDictionary]) -and $null -ne $sync['configs'])

    if ($Category -and $Category.Count -gt 0 -and $hasConfigs -and $sync.configs.appx_allowlist -and $sync.configs.appx_allowlist.SafeCategories) {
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
        if ($hasConfigs -and $sync.configs.appx) {
            $PackageIds = @($sync.configs.appx.PSObject.Properties | ForEach-Object { $_.Value.PackageId })
        }
    }

    $hasProtectCheck = $null -ne (Get-Command -Name 'Test-KaanAppxProtected' -ErrorAction SilentlyContinue)
    if (-not $IncludeProtected -and -not $hasProtectCheck) {
        Write-Host "    [HATA] Koruma kontrol yardimcisi (Test-KaanAppxProtected) bulunamadi; guvenlik geregi AppX temizligi durduruldu." -ForegroundColor Red
        return
    }
    $filteredPackages = [System.Collections.Generic.List[string]]::new()
    foreach ($pkg in @($PackageIds)) {
        if ([string]::IsNullOrWhiteSpace($pkg)) { continue }
        if (-not $IncludeProtected -and (Test-KaanAppxProtected -PackageIdOrKey $pkg)) {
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
            $escPkg = [System.Management.Automation.WildcardPattern]::Escape($pkg)
            $pattern = "*$escPkg*"

            # 1. Mevcut kullanıcılar için kaldır
            $foundPkgs = @(Get-AppxPackage -Name $pattern -AllUsers -ErrorAction SilentlyContinue)
            if ($foundPkgs.Count -gt 0) {
                $foundPkgs | Remove-AppxPackage -AllUsers -ErrorAction SilentlyContinue
            }

            # 2. Yeni kullanıcılar için provisioned paketini sil
            if ($PSVersionTable.PSEdition -eq 'Core' -and
                $null -eq (Get-Command -Name 'Get-AppxProvisionedPackage' -CommandType Function -ErrorAction SilentlyContinue) -and
                (Get-Command -Name 'Remove-WinUtilProvisionedAPPX' -ErrorAction SilentlyContinue)) {
                Remove-WinUtilProvisionedAPPX -PackageList @($pkg)
            } else {
                Get-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -like $pattern } | Remove-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue
            }

            $remaining = @(Get-AppxPackage -Name $pattern -AllUsers -ErrorAction SilentlyContinue)
            if ($remaining.Count -gt 0) {
                Write-Host "    [UYARI] Paket hala sistemde mevcut: $pkg ($($remaining.Count) ornek)" -ForegroundColor DarkYellow
            } else {
                Write-Host "    [OK] Basariyla kaldirildi / sistemde yok: $pkg" -ForegroundColor Green
            }
        } catch {
            Write-Host "    [UYARI] Kaldirilamadi: $pkg - $($_.Exception.Message)" -ForegroundColor DarkYellow
        }
    }

    Write-Host "[APPX] Bloatware temizligi tamamlandi." -ForegroundColor Green
}
