function Enable-KaanMsiMode {
    <#
    .SYNOPSIS
        GPU, Ağ Kartı (NIC) ve USB Controller için MSI (Message Signaled Interrupts) modunu ve 'High' önceliği etkinleştirir.
    .DESCRIPTION
        Kayıt defteri yedeği alarak PCI aygıtlarının Interrupt Management özelliklerini MSI moduna geçirir.
    #>
    [CmdletBinding()]
    param(
        [string[]]$Categories = @('GPU', 'Network', 'USB'),
        [string[]]$DeviceIds,
        [ValidateSet('High', 'Normal', 'Undefined')][string]$Priority = 'High',
        # MessageNumberLimit: kac MSI-X mesaj vektoru ayrilacagi.
        # VARSAYILAN 0 = DOKUNMA. Bu bilerek opt-in birakildi: aygitin
        # DESTEKLEDIGINDEN fazla vektor istemek surucunun baslamamasina
        # (Aygit Yoneticisi'nde sari unlem, Kod 10) yol acabilir ve bu, ekran
        # karti veya ag karti icin agir bir ariza demektir. Deger yalnizca
        # acikca istenirse yazilir ve her zaman yedeklenir.
        [ValidateRange(0, 2048)]
        [int]$MessageNumberLimit = 0,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "MSI" -Message "MSI Modu optimizasyonu başlatılıyor..."

    $devices = @(Get-KaanMsiDeviceList -ShowAll:$false)
    if ($devices.Count -eq 0) {
        Write-KaanUiLog -Level "WARN" -Component "MSI" -Message "MSI modu için uygun aygıt bulunamadı."
        return $false
    }

    $targetDevices = @(if ($DeviceIds -and $DeviceIds.Count -gt 0) {
        $devices | Where-Object { $DeviceIds -contains $_.DeviceID }
    } else {
        $devices | Where-Object { $Categories -contains $_.Category }
    })

    if ($targetDevices.Count -eq 0) {
        Write-KaanUiLog -Level "WARN" -Component "MSI" -Message "Seçilen kategorilerde ($($Categories -join ', ')) aygıt bulunamadı."
        return $false
    }

    $backupDir = if ($sync -and $sync.winutildir) { Join-Path $sync.winutildir "backups" } else { "$env:ProgramData\KaanToolbox\backups" }
    if (-not $isDryRun -and -not (Test-Path -LiteralPath $backupDir)) {
        New-Item -Path $backupDir -ItemType Directory -Force | Out-Null
    }

    $timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
    $backupJsonPath = Join-Path $backupDir "MsiState_$timestamp.json"
    $backupRegPath = Join-Path $backupDir "MsiState_$timestamp.reg"

    $stateList = New-Object System.Collections.Generic.List[object]
    $regBuilder = New-Object System.Text.StringBuilder
    [void]$regBuilder.AppendLine('Windows Registry Editor Version 5.00')
    [void]$regBuilder.AppendLine('')

    foreach ($d in $targetDevices) {
        $oldMsi = $null
        if (Test-Path -LiteralPath $d.MsiRegPath) {
            $oldMsi = (Get-ItemProperty -LiteralPath $d.MsiRegPath -Name 'MSISupported' -ErrorAction SilentlyContinue).MSISupported
        }
        $oldPriority = $null
        if (Test-Path -LiteralPath $d.AffinityRegPath) {
            $oldPriority = (Get-ItemProperty -LiteralPath $d.AffinityRegPath -Name 'DevicePriority' -ErrorAction SilentlyContinue).DevicePriority
        }
        $oldMessageLimit = $null
        if (Test-Path -LiteralPath $d.MsiRegPath) {
            $oldMessageLimit = (Get-ItemProperty -LiteralPath $d.MsiRegPath -Name 'MessageNumberLimit' -ErrorAction SilentlyContinue).MessageNumberLimit
        }

        $stateList.Add([pscustomobject]@{
            Name            = $d.Name
            Category        = $d.Category
            DeviceID        = $d.DeviceID
            MsiRegPath      = $d.MsiRegPath
            AffinityRegPath = $d.AffinityRegPath
            OldMsi          = $oldMsi
            OldPriority     = $oldPriority
            OldMessageLimit = $oldMessageLimit
        })

        # Reg stanza
        $rawMsi = $d.MsiRegPath -replace '^.*Registry::', '' -replace '^HKLM:\\', 'HKEY_LOCAL_MACHINE\'
        [void]$regBuilder.AppendLine("[$rawMsi]")
        if ($null -eq $oldMsi) {
            [void]$regBuilder.AppendLine('"MSISupported"=-')
        } else {
            [void]$regBuilder.AppendLine(('"MSISupported"=dword:{0:x8}' -f [int]$oldMsi))
        }
        if ($null -eq $oldMessageLimit) {
            [void]$regBuilder.AppendLine('"MessageNumberLimit"=-')
        } else {
            [void]$regBuilder.AppendLine(('"MessageNumberLimit"=dword:{0:x8}' -f [int]$oldMessageLimit))
        }
        [void]$regBuilder.AppendLine('')

        if ($d.AffinityRegPath) {
            $rawAff = $d.AffinityRegPath -replace '^.*Registry::', '' -replace '^HKLM:\\', 'HKEY_LOCAL_MACHINE\'
            [void]$regBuilder.AppendLine("[$rawAff]")
            if ($null -eq $oldPriority) {
                [void]$regBuilder.AppendLine('"DevicePriority"=-')
            } else {
                [void]$regBuilder.AppendLine(('"DevicePriority"=dword:{0:x8}' -f [int]$oldPriority))
            }
            [void]$regBuilder.AppendLine('')
        }
    }

    # ILK YEDEK KAZANIR (Kural 4). Ayni islem IKINCI kez uygulanirsa, o anda
    # okunan "onceki" degerler ARTIK BIZIM YAZDIGIMIZ degerlerdir. Yeni bir yedek
    # yazmak gercek Windows orijinalini iceren ilk yedegin uzerine daha YENI bir
    # dosya koyar; Restore-KaanMsiMode en yeniyi sectigi icin geri alma
    # DEGISTIRILMIS durumu yukler ve sessizce NO-OP olur (olculdu).
    # Set-KaanPolicyBundle ayni sozlesmeyi kayit defteri demetleri icin uyguluyordu.
    $existingMsiBackup = Get-KaanOriginalBackupFile -BackupDirectory $backupDir -Filter 'MsiState_*.json'
    if ($existingMsiBackup -and -not $isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "MSI" -Message "Orijinal MSI durum yedegi korunuyor (yenisi YAZILMADI): $($existingMsiBackup.Name)"
    }
    elseif (-not $isDryRun) {
        try {
            $stateList.ToArray() | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $backupJsonPath -Encoding UTF8 -ErrorAction Stop
            [IO.File]::WriteAllText($backupRegPath, $regBuilder.ToString(), [Text.Encoding]::Unicode)
            Write-KaanUiLog -Level "INFO" -Component "MSI" -Message "MSI durumu yedeklendi: $backupJsonPath"
        } catch {
            # Kural 4: yedek yoksa MSI degisikligi GERI ALINAMAZ. Onceki surum
            # yalnizca WARN loglayip devam ediyordu; Restore-KaanMsiMode ise yedek
            # bulamayinca $false donuyor - yani kullanici MSI modunu acmis ama bir
            # daha kapatamiyor durumda kaliyordu. Set-KaanPolicyBundle ile ayni
            # sozlesme: yedek alinamazsa degisiklik IPTAL.
            Write-KaanUiLog -Level "ERROR" -Component "MSI" -Message "MSI yedegi kaydedilemedi, degisiklik IPTAL edildi: $($_.Exception.Message)"
            return $false
        }
    }

    $priorityVal = switch ($Priority) {
        'High' { 3 }
        'Normal' { 2 }
        default { $null }
    }

    $successCount = 0
    foreach ($d in $targetDevices) {
        if ($isDryRun) {
            $limitNote = if ($MessageNumberLimit -gt 0) { ", MessageNumberLimit: $MessageNumberLimit" } else { "" }
            Write-KaanUiLog -Level "INFO" -Component "MSI" -Message "[DryRun] $($d.Name) ($($d.Category)) -> MSI: Enabled (1), Priority: $Priority$limitNote"
            $successCount++
            continue
        }

        try {
            if (-not (Test-Path -LiteralPath $d.MsiRegPath)) {
                New-Item -Path $d.MsiRegPath -ItemType Directory -Force | Out-Null
            }
            Set-ItemProperty -Path $d.MsiRegPath -Name "MSISupported" -Value 1 -Type DWord -Force -ErrorAction Stop

            if ($MessageNumberLimit -gt 0) {
                Set-ItemProperty -Path $d.MsiRegPath -Name "MessageNumberLimit" -Value $MessageNumberLimit -Type DWord -Force -ErrorAction Stop
                Write-KaanUiLog -Level "WARN" -Component "MSI" -Message "$($d.Name): MessageNumberLimit=$MessageNumberLimit yazildi. Aygit bu kadar vektoru desteklemiyorsa yeniden baslatmada Kod 10 verebilir; sorun olursa Restore-KaanMsiMode calistirin."
            }

            if ($null -ne $priorityVal) {
                if (-not (Test-Path -LiteralPath $d.AffinityRegPath)) {
                    New-Item -Path $d.AffinityRegPath -ItemType Directory -Force | Out-Null
                }
                Set-ItemProperty -Path $d.AffinityRegPath -Name "DevicePriority" -Value $priorityVal -Type DWord -Force -ErrorAction Stop
            }

            Write-KaanUiLog -Level "SUCCESS" -Component "MSI" -Message "MSI Etkinleştirildi: $($d.Name) ($($d.Category)) [Öncelik: $Priority]"
            $successCount++
        } catch {
            Write-KaanUiLog -Level "ERROR" -Component "MSI" -Message "MSI yazılamadı ($($d.Name)): $($_.Exception.Message)"
        }
    }

    $allSucceeded = ($successCount -eq $targetDevices.Count)
    if ($allSucceeded) {
        Write-KaanUiLog -Level "SUCCESS" -Component "MSI" -Message "Tüm hedeflenen aygıtlarda ($successCount adet) MSI modu başarıyla etkinleştirildi! (Yeniden başlatma önerilir)"
    }
    return $allSucceeded
}
