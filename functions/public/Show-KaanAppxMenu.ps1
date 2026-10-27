function Show-KaanAppxMenu {
    <#
    .SYNOPSIS
        Terminal üzerinde Windows UWP bloatware uygulamalarını listeler ve kaldırma işlemlerini yönetir.
    #>
    [CmdletBinding()]
    param()

    while ($true) {
        Show-KaanBanner -SubTitle "Windows UWP Bloatware Kaldirici"

        Write-Host "  Mevcut Bloatware Listesi (Yuklu Olanlar Temizlenir):" -ForegroundColor Cyan
        $appList = @()
        $idx = 1

        if ($sync.configs.appx) {
            foreach ($prop in $sync.configs.appx.PSObject.Properties) {
                $item = [PSCustomObject]@{
                    Index     = $idx
                    # appx.json semasinda "Name" alani YOK; gercek alan "Content".
                    # Onceki surum bos isim basiyor, kullanici hangi UWP paketini
                    # kaldirdigini GORMEDEN onayliyordu.
                    Name      = if ($prop.Value.Content) { [string]$prop.Value.Content } else { $prop.Name -replace '^WPFAppx','' }
                    PackageId = $prop.Value.PackageId
                    Category  = $prop.Value.Category
                }
                $appList += $item
                Write-Host ("  [{0,2}] {1,-38} ({2})" -f $idx, $item.Name, $item.Category) -ForegroundColor White
                $idx++
            }
        }

        Write-Host "`n-----------------------------------------------------------------------------------" -ForegroundColor DarkGray
        Write-Host "  [T] [!] TUM Bloatware Uygulamalarini Kaldir (Onerilen)" -ForegroundColor Green
        Write-Host "  [0] Ana Menuye Don" -ForegroundColor Red
        Write-Host "-----------------------------------------------------------------------------------" -ForegroundColor DarkGray

        $choice = Read-Host "  Kaldirilacak numaralari girin (orn: 1,3,5), [T] Tumunu Kaldir veya [0] Don"

        if ([string]::IsNullOrWhiteSpace($choice) -or $choice -eq "0") {
            break
        }

        if ($choice -imatch "^(T|all)$") {
            $confirm = Read-Host "`n  Listedeki tum bloatware paketleri silinecek. Onayliyor musunuz? (E/H)"
            if ($confirm -imatch "^(E|Y)$") {
                Invoke-KaanAppxCleanup -AllBloatware -DryRun:$sync.DryRun
                Read-Host "`n  Devam etmek icin ENTER tusuna basin..."
            }
        } else {
            $indexes = $choice -split "[, ]" | Where-Object { $_ -match "^[0-9]{1,9}$" } | ForEach-Object { [int]$_ }
            $selected = @($appList | Where-Object { $_.Index -in $indexes })
            if ($selected.Count -gt 0) {
                $targetIds = $selected | ForEach-Object { $_.PackageId }
                Invoke-KaanAppxCleanup -PackageIds $targetIds -DryRun:$sync.DryRun
                Read-Host "`n  Devam etmek icin ENTER tusuna basin..."
            }
        }
    }
}
