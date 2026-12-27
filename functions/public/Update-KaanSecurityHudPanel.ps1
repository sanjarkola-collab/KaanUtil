function Get-KaanSecurityHudSnapshot {
    <#
    .SYNOPSIS
        Sysmon, ASR, Canary Sentry ve oturum anahtari korumasinin durumu, Canli Guvenlik Paneli icin. SALT OKUNUR.
    .DESCRIPTION
        Her kaynak ayri okunur; biri hata verirse o kalem $null kalir ve panelde 'okunamadi'
        gorunur, digerleri etkilenmez. Hicbir sey degistirilmez.
    #>
    [CmdletBinding()]
    param()

    $read = {
        param([scriptblock]$Reader, [string]$What)
        try { return (& $Reader) } catch {
            Write-KaanUiLog -Level "WARN" -Component "SecurityHud" -Message "$What durumu okunamadi: $($_.Exception.Message)"
            return $null
        }
    }

    return [pscustomobject]@{
        Sysmon = & $read { Get-KaanSysmonStatus } 'Sysmon'
        Asr    = & $read { Get-KaanAsrStatus -MaxEvents 1 } 'ASR'
        Canary = & $read { Invoke-KaanCanarySentry -Status } 'Canary Sentry'
        Token  = & $read { Invoke-KaanDiscordTokenProtector -Status } 'Oturum anahtari korumasi'
        Time   = Get-Date
    }
}

function ConvertTo-KaanSecurityHudState {
    <#
    .SYNOPSIS
        Bir HUD anlik goruntusunu rozetlere cevirir: Ok (yesil), Bad (kirmizi), Unknown (gri).
    .DESCRIPTION
        Saf fonksiyon: yalniz dize ve hashtable uretir, boylece sonuc arayuz is parcacigina
        Invoke-WPFUIThread -Parameters ile tasinabilir ve pester'da makine olmadan sinanir.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param([Parameter(Mandatory = $true)]$Snapshot)

    $badge = {
        param([string]$Key, [string]$State, [string]$Text, [string]$Tip)
        @{ Key = $Key; State = $State; Text = $Text; Tip = $Tip }
    }

    $sysmon = $Snapshot.Sysmon
    $sysmonBadge = if ($null -eq $sysmon) {
        & $badge 'Sysmon' 'Unknown' 'okunamadı' 'Sysmon servis durumu okunamadı.'
    } elseif ($sysmon.Running -and $sysmon.DriverLoaded) {
        & $badge 'Sysmon' 'Ok' 'çalışıyor' "Servis $($sysmon.ServiceName) çalışıyor, SysmonDrv yüklü."
    } elseif ($sysmon.Installed) {
        & $badge 'Sysmon' 'Bad' 'çalışmıyor' 'Sysmon kurulu ama servis veya sürücü çalışmıyor.'
    } else {
        & $badge 'Sysmon' 'Bad' 'kurulu değil' 'Sysmon kurulu değil; süreç ve ağ olayları kaydedilmiyor.'
    }

    $asr = $Snapshot.Asr
    $asrBadge = if ($null -eq $asr) {
        & $badge 'Asr' 'Unknown' 'okunamadı' 'Defender ASR tercihleri okunamadı.'
    } elseif ([int]$asr.BlockModeCount -gt 0) {
        & $badge 'Asr' 'Ok' "$([int]$asr.BlockModeCount) engelle · $([int]$asr.AuditModeCount) denetim" "$([int]$asr.TotalRulesConfigured) ASR kuralı yapılandırılmış."
    } elseif ([int]$asr.AuditModeCount -gt 0) {
        & $badge 'Asr' 'Bad' "yalnız denetim ($([int]$asr.AuditModeCount))" 'ASR kuralları yalnız denetim kipinde; hiçbiri engellemiyor.'
    } else {
        & $badge 'Asr' 'Bad' 'kural yok' 'Etkin ASR kuralı yok (veya Defender başka bir virüsten koruma yüzünden pasif).'
    }

    $canary = $Snapshot.Canary
    $canaryBadge = if ($null -eq $canary) {
        & $badge 'Canary' 'Unknown' 'okunamadı' 'Canary manifesti okunamadı.'
    } elseif ([int]$canary.ActiveDecoys -eq 0) {
        & $badge 'Canary' 'Bad' 'tuzak yok' 'Yerleştirilmiş Canary tuzağı yok.'
    } elseif ([int]$canary.AuditedDecoys -lt [int]$canary.ActiveDecoys) {
        & $badge 'Canary' 'Bad' "$([int]$canary.AuditedDecoys)/$([int]$canary.ActiveDecoys) denetimde" 'Bazı tuzakların okunması kaydedilmiyor; yalnız silinmeleri fark edilir.'
    } else {
        & $badge 'Canary' 'Ok' "$([int]$canary.ActiveDecoys) tuzak aktif" 'Tüm tuzakların okunması Güvenlik olayı 4663 olarak kaydediliyor.'
    }

    $token = $Snapshot.Token
    $tokenBadge = if ($null -eq $token) {
        & $badge 'Token' 'Unknown' 'okunamadı' 'Oturum klasörlerinin izinleri okunamadı.'
    } elseif ([int]$token.TargetCount -eq 0) {
        & $badge 'Token' 'Unknown' 'istemci yok' 'Discord, Telegram Desktop veya Session kurulu değil.'
    } elseif ([int]$token.UnexpectedReadCount -gt 0) {
        $first = @($token.UnexpectedReads)[0]
        & $badge 'Token' 'Bad' "$([int]$token.UnexpectedReadCount) beklenmeyen okuma" "Son 7 günde istemci dışı bir süreç oturum klasörünü okudu (ilk: $($first.Process)). Olay 4663'ü inceleyin."
    } elseif ([int]$token.HardenedCount -lt [int]$token.TargetCount -or [int]$token.AuditedCount -lt [int]$token.TargetCount -or $token.AuditPolicyOn -ne $true) {
        & $badge 'Token' 'Bad' "korumasız ($([int]$token.HardenedCount)/$([int]$token.TargetCount))" 'Oturum klasörlerinin izinleri daraltılmamış veya okumalar denetlenmiyor.'
    } else {
        & $badge 'Token' 'Ok' "$([int]$token.TargetCount) klasör korunuyor" 'İzinler daraltılmış, okumalar denetleniyor; son 7 günde beklenmeyen okuma yok.'
    }

    $badges = @($sysmonBadge, $asrBadge, $canaryBadge, $tokenBadge)
    $bad = @($badges | Where-Object { $_.State -eq 'Bad' }).Count
    $summary = if ($bad -eq 0) { 'Tüm kalkanlar etkin.' } else { "$bad kalkan dikkat istiyor." }
    $timeText = "Son okuma: $($Snapshot.Time.ToString('HH:mm', [System.Globalization.CultureInfo]::InvariantCulture))"

    return @{ Badges = $badges; SummaryText = "$summary  ·  $timeText" }
}

function Update-KaanSecurityHudUi {
    <#
    .SYNOPSIS
        Rozet durumlarini Canli Guvenlik Paneli'ne yazar.
    .DESCRIPTION
        Yalniz dize ve hashtable'lar Invoke-WPFUIThread -Async -Parameters ile arayuz is
        parcacigina gider; kontrollere yalniz orada dokunulur. Pencere yoksa islem yapmaz.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param([Parameter(Mandatory = $true)][hashtable]$State)

    Invoke-WPFUIThread -Async -Parameters @{
        Badges      = $State.Badges
        SummaryText = $State.SummaryText
    } -ScriptBlock {
        param($Badges, $SummaryText)

        $syncRef = if (Test-Path 'variable:sync') { $sync } elseif (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) } else { $null }
        $form = if ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary])) { $syncRef['Form'] } elseif ($null -ne $syncRef -and $null -ne $syncRef.PSObject.Properties['Form']) { $syncRef.Form } else { $null }

        $brush = {
            param([string]$Key, [string]$Fallback)
            $resource = if ($null -ne $form) { $form.TryFindResource($Key) } else { $null }
            if ($resource -is [System.Windows.Media.Brush]) { return $resource }
            return [System.Windows.Media.BrushConverter]::new().ConvertFromString($Fallback)
        }

        if ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary])) {
            foreach ($badge in @($Badges)) {
                $color = switch ($badge.State) {
                    'Ok' { & $brush 'SuccessGlowColor' '#10B981' }
                    'Bad' { & $brush 'DangerGlowColor' '#EF4444' }
                    default { & $brush 'MutedForegroundColor' '#9CA3AF' }
                }
                $dot = $syncRef["WPFSecurityHud$($badge.Key)Dot"]
                $text = $syncRef["WPFSecurityHud$($badge.Key)Text"]
                $border = $syncRef["WPFSecurityHud$($badge.Key)Badge"]
                if ($null -ne $dot) { $dot.Fill = $color }
                if ($null -ne $text) { $text.Text = $badge.Text }
                if ($null -ne $border) {
                    $border.BorderBrush = $color
                    $border.ToolTip = $badge.Tip
                }
            }
            $hudSummary = $syncRef['WPFSecurityHudSummary']
            if ($null -ne $hudSummary) { $hudSummary.Text = $SummaryText }
        }
    }
}

function Update-KaanSecurityHudPanel {
    <#
    .SYNOPSIS
        Canli Guvenlik Paneli'ni arka planda yeniler.
    .DESCRIPTION
        Okuma (Defender tercihleri, auditpol, Guvenlik gunlugu) birkac saniye surebilir; bu yuzden
        Invoke-WPFRunspace ile calisir, arayuz is parcacigini asla bekletmez. Ayni anda tek yenileme;
        sekme bir dakika icinde yeniden acilirsa son sonuc kalir, -Force (Yenile dugmesi) haric.
        Salt okunur: makinede hicbir sey degismez.
    .PARAMETER Force
        Panel bir dakikadan kisa sure once dolduruldu olsa bile yeniler.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param([switch]$Force)

    $syncRef = if (Test-Path 'variable:sync') { $sync } elseif (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) } else { $null }
    if ($null -eq $syncRef) { return }
    $isDict = $syncRef -is [System.Collections.IDictionary]
    $form = if ($isDict) { $syncRef['Form'] } elseif ($null -ne $syncRef.PSObject.Properties['Form']) { $syncRef.Form } else { $null }
    $hudPanel = if ($isDict) { $syncRef['WPFSecurityHudPanel'] } elseif ($null -ne $syncRef.PSObject.Properties['WPFSecurityHudPanel']) { $syncRef.WPFSecurityHudPanel } else { $null }
    if ($null -ne $form -and $null -eq $hudPanel) { return }
    $busy = if ($isDict) { $syncRef['KaanSecurityHudBusy'] } elseif ($null -ne $syncRef.PSObject.Properties['KaanSecurityHudBusy']) { $syncRef.KaanSecurityHudBusy } else { $null }
    if ($busy -eq $true) { return }
    $last = if ($isDict) { $syncRef['KaanSecurityHudAt'] } elseif ($null -ne $syncRef.PSObject.Properties['KaanSecurityHudAt']) { $syncRef.KaanSecurityHudAt } else { $null }
    if (-not $Force -and $last -is [datetime] -and ((Get-Date) - $last).TotalSeconds -lt 60) { return }

    if ($isDict) { $syncRef['KaanSecurityHudBusy'] = $true } else { $syncRef.KaanSecurityHudBusy = $true }
    $hudSummary = if ($isDict) { $syncRef['WPFSecurityHudSummary'] } elseif ($null -ne $syncRef.PSObject.Properties['WPFSecurityHudSummary']) { $syncRef.WPFSecurityHudSummary } else { $null }
    if ($null -ne $hudSummary) {
        Invoke-WPFUIThread -Async -ScriptBlock {
            $s = if (Test-Path 'variable:sync') { $sync } elseif (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) } else { $null }
            $summary = if ($null -ne $s -and ($s -is [System.Collections.IDictionary])) { $s['WPFSecurityHudSummary'] } elseif ($null -ne $s -and $null -ne $s.PSObject.Properties['WPFSecurityHudSummary']) { $s.WPFSecurityHudSummary } else { $null }
            if ($null -ne $summary) { $summary.Text = 'Kalkanlar okunuyor...' }
        }
    }
    try {
        $handle = Invoke-WPFRunspace -ScriptBlock {
            try {
                $s = if (Test-Path 'variable:sync') { $sync } elseif (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) } else { $null }
                $state = ConvertTo-KaanSecurityHudState -Snapshot (Get-KaanSecurityHudSnapshot)
                if ($null -ne $s -and ($s -is [System.Collections.IDictionary])) { $s['KaanSecurityHudAt'] = Get-Date } elseif ($null -ne $s) { $s.KaanSecurityHudAt = Get-Date }
                Update-KaanSecurityHudUi -State $state | Out-Null
            } finally {
                $s = if (Test-Path 'variable:sync') { $sync } elseif (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) } else { $null }
                if ($null -ne $s -and ($s -is [System.Collections.IDictionary])) { $s['KaanSecurityHudBusy'] = $false } elseif ($null -ne $s) { $s.KaanSecurityHudBusy = $false }
            }
        }
        $isShuttingDown = if ($isDict) { $syncRef['ShuttingDown'] -eq $true } elseif ($null -ne $syncRef.PSObject.Properties['ShuttingDown']) { $syncRef.ShuttingDown -eq $true } else { $false }
        if ($null -eq $handle -and $isShuttingDown) {
            if ($isDict) { $syncRef['KaanSecurityHudBusy'] = $false } else { $syncRef.KaanSecurityHudBusy = $false }
        }
    } catch {
        # The worker never started, so its finally will not release the flag
        if ($isDict) { $syncRef['KaanSecurityHudBusy'] = $false } else { $syncRef.KaanSecurityHudBusy = $false }
        Write-KaanUiLog -Level "WARN" -Component "SecurityHud" -Message "Canli guvenlik paneli yenilenemedi: $($_.Exception.Message)"
    }
}
