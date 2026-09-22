function Update-KaanUiDispatch {
    <#
    .SYNOPSIS
        Arka plan Runspace ipliklerinden WPF UI ogelerini GUVENLI sekilde gunceller.
    .DESCRIPTION
        Onceki surum blogu "[Action]" delegate'ine cevirip
        Dispatcher.BeginInvoke ile gonderiyordu. PowerShell bir ScriptBlock'u
        delegate'e cevirdiginde govde, blogun KAYNAK RUNSPACE'inde calisir;
        o runspace arka plan ipligine bagli oldugunda govde UI ipliginde
        DEGIL arka plan ipliginde calisir ve her WPF erisimi
        "Baska bir is parcacigina ait..." hatasiyla patlar.
        Ayrintili olcum ve gerekce: Start-KaanUiDispatchPump.

        Yeni akis:
          - Zaten UI ipligindeysek blok DOGRUDAN calistirilir (eskisi gibi).
          - Degilsek is, UI ipliginin KENDI sahibi oldugu pompaya kuyruklanir.
          - Pompa yoksa (TUI, testler, pencere kapanmis) eski BeginInvoke
            yoluna dusulur; boylece pompasiz baglamlarda davranis kaybolmaz.
    #>
    param(
        [Parameter(Mandatory = $true)]
        [scriptblock]$Action,

        [ValidateSet("Background", "Normal", "Send")]
        [string]$Priority = "Background"
    )

    if ($null -eq $sync -or -not $sync.ContainsKey("Form") -or $null -eq $sync.Form) { return }
    $dispatcher = $sync.Form.Dispatcher
    if ($null -eq $dispatcher -or $dispatcher.HasShutdownStarted) { return }

    if ($dispatcher.CheckAccess()) {
        # UI ipligindeyiz: kuyruga koymak gereksiz gecikme olurdu.
        & $Action
        return
    }

    $queue = $sync.UiDispatchQueue
    if ($null -ne $queue) {
        try {
            $queue.Enqueue($Action)
            return
        } catch {
            # Kuyruk kullanilamiyorsa asagidaki eski yola dusulur.
            $null = $_
        }
    }

    $dispPriority = switch ($Priority) {
        "Normal" { [System.Windows.Threading.DispatcherPriority]::Normal }
        "Send"   { [System.Windows.Threading.DispatcherPriority]::Send }
        default  { [System.Windows.Threading.DispatcherPriority]::Background }
    }
    [void]$dispatcher.BeginInvoke($dispPriority, [Action]$Action)
}