function Get-KaanMsiDeviceList {
    <#
    .SYNOPSIS
        PCI aygıtlarını (GPU, Ağ Kartı, USB Denetleyicileri vb.) tarar ve MSI (Message Signaled Interrupts) durumunu listeler.
    .DESCRIPTION
        vadyaravadim/msi-mode-utility ve valleyofdoom/PC-Tuning referanslarına dayalı olarak
        MSI destekleyen donanımların kayıt defteri yollarını, mevcut durumunu ve önceliğini belirler.
    .OUTPUTS
        [pscustomobject[]] Aygıt listesi
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [switch]$ShowAll,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "MSI" -Message "[DryRun] PCI MSI aygıt listesi taranacak."
    }

    $includeClassGuids = @(
        '{4d36e968-e325-11ce-bfc1-08002be10318}',  # Display (GPU)
        '{4d36e972-e325-11ce-bfc1-08002be10318}',  # Net (NIC)
        '{4d36e96c-e325-11ce-bfc1-08002be10318}',  # Media (Ses kartları)
        '{36fc9e60-c465-11cf-8056-444553540000}'   # USB Host Controller
    )

    function Get-KaanDeviceNameInternal {
        param([Microsoft.Win32.RegistryKey]$Key)
        $fn = $Key.GetValue('FriendlyName')
        if ([string]::IsNullOrWhiteSpace($fn)) { $fn = $Key.GetValue('DeviceDesc') }
        if ($fn -and $fn -match ';') {
            $text = $fn.Split(';')[-1]
            if (-not [string]::IsNullOrWhiteSpace($text)) { $fn = $text }
        }
        return $fn
    }

    $pciRoot = 'HKLM:\SYSTEM\CurrentControlSet\Enum\PCI'
    $results = New-Object System.Collections.Generic.List[object]

    if (-not (Test-Path $pciRoot)) {
        Write-KaanUiLog -Level "WARN" -Component "MSI" -Message "PCI kayıt defteri kökü bulunamadı: $pciRoot"
        return @()
    }

    $presentIds = $null
    if (Get-Command -Name Get-PnpDevice -ErrorAction SilentlyContinue) {
        try {
            $pnpList = @(Get-PnpDevice -PresentOnly -ErrorAction Stop)
            if ($pnpList.Count -gt 0) {
                $presentIds = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
                foreach ($pnp in $pnpList) {
                    if (-not [string]::IsNullOrWhiteSpace($pnp.InstanceId)) {
                        [void]$presentIds.Add([string]$pnp.InstanceId)
                    }
                }
            }
        } catch {
            $presentIds = $null
        }
    }

    try {
        $devClasses = Get-ChildItem -LiteralPath $pciRoot -ErrorAction SilentlyContinue
        foreach ($devClass in $devClasses) {
            $instances = Get-ChildItem -LiteralPath $devClass.PSPath -ErrorAction SilentlyContinue
            foreach ($inst in $instances) {
                $instanceId = "PCI\$($devClass.PSChildName)\$($inst.PSChildName)"
                if ($null -ne $presentIds) {
                    if (-not $presentIds.Contains($instanceId)) { continue }
                } elseif (-not (Test-Path -LiteralPath (Join-Path $inst.PSPath 'Control'))) {
                    continue
                }

                $name = Get-KaanDeviceNameInternal -Key $inst
                if ([string]::IsNullOrWhiteSpace($name)) { continue }

                $imPath = Join-Path $inst.PSPath 'Device Parameters\Interrupt Management'
                if (-not (Test-Path -LiteralPath $imPath)) { continue }

                $msiPath = Join-Path $imPath 'MessageSignaledInterruptProperties'
                if (-not (Test-Path -LiteralPath $msiPath)) { continue }

                $classGuid = $inst.GetValue('ClassGUID')
                $service = $inst.GetValue('Service')

                if (-not $ShowAll) {
                    if ($classGuid -notin $includeClassGuids -and $service -ne 'HDAudBus') {
                        continue
                    }
                }

                $affPath = Join-Path $imPath 'Affinity Policy'

                $msiSupported = (Get-ItemProperty -LiteralPath $msiPath -Name 'MSISupported' -ErrorAction SilentlyContinue).MSISupported

                $status = 'Default'
                if ($msiSupported -eq 1) { $status = 'Enabled' }
                elseif ($msiSupported -eq 0) { $status = 'Disabled' }

                $devicePriority = $null
                if (Test-Path -LiteralPath $affPath) {
                    $devicePriority = (Get-ItemProperty -LiteralPath $affPath -Name 'DevicePriority' -ErrorAction SilentlyContinue).DevicePriority
                }

                $priorityStr = switch ($devicePriority) {
                    1 { 'Low' }
                    2 { 'Normal' }
                    3 { 'High' }
                    default { 'Undefined' }
                }

                $category = switch ($classGuid) {
                    '{4d36e968-e325-11ce-bfc1-08002be10318}' { 'GPU' }
                    '{4d36e972-e325-11ce-bfc1-08002be10318}' { 'Network' }
                    '{36fc9e60-c465-11cf-8056-444553540000}' { 'USB' }
                    '{4d36e96c-e325-11ce-bfc1-08002be10318}' { 'Audio' }
                    default { 'Other' }
                }

                $results.Add([PSCustomObject]@{
                    Name            = $name
                    Category        = $category
                    Service         = $service
                    Driver          = if ($service) { "$service.sys" } else { "Unknown" }
                    MSI             = $status
                    MSISupported    = $msiSupported
                    Priority        = $priorityStr
                    DeviceID        = $inst.PSChildName
                    MsiRegPath      = $msiPath
                    AffinityRegPath = $affPath
                })
            }
        }
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "MSI" -Message "PCI aygıtları taranırken hata: $($_.Exception.Message)"
    }

    return $results.ToArray()
}
