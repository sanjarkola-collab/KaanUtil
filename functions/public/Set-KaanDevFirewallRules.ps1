function Set-KaanDevFirewallRules {
    <#
    .SYNOPSIS
        Yerel gelistirme ve IDE portlari icin guvenlik duvari izin kurallari olusturur.
    .DESCRIPTION
        Sertlestirme sonrasi yerel gelistirme sunuculari (Node, Vite, Flask,
        ASP.NET Core, veritabanlari) gelen baglantilarda engellenebiliyor.
        Bu fonksiyon YALNIZCA gerekli portlar icin dar kapsamli izin kurallari
        tanimlar.

        KAPSAM SINIRI - GUVENLIK NOTU:
        Kurallar VARSAYILAN OLARAK yalnizca OZEL (Private) ve ETKI ALANI
        (Domain) ag profillerinde gecerlidir. Genel (Public) aglarda - kafe,
        havaalani, otel Wi-Fi - gelistirme portlarini acmak, yerel sunucuyu
        ayni agdaki herkese sunar. Public profili ancak -IncludePublic ile
        ACIKCA istenirse eklenir.

        Kurallar tek bir DisplayName altinda toplanir (KaanUtil_DevPorts_Allow)
        ve -Remove ile TAMAMEN kaldirilabilir; bu, geri alma simetrisini saglar.
    .PARAMETER Ports
        Izin verilecek TCP portlari. Varsayilan: 3000, 5000, 8000, 8080, 8081,
        1433 (SQL Server), 3306 (MySQL).
    .PARAMETER IncludePublic
        Kurali Genel (Public) ag profilinde de gecerli kilar. GUVENLIK RISKI:
        gelistirme sunucusu guvenilmeyen aglara acilir.
    .PARAMETER Remove
        Olusturulan izin kurallarini kaldirir.
    .PARAMETER DryRun
        Hicbir kural olusturmadan ne yapilacagini raporlar.
    .OUTPUTS
        [pscustomobject] Action, RuleName, Ports, Profiles, Success
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param(
        [ValidateNotNullOrEmpty()]
        [int[]]$Ports = @(3000, 5000, 8000, 8080, 8081, 1433, 3306, 5432, 6379, 11434, 1234, 4000, 6333),
        [switch]$LoopbackOnly,
        [switch]$IncludePublic,
        [switch]$Remove,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    $ruleName = 'KaanUtil_DevPorts_Allow'

    if (-not (Get-Command New-NetFirewallRule -ErrorAction SilentlyContinue)) {
        Write-KaanUiLog -Level "ERROR" -Component "DevFirewall" -Message "NetSecurity modulu yok; guvenlik duvari kurali yonetilemiyor."
        return [pscustomobject]@{ Action = 'None'; RuleName = $ruleName; Ports = @(); Profiles = ''; Success = $false }
    }

    # ---------------- Kaldirma ----------------
    if ($Remove) {
        if ($isDryRun) {
            Write-KaanUiLog -Level "INFO" -Component "DevFirewall" -Message "[DryRun] '$ruleName' kurali kaldirilacakti."
            return [pscustomobject]@{ Action = 'Remove'; RuleName = $ruleName; Ports = @(); Profiles = ''; Success = $true }
        }
        try {
            $existing = Get-NetFirewallRule -DisplayName $ruleName -ErrorAction SilentlyContinue
            if ($existing) {
                $existing | Remove-NetFirewallRule -ErrorAction Stop
                Write-KaanUiLog -Level "SUCCESS" -Component "DevFirewall" -Message "Gelistirici port kurali kaldirildi."
            } else {
                Write-KaanUiLog -Level "INFO" -Component "DevFirewall" -Message "Kaldirilacak gelistirici port kurali yok."
            }
            return [pscustomobject]@{ Action = 'Remove'; RuleName = $ruleName; Ports = @(); Profiles = ''; Success = $true }
        } catch {
            Write-KaanUiLog -Level "ERROR" -Component "DevFirewall" -Message "Kural kaldirilamadi: $($_.Exception.Message)"
            return [pscustomobject]@{ Action = 'Remove'; RuleName = $ruleName; Ports = @(); Profiles = ''; Success = $false }
        }
    }

    # ---------------- Olusturma ----------------
    # Public profili BILEREK disarida: gelistirme portlarini guvenilmeyen aga
    # acmak, yerel sunucuyu ayni agdaki herkese sunar.
    $profiles = if ($IncludePublic) { 'Domain,Private,Public' } else { 'Domain,Private' }
    $portList = @($Ports | Sort-Object -Unique)

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "DevFirewall" -Message "[DryRun] '$ruleName' olusturulacakti: TCP $($portList -join ', ') / profil: $profiles (LoopbackOnly=$LoopbackOnly)"
        return [pscustomobject]@{ Action = 'Create'; RuleName = $ruleName; Ports = $portList; Profiles = $profiles; Success = $true }
    }

    if ($IncludePublic) {
        Write-KaanUiLog -Level "WARN" -Component "DevFirewall" -Message "GENEL ag profili dahil edildi: gelistirme portlari guvenilmeyen aglara da acilacak."
    }

    try {
        # Once eskisini kaldir: port listesi degistiginde eski kural KALIRDI ve
        # artik istenmeyen portlar acik kalirdi.
        $existing = Get-NetFirewallRule -DisplayName $ruleName -ErrorAction SilentlyContinue
        if ($existing) { $existing | Remove-NetFirewallRule -ErrorAction SilentlyContinue }

        $firewallParams = @{
            DisplayName = $ruleName
            Description = "KaanUtil: yerel gelistirme ve IDE portlari icin gelen TCP izni."
            Direction   = 'Inbound'
            Action      = 'Allow'
            Protocol    = 'TCP'
            LocalPort   = $portList
            Profile     = $profiles
            ErrorAction = 'Stop'
        }
        if ($LoopbackOnly) {
            $firewallParams['LocalAddress'] = @('127.0.0.1', '::1')
            $firewallParams['RemoteAddress'] = @('127.0.0.1', '::1')
        }

        New-NetFirewallRule @firewallParams | Out-Null

        Write-KaanUiLog -Level "SUCCESS" -Component "DevFirewall" -Message "Gelistirici port izni olusturuldu: TCP $($portList -join ', ') (profil: $profiles, LoopbackOnly=$LoopbackOnly)"
        return [pscustomobject]@{ Action = 'Create'; RuleName = $ruleName; Ports = $portList; Profiles = $profiles; Success = $true }
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "DevFirewall" -Message "Gelistirici port kurali olusturulamadi: $($_.Exception.Message)"
        return [pscustomobject]@{ Action = 'Create'; RuleName = $ruleName; Ports = $portList; Profiles = $profiles; Success = $false }
    }
}
