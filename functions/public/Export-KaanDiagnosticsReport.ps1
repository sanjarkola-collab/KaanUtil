function Export-KaanDiagnosticsReport {
    <#
    .SYNOPSIS
        Sistem güvenlik skoru, açık portlar, DNS durumu ve donanım bilgilerini içeren kapsamlı JSON ve HTML raporu üretir.
    #>
    [CmdletBinding()]
    param(
        [string]$OutputPath = "",
        [switch]$DryRun
    )

    Write-KaanUiLog -Level "INFO" -Component "Diagnostics" -Message "Sistem tanı raporu hazırlanıyor..."

    try {
        if ([string]::IsNullOrWhiteSpace($OutputPath)) {
            $desktop = [System.Environment]::GetFolderPath([System.Environment+SpecialFolder]::Desktop)
            $timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
            $OutputPath = Join-Path $desktop "KaanToolbox_Report_${timestamp}.html"
        }

        # 1. Temel guvenlik durumu (LSA ve DoH dogrudan okunur)
        $lsaVal = (Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\Lsa' -Name 'RunAsPPL' -ErrorAction SilentlyContinue).RunAsPPL
        $lsa = if ($null -ne $lsaVal -and [int]$lsaVal -ge 1) { 1 } else { 0 }
        $doh = $false
        if (Get-Command -Name 'Test-KaanEncryptedDnsActive' -ErrorAction SilentlyContinue) {
            $doh = [bool](Test-KaanEncryptedDnsActive)
        }
        $asrCount = 0
        try {
            $mp = Get-MpPreference -ErrorAction SilentlyContinue
            if ($mp -and $mp.AttackSurfaceReductionRules_Actions) {
                $asrCount = @($mp.AttackSurfaceReductionRules_Actions | Where-Object { [int]$_ -eq 1 }).Count
            }
        } catch {
            Write-KaanUiLog -Level "DEBUG" -Component "Diagnostics" -Message "ASR sayisi okunamadi: $($_.Exception.Message)"
        }

        # 2. Açık Portlar / Dinleyiciler
        $listeners = @()
        try {
            $listeners = Get-NetTCPConnection -State Listen -ErrorAction SilentlyContinue | Select-Object -First 10 LocalAddress, LocalPort, OwningProcess
        } catch { Write-KaanUiLog -Level "WARN" -Component "Diagnostics" -Message "Dinleyici portlari okunamadi: $($_.Exception.Message)" }

        # 3. HTML Rapor Üretimi
        $html = @"
<!DOCTYPE html>
<html lang="tr">
<head>
    <meta charset="UTF-8">
    <title>Kaan Windows Toolbox & Security Suite - Tanı Raporu</title>
    <style>
        body { font-family: 'Segoe UI', Tahoma, Geneva, Verdana, sans-serif; background-color: #0F172A; color: #F8FAFC; padding: 30px; margin: 0; }
        .container { max-width: 900px; margin: auto; background-color: #1E293B; border-radius: 12px; padding: 25px; border: 1px solid #334155; box-shadow: 0 10px 25px rgba(0,0,0,0.5); }
        h1 { color: #38BDF8; margin-top: 0; border-bottom: 2px solid #38BDF8; padding-bottom: 10px; font-size: 24px; }
        .badge { display: inline-block; padding: 6px 14px; border-radius: 20px; font-weight: bold; font-size: 18px; margin-bottom: 20px; }
        .badge-high { background-color: #10B981; color: #022c22; }
        .badge-med { background-color: #F59E0B; color: #451a03; }
        .card { background-color: #0F172A; border-radius: 8px; padding: 15px; margin-bottom: 15px; border: 1px solid #334155; }
        .card h3 { color: #38BDF8; margin-top: 0; margin-bottom: 10px; }
        table { width: 100%; border-collapse: collapse; margin-top: 10px; }
        th, td { text-align: left; padding: 8px 12px; border-bottom: 1px solid #334155; font-size: 14px; }
        th { background-color: #1E293B; color: #94A3B8; }
        .footer { text-align: center; margin-top: 25px; color: #64748B; font-size: 12px; }
    </style>
</head>
<body>
    <div class="container">
        <h1>🛡️ Kaan Windows Toolbox & Security Suite — Sistem Tanı Raporu</h1>
        <p>Rapor Tarihi: $(Get-Date -Format "dd.MM.yyyy HH:mm:ss") | Bilgisayar: $env:COMPUTERNAME | Kullanıcı: $env:USERNAME</p>

        <div>
            <span>Etkin Defender ASR Kuralları: </span>
            <span class="badge $(if ($asrCount -gt 0) { 'badge-high' } else { 'badge-med' })">$asrCount kural (Blok)</span>
        </div>

        <div class="card">
            <h3>⚙️ Sistem ve Güvenlik Durumu</h3>
            <table>
                <tr><th>Bileşen</th><th>Durum</th></tr>
                <tr><td>İşletim Sistemi</td><td>$([System.Environment]::OSVersion.VersionString)</td></tr>
                <tr><td>LSA Bellek Koruması (RunAsPPL)</td><td>$(if ($lsa -ge 1) { '✅ ETKİN' } else { '⚠️ DEVRE DIŞI' })</td></tr>
                <tr><td>Windows Native DoH (Şifreli DNS)</td><td>$(if ($doh) { '✅ YAPILANDIRILDI' } else { '⚠️ YAPILANDIRILMAMIŞ' })</td></tr>
            </table>
        </div>

        <div class="card">
            <h3>🌐 Açık TCP Dinleyicileri (İlk 10 Port)</h3>
            <table>
                <tr><th>Yerel Adres</th><th>Port</th><th>Süreç ID (PID)</th></tr>
                $(foreach ($l in $listeners) { "<tr><td>$($l.LocalAddress)</td><td>$($l.LocalPort)</td><td>$($l.OwningProcess)</td></tr>" })
            </table>
        </div>

        <div class="footer">
            Kaan Windows Toolbox & Security Suite (KaanUtil) ile üretilmiştir.
        </div>
    </div>
</body>
</html>
"@

        if ($DryRun) {
            Write-KaanUiLog -Level "INFO" -Component "Diagnostics" -Message "[DryRun] Tani raporu yazilmadi; planlanan yol: $OutputPath"
        } else {
            [System.IO.File]::WriteAllText($OutputPath, $html, [System.Text.Encoding]::UTF8)
            Write-KaanUiLog -Level "SUCCESS" -Component "Diagnostics" -Message "Tanı raporu başarıyla kaydedildi: $OutputPath"
        }

        return $OutputPath
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "Diagnostics" -Message "Rapor oluşturma hatası: $($_.Exception.Message)"
        return $null
    }
}
