function Invoke-KaanOfficeHardening {
    <#
    .SYNOPSIS
        Microsoft Office telemetrisini kapatir, makro guvenligini sikilastirir ve Office ASR kurallarini uygular.
    .DESCRIPTION
        Uc bolumden olusur:

        1. TELEMETRI: Office 16.0 clienttelemetry ilkeleri (DisableTelemetry,
           SendCustomerData, SendTelemetry) ve kalite olcumu (qmenable,
           updatereliabilitydata) kapatilir.

        2. MAKRO GUVENLIGI: Word, Excel, PowerPoint, Outlook, Access, Publisher
           ve Visio icin:
             blockcontentexecutionfrominternet = 1
               Internet'ten gelen belgelerde etkin icerigi (makro/OLE) engeller.
               Makro tabanli bulasmanin ILK adimini keser.
             vbawarnings = 2
               "Bildirimle birlikte tum makrolari devre disi birak". Deger 4
               (tumunu sessizce engelle) daha sikidir ama mesru kurumsal
               belgeleri de sessizce kirar; 2, kullaniciya bilincli onay
               noktasi birakan dengeli ayardir.

        3. ASR: Office ile ilgili Defender kurallari. Bu bolum kendi ASR
           mantigini KOPYALAMAZ; Invoke-KaanEndpointHardening'e DELEGE eder.
           Sebep: ASR uygulama + geri alma durumu (Save/Restore-KaanEndpointState)
           orada zaten cozulmustur. Ikinci bir uygulayici yazmak, ayni kurallar
           icin iki farkli geri alma sozu veren rakip kod yollari olustururdu.

        GERI ALMA SIMETRISI:
        Registry degerleri yazilmadan ONCE mevcut durum
        %ProgramData%\KaanToolbox\state\office-hardening.json dosyasina alinir
        (varlik/deger cifti olarak). -Undo tam simetrik doner: onceden VAR OLAN
        deger geri yazilir, ONCEDEN YOK OLAN deger SILINIR. Durum kaydi
        yazilamazsa hicbir sey uygulanmaz - geri alinamayacak degisiklik
        yapmamak, ayari uygulamaktan onceliklidir (depo genel sozlesmesi).

        Dizin secimi: geri alinabilir AYAR DURUMU icin depo zaten
        ...\KaanToolbox\state\ kullaniyor (endpoint-hardening.json,
        tcp-global.json, tcp-congestion.json, dns-strict-v1.json).
        ...\backups\ ise MSI .reg/.json dokumleri icindir.
    .PARAMETER IncludeAsr
        Office ile ilgili Defender ASR kurallarini da uygular.
    .PARAMETER Undo
        Kayitli onceki registry durumunu geri yukler.
    .PARAMETER DryRun
        Hicbir degisiklik yapmadan ne yapilacagini raporlar.
    .OUTPUTS
        [bool] Tum adimlar basariliysa $true.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [switch]$IncludeAsr,
        [switch]$Undo,
        [switch]$DryRun,
        [ValidateNotNullOrEmpty()]
        [string]$StatePath = "$env:ProgramData\KaanToolbox\state\office-hardening.json"
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    # Office ile ilgili ASR kural anahtarlari (katalog: Invoke-KaanEndpointHardening).
    $officeAsrKeys = @(
        'BlockOfficeChildProcesses',
        'BlockOfficeMacroWin32Api',
        'BlockOfficeCodeInjection',
        'BlockOfficeExecutableContent',
        'BlockOfficeCommAppChildProcesses'
    )

    # ---------------- Uygulanacak kayitlar ----------------
    $telemetryRoots = @(
        "HKLM:\SOFTWARE\Policies\Microsoft\office\16.0\common\clienttelemetry",
        "HKCU:\SOFTWARE\Policies\Microsoft\office\16.0\common\clienttelemetry",
        "HKCU:\SOFTWARE\Policies\Microsoft\office\common\clienttelemetry"
    )
    $commonRoots = @(
        "HKLM:\SOFTWARE\Policies\Microsoft\office\16.0\common",
        "HKCU:\SOFTWARE\Policies\Microsoft\office\16.0\common"
    )
    $officeApps = @('Word', 'Excel', 'PowerPoint', 'Outlook', 'Access', 'Publisher', 'Visio')

    $targets = [System.Collections.Generic.List[object]]::new()
    foreach ($root in $telemetryRoots) {
        $targets.Add([pscustomobject]@{ Path = $root; Name = 'DisableTelemetry';  Value = 1 })
        $targets.Add([pscustomobject]@{ Path = $root; Name = 'SendCustomerData'; Value = 0 })
        $targets.Add([pscustomobject]@{ Path = $root; Name = 'SendTelemetry';    Value = 3 })
    }
    foreach ($root in $commonRoots) {
        $targets.Add([pscustomobject]@{ Path = $root; Name = 'qmenable';              Value = 0 })
        $targets.Add([pscustomobject]@{ Path = $root; Name = 'updatereliabilitydata'; Value = 0 })
    }
    foreach ($app in $officeApps) {
        $secPath = "HKCU:\SOFTWARE\Microsoft\Office\16.0\$app\Security"
        $targets.Add([pscustomobject]@{ Path = $secPath; Name = 'blockcontentexecutionfrominternet'; Value = 1 })
        $targets.Add([pscustomobject]@{ Path = $secPath; Name = 'vbawarnings';                       Value = 2 })
    }

    # ---------------- Geri alma ----------------
    if ($Undo) {
        if (-not (Test-Path -LiteralPath $StatePath -PathType Leaf)) {
            Write-KaanUiLog -Level "WARN" -Component "OfficeHardening" -Message "Office sertlestirme geri alma kaydi yok; degisiklik yapilmadi."
            return $false
        }
        if (-not (Test-KaanStateFileUsable -Path $StatePath -Component "OfficeHardening")) { return $false }
        try {
            $saved = Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
        } catch {
            Write-KaanUiLog -Level "ERROR" -Component "OfficeHardening" -Message "Geri alma kaydi okunamadi: $($_.Exception.Message)"
            return $false
        }

        $ok = $true
        foreach ($item in @($saved.Entries)) {
            if ($isDryRun) {
                Write-KaanUiLog -Level "INFO" -Component "OfficeHardening" -Message "[DryRun] Geri yuklenecek: $($item.Path)\$($item.Name)"
                continue
            }
            try {
                # Set-KaanRegistry reports a failed write as $false rather than throwing; dropping that
                # result deleted the record while the policies were still in place
                $restored = if ([bool]$item.Existed) {
                    Set-KaanRegistry -Path $item.Path -Name $item.Name -Type "DWord" -Value ([int]$item.Value) -Owner "OfficeHardening"
                } else {
                    # Onceden YOKTU: geri almada SILINIR. 0 yazmak degeri
                    # olusturur ve ilkeyi kalici kilardi.
                    Set-KaanRegistry -Path $item.Path -Name $item.Name -Value "<RemoveEntry>" -Owner "OfficeHardening"
                }
                if ($restored -is [bool] -and -not $restored) {
                    $ok = $false
                    Write-KaanUiLog -Level "ERROR" -Component "OfficeHardening" -Message "Geri alinamadi: $($item.Path)\$($item.Name)"
                }
            } catch {
                $ok = $false
                Write-KaanUiLog -Level "ERROR" -Component "OfficeHardening" -Message "Geri alinamadi ($($item.Path)\$($item.Name)): $($_.Exception.Message)"
            }
        }

        # The ASR rules -IncludeAsr turned on go back through the same delegate that applied them
        if ([bool]$saved.IncludeAsr) {
            if (Get-Command Undo-KaanEndpointHardening -ErrorAction SilentlyContinue) {
                $asrUndo = Undo-KaanEndpointHardening -AsrRuleKeys $officeAsrKeys -DryRun:$isDryRun
                if ($asrUndo -is [bool] -and -not $asrUndo) {
                    $ok = $false
                    Write-KaanUiLog -Level "WARN" -Component "OfficeHardening" -Message "Office ASR kurallari geri alinamadi."
                }
            } else {
                $ok = $false
                Write-KaanUiLog -Level "WARN" -Component "OfficeHardening" -Message "Undo-KaanEndpointHardening bulunamadi; Office ASR kurallari geri alinmadi."
            }
        }

        if ($ok -and -not $isDryRun) {
            Remove-Item -LiteralPath $StatePath -Force -ErrorAction SilentlyContinue
            Write-KaanUiLog -Level "SUCCESS" -Component "OfficeHardening" -Message "Office sertlestirmesi geri alindi."
        }
        return $ok
    }

    # ---------------- Uygulama ----------------
    Write-KaanUiLog -Level "INFO" -Component "OfficeHardening" -Message "Microsoft Office sertlestirmesi baslatiliyor (DryRun=$isDryRun)..."

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "OfficeHardening" -Message "[DryRun] $($targets.Count) kayit degeri yazilacak (telemetri + makro guvenligi)."
        if ($IncludeAsr) {
            Write-KaanUiLog -Level "INFO" -Component "OfficeHardening" -Message "[DryRun] $($officeAsrKeys.Count) Office ASR kurali uygulanacak."
        }
        return $true
    }

    if ((Get-Command -Name 'Test-KaanAdminElevation' -ErrorAction SilentlyContinue) -and -not (Test-KaanAdminElevation)) {
        Write-KaanUiLog -Level "ERROR" -Component "OfficeHardening" -Message "Office sertlestirmesi yonetici yetkisi gerektirir."
        return $false
    }

    # Degisiklikten ONCE mevcut durumu al. Yazilamazsa HICBIR SEY uygulanmaz.
    # First record wins. Snapshotting again on a second apply recorded the hardened values as the
    # originals, and undo then wrote them back; values recorded earlier are kept, only new ones added.
    $snapshot = [System.Collections.Generic.List[object]]::new()
    $recordedKeys = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    $previousIncludeAsr = $false
    # A record whose owner is not trusted is not merged as "the original"
    if (-not (Test-KaanStateFileUsable -Path $StatePath -Component "OfficeHardening")) { return $false }
    if (Test-Path -LiteralPath $StatePath -PathType Leaf) {
        try {
            $previous = Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
        } catch {
            Write-KaanUiLog -Level "ERROR" -Component "OfficeHardening" -Message "Mevcut geri alma kaydi okunamadi; uzerine yazilmadi ve HICBIR ayar degistirilmedi: $($_.Exception.Message)"
            return $false
        }
        $previousIncludeAsr = [bool]$previous.IncludeAsr
        foreach ($entry in @($previous.Entries)) {
            if ($null -eq $entry) { continue }
            $snapshot.Add($entry)
            [void]$recordedKeys.Add(("{0}|{1}" -f $entry.Path, $entry.Name))
        }
    }
    foreach ($t in $targets) {
        if ($recordedKeys.Contains(("{0}|{1}" -f $t.Path, $t.Name))) { continue }
        $existed = $false
        $current = $null
        try {
            $prop = Get-ItemProperty -LiteralPath $t.Path -Name $t.Name -ErrorAction Stop
            $current = $prop.($t.Name)
            $existed = ($null -ne $current)
        } catch {
            # Anahtar veya deger yok: geri almada SILINMESI gerektigi kaydedilir.
            $existed = $false
        }
        $snapshot.Add([pscustomobject]@{ Path = $t.Path; Name = $t.Name; Existed = $existed; Value = $current })
    }

    try {
        # The record is replayed with admin rights: its folder is hardened and an existing record
        # whose owner is not trusted is neither merged nor overwritten
        if (-not (Initialize-KaanStateDirectory -Path $StatePath -Component "OfficeHardening")) { throw "Geri alma klasoru guvenli sekilde hazirlanamadi." }
        if (-not (Test-KaanStateFileUsable -Path $StatePath -Component "OfficeHardening")) { throw "Mevcut geri alma kaydinin sahibi guvenilir degil." }
        ([pscustomobject]@{
            Version    = 1
            UpdatedAt  = (Get-Date).ToString('o')
            IncludeAsr = ($IncludeAsr -or $previousIncludeAsr)
            Entries    = $snapshot.ToArray()
        } | ConvertTo-Json -Depth 6) | Set-Content -LiteralPath $StatePath -Encoding UTF8 -ErrorAction Stop
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "OfficeHardening" -Message "Geri alma kaydi yazilamadi; HICBIR ayar degistirilmedi: $($_.Exception.Message)"
        return $false
    }

    $success = $true
    $written = 0
    foreach ($t in $targets) {
        $result = Set-KaanRegistry -Path $t.Path -Name $t.Name -Type "DWord" -Value $t.Value -Owner "OfficeHardening"
        if ($result -is [bool] -and -not $result) {
            $success = $false
            Write-KaanUiLog -Level "WARN" -Component "OfficeHardening" -Message "Yazilamadi: $($t.Path)\$($t.Name)"
        } else {
            $written++
        }
    }
    Write-KaanUiLog -Level "INFO" -Component "OfficeHardening" -Message "$written / $($targets.Count) Office ilkesi uygulandi (telemetri + makro guvenligi)."

    if ($IncludeAsr -and $success) {
        # ASR mantigi KOPYALANMAZ: uygulama ve geri alma durumu
        # Invoke-KaanEndpointHardening icinde zaten cozulmustur.
        if (Get-Command Invoke-KaanEndpointHardening -ErrorAction SilentlyContinue) {
            $asrResult = Invoke-KaanEndpointHardening -AsrRuleKeys $officeAsrKeys -DryRun:$isDryRun
            if ($asrResult -is [bool] -and -not $asrResult) {
                $success = $false
                Write-KaanUiLog -Level "WARN" -Component "OfficeHardening" -Message "Office ASR kurallari eksik uygulandi."
            }
        } else {
            $success = $false
            Write-KaanUiLog -Level "WARN" -Component "OfficeHardening" -Message "Invoke-KaanEndpointHardening bulunamadi; ASR kurallari uygulanmadi."
        }
    }

    if ($success) {
        Write-KaanUiLog -Level "SUCCESS" -Component "OfficeHardening" -Message "Microsoft Office sertlestirmesi tamamlandi."
    }
    return $success
}
