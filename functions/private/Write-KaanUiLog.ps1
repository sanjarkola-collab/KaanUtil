function Write-KaanUiLog {
    <#
    .SYNOPSIS
        Zaman damgalı log girdisini hem diske hem konsola hem de WPF GUI canlı log ekranına yazar.
    #>
    param(
        [Parameter(Mandatory = $true)]
        [string]$Message,

        [ValidateSet("INFO", "SUCCESS", "WARN", "ERROR", "DEBUG")]
        [string]$Level = "INFO",

        [string]$Component = "KaanToolbox"
    )

    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss.fff"
    $line = "[$timestamp] [$Level] [$Component] $Message"

    # In-Memory Thread-Safe Ring Buffer
    if ("KaanRingLogger" -as [type]) {
        try { [KaanRingLogger]::Log($Level, $Component, $Message) } catch { $null = $_.Exception }
    }

    # Konsola yaz
    $fgColor = switch ($Level) {
        "SUCCESS" { "Green" }
        "WARN"    { "Yellow" }
        "ERROR"   { "Red" }
        "DEBUG"   { "DarkGray" }
        default   { "Cyan" }
    }
    Write-Host $line -ForegroundColor $fgColor

    # Diske güvenli yaz.
    # DIKKAT: Bu fonksiyonun HICBIR catch blogu Write-KaanUiLog cagiramaz;
    # bir onceki surumde bu yapiliyordu ve disk logu basarisiz oldugunda
    # sonsuz ozyineleme (StackOverflow) olusuyordu. Hata yalnizca Write-Host
    # ile bildirilir.
    $fileLoggingDisabled = ($null -ne $sync -and $sync.ContainsKey("DisableFileLogging") -and $sync.DisableFileLogging)
    if (-not $fileLoggingDisabled) {
        try {
            $logPath = $null
            if ($null -ne $sync -and $sync.ContainsKey("logPath") -and -not [string]::IsNullOrWhiteSpace($sync.logPath)) {
                $logPath = $sync.logPath
            } else {
                $logDir = "$env:ProgramData\KaanToolbox\logs"
                if (-not (Test-Path $logDir)) {
                    New-Item -Path $logDir -ItemType Directory -Force | Out-Null
                }
                $logPath = Join-Path $logDir "KaanToolbox_$(Get-Date -Format 'yyyyMMdd').log"
                if ($null -ne $sync) { $sync.logPath = $logPath }
            }

            if (-not [string]::IsNullOrWhiteSpace($logPath)) {
                Add-Content -Path $logPath -Value $line -Encoding UTF8 -ErrorAction Stop
            }
        } catch {
            Write-Host "[$timestamp] [WARN] [WriteKaanUiLog] Disk gunlugu yazilamadi: $($_.Exception.Message)" -ForegroundColor Yellow
        }
    }

    # WPF Canlı Log Konsoluna Dispatcher ile ekle
    if ($null -ne $sync -and $sync.ContainsKey("LogBox") -and $null -ne $sync.LogBox) {
        Update-KaanUiDispatch ({
            try {
                if ($sync.LogBox.Text.Length -gt 100000) {
                    $sync.LogBox.Text = $sync.LogBox.Text.Substring(50000)
                }
                $sync.LogBox.AppendText("$line`r`n")
                $sync.LogBox.ScrollToEnd()
            } catch {
                Write-Host "[$timestamp] [WARN] [WriteKaanUiLog] GUI log kutusuna yazilamadi: $($_.Exception.Message)" -ForegroundColor Yellow
            }
        }.GetNewClosure())
    }
}
