function Get-KaanInterruptAffinity {
    <#
    .SYNOPSIS
        Scans PCI devices (GPU and Network Adapters) and queries their hardware IRQ CPU Affinity policy.
    .DESCRIPTION
        Inspects Interrupt Management\Affinity Policy under HKLM:\SYSTEM\CurrentControlSet\Enum\PCI\
        to display current DevicePolicy and AssignmentSetOverride processor bitmasks.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param()

    $results = New-Object System.Collections.Generic.List[psobject]
    $pciBase = "HKLM:\SYSTEM\CurrentControlSet\Enum\PCI"

    if (-not (Test-Path -LiteralPath $pciBase)) { return @() }

    # GPU ve Ag Bagdastiricilarini bul
    $adapters = @(Get-CimInstance Win32_NetworkAdapter -ErrorAction SilentlyContinue | Where-Object { $_.PNPDeviceID -like "PCI\*" -and $_.PhysicalAdapter -eq $true })
    $gpus = @(Get-KaanCachedCimInstance -ClassName 'Win32_VideoController' -ErrorAction SilentlyContinue | Where-Object { $_.PNPDeviceID -like "PCI\*" })

    $allDevices = @()
    foreach ($a in $adapters) { if ($a -and $a.PNPDeviceID) { $allDevices += [pscustomobject]@{ Type = "NIC"; Name = $a.Name; PnpId = $a.PNPDeviceID } } }
    foreach ($g in $gpus) { if ($g -and $g.PNPDeviceID) { $allDevices += [pscustomobject]@{ Type = "GPU"; Name = $g.Name; PnpId = $g.PNPDeviceID } } }

    foreach ($dev in $allDevices) {
        if ([string]::IsNullOrWhiteSpace($dev.PnpId)) { continue }
        $cleanPnp = $dev.PnpId.Replace("PCI\", "")
        $affPath = "$pciBase\$cleanPnp\Device Parameters\Interrupt Management\Affinity Policy"

        $policyVal = $null
        $maskVal = $null
        if (Test-Path -LiteralPath $affPath) {
            try {
                $prop = Get-ItemProperty -LiteralPath $affPath -ErrorAction SilentlyContinue
                if ($prop) {
                    $policyVal = $prop.DevicePolicy
                    $maskVal = $prop.AssignmentSetOverride
                }
            } catch { Write-KaanUiLog -Level "WARN" -Component "InterruptAffinity" -Message "Kesme benzesim ilkesi okunamadi ($affPath): $($_.Exception.Message)" }
        }

        $policyDesc = switch ($policyVal) {
            0 { "Machine Default (Varsayilan)" }
            1 { "All Processors" }
            2 { "One Processor (Any)" }
            3 { "Spread Across Processors" }
            4 { "Specified Processors (Ozel Cekirdek Atamasi)" }
            default { "Varsayilan (Tanimlanmamis)" }
        }

        $results.Add([pscustomobject]@{
            DeviceType      = $dev.Type
            DeviceName      = $dev.Name
            PnpId           = $dev.PnpId
            AffinityPath    = $affPath
            DevicePolicy    = $policyVal
            PolicyDescription = $policyDesc
            AffinityMask    = $maskVal
        })
    }

    return $results.ToArray()
}

function Set-KaanInterruptAffinity {
    <#
    .SYNOPSIS
        Optimizes hardware interrupt (IRQ) routing by pinning GPU and NIC interrupts to dedicated performance CPU cores.
    .DESCRIPTION
        Redirects high-frequency hardware interrupts away from Core 0 (which handles DWM, OS scheduling,
        and audio mixing) to specific physical performance cores (e.g. NIC -> Core 2, GPU -> Core 4/6).
        Significantly lowers micro-stuttering and network packet processing jitter in competitive esports titles.
    .PARAMETER TargetCoreNIC
        Zero-indexed CPU Core to assign Network Adapter interrupts to (defaults to Core 2, bitmask 0x4).
    .PARAMETER TargetCoreGPU
        Zero-indexed CPU Core to assign GPU interrupts to (defaults to Core 4, bitmask 0x10).
    .PARAMETER Undo
        Restores default Windows interrupt routing policy (DevicePolicy = 0).
    .PARAMETER DryRun
        Simulates registry modifications without altering device parameters.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [int]$TargetCoreNIC = 2,
        [int]$TargetCoreGPU = 4,
        [switch]$Undo,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    $devices = @(Get-KaanInterruptAffinity)

    if ($devices.Count -eq 0) {
        Write-KaanUiLog -Level "WARN" -Component "InterruptAffinity" -Message "Uygun PCI GPU veya Ag Bagdastiricisi bulunamadi."
        return $false
    }

    # Geri alma sozlesmesi: uygulama ve geri alma "InterruptAffinity" ilke demeti uzerinden
    # yurutulur. Set-KaanPolicyBundle her degerin ONCEKI durumunu degisiklikten
    # once yedekler; deger o sirada YOKSA '__ABSENT__' isaretlenir ve geri alma
    # onu SILER.
    #
    # Onceki surum: (a) Get-KaanInterruptAffinity ile okunan $dev.DevicePolicy /
    # $dev.AffinityMask hicbir yere KAYDEDILMIYOR, (b) geri alma kosulsuz
    # DevicePolicy=0 yaziyordu - surucu tarafindan 3 ayarlanmis bir kartta yanlis
    # deger olusur, deger onceden hic yoksa silinmek yerine 0 birakilirdi,
    # (c) dort Set-KaanRegistry cagrisinin donusu de | Out-Null ile atilip
    # $appliedCount kosulsuz artiyordu: tum yazmalar erisim reddiyle basarisiz
    # olsa bile fonksiyon SUCCESS loglayip $true donuyordu.
    $bundleName = "InterruptAffinity"

    if ($Undo) {
        Write-KaanUiLog -Level "INFO" -Component "InterruptAffinity" -Message "IRQ politikalari kayitli onceki duruma donduruluyor (DryRun=$isDryRun)..."
        # Yalniz bu demetin yazdigi iki deger, PCI aygitlarinin Affinity Policy anahtarinda geri yuklenir
        $affinityPattern = '^HKLM:\\SYSTEM\\CurrentControlSet\\Enum\\PCI\\[^\\]+\\[^\\]+\\Device Parameters\\Interrupt Management\\Affinity Policy$'
        $definition = @(
            @{ PathPattern = $affinityPattern; Name = "DevicePolicy";          Type = "DWord" },
            @{ PathPattern = $affinityPattern; Name = "AssignmentSetOverride"; Type = "Binary" }
        )
        $restored = Restore-KaanPolicyBundle -BundleName $bundleName -Values $definition -Component "InterruptAffinity" -DryRun:$isDryRun
        if ($restored -is [bool] -and -not $restored) {
            Write-KaanUiLog -Level "ERROR" -Component "InterruptAffinity" -Message "IRQ politikalari geri alinamadi."
            return $false
        }
        Write-KaanUiLog -Level "SUCCESS" -Component "InterruptAffinity" -Message "IRQ Cekirdek Onceliklendirmesi geri alindi. Yeniden baslatma sonrasi aktif olur."
        return $true
    }

    $procCount = [Environment]::ProcessorCount
    if ($procCount -le 1) {
        Write-KaanUiLog -Level "WARN" -Component "InterruptAffinity" -Message "Tek mantiksal islemcili sistemde IRQ cekirdek sabitlemesi atlandi."
        return $false
    }

    # Hibrit CPU'larda E-core'lardan kacin: P-core mantiksal cekirdek sinirini hesapla
    $pCoreLogicalLimit = $procCount
    try {
        $cpuInfo = Get-KaanCachedCimInstance -ClassName 'Win32_Processor' -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($cpuInfo -and $cpuInfo.Name -match 'Intel' -and [int]$cpuInfo.NumberOfLogicalProcessors -gt [int]$cpuInfo.NumberOfCores -and [int]$cpuInfo.NumberOfLogicalProcessors -lt ([int]$cpuInfo.NumberOfCores * 2)) {
            $pCoreCount = [int]$cpuInfo.NumberOfLogicalProcessors - [int]$cpuInfo.NumberOfCores
            $pCoreLogicalLimit = [math]::Max(2, ($pCoreCount * 2))
        }
    } catch {
        Write-KaanUiLog -Level "DEBUG" -Component "InterruptAffinity" -Message "CPU topolojisi sorgulanamadi: $($_.Exception.Message)"
    }
    $maxValidCore = [math]::Min([math]::Min($procCount, $pCoreLogicalLimit), 63) - 1
    if ($maxValidCore -lt 0) { $maxValidCore = 0 }

    $values = New-Object System.Collections.Generic.List[object]
    foreach ($dev in $devices) {
        $targetPath = $dev.AffinityPath

        $requestedCore = if ($dev.DeviceType -eq "NIC") { $TargetCoreNIC } else { $TargetCoreGPU }
        $coreIndex = $requestedCore
        if ($coreIndex -lt 1 -or $coreIndex -gt $maxValidCore) {
            $coreIndex = if ($maxValidCore -ge 2) { [math]::Max(1, ($requestedCore % ($maxValidCore + 1))) } else { $maxValidCore }
            if ($coreIndex -eq 0 -and $maxValidCore -ge 1) { $coreIndex = 1 }
            Write-KaanUiLog -Level "INFO" -Component "InterruptAffinity" -Message ("Hedef cekirdek {0} donanim/P-core siniri ({1}) disinda; Core {2} secildi." -f $requestedCore, $maxValidCore, $coreIndex)
        }

        # Target Core Mask Calculation as REG_BINARY (little-endian KAFFINITY byte[])
        [uint64]$mask = [uint64]1 -shl $coreIndex
        [byte[]]$maskBytes = [System.BitConverter]::GetBytes($mask)

        Write-KaanUiLog -Level "INFO" -Component "InterruptAffinity" -Message ("{0} [{1}] -> CPU Core {2} (Mask: 0x{3:X}) uzerine sabitleniyor..." -f $dev.DeviceType, $dev.DeviceName, $coreIndex, $mask)

        $values.Add(@{ Path = $targetPath; Name = "DevicePolicy";          Type = "DWord";  Value = 4 })
        $values.Add(@{ Path = $targetPath; Name = "AssignmentSetOverride"; Type = "Binary"; Value = $maskBytes })
    }

    $result = Set-KaanPolicyBundle -BundleName $bundleName -Values $values.ToArray() -Component "InterruptAffinity" -DryRun:$isDryRun
    if ($result -is [bool] -and -not $result) {
        Write-KaanUiLog -Level "ERROR" -Component "InterruptAffinity" -Message "IRQ Cekirdek Onceliklendirmesi uygulanamadi."
        return $false
    }

    Write-KaanUiLog -Level "SUCCESS" -Component "InterruptAffinity" -Message ("IRQ Cekirdek Onceliklendirmesi tamamlandi ($($devices.Count) aygit yapilandirildi). Yeniden baslatma sonrasi aktif olur.")
    return $true
}