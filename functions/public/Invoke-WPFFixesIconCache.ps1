function Invoke-WPFFixesIconCache {
    <#
    .SYNOPSIS
        Simge, kucuk resim (thumbnail) ve DirectX golgelendirici (D3DSCache) onbellegini guvenli bicimde onarir.
    .DESCRIPTION
        Flyoobe ve FluentCleaner yaklasimindan esinlenerek %LOCALAPPDATA%\IconCache.db,
        Explorer iconcache_*.db / thumbcache_*.db ve D3DSCache dosyalarini temizler,
        ardindan ie4uinit.exe -show ve Explorer yeniden baslatma ile arayuzu yeniler.
    #>
    [CmdletBinding()]
    param(
        [switch]$DryRun
    )

    $isDryRun = [bool]$DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    $localApp = $env:LOCALAPPDATA
    if ([string]::IsNullOrWhiteSpace($localApp)) {
        Write-Warning "LOCALAPPDATA ortam degiskeni bulunamadi."
        return
    }

    $explorerCacheDir = Join-Path $localApp "Microsoft\Windows\Explorer"
    $d3dCacheDir = Join-Path $localApp "D3DSCache"
    $legacyIconDb = Join-Path $localApp "IconCache.db"

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "CacheRepair" -Message "[DryRun] Simge (IconCache.db / iconcache_*), thumbnail (thumbcache_*) ve D3DSCache onbellegi temizlenip Explorer yenilenecek."
        return
    }

    Write-KaanUiLog -Level "INFO" -Component "CacheRepair" -Message "Simge, thumbnail ve DirectX shader onbellegi temizleniyor..."

    $removedCount = 0
    $explorerStopped = $false
    try {
        $explorerProcs = @(Get-Process -Name "explorer" -ErrorAction SilentlyContinue)
        if ($explorerProcs.Count -gt 0) {
            Stop-Process -Name "explorer" -Force -ErrorAction SilentlyContinue
            Start-Sleep -Milliseconds 400
            $explorerStopped = $true
        }

        if (Test-Path -LiteralPath $legacyIconDb) {
            Remove-Item -LiteralPath $legacyIconDb -Force -ErrorAction SilentlyContinue
            $removedCount++
        }

        if (Test-Path -LiteralPath $explorerCacheDir) {
            $cacheFiles = @(Get-ChildItem -LiteralPath $explorerCacheDir -Filter "iconcache_*.db" -File -ErrorAction SilentlyContinue)
            $cacheFiles += @(Get-ChildItem -LiteralPath $explorerCacheDir -Filter "thumbcache_*.db" -File -ErrorAction SilentlyContinue)
            foreach ($file in $cacheFiles) {
                Remove-Item -LiteralPath $file.FullName -Force -ErrorAction SilentlyContinue
                if (-not (Test-Path -LiteralPath $file.FullName)) {
                    $removedCount++
                }
            }
        }

        if (Test-Path -LiteralPath $d3dCacheDir) {
            $d3dItems = @(Get-ChildItem -LiteralPath $d3dCacheDir -ErrorAction SilentlyContinue)
            foreach ($item in $d3dItems) {
                Remove-Item -LiteralPath $item.FullName -Recurse -Force -ErrorAction SilentlyContinue
                $removedCount++
            }
        }

        $ie4uinit = Join-Path $env:SystemRoot "System32\ie4uinit.exe"
        if (Test-Path -LiteralPath $ie4uinit) {
            Start-Process -FilePath $ie4uinit -ArgumentList "-show" -WindowStyle Hidden -ErrorAction SilentlyContinue
        }
    }
    finally {
        if ($explorerStopped -and -not (Get-Process -Name "explorer" -ErrorAction SilentlyContinue)) {
            Start-Process -FilePath "explorer.exe" -ErrorAction SilentlyContinue
        }
    }

    Write-KaanUiLog -Level "SUCCESS" -Component "CacheRepair" -Message "Simge ve shader onbellegi yenilendi ($removedCount oge temizlendi)."
}
