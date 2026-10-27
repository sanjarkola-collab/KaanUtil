function Show-KaanCliToolsMenu {
    <#
    .SYNOPSIS
        Terminal üzerinde modern CLI / TUI araçlarını listeler ve yükleme işlemlerini yönetir.
    #>
    [CmdletBinding()]
    param()

    while ($true) {
        Show-KaanBanner -SubTitle "Modern CLI / TUI Guc Araclari"

        $toolList = @()
        $idx = 1

        # applications.json'da "CliPowerTools" diye bir anahtar HIC YOK (354 duz
        # anahtarin hicbiri bu ad degil, boyle bir kategori de yok). Onceki surum
        # bu olu anahtara baktigi icin $toolList her zaman bos kaliyor, girilen
        # numaralar sessizce yok sayiliyordu. Liste artik [T] ile ayni kaynaktan
        # (Get-KaanCliToolIds) gelir; ad/aciklama varsa katalogdan zenginlestirilir.
        foreach ($toolId in @(Get-KaanCliToolIds)) {
            $catalogEntry = $null
            if ($sync.configs.applications) {
                $catalogEntry = $sync.configs.applications.PSObject.Properties |
                    Where-Object { (([string]$_.Value.winget -split ';')[-1].Trim()) -eq $toolId } |
                    Select-Object -First 1
            }

            $item = [PSCustomObject]@{
                Index       = $idx
                Id          = $toolId
                Name        = if ($catalogEntry -and $catalogEntry.Value.content) { [string]$catalogEntry.Value.content } else { ($toolId -split '\.')[-1] }
                Description = if ($catalogEntry -and $catalogEntry.Value.description) { [string]$catalogEntry.Value.description } else { $toolId }
            }
            $toolList += $item
            Write-Host ("  [{0,2}] {1,-26} ({2})" -f $idx, $item.Name, $item.Id) -ForegroundColor White
            $idx++
        }

        Write-Host "`n-----------------------------------------------------------------------------------" -ForegroundColor DarkGray
        Write-Host "  [T] [!] TUM Modern CLI Araclarini Kur (Tek Tikla Full Setup)" -ForegroundColor Green
        Write-Host "  [0] Ana Menuye Don" -ForegroundColor Red
        Write-Host "-----------------------------------------------------------------------------------" -ForegroundColor DarkGray

        $choice = Read-Host "  Kurmak istediginiz numaralari girin (orn: 1,3,5), [T] Tumunu Kur veya [0] Don"

        if ([string]::IsNullOrWhiteSpace($choice) -or $choice -eq "0") {
            break
        }

        if ($choice -imatch "^(T|all)$") {
            Install-KaanCliTools -DryRun:$sync.DryRun
            Read-Host "`n  Devam etmek icin ENTER tusuna basin..."
        } else {
            $indexes = $choice -split "[, ]" | Where-Object { $_ -match "^[0-9]{1,9}$" } | ForEach-Object { [int]$_ }
            $selected = @($toolList | Where-Object { $_.Index -in $indexes })
            if ($selected.Count -gt 0) {
                foreach ($t in $selected) {
                    Install-KaanApplication -PackageId $t.Id -Name $t.Name -DryRun:$sync.DryRun
                }
                Read-Host "`n  Devam etmek icin ENTER tusuna basin..."
            }
        }
    }
}
