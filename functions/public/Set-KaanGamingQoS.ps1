function Set-KaanGamingQoS {
    <#
    .SYNOPSIS
        Oyun yururtulebilirleri icin DSCP 46 (Expedited Forwarding) QoS politikalari olusturur veya kaldirir.
    .DESCRIPTION
        Rekabetci oyun yururtulebilirleri icin Windows QoS politikalari yonetir:
          - cs2.exe (Counter-Strike 2)
          - VALORANT-Win64-Shipping.exe (Valorant)
          - RiotClientServices.exe (Riot Client)
          - FortniteClient-Win64-Shipping.exe (Fortnite)
          - r5apex.exe (Apex Legends)
          - overwatch.exe (Overwatch)
          - LeagueClient.exe (League of Legends)

        DSCP 46 (EF - Expedited Forwarding) degerini kullanarak ag trafiginini
        onceliklendirir. QoS destekleyen router/switch cihazlarinda oyun paketleri
        diger trafikten once islenir.

        Tum politikalar 'KaanQoS-' on ekiyle olusturulur ve kolayca yonetilebilir.
    .PARAMETER Enable
        Desteklenen oyunlar icin DSCP 46 QoS politikalari olusturur.
    .PARAMETER Remove
        Tum KaanQoS- on ekli politikalari kaldirir.
    .PARAMETER ListPolicies
        Mevcut KaanQoS- politikalarini listeler.
    .PARAMETER DryRun
        Degisiklikleri uygulamadan sadece ne yapilacagini gosterir.
    .OUTPUTS
        [pscustomobject[]] Islem sonuc raporu
    .EXAMPLE
        Set-KaanGamingQoS -Enable
        # Tum desteklenen oyunlar icin DSCP 46 QoS politikalari olusturur
    .EXAMPLE
        Set-KaanGamingQoS -Remove
        # Tum KaanQoS politikalarini kaldirir
    .EXAMPLE
        Set-KaanGamingQoS -ListPolicies
        # Mevcut KaanQoS politikalarini listeler
    .EXAMPLE
        Set-KaanGamingQoS -Enable -DryRun
        # Degisiklikleri uygulamadan simule eder
    #>
    [CmdletBinding(DefaultParameterSetName = 'Enable')]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [Parameter(ParameterSetName = 'Enable')]
        [switch]$Enable,

        [Parameter(ParameterSetName = 'Remove')]
        [switch]$Remove,

        [Parameter(ParameterSetName = 'List')]
        [switch]$ListPolicies,

        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    $isEnableMode = $Enable.IsPresent -or (-not $Remove -and -not $ListPolicies)
    if ($PSBoundParameters.ContainsKey('Enable') -and -not $Enable) {
        $isEnableMode = $false
    }
    $component = "GamingQoS"
    $policyPrefix = "KaanQoS-"
    $dscpValue = 46   # Expedited Forwarding

    # --- Desteklenen oyunlar ---
    $gameDefinitions = @(
        @{ Name = "CS2";       Exe = "cs2.exe" }
        @{ Name = "Valorant";  Exe = "VALORANT-Win64-Shipping.exe" }
        @{ Name = "RiotClient"; Exe = "RiotClientServices.exe" }
        @{ Name = "Fortnite";  Exe = "FortniteClient-Win64-Shipping.exe" }
        @{ Name = "Apex";      Exe = "r5apex.exe" }
        @{ Name = "Overwatch"; Exe = "overwatch.exe" }
        @{ Name = "LoL";       Exe = "LeagueClient.exe" }
    )

    # --- Yonetici yetkisi kontrolu ---
    if ($isDryRun -and -not $ListPolicies) {
        Write-KaanUiLog -Level "INFO" -Component $component -Message "[DryRun] Yonetici yetkisi kontrolu atlandi; simule ediliyor."
    } else {
        $isAdmin = $false
        try {
            $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
            $principal = [Security.Principal.WindowsPrincipal]$identity
            $isAdmin = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
        }
        catch {
            Write-KaanUiLog -Level "ERROR" -Component $component -Message "Yetki kontrolu yapilamadi: $($_.Exception.Message)"
        }

        # ListPolicies admin gerektirmez, diger islemler gerektirir
        if (-not $ListPolicies -and -not $isAdmin) {
            Write-KaanUiLog -Level "ERROR" -Component $component -Message "QoS politikasi olusturmak/kaldirmak icin Yonetici yetkisi gereklidir."
            Write-Host "  [HATA] Bu islem Yonetici (Administrator) olarak calistirilmalidir." -ForegroundColor Red
            return
        }
    }

    # ========================================================================
    #  ListPolicies Modu
    # ========================================================================
    if ($ListPolicies) {
        Write-KaanUiLog -Level "INFO" -Component $component -Message "Mevcut KaanQoS politikalari listeleniyor..."

        $existing = @()
        try {
            $allPolicies = Get-NetQosPolicy -ErrorAction SilentlyContinue
            if ($allPolicies) {
                $existing = @($allPolicies | Where-Object { $_.Name -like "${policyPrefix}*" })
            }
        }
        catch {
            Write-KaanUiLog -Level "WARN" -Component $component -Message "QoS politikalari okunamadi: $($_.Exception.Message)"
        }

        if ($existing.Count -eq 0) {
            Write-Host ""
            Write-Host "  Hicbir KaanQoS politikasi bulunamadi." -ForegroundColor DarkGray
            Write-Host ""
            Write-KaanUiLog -Level "INFO" -Component $component -Message "Hicbir KaanQoS politikasi bulunamadi."
            return @()
        }

        Write-Host ""
        Write-Host "  ╔══════════════════════════════════════════════════════════════╗" -ForegroundColor Cyan
        Write-Host "  ║              KAAN QoS POLITIKA LISTESI                      ║" -ForegroundColor Cyan
        Write-Host "  ╠══════════════════════════════════════════════════════════════╣" -ForegroundColor Cyan
        Write-Host ("  ║  {0,-20} {1,-15} {2,-8} {3,-12} ║" -f "Politika Adi", "Uygulama", "DSCP", "Durum") -ForegroundColor Cyan
        Write-Host "  ╠══════════════════════════════════════════════════════════════╣" -ForegroundColor Cyan

        foreach ($pol in $existing) {
            $appName = if ($pol.AppPathNameMatchCondition) { $pol.AppPathNameMatchCondition } else { "N/A" }
            $dscpVal = if ($null -ne $pol.DSCPValue) { $pol.DSCPValue.ToString() } else { "N/A" }
            Write-Host ("  ║  {0,-20} {1,-15} {2,-8} {3,-12} ║" -f $pol.Name, $appName, $dscpVal, "Aktif") -ForegroundColor Green
        }

        Write-Host "  ╚══════════════════════════════════════════════════════════════╝" -ForegroundColor Cyan
        Write-Host ""

        Write-KaanUiLog -Level "INFO" -Component $component -Message "$($existing.Count) adet KaanQoS politikasi bulundu."
        return $existing
    }

    # ========================================================================
    #  Remove Modu
    # ========================================================================
    if ($Remove) {
        Write-KaanUiLog -Level "INFO" -Component $component -Message "KaanQoS politikalari kaldiriliyor..."

        $removed = New-Object 'System.Collections.Generic.List[psobject]'
        $existingPolicies = @()
        try {
            $allPolicies = Get-NetQosPolicy -ErrorAction SilentlyContinue
            if ($allPolicies) {
                $existingPolicies = @($allPolicies | Where-Object { $_.Name -like "${policyPrefix}*" })
            }
        }
        catch {
            Write-KaanUiLog -Level "WARN" -Component $component -Message "QoS politikalari okunamadi: $($_.Exception.Message)"
        }

        if ($existingPolicies.Count -eq 0) {
            Write-Host "  Kaldirilacak KaanQoS politikasi bulunamadi." -ForegroundColor DarkGray
            Write-KaanUiLog -Level "INFO" -Component $component -Message "Kaldirilacak KaanQoS politikasi bulunamadi."
            return @()
        }

        foreach ($pol in $existingPolicies) {
            $status = "Basarili"
            try {
                if ($isDryRun) {
                    Write-Host "  [DryRun] Kaldirilacak: $($pol.Name)" -ForegroundColor Yellow
                    $status = "DryRun"
                }
                else {
                    Remove-NetQosPolicy -Name $pol.Name -Confirm:$false -ErrorAction Stop
                    Write-Host "  [OK] Kaldirildi: $($pol.Name)" -ForegroundColor Green
                }
            }
            catch {
                $status = "Hata: $($_.Exception.Message)"
                Write-Host "  [HATA] $($pol.Name): $($_.Exception.Message)" -ForegroundColor Red
                Write-KaanUiLog -Level "ERROR" -Component $component -Message "Politika kaldirilamadi: $($pol.Name) - $($_.Exception.Message)"
            }

            $removed.Add([pscustomobject]@{
                PolicyName = $pol.Name
                Action     = "Remove"
                Status     = $status
            })
        }

        $successCount = @($removed | Where-Object { $_.Status -eq "Basarili" -or $_.Status -eq "DryRun" }).Count
        if ($isDryRun) {
            Write-KaanUiLog -Level "INFO" -Component $component -Message "[DryRun] $successCount adet KaanQoS politikasi kaldirilacak."
        }
        else {
            Write-KaanUiLog -Level "SUCCESS" -Component $component -Message "$successCount adet KaanQoS politikasi basariyla kaldirildi."
        }

        return $removed.ToArray()
    }

    # ========================================================================
    #  Enable Modu (Varsayilan)
    # ========================================================================
    if (-not $isEnableMode) {
        return @()
    }
    Write-KaanUiLog -Level "INFO" -Component $component -Message "Oyun QoS politikalari olusturuluyor (DSCP $dscpValue - Expedited Forwarding)..."

    # Mevcut KaanQoS politikalarini kontrol et
    $existingNames = @()
    try {
        $allPolicies = Get-NetQosPolicy -ErrorAction SilentlyContinue
        if ($allPolicies) {
            $existingNames = @($allPolicies | Where-Object { $_.Name -like "${policyPrefix}*" } | ForEach-Object { $_.Name })
        }
    }
    catch {
        Write-KaanUiLog -Level "WARN" -Component $component -Message "Mevcut QoS politikalari kontrol edilemedi: $($_.Exception.Message)"
    }

    $results = New-Object 'System.Collections.Generic.List[psobject]'

    foreach ($game in $gameDefinitions) {
        $policyName = "${policyPrefix}$($game.Name)"
        $status = "Basarili"

        # Zaten varsa atla
        if ($existingNames -contains $policyName) {
            Write-Host "  [ATLA] $policyName zaten mevcut." -ForegroundColor DarkGray
            Write-KaanUiLog -Level "INFO" -Component $component -Message "Politika zaten mevcut, atlaniyor: $policyName"
            $results.Add([pscustomobject]@{
                PolicyName = $policyName
                Executable = $game.Exe
                DSCP       = $dscpValue
                Action     = "Skip"
                Status     = "Zaten mevcut"
            })
            continue
        }

        try {
            if ($isDryRun) {
                Write-Host "  [DryRun] Olusturulacak: $policyName -> $($game.Exe) (DSCP $dscpValue)" -ForegroundColor Yellow
                $status = "DryRun"
            }
            else {
                $qosParams = @{
                    Name                      = $policyName
                    AppPathNameMatchCondition = $game.Exe
                    DSCPAction                = $dscpValue
                    IPProtocolMatchCondition  = "Both"
                    NetworkProfile            = "All"
                    ErrorAction               = "Stop"
                }
                $null = New-NetQosPolicy @qosParams
                Write-Host "  [OK] Olusturuldu: $policyName -> $($game.Exe) (DSCP $dscpValue)" -ForegroundColor Green
            }
        }
        catch {
            $status = "Hata: $($_.Exception.Message)"
            Write-Host "  [HATA] ${policyName}: $($_.Exception.Message)" -ForegroundColor Red
            Write-KaanUiLog -Level "ERROR" -Component $component -Message "Politika olusturulamadi: $policyName - $($_.Exception.Message)"
        }

        $results.Add([pscustomobject]@{
            PolicyName = $policyName
            Executable = $game.Exe
            DSCP       = $dscpValue
            Action     = "Create"
            Status     = $status
        })
    }

    # --- Ozet ---
    $successCount = @($results | Where-Object { $_.Status -eq "Basarili" -or $_.Status -eq "DryRun" }).Count
    $skipCount    = @($results | Where-Object { $_.Action -eq "Skip" }).Count
    $errorCount   = @($results | Where-Object { $_.Status -like "Hata:*" }).Count

    Write-Host ""
    if ($isDryRun) {
        Write-Host "  [DryRun] Ozet: $successCount olusturulacak, $skipCount zaten mevcut, $errorCount hata" -ForegroundColor Yellow
        Write-KaanUiLog -Level "INFO" -Component $component -Message "[DryRun] $successCount politika olusturulacak, $skipCount mevcut, $errorCount hata."
    }
    else {
        Write-Host "  Ozet: $successCount olusturuldu, $skipCount zaten mevcut, $errorCount hata" -ForegroundColor Cyan
        if ($errorCount -eq 0 -and $successCount -gt 0) {
            Write-KaanUiLog -Level "SUCCESS" -Component $component -Message "$successCount adet oyun QoS politikasi basariyla olusturuldu (DSCP $dscpValue)."
        }
        elseif ($errorCount -gt 0) {
            Write-KaanUiLog -Level "WARN" -Component $component -Message "$successCount basarili, $errorCount hatali politika olusturma."
        }
        else {
            Write-KaanUiLog -Level "INFO" -Component $component -Message "Tum politikalar zaten mevcuttu, degisiklik yapilmadi."
        }
    }

    return $results.ToArray()
}
