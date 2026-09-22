function Start-KaanUiDispatchPump {
    <#
    .SYNOPSIS
        UI ipligine ait is kuyrugunu ve genel Dispatcher hata kalkanini kurar.
    .DESCRIPTION
        NEDEN VAR - OLCULEN KUSUR:

        Arka plan runspace'inden gelen UI guncellemeleri
        "Dispatcher.BeginInvoke([Action]$scriptblock)" ile gonderiliyordu.
        Bu YETERLI DEGIL: PowerShell bir ScriptBlock'u delegate'e cevirdiginde
        govde, blogun KAYNAK RUNSPACE'inde calisir. O runspace arka plan
        ipligine bagli oldugunda blok UI ipliginde DEGIL, arka plan ipliginde
        calisir ve her WPF erisimi soyle patlar:
            "Baska bir is parcacigina ait oldugundan cagiran is parcacigi
             bu nesneye erisemiyor."

        OLCULDU (gercek WPF penceresi + gercek runspace ile):
            UI ipligi = 10, arka plan ipligi = 12
            Form.Dispatcher.CheckAccess() -> False   (dogru dal secildi)
            BeginInvoke ile gonderilen blogun govdesi -> iplik 12  (YANLIS)
        Ustelik davranis KARARSIZ: baska bir kosuda ayni desen iplik 10'da
        calisti. Kararsizlik, kullanicinin gordugu tabloyu birebir aciklar -
        bazi guncellemeler gecer, bazilari patlar.

        COZUM: isi UI ipliginin KENDI sahibi oldugu bir isleyiciye biraktir.
        Buradaki DispatcherTimer'in Tick blogu BU runspace'te (UI runspace)
        olusturulur; dolayisiyla govdesi TANIM GEREGI UI ipliginde calisir.
        Arka plan yalnizca kuyruga yazar.

        AYRICA: her kuyruk ogesi try/catch ile sarilir. Onceki surumde bir
        Dispatcher geri cagrisindaki istisna ShowDialog'a kadar cikip TUM
        ARAYUZU KAPATIYORDU (olculen belirti:
        'Exception setting "Text" ... ShowDialog').
    .PARAMETER IntervalMilliseconds
        Kuyrugun bosaltilma araligi. Varsayilan 40 ms.
    #>
    [CmdletBinding()]
    param(
        [ValidateRange(10, 1000)]
        [int]$IntervalMilliseconds = 40
    )

    if ($null -eq $sync -or -not $sync.ContainsKey("Form") -or $null -eq $sync.Form) { return $false }
    $dispatcher = $sync.Form.Dispatcher
    if ($null -eq $dispatcher) { return $false }

    # Pompa YALNIZCA UI ipliginden kurulabilir; aksi halde Tick blogu yine
    # yanlis runspace'e baglanir ve sorun aynen surer.
    if (-not $dispatcher.CheckAccess()) {
        Write-KaanUiLog -Level "ERROR" -Component "UI" -Message "Start-KaanUiDispatchPump UI ipligi disindan cagrildi; pompa kurulmadi."
        return $false
    }

    if ($null -eq $sync.UiDispatchQueue) {
        $sync.UiDispatchQueue = [System.Collections.Queue]::Synchronized([System.Collections.Queue]::new())
    }
    if ($null -ne $sync.UiDispatchPump) { return $true }

    # Genel kalkan: hicbir Dispatcher geri cagrisi arayuzu kapatamaz.
    try {
        $dispatcher.add_UnhandledException([System.Windows.Threading.DispatcherUnhandledExceptionEventHandler]{
            param($eventSender, $eventArgs)
            $eventArgs.Handled = $true
            try {
                Write-Host ("[UYARI] [UI] Dispatcher geri cagrisinda yakalanan hata: " + $eventArgs.Exception.Message) -ForegroundColor Yellow
            } catch { $null = $_ }
        })
    } catch {
        Write-Host ("[UYARI] [UI] Dispatcher hata kalkani baglanamadi: " + $_.Exception.Message) -ForegroundColor Yellow
    }

    $timer = New-Object System.Windows.Threading.DispatcherTimer
    $timer.Interval = [TimeSpan]::FromMilliseconds($IntervalMilliseconds)
    $timer.Add_Tick({
        $queue = $sync.UiDispatchQueue
        if ($null -eq $queue) { return }
        # Tek turda sinirli sayida oge islenir: cok sayida gunluk satiri
        # arayuzu kilitlemesin.
        $budget = 200
        while ($queue.Count -gt 0 -and $budget -gt 0) {
            $budget--
            $item = $null
            try { $item = $queue.Dequeue() } catch { break }
            if ($null -eq $item) { continue }
            try {
                & $item
            } catch {
                # Kuyruk ogesinin hatasi POMPAYI DURDURMAZ ve arayuzu kapatmaz.
                try {
                    Write-Host ("[UYARI] [UI] Arayuz guncellemesi basarisiz: " + $_.Exception.Message) -ForegroundColor Yellow
                } catch { $null = $_ }
            }
        }
    })
    $timer.Start()
    $sync.UiDispatchPump = $timer
    return $true
}


function Stop-KaanUiDispatchPump {
    <#
    .SYNOPSIS
        UI is kuyrugu pompasini durdurur ve kalan ogeleri atar.
    #>
    [CmdletBinding()]
    param()

    if ($null -ne $sync -and $null -ne $sync.UiDispatchPump) {
        try { $sync.UiDispatchPump.Stop() } catch { $null = $_ }
        $sync.UiDispatchPump = $null
    }
    if ($null -ne $sync -and $null -ne $sync.UiDispatchQueue) {
        try { $sync.UiDispatchQueue.Clear() } catch { $null = $_ }
    }
}