function Get-KaanDriverStatusSnapshot {
    <#
    .SYNOPSIS
        Network reachability and problem devices, for the CrysisConfig driver panel. READ-ONLY.

    .DESCRIPTION
        The network test is the same as driverguncelle's: a raw 1.5 s TCP connect to 1.1.1.1:53,
        independent of DNS and HTTPS. Devices are every present device whose status is not OK,
        read from Get-PnpDevice, or Win32_PnPEntity where that module is missing. Nothing here
        names a vendor or a model.

        With -ForcedOffline (KaanUtil started with -Offline) the network is not touched at all.
    #>
    [CmdletBinding()]
    param([int]$TimeoutMs = 1500, [switch]$ForcedOffline)

    $online = $false
    if (-not $ForcedOffline) {
        $client = New-Object System.Net.Sockets.TcpClient
        try {
            $attempt = $client.BeginConnect('1.1.1.1', 53, $null, $null)
            $online = $attempt.AsyncWaitHandle.WaitOne($TimeoutMs) -and $client.Connected
            if ($online) { $client.EndConnect($attempt) }
        } catch {
            $online = $false
        } finally {
            $client.Close()
        }
    }

    $devices = @()
    $readError = $null
    try {
        if (Get-Command -Name Get-PnpDevice -ErrorAction SilentlyContinue) {
            $devices = @(Get-PnpDevice -PresentOnly -ErrorAction Stop | Where-Object { $_.Status -ne 'OK' } |
                    ForEach-Object { [pscustomobject]@{ Name = [string]$_.FriendlyName; Class = [string]$_.Class; Problem = [int]$_.ConfigManagerErrorCode } })
        } else {
            $devices = @(Get-CimInstance -ClassName Win32_PnPEntity -ErrorAction Stop | Where-Object { $_.ConfigManagerErrorCode -ne 0 } |
                    ForEach-Object { [pscustomobject]@{ Name = [string]$_.Name; Class = [string]$_.PNPClass; Problem = [int]$_.ConfigManagerErrorCode } })
        }
    } catch {
        $readError = $_.Exception.Message
    }

    return [pscustomobject]@{
        Online    = [bool]$online
        ForcedOffline = [bool]$ForcedOffline
        Devices   = $devices
        ReadError = $readError
        Time      = Get-Date
    }
}

function Update-KaanDriverStatusUi {
    <#
    .SYNOPSIS
        Writes a driver snapshot into the CrysisConfig driver panel.

    .DESCRIPTION
        Texts and chip data are prepared on the caller's thread; only plain strings and
        hashtables travel to the interface thread, through Invoke-WPFUIThread -Parameters. The
        chips are built there, since WPF elements belong to the thread that creates them. No-op
        without a window.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)]$Snapshot)

    $hintOf = {
        param([int]$Code)
        switch ($Code) {
            28 { 'sürücü yok' }
            1 { 'yanlış yapılandırılmış' }
            10 { 'başlatılamıyor' }
            14 { 'yeniden başlatma bekliyor' }
            22 { 'devre dışı' }
            24 { 'bağlı değil' }
            default { if ($Code -gt 0) { "kod $Code" } else { 'durum OK değil' } }
        }
    }

    $devices = @($Snapshot.Devices)
    # A device with no driver is what the repair button fixes; list those first
    $ordered = @($devices | Sort-Object @{ Expression = { if ($_.Problem -eq 28) { 0 } else { 1 } } }, Name)
    $shown = 8
    $chips = @($ordered | Select-Object -First $shown | ForEach-Object {
            @{
                Name    = if ([string]::IsNullOrWhiteSpace($_.Name)) { '(adsız aygıt)' } else { $_.Name }
                Detail  = "$($_.Class) · $(& $hintOf $_.Problem)"
                Missing = ($_.Problem -eq 28)
            }
        })
    $missingCount = @($devices | Where-Object { $_.Problem -eq 28 }).Count
    # Unplugged (24) and disabled (22) devices are not something a driver install fixes
    $repairable = @($devices | Where-Object { @(22, 24) -notcontains $_.Problem }).Count

    $networkText = if ($Snapshot.ForcedOffline) {
        'Çevrimdışı kip: yalnız yerel Drivers\ deposu'
    } elseif ($Snapshot.Online) {
        'Çevrimiçi: Windows Update ve yerel depo'
    } else {
        'Ağ yok: yalnız yerel Drivers\ deposu'
    }
    $summaryText = if ($null -ne $Snapshot.ReadError) {
        "Aygıtlar okunamadı: $($Snapshot.ReadError)"
    } elseif ($devices.Count -eq 0) {
        'Tüm aygıtlar çalışıyor.'
    } else {
        "$($devices.Count) sorunlu aygıt, $missingCount tanesinin sürücüsü yok."
    }
    $moreText = if ($ordered.Count -gt $shown) { "+$($ordered.Count - $shown) aygıt daha" } else { '' }
    $timeText = "Son tarama: $($Snapshot.Time.ToString('HH:mm', [System.Globalization.CultureInfo]::InvariantCulture))"

    Invoke-WPFUIThread -Async -Parameters @{
        Online = [bool]$Snapshot.Online
        NetworkText = $networkText
        SummaryText = $summaryText
        MoreText = $moreText
        TimeText = $timeText
        Chips = $chips
        HasProblems = ($repairable -gt 0)
    } -ScriptBlock {
        param($Online, $NetworkText, $SummaryText, $MoreText, $TimeText, $Chips, $HasProblems)

        $brush = {
            param([string]$Key, [string]$Fallback)
            $resource = if ($null -ne $sync.Form) { $sync.Form.TryFindResource($Key) } else { $null }
            if ($resource -is [System.Windows.Media.Brush]) { return $resource }
            return [System.Windows.Media.BrushConverter]::new().ConvertFromString($Fallback)
        }

        if ($null -ne $sync.WPFDriverNetDot) {
            $sync.WPFDriverNetDot.Fill = if ($Online) { & $brush 'SuccessGlowColor' '#10B981' } else { & $brush 'WarningGlowColor' '#F59E0B' }
        }
        if ($null -ne $sync.WPFDriverNetText) { $sync.WPFDriverNetText.Text = $NetworkText }
        if ($null -ne $sync.WPFDriverSummary) { $sync.WPFDriverSummary.Text = "$SummaryText  ·  $TimeText" }
        if ($null -ne $sync.WPFDriverRepairNow) { $sync.WPFDriverRepairNow.IsEnabled = [bool]$HasProblems }

        $list = $sync.WPFDriverDeviceList
        if ($null -eq $list) { return }
        $list.Children.Clear()
        foreach ($chip in @($Chips)) {
            $border = New-Object System.Windows.Controls.Border
            $border.CornerRadius = [System.Windows.CornerRadius]::new(6)
            $border.Padding = [System.Windows.Thickness]::new(10, 5, 10, 5)
            $border.Margin = [System.Windows.Thickness]::new(0, 6, 6, 0)
            $border.BorderThickness = [System.Windows.Thickness]::new(1)
            $border.Background = & $brush 'ChipInactiveColor' '#1F2937'
            $border.BorderBrush = if ($chip.Missing) { & $brush 'WarningGlowColor' '#F59E0B' } else { & $brush 'CardBorderColor' '#1F2937' }

            $stack = New-Object System.Windows.Controls.StackPanel
            $name = New-Object System.Windows.Controls.TextBlock
            # The window's TextBlock style paints a background; a chip's text sits on the chip
            $name.Background = [System.Windows.Media.Brushes]::Transparent
            $name.Text = $chip.Name
            $name.FontWeight = [System.Windows.FontWeights]::SemiBold
            $name.MaxWidth = 260
            $name.TextTrimming = [System.Windows.TextTrimming]::CharacterEllipsis
            $name.Foreground = & $brush 'MainForegroundColor' '#F7F7F7'
            $detail = New-Object System.Windows.Controls.TextBlock
            $detail.Background = [System.Windows.Media.Brushes]::Transparent
            $detail.Text = $chip.Detail
            $detail.FontSize = 11
            $detail.Foreground = & $brush 'MutedForegroundColor' '#9CA3AF'
            [void]$stack.Children.Add($name)
            [void]$stack.Children.Add($detail)
            $border.Child = $stack
            $border.ToolTip = "$($chip.Name)`n$($chip.Detail)"
            [void]$list.Children.Add($border)
        }
        if (-not [string]::IsNullOrEmpty($MoreText)) {
            $more = New-Object System.Windows.Controls.TextBlock
            $more.Background = [System.Windows.Media.Brushes]::Transparent
            $more.Text = $MoreText
            $more.Margin = [System.Windows.Thickness]::new(4, 12, 0, 0)
            $more.Foreground = & $brush 'MutedForegroundColor' '#9CA3AF'
            [void]$list.Children.Add($more)
        }
    }
}

function Update-KaanDriverStatusPanel {
    <#
    .SYNOPSIS
        Refreshes the CrysisConfig driver panel in the background.

    .DESCRIPTION
        The snapshot takes a second or two (network test, device query), so it runs through
        Invoke-WPFRunspace and never on the interface thread. One refresh at a time; opening the
        tab again within a minute reuses the last result unless -Force is given (the Yenile
        button). Read-only: nothing on the machine changes.

    .PARAMETER Force
        Refresh even if the panel was filled less than a minute ago.
    #>
    [CmdletBinding()]
    param([switch]$Force)

    if ($null -eq $sync) { return }
    # A window without the panel in it (yet): nothing to draw into, so nothing is measured
    if ($null -ne $sync.Form -and $null -eq $sync.WPFDriverStatusPanel) { return }
    if ($sync.KaanDriverStatusBusy -eq $true) { return }
    $last = $sync.KaanDriverStatusAt
    if (-not $Force -and $last -is [datetime] -and ((Get-Date) - $last).TotalSeconds -lt 60) { return }

    $sync.KaanDriverStatusBusy = $true
    if ($null -ne $sync.WPFDriverSummary) {
        Invoke-WPFUIThread -Async -ScriptBlock {
            if ($null -ne $sync.WPFDriverSummary) { $sync.WPFDriverSummary.Text = 'Aygıtlar taranıyor...' }
        }
    }
    try {
        Invoke-WPFRunspace -ScriptBlock {
            try {
                $snapshot = Get-KaanDriverStatusSnapshot -ForcedOffline:($sync.Offline -eq $true)
                $sync.KaanDriverStatusAt = Get-Date
                Update-KaanDriverStatusUi -Snapshot $snapshot | Out-Null
            } finally {
                $sync.KaanDriverStatusBusy = $false
            }
        } | Out-Null
    } catch {
        # The worker never started, so its finally will not release the flag
        $sync.KaanDriverStatusBusy = $false
        Write-KaanUiLog -Level "WARN" -Component "DriverManager" -Message "Surucu durum paneli yenilenemedi: $($_.Exception.Message)"
    }
}
