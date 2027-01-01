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
        foreach ($endpoint in @(@{ Host = 'www.catalog.update.microsoft.com'; Port = 443 }, @{ Host = '1.1.1.1'; Port = 443 })) {
            $client = New-Object System.Net.Sockets.TcpClient
            try {
                $attempt = $client.BeginConnect($endpoint.Host, $endpoint.Port, $null, $null)
                $connected = $attempt.AsyncWaitHandle.WaitOne($TimeoutMs) -and $client.Connected
                if ($connected) {
                    $client.EndConnect($attempt)
                    $online = $true
                    break
                }
            } catch {
                $online = $false
            } finally {
                $client.Close()
            }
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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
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

        $syncRef = if (Test-Path 'variable:sync') { $sync } elseif (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) } else { $null }
        $form = if ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary])) { $syncRef['Form'] } elseif ($null -ne $syncRef -and $null -ne $syncRef.PSObject.Properties['Form']) { $syncRef.Form } else { $null }

        $brush = {
            param([string]$Key, [string]$Fallback)
            $resource = if ($null -ne $form) { $form.TryFindResource($Key) } else { $null }
            if ($resource -is [System.Windows.Media.Brush]) { return $resource }
            return [System.Windows.Media.BrushConverter]::new().ConvertFromString($Fallback)
        }

        if ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary])) {
            $netDot = $syncRef['WPFDriverNetDot']
            if ($null -ne $netDot) {
                $netDot.Fill = if ($Online) { & $brush 'SuccessGlowColor' '#10B981' } else { & $brush 'WarningGlowColor' '#F59E0B' }
            }
            $netText = $syncRef['WPFDriverNetText']
            if ($null -ne $netText) { $netText.Text = $NetworkText }
            $summary = $syncRef['WPFDriverSummary']
            if ($null -ne $summary) { $summary.Text = "$SummaryText  ·  $TimeText" }
            $repairNow = $syncRef['WPFDriverRepairNow']
            if ($null -ne $repairNow) { $repairNow.IsEnabled = [bool]$HasProblems }

            $list = $syncRef['WPFDriverDeviceList']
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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param([switch]$Force)

    $syncRef = if (Test-Path 'variable:sync') { $sync } elseif (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) } else { $null }
    if ($null -eq $syncRef) { return }
    $isDict = $syncRef -is [System.Collections.IDictionary]
    $form = if ($isDict) { $syncRef['Form'] } elseif ($null -ne $syncRef.PSObject.Properties['Form']) { $syncRef.Form } else { $null }
    $driverPanel = if ($isDict) { $syncRef['WPFDriverStatusPanel'] } elseif ($null -ne $syncRef.PSObject.Properties['WPFDriverStatusPanel']) { $syncRef.WPFDriverStatusPanel } else { $null }
    if ($null -ne $form -and $null -eq $driverPanel) { return }
    $busy = if ($isDict) { $syncRef['KaanDriverStatusBusy'] } elseif ($null -ne $syncRef.PSObject.Properties['KaanDriverStatusBusy']) { $syncRef.KaanDriverStatusBusy } else { $null }
    if ($busy -eq $true) { return }
    $last = if ($isDict) { $syncRef['KaanDriverStatusAt'] } elseif ($null -ne $syncRef.PSObject.Properties['KaanDriverStatusAt']) { $syncRef.KaanDriverStatusAt } else { $null }
    if (-not $Force -and $last -is [datetime] -and ((Get-Date) - $last).TotalSeconds -lt 60) { return }

    $shuttingDown = if ($isDict) { $syncRef['ShuttingDown'] -eq $true } elseif ($null -ne $syncRef.PSObject.Properties['ShuttingDown']) { $syncRef.ShuttingDown -eq $true } else { $false }
    if ($shuttingDown) { return }

    if ($isDict) { $syncRef['KaanDriverStatusBusy'] = $true } else { $syncRef.KaanDriverStatusBusy = $true }
    $driverSummary = if ($isDict) { $syncRef['WPFDriverSummary'] } elseif ($null -ne $syncRef.PSObject.Properties['WPFDriverSummary']) { $syncRef.WPFDriverSummary } else { $null }
    if ($null -ne $driverSummary) {
        Invoke-WPFUIThread -Async -ScriptBlock {
            $s = if (Test-Path 'variable:sync') { $sync } elseif (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) } else { $null }
            $summary = if ($null -ne $s -and ($s -is [System.Collections.IDictionary])) { $s['WPFDriverSummary'] } elseif ($null -ne $s -and $null -ne $s.PSObject.Properties['WPFDriverSummary']) { $s.WPFDriverSummary } else { $null }
            if ($null -ne $summary) { $summary.Text = 'Aygıtlar taranıyor...' }
        }
    }
    try {
        $handle = Invoke-WPFRunspace -ScriptBlock {
            try {
                $s = if (Test-Path 'variable:sync') { $sync } elseif (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) } else { $null }
                $isOffline = if ($null -ne $s -and ($s -is [System.Collections.IDictionary])) { $s['Offline'] -eq $true } elseif ($null -ne $s -and $null -ne $s.PSObject.Properties['Offline']) { $s.Offline -eq $true } else { $false }
                $snapshot = Get-KaanDriverStatusSnapshot -ForcedOffline:$isOffline
                if ($null -ne $s -and ($s -is [System.Collections.IDictionary])) { $s['KaanDriverStatusAt'] = Get-Date } elseif ($null -ne $s) { $s.KaanDriverStatusAt = Get-Date }
                Update-KaanDriverStatusUi -Snapshot $snapshot | Out-Null
            } finally {
                $s = if (Test-Path 'variable:sync') { $sync } elseif (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) } else { $null }
                if ($null -ne $s -and ($s -is [System.Collections.IDictionary])) { $s['KaanDriverStatusBusy'] = $false } elseif ($null -ne $s) { $s.KaanDriverStatusBusy = $false }
            }
        }
        $shuttingDownAfter = if ($isDict) { $syncRef['ShuttingDown'] -eq $true } elseif ($null -ne $syncRef.PSObject.Properties['ShuttingDown']) { $syncRef.ShuttingDown -eq $true } else { $false }
        if ($null -eq $handle -and $shuttingDownAfter) {
            if ($isDict) { $syncRef['KaanDriverStatusBusy'] = $false } else { $syncRef.KaanDriverStatusBusy = $false }
        }
    } catch {
        # The worker never started, so its finally will not release the flag
        if ($isDict) { $syncRef['KaanDriverStatusBusy'] = $false } else { $syncRef.KaanDriverStatusBusy = $false }
        Write-KaanUiLog -Level "WARN" -Component "DriverManager" -Message "Surucu durum paneli yenilenemedi: $($_.Exception.Message)"
    }
}
