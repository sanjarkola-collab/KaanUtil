function Invoke-KaanLiveKernelHud {
    <#
    .SYNOPSIS
        Updates real-time kernel telemetry, DPC metrics, timer precision, and security badges.
    .DESCRIPTION
        Collects live hardware performance metrics, MSI status, GoodbyeDPI runtime status,
        and high-resolution timer state to refresh HUD indicators in the UI.
    #>
    [CmdletBinding()]
    param()

    Write-KaanUiLog -Level "INFO" -Component "KernelHUD" -Message "Canli Kernel HUD ve sistem telemetrisi yenileniyor..."

    $dpcReport = Get-KaanDpcLatency
    $secDash = Get-KaanSecurityDashboard

    $hudData = [pscustomobject]@{
        TimerResolutionMs = $dpcReport.CurrentTimerResolutionMs
        TimerStatus       = if ($dpcReport.CurrentTimerResolutionMs -le 0.6) { "Kilitli (0.5ms - Mukemmel)" } else { "Varsayilan (~1.0ms)" }
        DpcLoadPercent    = $dpcReport.DpcTimePercent
        InterruptPercent  = $dpcReport.InterruptTimePercent
        SecurityScore     = $secDash.SecurityScore
        DpiServiceActive  = [bool](Get-Service -Name "GoodbyeDPI_KaanSuite", "GoodbyeDPI" -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq "Running" } | Select-Object -First 1)
        VpnGuardActive    = [bool](Get-ScheduledTask -TaskName "KaanUtil_VpnGuard" -ErrorAction SilentlyContinue)
    }

    Write-KaanUiLog -Level "SUCCESS" -Component "KernelHUD" -Message ("HUD Durumu: Timer={0} ({1}) | DPC=%{2} | Guvenlik Skoru={3}/100 | DPI={4}" -f $hudData.TimerResolutionMs, $hudData.TimerStatus, $hudData.DpcLoadPercent, $hudData.SecurityScore, $hudData.DpiServiceActive)

    # NOT: Burada onceden $sync.WPFKaanConfigStatusBadge kontrolune yazan bir
    # Update-KaanUiDispatch blogu vardi. Boyle bir kontrol depoda HIC YOK
    # (ne xaml/inputXML.xaml'de, ne config/*.json'da, ne de derlenmeyen
    # _kaan-parts taslaklarinda - o klasor artik depodan kaldirildi); kosul
# hicbir zaman saglanmiyordu. Olu UI
    # yazmasi kaldirildi. Sonuc cagirana DONDURULUR; terminal ozeti zaten
    # yukaridaki SUCCESS gunlugunde, ayrintili gosterim ise
    # Show-KaanDiagnosticsMenu icinde yapilir.
    return $hudData
}
