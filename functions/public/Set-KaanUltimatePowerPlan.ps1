function Set-KaanUltimatePowerPlan {
    <#
    .SYNOPSIS
        Windows "Nihai Performans" (Ultimate Performance) güç planını etkinleştirir ve aktif hale getirir.
    #>
    [CmdletBinding()]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-Host "`n[POWER] Nihai Performans (Ultimate Performance) guc plani ayarlaniyor..." -ForegroundColor Cyan

    if ($isDryRun) {
        Write-Host " [DryRun] Ultimate Performance guc plani etkinlestirilecek." -ForegroundColor Yellow
        return
    }

    try {
        # Ultimate Performance GUID şemasını çoğalt
        $out = powercfg -duplicatescheme e9a42b02-d5df-448d-aa00-03f14749eb61 2>&1
        $guidMatch = [regex]::Match($out, "([a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12})")
        $targetGuid = $null
        if ($guidMatch.Success) {
            $targetGuid = $guidMatch.Groups[1].Value
        } else {
            # Zaten varsa bulup aktif et.
            #
            # REGEX HATASI: onceki desen
            #   "(GUID)\s+\(Nihai Performans|Ultimate Performance\)"
            # seklindeydi. '|' TUM deseni ikiye boler, parantez icini degil; yani
            # ikinci alternatif "Ultimate Performance\)" tek basina eslesebiliyor
            # ve o durumda Groups[1] BOS kaliyordu. Sonuc: powercfg -setactive ""
            # calisiyor, plan degismiyor ama ekrana "[OK] ... aktif edildi" yaziliyordu.
            # Alternatif artik kendi gruplama parantezinde.
            $schemes = (powercfg -list | Out-String)
            $uMatch = [regex]::Match($schemes, "([a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12})\s+\((?:Nihai Performans|Ultimate Performance)\)")
            if ($uMatch.Success) { $targetGuid = $uMatch.Groups[1].Value }
        }

        if ([string]::IsNullOrWhiteSpace($targetGuid)) {
            Write-Host "[POWER] Guc plani olusturulamadi veya desteklenmiyor." -ForegroundColor DarkYellow
        } else {
            powercfg -setactive $targetGuid

            # Bos/gecersiz GUID sessizce basarisiz olabilir; sonucu DOGRULA.
            $active = (powercfg -getactivescheme | Out-String)
            if ($active -match [regex]::Escape($targetGuid)) {
                Write-Host "[POWER] [OK] Nihai Performans guc plani aktif edildi (GUID: $targetGuid)" -ForegroundColor Green
            } else {
                Write-Host "[POWER] Guc plani aktif edilemedi (GUID: $targetGuid)." -ForegroundColor DarkYellow
            }
        }
    } catch {
        Write-Host "[POWER] Hata: $($_.Exception.Message)" -ForegroundColor Red
    }
}
