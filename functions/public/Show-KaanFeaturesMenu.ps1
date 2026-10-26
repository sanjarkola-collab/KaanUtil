function Show-KaanFeaturesMenu {
    <#
    .SYNOPSIS
        Terminal üzerinde Windows İsteğe Bağlı Özelliklerini (WSL, Hyper-V, Sandbox, .NET 3.5 vb.) yönetir.
    #>
    [CmdletBinding()]
    param()

    while ($true) {
        Show-KaanBanner -SubTitle "Windows Istege Bagli Ozellikler (Features)"

        Write-Host "  Mevcut Windows Ozellikleri:" -ForegroundColor Cyan
        $featList = @()
        $idx = 1

        if ($sync.configs.feature) {
            foreach ($prop in $sync.configs.feature.PSObject.Properties) {
                $item = [PSCustomObject]@{
                    Index       = $idx
                    Key         = $prop.Name
                    # feature.json semasinda "Name" alani YOK; gercek alan "Content".
                    Name        = if ($prop.Value.Content) { [string]$prop.Value.Content } else { $prop.Name -replace '^WPFFeature','' }
                    Description = $prop.Value.Description
                }
                $featList += $item
                Write-Host ("  [{0,2}] {1,-42}" -f $idx, $item.Name) -ForegroundColor White
                Write-Host ("       -> {0}" -f $item.Description) -ForegroundColor Gray
                $idx++
            }
        }

        Write-Host "`n-----------------------------------------------------------------------------------" -ForegroundColor DarkGray
        Write-Host "  [0] Ana Menuye Don" -ForegroundColor Red
        Write-Host "-----------------------------------------------------------------------------------" -ForegroundColor DarkGray

        $choice = Read-Host "  Etkinlestirmek istediginiz ozelligin numarasini girin (orn: 1)"

        if ([string]::IsNullOrWhiteSpace($choice) -or $choice -eq "0") {
            break
        }

        # SAYISAL DOGRULAMA. Onceki surumde dogrudan '[int]$choice' yaziliyordu;
        # $choice yalnizca bos/"0" icin denetlendiginden harf veya Int32 sinirini
        # asan bir sayi girildiginde donusum ISTISNA firlatiyor ve menu cokuyordu.
        # OLCULDU:  [int]'abc' -> "The input string 'abc' was not in a correct format."
        #           [int]'99999999999999999999' -> "Value was either too large..."
        # Onceki \d tabanli desen bunu ONLEMIYORDU: 99999999999 ve '٣' gibi ASCII olmayan rakamlar
        # desenden gecip yine [int]'te patliyordu. Yalniz ASCII ve en fazla 9 hane
        # (her zaman Int32'ye sigar); diger TUI menuleri ayni deseni kullanir.
        if ($choice -notmatch '^[0-9]{1,9}$') {
            Write-Host "`n  Gecersiz secim: '$choice'. Lutfen listedeki numaralardan birini girin." -ForegroundColor Yellow
            Start-Sleep -Milliseconds 900
            continue
        }

        $selected = $featList | Where-Object { $_.Index -eq [int]$choice }
        if ($selected) {
            Write-Host "`n  [1] Etkinlestir (Kur)" -ForegroundColor Green
            Write-Host "  [2] Devre Disi Birak (Kaldir)" -ForegroundColor Yellow
            Write-Host "  [0] Iptal" -ForegroundColor Red
            $sub = Read-Host "  Seciminiz [1-2]"
            if ($sub -eq "1") {
                Invoke-KaanFeatureInstall -FeatureKey $selected.Key -DryRun:$sync.DryRun
                Read-Host "`n  Devam etmek icin ENTER tusuna basin..."
            } elseif ($sub -eq "2") {
                Invoke-KaanFeatureInstall -FeatureKey $selected.Key -Uninstall -DryRun:$sync.DryRun
                Read-Host "`n  Devam etmek icin ENTER tusuna basin..."
            }
        }
    }
}
