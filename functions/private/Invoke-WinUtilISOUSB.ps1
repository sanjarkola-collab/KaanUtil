function Invoke-WinUtilISORefreshUSBDrives {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param()
    $combo    = $sync["WPFWin11ISOUSBDriveComboBox"]
    # A USB-attached disk that holds the running system or the boot partition is never offered
    $removable = @(Get-Disk | Where-Object { $_.BusType -eq "USB" -and -not $_.IsSystem -and -not $_.IsBoot } | Sort-Object Number)

    $combo.Items.Clear()

    if ($removable.Count -eq 0) {
        $combo.Items.Add("No USB drives detected.")
        $combo.SelectedIndex = 0
        $sync["Win11ISOUSBDisks"] = @()
        Write-WinUtilISOLog "No USB drives detected."
        return
    }

    foreach ($disk in $removable) {
        $sizeGB = [math]::Round($disk.Size / 1GB, 1)
        $combo.Items.Add("Disk $($disk.Number): $($disk.FriendlyName)  [$sizeGB GB] - $($disk.PartitionStyle)")
    }
    $combo.SelectedIndex = 0
    Write-WinUtilISOLog "Found $($removable.Count) USB drive(s)."
    $sync["Win11ISOUSBDisks"] = $removable
}

function Get-WinUtilFreeDriveLetter {
    <#
    .SYNOPSIS
        Returns the first unused drive letter between D and Z, or $null when there is none.
    #>

    $used = (Get-PSDrive -PSProvider FileSystem).Name
    foreach ($c in [char[]](68..90)) {
        if ($used -notcontains [string]$c) { return $c }
    }
    return $null
}

function Test-WinUtilISOUSBTarget {
    <#
    .SYNOPSIS
        Checks that disk number N is still the USB disk the user picked. Returns $null when it is,
        otherwise the reason in Turkish.
    .DESCRIPTION
        The list is read when "USB" or "Yenile" is pressed, and diskpart cleans by number alone.
        A stick pulled out and another USB disk plugged in can take the same number, and the
        confirmation still shows the old name; this check runs before the confirmation and again
        before every clean.
    .PARAMETER Expected
        The disk as listed: Number, UniqueId, SerialNumber, Size, FriendlyName.
    #>
    param([Parameter(Mandatory)]$Expected)

    $live = Get-Disk -Number $Expected.Number -ErrorAction SilentlyContinue
    if (-not $live) {
        return "Disk $($Expected.Number) artik bagli degil; listeyi yenileyip yeniden secin."
    }
    if ([string]$live.BusType -ne 'USB' -or $live.IsSystem -or $live.IsBoot) {
        return "Disk $($Expected.Number) USB veri diski degil (sistem ya da onyukleme diski); silinmedi."
    }
    if ([string]$live.UniqueId -ne [string]$Expected.UniqueId -or [string]$live.SerialNumber -ne [string]$Expected.SerialNumber -or
        [uint64]$live.Size -ne [uint64]$Expected.Size -or [string]$live.FriendlyName -ne [string]$Expected.FriendlyName) {
        return "Disk $($Expected.Number) listelendiginden beri degismis (simdi: $($live.FriendlyName)); listeyi yenileyip yeniden secin."
    }
    return $null
}

function Invoke-WinUtilISOWriteUSB {
    # Erases the chosen drive; never in DryRun
    if (Test-KaanDryRunBlocked -Action "Win11 ISO: USB bellege yaz (surucu silinir)") { return }

    $contentsDir = $sync["Win11ISOContentsDir"]
    $usbDisks    = $sync["Win11ISOUSBDisks"]

    if (-not $contentsDir -or -not (Test-Path $contentsDir)) {
        Show-WinUtilMessage -Message "No modified ISO content found. Please complete Steps 1-3 first." -Title "Not Ready" -Button "OK" -Icon "Warning" | Out-Null
        return
    }

    $installEsd = Join-Path $contentsDir "sources\install.esd"
    if (Test-Path $installEsd) {
        $esdSizeBytes = (Get-Item $installEsd).Length
        if ($esdSizeBytes -ge 4GB) {
            $esdSizeMB = [math]::Ceiling($esdSizeBytes / 1MB)
            Show-WinUtilMessage -Message "This ISO uses an install.esd file that is $esdSizeMB MB. KaanUtil's FAT32 USB format cannot store files larger than 4 GB.`n`nExport an ISO instead or use media with install.wim." -Title "USB Creation Not Supported" -Button "OK" -Icon "Warning" | Out-Null
            return
        }
    }

    $combo = $sync["WPFWin11ISOUSBDriveComboBox"]
    $selectedIndex = $combo.SelectedIndex
    $selectedItemText = [string]$combo.SelectedItem
    $usbDisks = @($usbDisks)

    $targetDisk = $null
    if ($selectedIndex -ge 0 -and $selectedIndex -lt $usbDisks.Count) {
        $targetDisk = $usbDisks[$selectedIndex]
    } elseif ($selectedItemText -match 'Disk\s+(\d+):') {
        $selectedDiskNum = [int]$matches[1]
        $targetDisk = $usbDisks | Where-Object { $_.Number -eq $selectedDiskNum } | Select-Object -First 1
    }

    if (-not $targetDisk) {
        Show-WinUtilMessage -Message "Please select a USB drive from the dropdown." -Title "No Drive Selected" -Button "OK" -Icon "Warning" | Out-Null
        return
    }

    $diskNum = $targetDisk.Number
    $sizeGB  = [math]::Round($targetDisk.Size / 1GB, 1)
    $expectedDisk = [pscustomobject]@{
        Number       = $targetDisk.Number
        UniqueId     = [string]$targetDisk.UniqueId
        SerialNumber = [string]$targetDisk.SerialNumber
        Size         = [uint64]$targetDisk.Size
        FriendlyName = [string]$targetDisk.FriendlyName
    }

    $targetProblem = Test-WinUtilISOUSBTarget -Expected $expectedDisk
    if ($targetProblem) {
        Write-WinUtilISOLog -Level "WARN" -Message $targetProblem
        Show-WinUtilMessage -Message $targetProblem -Title "USB Drive Changed" -Button "OK" -Icon "Warning" | Out-Null
        return
    }

    $confirm = Show-WinUtilMessage -Message "ALL data on Disk $diskNum ($($targetDisk.FriendlyName), $sizeGB GB) will be PERMANENTLY ERASED.`n`nAre you sure you want to continue?" -Title "Confirm USB Erase" -Button "YesNo" -Icon "Warning"
    if ($confirm -ne "Yes") {
        Write-WinUtilISOLog "USB write cancelled by user."
        return
    }

    Start-WinUtilJob -Name "USB write" -Description "Writing USB drive" -Parameters @{
        DiskNumber   = $diskNum
        ContentsDir  = $contentsDir
        ExpectedDisk = $expectedDisk
    } -ScriptBlock {
        param($DiskNumber, $contentsDir, $ExpectedDisk)

        Invoke-WPFUIThread -ScriptBlock { $sync["WPFWin11ISOWriteUSBButton"].IsEnabled = $false }

        try {
            Write-WinUtilISOLog "Starting USB write to Disk $DiskNumber..."
            Step-WinUtilJob -Status "Formatting USB drive..." -Percent 10

            # The disk may have changed between the confirmation and now; diskpart cleans by number
            $targetProblem = Test-WinUtilISOUSBTarget -Expected $ExpectedDisk
            if ($targetProblem) { throw $targetProblem }

            # Phase 1: Clean disk via diskpart (retry once if the drive is not yet ready)
            $dpStagingDir = if (Get-Command -Name 'Get-KaanSecureStagingDirectory' -ErrorAction SilentlyContinue) {
                Get-KaanSecureStagingDirectory -Name 'staging' -Unique -Component 'ISOUSB'
            } else {
                $null
            }
            $dpBaseDir = if (-not [string]::IsNullOrWhiteSpace($dpStagingDir)) { $dpStagingDir } else { $env:TEMP }
            $dpOwnsDir = (-not [string]::IsNullOrWhiteSpace($dpStagingDir))
            try {
                $dpFile1 = Join-Path $dpBaseDir "winutil_diskpart_$(Get-Random).txt"
                "select disk $DiskNumber`nclean`nexit" | Set-Content -LiteralPath $dpFile1 -Encoding ASCII
                Write-WinUtilISOLog "Running diskpart clean on Disk $DiskNumber..."
                $dpCleanOut = diskpart /s $dpFile1
                $dpCleanRc = $LASTEXITCODE
                $dpCleanOut | Where-Object { $_ -match '\S' } | ForEach-Object { Write-WinUtilISOLog "  diskpart: $_" }
                Remove-Item -LiteralPath $dpFile1 -Force -ErrorAction SilentlyContinue

                if (($dpCleanOut -join ' ') -match 'device is not ready') {
                    Write-WinUtilISOLog "Disk $DiskNumber was not ready; waiting 5 seconds and retrying clean..."
                    Start-Sleep -Seconds 5
                    Update-Disk -Number $DiskNumber
                    $targetProblem = Test-WinUtilISOUSBTarget -Expected $ExpectedDisk
                    if ($targetProblem) { throw $targetProblem }
                    $dpFile1b = Join-Path $dpBaseDir "winutil_diskpart_$(Get-Random).txt"
                    "select disk $DiskNumber`nclean`nexit" | Set-Content -LiteralPath $dpFile1b -Encoding ASCII
                    diskpart /s $dpFile1b | Where-Object { $_ -match '\S' } | ForEach-Object { Write-WinUtilISOLog "  diskpart: $_" }
                    $dpRetryRc = $LASTEXITCODE
                    Remove-Item -LiteralPath $dpFile1b -Force -ErrorAction SilentlyContinue
                    if ($dpRetryRc -ne 0) { throw "diskpart clean retry failed on Disk $DiskNumber (exit code $dpRetryRc)." }
                } elseif ($dpCleanRc -ne 0) {
                    throw "diskpart clean failed on Disk $DiskNumber (exit code $dpCleanRc)."
                }

                # Phase 2: Initialize as GPT
                Start-Sleep -Seconds 2
                Update-Disk -Number $DiskNumber
                $diskObj = Get-Disk -Number $DiskNumber
                if ($diskObj.PartitionStyle -eq 'RAW') {
                    Initialize-Disk -Number $DiskNumber -PartitionStyle GPT -ErrorAction Stop
                    Write-WinUtilISOLog "Disk $DiskNumber initialized as GPT."
                } else {
                    Set-Disk -Number $DiskNumber -PartitionStyle GPT -ErrorAction Stop
                    Write-WinUtilISOLog "Disk $DiskNumber converted to GPT (was $($diskObj.PartitionStyle))."
                }

                # Phase 3: Create FAT32 partition via diskpart, then format with Format-Volume
                # (diskpart's 'format' command can fail with "no volume selected" on fresh/never-formatted drives)
                $volLabel = "W11-" + (Get-Date).ToString('yyMMdd')
                $dpFile2  = Join-Path $dpBaseDir "winutil_diskpart2_$(Get-Random).txt"
                $maxFat32PartitionMB = 32000
                $diskSizeMB = [int][Math]::Floor((Get-Disk -Number $DiskNumber).Size / 1MB)
                $createPartitionCommand = "create partition primary"
                if ($diskSizeMB -gt $maxFat32PartitionMB) {
                    $createPartitionCommand = "create partition primary size=$maxFat32PartitionMB"
                    Write-WinUtilISOLog "Disk $DiskNumber is $diskSizeMB MB; creating FAT32 partition capped at $maxFat32PartitionMB MB (32 GB)."
                }

                @(
                    "select disk $DiskNumber"
                    $createPartitionCommand
                    "exit"
                ) | Set-Content -LiteralPath $dpFile2 -Encoding ASCII
                Write-WinUtilISOLog "Creating partitions on Disk $DiskNumber..."
                diskpart /s $dpFile2 | Where-Object { $_ -match '\S' } | ForEach-Object { Write-WinUtilISOLog "  diskpart: $_" }
                $dpCreateRc = $LASTEXITCODE
                Remove-Item -LiteralPath $dpFile2 -Force -ErrorAction SilentlyContinue
                if ($dpCreateRc -ne 0) { throw "diskpart create partition failed on Disk $DiskNumber (exit code $dpCreateRc)." }
            } finally {
                if ($dpOwnsDir -and (Test-Path -LiteralPath $dpBaseDir)) {
                    Remove-Item -LiteralPath $dpBaseDir -Recurse -Force -ErrorAction SilentlyContinue
                }
            }

            Step-WinUtilJob -Status "Formatting USB partition..." -Percent 25
            Start-Sleep -Seconds 3
            Update-Disk -Number $DiskNumber

            $partitions = Get-Partition -DiskNumber $DiskNumber
            Write-WinUtilISOLog "Partitions on Disk $DiskNumber after creation: $($partitions.Count)"
            foreach ($p in $partitions) {
                Write-WinUtilISOLog "  Partition $($p.PartitionNumber)  Type=$($p.Type)  Letter=$($p.DriveLetter)  Size=$([math]::Round($p.Size/1MB))MB"
            }

            $winpePart = $partitions | Where-Object { $_.Type -eq "Basic" } | Select-Object -Last 1
            if (-not $winpePart) {
                throw "Could not find the Basic partition on Disk $DiskNumber after creation."
            }

            # Format using Format-Volume (reliable on fresh drives; diskpart format fails
            # with 'no volume selected' when the partition has never been formatted before)
            Write-WinUtilISOLog "Formatting Partition $($winpePart.PartitionNumber) as FAT32 (label: $volLabel)..."
            Get-Partition -DiskNumber $DiskNumber -PartitionNumber $winpePart.PartitionNumber -ErrorAction Stop |
                Format-Volume -FileSystem FAT32 -NewFileSystemLabel $volLabel -Force -Confirm:$false -ErrorAction Stop
            Write-WinUtilISOLog "Partition $($winpePart.PartitionNumber) formatted as FAT32."

            Step-WinUtilJob -Status "Assigning drive letters..." -Percent 30
            Start-Sleep -Seconds 2
            Update-Disk -Number $DiskNumber
            $refreshedPart = Get-Partition -DiskNumber $DiskNumber -PartitionNumber $winpePart.PartitionNumber -ErrorAction SilentlyContinue
            if ($null -ne $refreshedPart) { $winpePart = $refreshedPart }

            if (-not [string]::IsNullOrWhiteSpace([string]$winpePart.DriveLetter)) {
                try { Remove-PartitionAccessPath -DiskNumber $DiskNumber -PartitionNumber $winpePart.PartitionNumber -AccessPath "$($winpePart.DriveLetter):" } catch { Write-WinUtilISOLog -Level "WARN" -Message "Could not remove existing partition access path: $_" }
            }
            $usbLetter = Get-WinUtilFreeDriveLetter
            if (-not $usbLetter) { throw "No free drive letters (D-Z) available to assign to the USB data partition." }
            Set-Partition -DiskNumber $DiskNumber -PartitionNumber $winpePart.PartitionNumber -NewDriveLetter $usbLetter -ErrorAction Stop
            Write-WinUtilISOLog "Assigned drive letter $usbLetter to WINPE partition (Partition $($winpePart.PartitionNumber))."
            Start-Sleep -Seconds 2

            $usbDrive = "${usbLetter}:"
            $retries = 0
            while (-not (Test-Path $usbDrive) -and $retries -lt 6) {
                $retries++
                Write-WinUtilISOLog "Waiting for $usbDrive to become accessible (attempt $retries/6)..."
                Start-Sleep -Seconds 2
            }
            if (-not (Test-Path $usbDrive)) { throw "Drive $usbDrive is not accessible after letter assignment." }
            Write-WinUtilISOLog "USB data partition: $usbDrive"

            $contentSizeBytes = (Get-ChildItem -LiteralPath $contentsDir -File -Recurse -Force | Measure-Object -Property Length -Sum).Sum
            if (-not $contentSizeBytes) { $contentSizeBytes = 0 }
            $usbVolume = Get-Volume -DriveLetter $usbLetter
            $partitionCapacityBytes = [int64]$usbVolume.Size
            $partitionFreeBytes = [int64]$usbVolume.SizeRemaining

            $contentSizeGB = [math]::Round($contentSizeBytes / 1GB, 2)
            $partitionCapacityGB = [math]::Round($partitionCapacityBytes / 1GB, 2)
            $partitionFreeGB = [math]::Round($partitionFreeBytes / 1GB, 2)

            Write-WinUtilISOLog "Source content size: $contentSizeGB GB. USB partition capacity: $partitionCapacityGB GB, free: $partitionFreeGB GB."

            if ($contentSizeBytes -gt $partitionCapacityBytes) {
                throw "ISO content ($contentSizeGB GB) is larger than the USB partition capacity ($partitionCapacityGB GB). Use a larger USB drive or reduce image size."
            }

            if ($contentSizeBytes -gt $partitionFreeBytes) {
                throw "Insufficient free space on USB partition. Required: $contentSizeGB GB, available: $partitionFreeGB GB."
            }

            Step-WinUtilJob -Status "Copying Windows 11 files to USB..." -Percent 45

            # Copy files; split install.wim if > 4 GB (FAT32 limit)
            $installWim = Join-Path $contentsDir "sources\install.wim"
            if (Test-Path $installWim) {
                $wimSizeMB = [math]::Round((Get-Item $installWim).Length / 1MB)
                if ($wimSizeMB -gt 3800) {
                    Write-WinUtilISOLog "install.wim is $wimSizeMB MB - splitting for FAT32 compatibility... This will take several minutes."
                    Set-ItemProperty -LiteralPath $installWim -Name IsReadOnly -Value $false
                    $splitDest = Join-Path $usbDrive "sources\install.swm"
                    New-Item -ItemType Directory -Path (Split-Path $splitDest) -Force | Out-Null
                    Split-WindowsImage -ImagePath $installWim -SplitImagePath $splitDest -FileSize 3800 -CheckIntegrity -ErrorAction Stop
                    Write-WinUtilISOLog "install.wim split complete."
                    Write-WinUtilISOLog "Copying remaining files to USB..."
                    Invoke-WinUtilRobocopy -Source $contentsDir -Destination $usbDrive -Arguments @("/E","/XF","install.wim","/NFL","/NDL","/NJH","/NJS")
                } else {
                    Invoke-WinUtilRobocopy -Source $contentsDir -Destination $usbDrive -Arguments @("/E","/NFL","/NDL","/NJH","/NJS")
                }
            } else {
                Invoke-WinUtilRobocopy -Source $contentsDir -Destination $usbDrive -Arguments @("/E","/NFL","/NDL","/NJH","/NJS")
            }

            Step-WinUtilJob -Status "Finalising USB drive..." -Percent 90
            Write-WinUtilISOLog "Files copied to USB."
            Step-WinUtilJob -Status "USB write complete" -Percent 100
            Write-WinUtilISOLog "USB drive is ready for use."

            Show-WinUtilMessage -Message "USB drive created successfully!`n`nYou can now boot from this drive to install Windows 11." -Title "USB Ready" -Button "OK" -Icon "Info" | Out-Null
        } catch {
            Write-WinUtilISOLog -Level "ERROR" -Message "USB write failed: $_"
            $_.Exception.Data["WinUtilErrorReported"] = $true
            Show-WinUtilMessage -Message "USB write failed:`n`n$_" -Title "USB Write Error" -Button "OK" -Icon "Error" | Out-Null
            throw
        } finally {
            Invoke-WPFUIThread -ScriptBlock { $sync["WPFWin11ISOWriteUSBButton"].IsEnabled = $true }
        }
    }
}
function Invoke-WinUtilISOUSB {
    <#
    .SYNOPSIS
        Primary dispatcher and entrypoint for Windows 11 bootable USB creation operations.
    .DESCRIPTION
        Coordinates USB drive discovery, partition safety validation, and writing the
        modified Windows 11 setup media to a bootable USB drive (FAT32/GPT).
        Delegates to Invoke-WinUtilISORefreshUSBDrives, Invoke-WinUtilISOWriteUSB,
        Test-WinUtilISOUSBTarget, and Get-WinUtilFreeDriveLetter.
    .PARAMETER Action
        The USB operation to perform: 'Refresh', 'Write', 'Validate', 'GetDrives', or 'Status'.
        Default is 'Status'.
    .PARAMETER ExpectedDisk
        Disk object for safety validation against drive swapping.
    .OUTPUTS
        [pscustomobject] or void depending on the action executed.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [Parameter(Position = 0)]
        [ValidateSet('Refresh', 'Write', 'Validate', 'GetDrives', 'Status')]
        [string]$Action = 'Status',

        [Parameter()]
        [object]$ExpectedDisk
    )

    switch ($Action) {
        'Refresh' { return (Invoke-WinUtilISORefreshUSBDrives) }
        'Write'   { return (Invoke-WinUtilISOWriteUSB) }
        'Validate' {
            if ($null -ne $ExpectedDisk) {
                return (Test-WinUtilISOUSBTarget -Expected $ExpectedDisk)
            }
            return "No expected disk specified for validation."
        }
        default {
            $drives = @(Get-Disk -ErrorAction SilentlyContinue | Where-Object { $_.BusType -eq "USB" -and -not $_.IsSystem -and -not $_.IsBoot } | Sort-Object Number)
            $freeLetter = Get-WinUtilFreeDriveLetter
            $contentsDir = if ($null -ne $sync) { [string]$sync["Win11ISOContentsDir"] } else { $null }
            return [pscustomobject]@{
                AvailableUsbDrives = $drives
                FreeDriveLetter    = $freeLetter
                ContentsDir        = $contentsDir
                ContentsReady      = ($null -ne $contentsDir -and (Test-Path -LiteralPath $contentsDir))
            }
        }
    }
}
