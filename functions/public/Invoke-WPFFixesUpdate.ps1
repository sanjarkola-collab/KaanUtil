function Invoke-WPFFixesUpdate {

    <#

    .SYNOPSIS
        Performs various tasks in an attempt to repair Windows Update

    .DESCRIPTION
        1. (Aggressive Only) Scans the system for corruption using the Invoke-WPFSystemRepair function
        2. Stops Windows Update Services
        3. Remove the QMGR Data file, which stores BITS jobs
        4. (Aggressive Only) Renames the DataStore and CatRoot2 folders
            DataStore - Contains the Windows Update History and Log Files
            CatRoot2 - Contains the Signatures for Windows Update Packages
        5. Renames the Windows Update Download Folder
        6. Deletes the Windows Update Log
        7. (Aggressive Only) Resets the Security Descriptors on the Windows Update Services
        8. Reregisters the BITS and Windows Update DLLs
        9. Removes the WSUS client settings and the named Windows Update policy values
           (Aggressive Only) Exports, then deletes the Policies hives, the local GPO folders and
           the security policy; without a complete export nothing of these is touched
        10. Resets WinSock
        11. Gets and deletes all BITS jobs
        12. Sets the startup type of the Windows Update Services then starts them
        13. Forces Windows Update to check for updates

    .PARAMETER Aggressive
        If specified, the script will take additional steps to repair Windows Update that are more dangerous, take a significant amount of time, or are generally unnecessary

    #>

    param(
        $Aggressive = $false,
        [switch]$DryRun
    )

    $isDryRun = [bool]$DryRun -or ((Get-Command -Name 'Test-KaanDryRunBlocked' -ErrorAction SilentlyContinue) -and (Test-KaanDryRunBlocked -Action 'Windows Update Fix' -Detail "Aggressive=$Aggressive"))
    if ($isDryRun) {
        Write-WinUtilLog -Level "INFO" -Component "Updates" -Message "[DryRun] Windows Update onarimi simule edildi (Aggressive=$Aggressive)."
        return
    }

    Write-Progress -Id 0 -Activity "Repairing Windows Update" -PercentComplete 0
    Step-WinUtilJob -State "Indeterminate"
    Write-Host "Starting Windows Update Repair..."
    # Wait for the first progress bar to show, otherwise the second one won't show
    Start-Sleep -Milliseconds 200

    if ($Aggressive) {
        Invoke-WPFSystemRepair
    }


    Write-Progress -Id 0 -Activity "Repairing Windows Update" -Status "Stopping Windows Update Services..." -PercentComplete 10
    # Stop the Windows Update Services
    Write-Progress -Id 2 -ParentId 0 -Activity "Stopping Services" -Status "Stopping BITS..." -PercentComplete 0
    Stop-Service -Name BITS -Force -ErrorAction SilentlyContinue
    Write-Progress -Id 2 -ParentId 0 -Activity "Stopping Services" -Status "Stopping wuauserv..." -PercentComplete 20
    Stop-Service -Name wuauserv -Force -ErrorAction SilentlyContinue
    Write-Progress -Id 2 -ParentId 0 -Activity "Stopping Services" -Status "Stopping appidsvc..." -PercentComplete 40
    Stop-Service -Name appidsvc -Force -ErrorAction SilentlyContinue
    Write-Progress -Id 2 -ParentId 0 -Activity "Stopping Services" -Status "Stopping cryptsvc..." -PercentComplete 60
    Stop-Service -Name cryptsvc -Force -ErrorAction SilentlyContinue
    Write-Progress -Id 2 -ParentId 0 -Activity "Stopping Services" -Status "Completed" -PercentComplete 100


    # Remove the QMGR Data file
    Write-Progress -Id 0 -Activity "Repairing Windows Update" -Status "Renaming/Removing Files..." -PercentComplete 20
    Write-Progress -Id 3 -ParentId 0 -Activity "Renaming/Removing Files" -Status "Removing QMGR Data files..." -PercentComplete 0
    Remove-Item "$env:allusersprofile\Application Data\Microsoft\Network\Downloader\qmgr*.dat" -ErrorAction SilentlyContinue


    $bakStamp = [DateTime]::UtcNow.ToString('yyyyMMddHHmmss', [Globalization.CultureInfo]::InvariantCulture)
    if ($Aggressive) {
        # Rename the Windows Update Log and Signature Folders
        Write-Progress -Id 3 -ParentId 0 -Activity "Renaming/Removing Files" -Status "Renaming the Windows Update Log, Download, and Signature Folder..." -PercentComplete 20
        Rename-Item $env:systemroot\SoftwareDistribution\DataStore "DataStore.$bakStamp.bak" -ErrorAction SilentlyContinue
        Rename-Item $env:systemroot\System32\Catroot2 "catroot2.$bakStamp.bak" -ErrorAction SilentlyContinue
    }

    # Rename the Windows Update Download Folder
    Write-Progress -Id 3 -ParentId 0 -Activity "Renaming/Removing Files" -Status "Renaming the Windows Update Download Folder..." -PercentComplete 20
    Rename-Item $env:systemroot\SoftwareDistribution\Download "Download.$bakStamp.bak" -ErrorAction SilentlyContinue

    # Delete the legacy Windows Update Log
    Write-Progress -Id 3 -ParentId 0 -Activity "Renaming/Removing Files" -Status "Removing the old Windows Update log..." -PercentComplete 80
    Remove-Item $env:systemroot\WindowsUpdate.log -ErrorAction SilentlyContinue
    Write-Progress -Id 3 -ParentId 0 -Activity "Renaming/Removing Files" -Status "Completed" -PercentComplete 100


    if ($Aggressive) {
        # Reset the Security Descriptors on the Windows Update Services
        Write-Progress -Id 0 -Activity "Repairing Windows Update" -Status "Resetting the WU Service Security Descriptors..." -PercentComplete 25
        Write-Progress -Id 4 -ParentId 0 -Activity "Resetting the WU Service Security Descriptors" -Status "Resetting the BITS Security Descriptor..." -PercentComplete 0
        Start-Process -NoNewWindow -FilePath "sc.exe" -ArgumentList @("sdset", "bits", "D:(A;;CCLCSWRPWPDTLOCRRC;;;SY)(A;;CCDCLCSWRPWPDTLOCRSDRCWDWO;;;BA)(A;;CCLCSWLOCRRC;;;AU)(A;;CCLCSWRPWPDTLOCRRC;;;PU)") -Wait
        Write-Progress -Id 4 -ParentId 0 -Activity "Resetting the WU Service Security Descriptors" -Status "Resetting the wuauserv Security Descriptor..." -PercentComplete 50
        Start-Process -NoNewWindow -FilePath "sc.exe" -ArgumentList @("sdset", "wuauserv", "D:(A;;CCLCSWRPWPDTLOCRRC;;;SY)(A;;CCDCLCSWRPWPDTLOCRSDRCWDWO;;;BA)(A;;CCLCSWLOCRRC;;;AU)(A;;CCLCSWRPWPDTLOCRRC;;;PU)") -Wait
        Write-Progress -Id 4 -ParentId 0 -Activity "Resetting the WU Service Security Descriptors" -Status "Completed" -PercentComplete 100
    }


    # Reregister the BITS and Windows Update DLLs
    Write-Progress -Id 0 -Activity "Repairing Windows Update" -Status "Reregistering DLLs..." -PercentComplete 40
    $oldLocation = Get-Location
    Set-Location $env:systemroot\system32
    try {
        $i = 0
        $DLLs = @(
            "atl.dll", "urlmon.dll", "mshtml.dll", "shdocvw.dll", "browseui.dll",
            "jscript.dll", "vbscript.dll", "scrrun.dll", "msxml.dll", "msxml3.dll",
            "msxml6.dll", "actxprxy.dll", "softpub.dll", "wintrust.dll", "dssenh.dll",
            "rsaenh.dll", "gpkcsp.dll", "sccbase.dll", "slbcsp.dll", "cryptdlg.dll",
            "oleaut32.dll", "ole32.dll", "shell32.dll", "initpki.dll", "wuapi.dll",
            "wuaueng.dll", "wuaueng1.dll", "wucltui.dll", "wups.dll", "wups2.dll",
            "wuweb.dll", "qmgr.dll", "qmgrprxy.dll", "wucltux.dll", "muweb.dll", "wuwebv.dll"
        )
        foreach ($dll in $DLLs) {
            Write-Progress -Id 5 -ParentId 0 -Activity "Reregistering DLLs" -Status "Registering $dll..." -PercentComplete ($i / $DLLs.Count * 100)
            $i++
            Start-Process -NoNewWindow -FilePath "regsvr32.exe" -ArgumentList @("/s", $dll) -Wait
        }
    } finally {
        Set-Location $oldLocation
    }
    Write-Progress -Id 5 -ParentId 0 -Activity "Reregistering DLLs" -Status "Completed" -PercentComplete 100


    # Remove the WSUS client settings
    if (Test-Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate") {
        Write-Progress -Id 0 -Activity "Repairing Windows Update" -Status "Removing WSUS client settings..." -PercentComplete 60
        Write-Progress -Id 6 -ParentId 0 -Activity "Removing WSUS client settings" -PercentComplete 0
        Remove-ItemProperty -Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate" -Name "AccountDomainSid" -ErrorAction SilentlyContinue
        Remove-ItemProperty -Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate" -Name "PingID" -ErrorAction SilentlyContinue
        Remove-ItemProperty -Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate" -Name "SusClientId" -ErrorAction SilentlyContinue
        Write-Progress -Id 6 -ParentId 0 -Activity "Removing WSUS client settings" -Status "Completed" -PercentComplete 100
    }

    # Remove Group Policy Windows Update settings
    Write-Progress -Id 0 -Activity "Repairing Windows Update" -Status "Removing Group Policy Windows Update settings..." -PercentComplete 60
    Write-Progress -Id 7 -ParentId 0 -Activity "Removing Group Policy Windows Update settings" -PercentComplete 0
    Remove-ItemProperty -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate" -Name "ExcludeWUDriversInQualityUpdate" -ErrorAction SilentlyContinue
    Write-Host "Defaulting driver offering through Windows Update..."
    Remove-ItemProperty -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Device Metadata" -Name "PreventDeviceMetadataFromNetwork" -ErrorAction SilentlyContinue
    Remove-ItemProperty -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\DriverSearching" -Name "DontPromptForWindowsUpdate" -ErrorAction SilentlyContinue
    Remove-ItemProperty -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\DriverSearching" -Name "DontSearchWindowsUpdate" -ErrorAction SilentlyContinue
    Remove-ItemProperty -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\DriverSearching" -Name "DriverUpdateWizardWuSearchEnabled" -ErrorAction SilentlyContinue
    Remove-ItemProperty -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate" -Name "ExcludeWUDriversInQualityUpdate" -ErrorAction SilentlyContinue
    Write-Host "Defaulting Windows Update automatic restart..."
    Remove-ItemProperty -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU" -Name "NoAutoRebootWithLoggedOnUsers" -ErrorAction SilentlyContinue
    Remove-ItemProperty -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU" -Name "AUPowerManagement" -ErrorAction SilentlyContinue
    Write-Host "Clearing ANY Windows Update Policy settings..."
    Remove-ItemProperty -Path "HKLM:\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings" -Name "BranchReadinessLevel" -ErrorAction SilentlyContinue
    Remove-ItemProperty -Path "HKLM:\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings" -Name "DeferFeatureUpdatesPeriodInDays" -ErrorAction SilentlyContinue
    Remove-ItemProperty -Path "HKLM:\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings" -Name "DeferQualityUpdatesPeriodInDays" -ErrorAction SilentlyContinue
    if ($Aggressive) {
        # Deleting the whole Policies hives, the local GPO folders and the security policy removes
        # every policy, not only the update ones: KaanUtil's own tweaks, antivirus, browser and
        # corporate settings, Insider enrolment. The normal repair stops at the named update values
        # above; the aggressive one goes on only after the hives were exported.
        $policyBackupDir = Join-Path (Get-KaanBackupRoot) ("WindowsUpdateReset_{0}" -f (Get-Date -Format 'yyyyMMdd_HHmmss'))
        $policyHives = @(
            'HKCU\Software\Microsoft\Windows\CurrentVersion\Policies', 'HKCU\Software\Microsoft\WindowsSelfHost', 'HKCU\Software\Policies',
            'HKLM\Software\Microsoft\Policies', 'HKLM\Software\Microsoft\Windows\CurrentVersion\Policies',
            'HKLM\Software\Microsoft\Windows\CurrentVersion\WindowsStore\WindowsUpdate', 'HKLM\Software\Microsoft\WindowsSelfHost',
            'HKLM\Software\Policies', 'HKLM\Software\WOW6432Node\Microsoft\Policies',
            'HKLM\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Policies',
            'HKLM\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\WindowsStore\WindowsUpdate'
        )
        $exported = Set-KaanSecureDirectory -Path $policyBackupDir -Component "Updates"
        $prevEap = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            foreach ($hive in $policyHives) {
                if (-not $exported) { break }
                if (-not (Test-Path -LiteralPath "Registry::$hive")) { continue }
                $global:LASTEXITCODE = 0
                & reg.exe export $hive (Join-Path $policyBackupDir (($hive -replace '\\', '_') + '.reg')) /y *> $null
                $exported = $LASTEXITCODE -eq 0
            }
        } finally {
            $ErrorActionPreference = $prevEap
        }

        if ($exported) {
            Write-WinUtilLog -Component "Updates" -Message "Policy hives exported to $policyBackupDir before the aggressive reset."
            foreach ($hive in $policyHives) {
                Remove-Item -LiteralPath "Registry::$hive" -Recurse -Force -ErrorAction SilentlyContinue
            }
            $secDbPath = Join-Path $policyBackupDir 'defltbase.sdb'
            Start-Process -NoNewWindow -FilePath "secedit" -ArgumentList @("/configure", "/cfg", "$env:windir\inf\defltbase.inf", "/db", $secDbPath, "/verbose") -Wait
            Start-Process -NoNewWindow -FilePath "cmd.exe" -ArgumentList @('/c', 'RD', '/S', '/Q', "`"$env:WinDir\System32\GroupPolicyUsers`"") -Wait
            Start-Process -NoNewWindow -FilePath "cmd.exe" -ArgumentList @('/c', 'RD', '/S', '/Q', "`"$env:WinDir\System32\GroupPolicy`"") -Wait
            Start-Process -NoNewWindow -FilePath "gpupdate" -ArgumentList @("/force") -Wait
        } else {
            Write-WinUtilLog -Level "ERROR" -Component "Updates" -Message "Policy hives could not be exported to $policyBackupDir; they, the local GPO and the security policy were left as they are."
        }
    }
    Write-Progress -Id 7 -ParentId 0 -Activity "Removing Group Policy Windows Update settings" -Status "Completed" -PercentComplete 100


    # Reset WinSock (waited for, so the reboot prompt below comes after it)
    Write-Progress -Id 0 -Activity "Repairing Windows Update" -Status "Resetting WinSock..." -PercentComplete 65
    Write-Progress -Id 7 -ParentId 0 -Activity "Resetting WinSock" -Status "Resetting WinSock..." -PercentComplete 0
    Start-Process -NoNewWindow -FilePath "netsh" -ArgumentList @("winsock", "reset") -Wait
    Start-Process -NoNewWindow -FilePath "netsh" -ArgumentList @("winhttp", "reset", "proxy") -Wait
    Start-Process -NoNewWindow -FilePath "netsh" -ArgumentList @("int", "ip", "reset") -Wait
    Write-Progress -Id 7 -ParentId 0 -Activity "Resetting WinSock" -Status "Completed" -PercentComplete 100


    # Get and delete all BITS jobs
    Write-Progress -Id 0 -Activity "Repairing Windows Update" -Status "Deleting BITS jobs..." -PercentComplete 75
    Write-Progress -Id 8 -ParentId 0 -Activity "Deleting BITS jobs" -Status "Deleting BITS jobs..." -PercentComplete 0
    try { Get-BitsTransfer -ErrorAction SilentlyContinue | Remove-BitsTransfer -ErrorAction SilentlyContinue } catch { Write-WinUtilLog -Level "WARN" -Component "Updates" -Message "BITS gorevleri temizlenemedi: $($_.Exception.Message)" }
    Write-Progress -Id 8 -ParentId 0 -Activity "Deleting BITS jobs" -Status "Completed" -PercentComplete 100


    # Change the startup type of the Windows Update Services and start them
    Write-Progress -Id 0 -Activity "Repairing Windows Update" -Status "Starting Windows Update Services..." -PercentComplete 90
    Write-Progress -Id 9 -ParentId 0 -Activity "Starting Windows Update Services" -Status "Starting BITS..." -PercentComplete 0
    try { Get-Service BITS -ErrorAction SilentlyContinue | Set-Service -StartupType Manual -PassThru -ErrorAction SilentlyContinue | Start-Service -ErrorAction SilentlyContinue } catch { Write-WinUtilLog -Level "WARN" -Component "Updates" -Message "BITS baslatilamadi: $($_.Exception.Message)" }
    Write-Progress -Id 9 -ParentId 0 -Activity "Starting Windows Update Services" -Status "Starting wuauserv..." -PercentComplete 25
    try { Get-Service wuauserv -ErrorAction SilentlyContinue | Set-Service -StartupType Manual -PassThru -ErrorAction SilentlyContinue | Start-Service -ErrorAction SilentlyContinue } catch { Write-WinUtilLog -Level "WARN" -Component "Updates" -Message "wuauserv baslatilamadi: $($_.Exception.Message)" }
    Write-Progress -Id 9 -ParentId 0 -Activity "Starting Windows Update Services" -Status "Starting AppIDSvc..." -PercentComplete 50
    # The AppIDSvc service is protected, so the startup type has to be changed in the registry
    try {
        Set-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Services\AppIDSvc" -Name "Start" -Type DWord -Value 3 -ErrorAction SilentlyContinue # Manual
        Start-Service AppIDSvc -ErrorAction SilentlyContinue
    } catch { Write-WinUtilLog -Level "WARN" -Component "Updates" -Message "AppIDSvc baslatilamadi: $($_.Exception.Message)" }
    Write-Progress -Id 9 -ParentId 0 -Activity "Starting Windows Update Services" -Status "Starting CryptSvc..." -PercentComplete 75
    try { Get-Service CryptSvc -ErrorAction SilentlyContinue | Set-Service -StartupType Manual -PassThru -ErrorAction SilentlyContinue | Start-Service -ErrorAction SilentlyContinue } catch { Write-WinUtilLog -Level "WARN" -Component "Updates" -Message "CryptSvc baslatilamadi: $($_.Exception.Message)" }
    Write-Progress -Id 9 -ParentId 0 -Activity "Starting Windows Update Services" -Status "Completed" -PercentComplete 100


    # Force Windows Update to check for updates
    Write-Progress -Id 0 -Activity "Repairing Windows Update" -Status "Forcing discovery..." -PercentComplete 95
    Write-Progress -Id 10 -ParentId 0 -Activity "Forcing discovery" -Status "Forcing discovery..." -PercentComplete 0
    try {
        (New-Object -ComObject Microsoft.Update.AutoUpdate).DetectNow()
    } catch {
        Write-WinUtilLog -Level "ERROR" -Component "Updates" -Message "Failed to create Windows Update COM object: $_"
        Write-Warning "Failed to create Windows Update COM object: $_"
    }
    Start-Process -NoNewWindow -FilePath "wuauclt" -ArgumentList @("/resetauthorization", "/detectnow")
    Write-Progress -Id 10 -ParentId 0 -Activity "Forcing discovery" -Status "Completed" -PercentComplete 100
    Write-Progress -Id 0 -Activity "Repairing Windows Update" -Status "Completed" -PercentComplete 100

    Show-WinUtilMessage -Message "Stock settings loaded.`n Please reboot your computer" -Title "Reset Windows Update" -Button "OK" -Icon "Information" | Out-Null

    # Remove the progress bars
    Write-Progress -Id 0 -Activity "Repairing Windows Update" -Completed
    Write-Progress -Id 1 -Activity "Scanning for corruption" -Completed
    Write-Progress -Id 2 -Activity "Stopping Services" -Completed
    Write-Progress -Id 3 -Activity "Renaming/Removing Files" -Completed
    Write-Progress -Id 4 -Activity "Resetting the WU Service Security Descriptors" -Completed
    Write-Progress -Id 5 -Activity "Reregistering DLLs" -Completed
    Write-Progress -Id 6 -Activity "Removing Group Policy Windows Update settings" -Completed
    Write-Progress -Id 7 -Activity "Resetting WinSock" -Completed
    Write-Progress -Id 8 -Activity "Deleting BITS jobs" -Completed
    Write-Progress -Id 9 -Activity "Starting Windows Update Services" -Completed
    Write-Progress -Id 10 -Activity "Forcing discovery" -Completed
}

function Confirm-WPFFixesUpdate {
    <#
    .SYNOPSIS
        Asks before the Windows Update reset; it restarts services, renames the download cache,
        deletes update policy values and resets the network stack, and needs a reboot.
    #>
    $msg = "Windows Update bilesenleri sifirlanacak: guncelleme servisleri durdurulup yeniden baslatilir, indirme onbellegi yeniden adlandirilir, Windows Update ilke degerleri (surucu, erteleme, otomatik yeniden baslatma) silinir ve Winsock / WinHTTP / IP yigini sifirlanir. Sonunda yeniden baslatma gerekir.`n`nNot: Agresif (-Aggressive) kip secilirse tum Policies anahtarlari, yerel GPO ve guvenlik ilkesi (secedit) once yedeklenip sifirlanir.`n`nDevam edilsin mi?"
    $confirmation = Show-WinUtilMessage `
        -Message $msg `
        -Title "Windows Update sifirlansin mi?" `
        -Button "YesNo" `
        -Icon "Warning"

    if ($confirmation -ne "Yes") {
        Write-WinUtilLog -Component "Updates" -Message "Windows Update reset cancelled."
        return $false
    }
    return $true
}
