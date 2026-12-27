function Set-KaanPagefile {
    <#
    .SYNOPSIS
        Windows Sanal Bellek (Pagefile) Dinamik Optimizasyonu
    .DESCRIPTION
        Sistem RAM ve bos disk alanina gore dinamik hesaplanan boyutta statik bir sayfa
        dosyasi (pagefile.sys) ayarlar.
        - Sistem RAM miktarinin tam 1.5 kati olarak dinamik hesaplanir (Init=Max).
        - Bos diskin %20 siniri asilmaz, asgari 2048 MB guvencesi vardir.
        - Baslangic ve En Buyuk boyut ayni tutulur (Init=Max); bu sayede oyun sirasinda
          Windows'un disk uzerinde sayfa dosyasini buyutup kucultmesi engellenir ve
          1% low FPS takilmalari (micro-stutter) giderilir.
        - Geri alma sozlesmesi: Orijinal AutomaticManagedPagefile ve mevcut pagefile
          ayari degistirilmeden once backups altina yedeklenir.
    .PARAMETER DryRun
        Sistemde gercek mutasyon yapmadan hesaplanan degeri simule eder.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param([switch]$DryRun)

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    try {
        $compSys = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop
        if ($null -eq $compSys) { throw "Win32_ComputerSystem okunamadi; pagefile boyutu hesaplanamiyor." }

        $ramBytes = [double]$compSys.TotalPhysicalMemory
        $ramGB = [int][math]::Round($ramBytes / 1GB)

        $sysDrive = if ($env:SystemDrive) { $env:SystemDrive } else { "C:" }
        $disk = Get-CimInstance -ClassName Win32_LogicalDisk -Filter "DeviceID='$sysDrive'" -ErrorAction Stop
        if ($null -eq $disk) { throw "Sistem surucusu ($sysDrive) sorgulanamadi." }

        $freeDiskMB = [int][math]::Floor(([double]$disk.FreeSpace) / 1MB)
        $pfTargetMB = Get-KaanDynamicPagefileSizeMB -RamGB $ramGB -FreeDiskMB $freeDiskMB

        if ($isDryRun) {
            Write-KaanUiLog -Level "INFO" -Component "Pagefile" -Message "[DryRun] RAM=${ramGB}GB, BosDisk=${freeDiskMB}MB -> Pagefile hedef: $pfTargetMB MB (Init=Max)"
            return $true
        }

        # Degistirmeden ONCE orijinal durumu yedekle (ilk yedek kazanir)
        $backupDir = if (Get-Command -Name 'Get-KaanUnifiedBackupRoot' -ErrorAction SilentlyContinue) {
            Get-KaanUnifiedBackupRoot
        } elseif ($sync -and $sync.winutildir) {
            Join-Path $sync.winutildir "backups"
        } elseif (-not [string]::IsNullOrWhiteSpace($env:LocalAppData)) {
            Join-Path $env:LocalAppData "winutil\backups"
        } else {
            "$env:ProgramData\KaanToolbox\backups"
        }
        $stateFile = Join-Path $backupDir "Pagefile_original.json"
        if (-not (Test-Path -LiteralPath $stateFile)) {
            if (-not (Test-Path -LiteralPath $backupDir)) { New-Item -Path $backupDir -ItemType Directory -Force | Out-Null }
            $origPf = Get-CimInstance -ClassName Win32_PageFileSetting -ErrorAction SilentlyContinue |
                Select-Object Name, InitialSize, MaximumSize
            [pscustomobject]@{
                AutomaticManagedPagefile = [bool]$compSys.AutomaticManagedPagefile
                OriginalPageFiles        = @($origPf)
                SavedAt                  = (Get-Date).ToString('o')
            } | ConvertTo-Json -Depth 3 | Set-Content -LiteralPath $stateFile -Encoding UTF8 -ErrorAction Stop
        }

        # 1. Otomatik yonetimi devre disi birak (artik elle kontrol edilecek)
        if ($compSys.PSObject.Properties['AutomaticManagedPagefile'] -and $compSys.AutomaticManagedPagefile) {
            $compSys.AutomaticManagedPagefile = $false
            Set-CimInstance -InputObject $compSys -ErrorAction Stop
            Write-KaanUiLog -Level "INFO" -Component "Pagefile" -Message "Otomatik sayfa dosyasi yonetimi kapatildi (manuel kilit moduna alindi)."
        }

        # 2. Statik sayfa dosyasini tanimla
        $pfPath = Join-Path $sysDrive "pagefile.sys"
        $currentPf = Get-CimInstance -ClassName Win32_PageFileSetting -ErrorAction SilentlyContinue |
            Where-Object { [string]$_.Name -like "$sysDrive*" } | Select-Object -First 1

        if ($currentPf) {
            if ([int]$currentPf.InitialSize -eq $pfTargetMB -and [int]$currentPf.MaximumSize -eq $pfTargetMB) {
                Write-KaanUiLog -Level "INFO" -Component "Pagefile" -Message "Sayfa dosyasi zaten $pfTargetMB MB statik boyutta kilitli."
                return $true
            }
            $currentPf.InitialSize = [uint32]$pfTargetMB
            $currentPf.MaximumSize = [uint32]$pfTargetMB
            Set-CimInstance -InputObject $currentPf -ErrorAction Stop
            Write-KaanUiLog -Level "SUCCESS" -Component "Pagefile" -Message "$pfPath -> $pfTargetMB MB statik boyuta guncellendi (Init=Max)."
        } else {
            New-CimInstance -ClassName Win32_PageFileSetting -Property @{
                Name        = $pfPath
                InitialSize = [uint32]$pfTargetMB
                MaximumSize = [uint32]$pfTargetMB
            } -ErrorAction Stop | Out-Null
            Write-KaanUiLog -Level "SUCCESS" -Component "Pagefile" -Message "$pfPath -> $pfTargetMB MB statik boyutta olusturuldu (Init=Max)."
        }

        Write-KaanUiLog -Level "INFO" -Component "Pagefile" -Message "Sanal bellek optimizasyonu basarili. Degisiklik yeniden baslatma sonrasi tam aktiflesir."
        return $true
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "Pagefile" -Message "Pagefile ayarlanamadi: $($_.Exception.Message)"
        return $false
    }
}
