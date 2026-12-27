function Get-KaanTokenProtectorTarget {
    <#
    .SYNOPSIS
        Token koruyucunun ilgilendigi istemci oturum klasorleri ve istemcinin kendi surecleri.
    .DESCRIPTION
        Liste kurulu olup olmamaya bakmaz; cagiran var olanlari secer. Processes, -Status'un
        "beklenen okuyucu" saydigi surec adlaridir (yalniz dosya adi, buyuk/kucuk harf duyarsiz).
        Ayrica AppData disinda calisan tasinabilir (portable) Telegram.exe sureclerini tespit eder
        ve ayni dizindeki tdata klasorunu hedeflere ekler.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param()

    $appData = [Environment]::GetFolderPath([Environment+SpecialFolder]::ApplicationData)
    $targets = [System.Collections.Generic.List[object]]::new()
    $targets.Add([pscustomobject]@{ App = 'Discord';          Folder = "$appData\discord\Local Storage\leveldb";       Processes = @('Discord.exe') })
    $targets.Add([pscustomobject]@{ App = 'Discord Canary';   Folder = "$appData\discordcanary\Local Storage\leveldb"; Processes = @('DiscordCanary.exe') })
    $targets.Add([pscustomobject]@{ App = 'Discord PTB';      Folder = "$appData\discordptb\Local Storage\leveldb";    Processes = @('DiscordPTB.exe') })
    $targets.Add([pscustomobject]@{ App = 'Telegram Desktop'; Folder = "$appData\Telegram Desktop\tdata";              Processes = @('Telegram.exe') })
    $targets.Add([pscustomobject]@{ App = 'Session';          Folder = "$appData\Session";                              Processes = @('Session.exe') })

    $seenFolders = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($t in $targets) {
        [void]$seenFolders.Add([string]$t.Folder)
    }

    $runningTelegrams = @(Get-CimInstance Win32_Process -Filter "Name='Telegram.exe'" -ErrorAction SilentlyContinue)
    if ($runningTelegrams.Count -eq 0) {
        $procs = @(Get-Process -Name 'Telegram' -ErrorAction SilentlyContinue)
        $runningTelegrams = foreach ($p in $procs) {
            try {
                if ($p.Path) { [pscustomobject]@{ ExecutablePath = $p.Path } }
            } catch {
                Write-Verbose ("Telegram surec yolu okunamadi: " + $_.Exception.Message)
            }
        }
    }

    foreach ($tp in $runningTelegrams) {
        if ($tp.ExecutablePath) {
            $exePath = [string]$tp.ExecutablePath
            if (-not [string]::IsNullOrWhiteSpace($exePath) -and -not $exePath.StartsWith($appData, [StringComparison]::OrdinalIgnoreCase)) {
                $tDir = Split-Path -Parent $exePath
                $tdata = Join-Path $tDir "tdata"
                if (Test-Path -LiteralPath $tdata -PathType Container) {
                    if ($seenFolders.Add($tdata)) {
                        $targets.Add([pscustomobject]@{
                            App       = 'Telegram Portable'
                            Folder    = $tdata
                            Processes = @('Telegram.exe')
                        })
                    }
                }
            }
        }
    }

    return @($targets)
}

function Get-KaanTokenProtectorSecurity {
    <#
    .SYNOPSIS
        Bir klasorun guvenlik tanimlayicisini okur (Windows PowerShell 5.1 ve PowerShell 7).
    .DESCRIPTION
        Audit bolumu SeSecurityPrivilege ister; .NET bunu yukseltilmis cagiran icin kendisi acar,
        yukseltilmemis oturumda Audit isteyen cagri hata verir.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Folder,

        [System.Security.AccessControl.AccessControlSections]$Sections = 'Access, Owner'
    )

    $info = [System.IO.DirectoryInfo]::new($Folder)
    if ($PSVersionTable.PSVersion.Major -ge 6) { return [System.IO.FileSystemAclExtensions]::GetAccessControl($info, $Sections) }
    return $info.GetAccessControl($Sections)
}

function Set-KaanTokenProtectorSecurity {
    <#
    .SYNOPSIS
        Bir klasore guvenlik tanimlayicisi yazar; yalniz nesnede degistirilmis bolumler yazilir.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Folder,

        [Parameter(Mandatory = $true)]
        [System.Security.AccessControl.DirectorySecurity]$Security
    )

    $info = [System.IO.DirectoryInfo]::new($Folder)
    if ($PSVersionTable.PSVersion.Major -ge 6) { [System.IO.FileSystemAclExtensions]::SetAccessControl($info, $Security) }
    else { $info.SetAccessControl($Security) }
}

function Invoke-KaanDiscordTokenProtector {
    <#
    .SYNOPSIS
        Discord, Telegram Desktop ve Session oturum klasorlerinin izinlerini daraltir ve okunmalarini denetime alir.
    .DESCRIPTION
        NE YAPAR
          1. DACL: klasorun mirasi kesilir; yalniz oturumdaki kullanici, SYSTEM ve Administrators
             tam yetki alir. Ust klasore sonradan eklenen genis bir izin (Everyone, Users) buraya
             inmez; baska bir yerel hesap veya oturum klasoru okuyamaz.
          2. SACL: klasore ve icindeki dosyalara 'Everyone, ReadData, basari' denetim kurali yazilir
             ve 'File System' denetim alt kategorisi basari icin acilir. Her okuma, okuyan surecle
             birlikte Guvenlik olayi 4663 olarak kaydedilir. -Status istemcinin kendisi disindaki
             okuyuculari bildirir; Canli Guvenlik Paneli bunu gosterir.

        NE YAPMAZ
          Ayni kullanici olarak calisan bir zararliyi ENGELLEMEZ. NTFS izinleri, EFS ve DPAPI ayni
          kullanici baglaminda seffaftir ve InfoStealer'lar tam olarak o baglamda calisir. Bu modul
          erisimi gorunur kilar, durdurmaz.

        GERI ALMA SOZLESMESI
          Her klasorun DACL ve SACL'i degisiklikten ONCE SDDL olarak yedeklenir; klasor basina ilk
          yakalanan kazanir. Denetim alt kategorisi yalniz basari bitinden yoksunsa acilir ve onceki
          deger ayni yedege yazilir. Yedek yazilamazsa hicbir sey degistirilmez.
          Undo-KaanDiscordTokenProtector ikisini de geri yukler.

        Baglanti noktasi (junction/symlink) olan, ya da sahibi bu kullanici, SYSTEM veya
        Administrators olmayan klasorlere dokunulmaz.
    .PARAMETER Status
        Hicbir sey degistirmeden klasor, denetim ve son 7 gunun 4663 kayitlarini dondurur.
    .PARAMETER Undo
        Undo-KaanDiscordTokenProtector'a devreder.
    .PARAMETER DryRun
        Sistemi degistirmeden yapilacaklari gunluge yazar.
    .OUTPUTS
        [bool]; -Status ile [pscustomobject].
    .EXAMPLE
        Invoke-KaanDiscordTokenProtector -Status
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [switch]$Status,
        [switch]$Undo,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    if ($Undo) {
        return (Undo-KaanDiscordTokenProtector -DryRun:$isDryRun)
    }

    $userSid = [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $trustedSidList = [System.Collections.Generic.List[string]]::new()
    foreach ($sid in @($userSid, 'S-1-5-18', 'S-1-5-32-544')) {
        if (-not [string]::IsNullOrWhiteSpace($sid) -and -not $trustedSidList.Contains($sid)) {
            $trustedSidList.Add($sid)
        }
    }
    try {
        $cs = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($cs -and -not [string]::IsNullOrWhiteSpace([string]$cs.UserName)) {
            $ntAcct = New-Object System.Security.Principal.NTAccount([string]$cs.UserName)
            $interactiveSid = $ntAcct.Translate([System.Security.Principal.SecurityIdentifier]).Value
            if (-not [string]::IsNullOrWhiteSpace($interactiveSid) -and -not $trustedSidList.Contains($interactiveSid)) {
                $trustedSidList.Add($interactiveSid)
            }
        }
    } catch {
        Write-KaanUiLog -Level "DEBUG" -Component "TokenProtector" -Message "Etkilesimli kullanici SID okunamadi: $($_.Exception.Message)"
    }
    $trustedSids = @($trustedSidList)
    $present = @(Get-KaanTokenProtectorTarget | Where-Object { Test-Path -LiteralPath $_.Folder -PathType Container })

    if ($Status) {
        $folders = foreach ($t in $present) {
            $hardened = $null
            $audited = $null
            try {
                $sec = Get-KaanTokenProtectorSecurity -Folder $t.Folder -Sections 'Access, Owner'
                $foreign = @($sec.GetAccessRules($true, $true, [System.Security.Principal.SecurityIdentifier]) | Where-Object { $trustedSids -notcontains $_.IdentityReference.Value -and $_.IdentityReference.Value -ne 'S-1-15-2-1' })
                $hardened = $sec.AreAccessRulesProtected -and $foreign.Count -eq 0
            } catch { $hardened = $null }
            try {
                $auditSec = Get-KaanTokenProtectorSecurity -Folder $t.Folder -Sections 'Audit'
                $readRules = @($auditSec.GetAuditRules($true, $false, [System.Security.Principal.SecurityIdentifier]) |
                        Where-Object { $_.IdentityReference.Value -eq 'S-1-1-0' -and ($_.FileSystemRights -band [System.Security.AccessControl.FileSystemRights]::ReadData) })
                $audited = $readRules.Count -gt 0
            } catch { $audited = $null }
            [pscustomobject]@{ App = $t.App; Folder = $t.Folder; Hardened = $hardened; Audited = $audited }
        }
        $folders = @($folders)

        # Events: 4663 on a protected folder by a process that is not the client itself
        $expected = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        foreach ($name in @('MsMpEng.exe', 'SearchProtocolHost.exe', 'SearchIndexer.exe')) { [void]$expected.Add($name) }
        $unexpected = [System.Collections.Generic.List[object]]::new()
        $eventsRead = $false
        if ($present.Count -gt 0) {
            $events = @()
            try {
                $events = @(Get-WinEvent -FilterHashtable @{ LogName = 'Security'; Id = 4663; StartTime = (Get-Date).AddDays(-7) } -MaxEvents 500 -ErrorAction Stop)
                $eventsRead = $true
            } catch {
                if ([string]$_.FullyQualifiedErrorId -like 'NoMatchingEventsFound*') { $eventsRead = $true }
            }
            foreach ($evt in $events) {
                $data = @{}
                foreach ($node in @(([xml]$evt.ToXml()).Event.EventData.Data)) { $data[[string]$node.Name] = [string]$node.'#text' }
                $object = [string]$data['ObjectName']
                $process = [string]$data['ProcessName']
                foreach ($t in $present) {
                    $isInside = $object.Equals($t.Folder, [StringComparison]::OrdinalIgnoreCase) -or
                        $object.StartsWith($t.Folder + '\', [StringComparison]::OrdinalIgnoreCase)
                    if (-not $isInside) { continue }
                    $leaf = [System.IO.Path]::GetFileName($process)
                    $isClient = @($t.Processes | Where-Object { [string]::Equals($_, $leaf, [StringComparison]::OrdinalIgnoreCase) }).Count -gt 0
                    if (-not $isClient -and -not $expected.Contains($leaf)) {
                        $unexpected.Add([pscustomobject]@{ Time = $evt.TimeCreated; App = $t.App; Process = $process; Object = $object })
                    }
                    break
                }
            }
        }

        $auditSetting = Get-KaanFileSystemAuditSetting -Component "TokenProtector"
        return [pscustomobject]@{
            TargetCount         = $folders.Count
            HardenedCount       = @($folders | Where-Object { $_.Hardened -eq $true }).Count
            AuditedCount        = @($folders | Where-Object { $_.Audited -eq $true }).Count
            AuditPolicyOn       = if ($null -eq $auditSetting) { $null } else { [bool]($auditSetting -band 1) }
            EventsRead          = $eventsRead
            UnexpectedReadCount = $unexpected.Count
            UnexpectedReads     = @($unexpected | Select-Object -First 10)
            Folders             = $folders
        }
    }

    Write-KaanUiLog -Level "INFO" -Component "TokenProtector" -Message "Discord/Telegram/Session oturum klasorleri korumaya aliniyor (DryRun=$isDryRun)..."

    # Skipped folders are decided before the backup, so Undo never meets a folder it must not write
    $eligible = foreach ($t in $present) {
        try {
            $item = Get-Item -LiteralPath $t.Folder -Force -ErrorAction Stop
            if ($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) {
                Write-KaanUiLog -Level "WARN" -Component "TokenProtector" -Message "$($t.App): klasor bir baglanti noktasi; izin degisikligi hedefini etkileyecegi icin atlandi: $($t.Folder)"
                continue
            }
            $ownerSid = (Get-KaanTokenProtectorSecurity -Folder $t.Folder -Sections 'Owner').GetOwner([System.Security.Principal.SecurityIdentifier]).Value
            if ($trustedSids -notcontains $ownerSid) {
                Write-KaanUiLog -Level "WARN" -Component "TokenProtector" -Message "$($t.App): klasorun sahibi bu kullanici degil ($ownerSid); dokunulmadi: $($t.Folder)"
                continue
            }
            $t | Add-Member -NotePropertyName OriginalOwnerSid -NotePropertyValue $ownerSid -Force
            $t
        } catch {
            Write-KaanUiLog -Level "WARN" -Component "TokenProtector" -Message "$($t.App) okunamadi, atlandi ($($t.Folder)): $($_.Exception.Message)"
        }
    }
    $present = @($eligible)
    if ($present.Count -eq 0) {
        Write-KaanUiLog -Level "WARN" -Component "TokenProtector" -Message "Korunabilecek Discord, Telegram Desktop veya Session oturum klasoru bulunamadi; uygulanacak bir sey yok."
        return $false
    }

    if ($isDryRun) {
        foreach ($t in $present) {
            Write-KaanUiLog -Level "INFO" -Component "TokenProtector" -Message "[DryRun] $($t.App): miras kesilip yalniz kullanici/SYSTEM/Administrators birakilacak, okuma denetimi eklenecek: $($t.Folder)"
        }
        Write-KaanUiLog -Level "INFO" -Component "TokenProtector" -Message "[DryRun] Dosya sistemi denetimi kapaliysa basari icin acilacak; onceki SDDL ve denetim ayari yedeklenecek."
        return $true
    }

    # --- Rule 4: everything is saved before anything changes -------------------------------
    # The undo replays these SDDLs with admin rights: only a backup with a trusted owner is read,
    # and the rewrite goes to the hardened backup root
    $backupFile = Get-KaanTrustedBackupFile -Filter 'TokenProtector_*.json' -Component "TokenProtector"
    try {
        if ($backupFile) {
            $state = Get-Content -LiteralPath $backupFile.FullName -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
            $backupName = $backupFile.Name
        } else {
            $state = [pscustomobject]@{ SavedUtc = [DateTime]::UtcNow.ToString('o'); AuditBefore = $null; AuditChanged = $false; Folders = @() }
            $backupName = "TokenProtector_{0}.json" -f (Get-Date -Format 'yyyyMMdd_HHmmss')
        }

        $savedFolders = [System.Collections.Generic.List[object]]::new()
        foreach ($entry in @($state.Folders)) { if ($null -ne $entry) { $savedFolders.Add($entry) } }
        foreach ($t in $present) {
            if (@($savedFolders | Where-Object { [string]::Equals([string]$_.Folder, $t.Folder, [StringComparison]::OrdinalIgnoreCase) }).Count -gt 0) { continue }
            $original = Get-KaanTokenProtectorSecurity -Folder $t.Folder -Sections 'Access, Audit'
            $savedFolders.Add([pscustomobject]@{ App = $t.App; Folder = $t.Folder; Sddl = $original.GetSecurityDescriptorSddlForm([System.Security.AccessControl.AccessControlSections]'Access, Audit') })
        }

        $auditBefore = $state.AuditBefore
        if ($null -eq $auditBefore) {
            $auditBefore = Get-KaanFileSystemAuditSetting -Component "TokenProtector"
            if ($null -eq $auditBefore) { throw "dosya sistemi denetim ayari okunamadi (yonetici olarak calistirin)" }
        }
        $auditChanged = [bool]$state.AuditChanged -or -not ([int]$auditBefore -band 1)

        $newState = [pscustomobject]@{ SavedUtc = $state.SavedUtc; AuditBefore = [int]$auditBefore; AuditChanged = $auditChanged; Folders = $savedFolders.ToArray() }
        $backupPath = Save-KaanTrustedBackupFile -Name $backupName -Content (ConvertTo-Json -InputObject $newState -Depth 4) -Replaces $backupFile -Component "TokenProtector"
        Write-KaanUiLog -Level "INFO" -Component "TokenProtector" -Message "Onceki izinler ve denetim ayari yedeklendi: $backupPath"
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "TokenProtector" -Message "Yedek alinamadi; hicbir sey degistirilmedi: $($_.Exception.Message)"
        return $false
    }

    # --- Audit policy: only switched on, never off ---------------------------------------
    $auditNow = Get-KaanFileSystemAuditSetting -Component "TokenProtector"
    $auditOn = ($null -ne $auditNow) -and ([int]$auditNow -band 1)
    if (-not $auditOn) {
        $baseline = if ($null -ne $auditNow) { [int]$auditNow } else { [int]$auditBefore }
        $auditOn = Set-KaanFileSystemAuditSetting -Value ($baseline -bor 1) -Component "TokenProtector"
        if (-not $auditOn) {
            Write-KaanUiLog -Level "WARN" -Component "TokenProtector" -Message "Dosya sistemi denetimi acilamadi; izinler daraltilacak ama okumalar KAYDEDILMEYECEK."
        }
    }

    # --- Folders --------------------------------------------------------------------------
    $inherit = [System.Security.AccessControl.InheritanceFlags]'ContainerInherit, ObjectInherit'
    $none = [System.Security.AccessControl.PropagationFlags]::None
    $allow = [System.Security.AccessControl.AccessControlType]::Allow
    $failed = 0
    $done = 0
    foreach ($t in $present) {
        try {
            $sec = Get-KaanTokenProtectorSecurity -Folder $t.Folder -Sections 'Access, Audit'
            $appPackageRules = @($sec.GetAccessRules($true, $true, [System.Security.Principal.SecurityIdentifier]) |
                Where-Object { $_.IdentityReference.Value -eq 'S-1-15-2-1' })
            $sec.SetAccessRuleProtection($true, $false)
            foreach ($rule in @($sec.GetAccessRules($true, $false, [System.Security.Principal.SecurityIdentifier]))) {
                $sec.RemoveAccessRuleSpecific($rule)
            }
            $folderSids = [System.Collections.Generic.List[string]]::new()
            foreach ($sid in $trustedSids) {
                if (-not [string]::IsNullOrWhiteSpace($sid) -and -not $folderSids.Contains($sid)) { $folderSids.Add($sid) }
            }
            if ($t.PSObject.Properties['OriginalOwnerSid'] -and -not [string]::IsNullOrWhiteSpace([string]$t.OriginalOwnerSid) -and -not $folderSids.Contains([string]$t.OriginalOwnerSid)) {
                $folderSids.Add([string]$t.OriginalOwnerSid)
            }
            foreach ($sid in $folderSids) {
                $identity = New-Object System.Security.Principal.SecurityIdentifier($sid)
                $sec.AddAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule(
                                $identity, [System.Security.AccessControl.FileSystemRights]::FullControl, $inherit, $none, $allow)))
            }
            if ($appPackageRules.Count -gt 0) {
                $appPkgSid = New-Object System.Security.Principal.SecurityIdentifier('S-1-15-2-1')
                foreach ($pkgRule in $appPackageRules) {
                    $sec.AddAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule(
                                    $appPkgSid, $pkgRule.FileSystemRights, $inherit, $none, $pkgRule.AccessControlType)))
                }
            }
            $everyone = New-Object System.Security.Principal.SecurityIdentifier([System.Security.Principal.WellKnownSidType]::WorldSid, $null)
            $sec.AddAuditRule((New-Object System.Security.AccessControl.FileSystemAuditRule(
                            $everyone, [System.Security.AccessControl.FileSystemRights]::ReadData, $inherit, $none, [System.Security.AccessControl.AuditFlags]::Success)))

            Set-KaanTokenProtectorSecurity -Folder $t.Folder -Security $sec
            $done++
            Write-KaanUiLog -Level "SUCCESS" -Component "TokenProtector" -Message "$($t.App): izinler daraltildi ve okuma denetimi eklendi."
        } catch {
            $failed++
            Write-KaanUiLog -Level "ERROR" -Component "TokenProtector" -Message "$($t.App) korunamadi ($($t.Folder)): $($_.Exception.Message)"
        }
    }

    if ($failed -gt 0 -or $done -eq 0) {
        Write-KaanUiLog -Level "ERROR" -Component "TokenProtector" -Message "Oturum anahtari korumasi eksik: $done klasor korundu, $failed basarisiz. Geri alma yedegi: $backupPath"
        return $false
    }
    $auditNote = if ($auditOn) { "okumalar Guvenlik olayi 4663 olarak kaydedilir" } else { "okumalar KAYDEDILMEZ (denetim kapali)" }
    Write-KaanUiLog -Level "SUCCESS" -Component "TokenProtector" -Message "$done oturum klasoru korumaya alindi; $auditNote. Ayni kullanici olarak calisan zararliyi engellemez, gorunur kilar."
    return $true
}
