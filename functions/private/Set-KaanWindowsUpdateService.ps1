function Set-KaanWindowsUpdateService {
    <#
    .SYNOPSIS
        Windows Update servislerinin baslangic turunu KORUMALI SERVISLERI de kapsayacak
        sekilde ayarlar ve sonucu cagirana bildirir.
    .DESCRIPTION
        Uc Guncelleme profilinin (default / disable / security) ortak servis katmani.

        NEDEN AYRI BIR YARDIMCI:
        1) WaaSMedicSvc (Windows Update Medic Service) KORUMALI bir servistir.
           `Set-Service -Name WaaSMedicSvc -StartupType Disabled` YONETICI OLARAK BILE
           "PermissionDenied / Access is denied" ile duser; SCM bu servise yazmayi
           engeller. Tek calisan yontem kayit defterindeki Start degerini dogrudan
           yazmaktir (2=Automatic, 3=Manual, 4=Disabled).
        2) WaaSMedic'in ISI, kapatilan Windows Update servislerini ONARMAKTIR. Onu
           dislayan bir "Guncellemeleri Devre Disi Birak" islemi Windows tarafindan
           sessizce geri alinir - kullanicinin gordugu belirti tam olarak budur:
           dugmeye basilir, "kapatildi" yazar, bir sure sonra guncellemeler geri gelir.
        3) Onceki kod `Set-Service`'i -ErrorAction Stop olmadan cagiriyordu; yonetici
           olmayan oturumda hata SESSIZCE yutuluyor, ardindan kosulsuz "islem tamam"
           banneri basiliyordu. Bu yardimci basari/basarisizligi DONDURUR.
    .PARAMETER Name
        Servis adi.
    .PARAMETER StartupType
        Hedef baslangic turu.
    .PARAMETER Stop
        Baslangic turu ayarlanmadan once servisi durdurmayi dener.
    .PARAMETER Start
        Baslangic turu ayarlandiktan sonra servisi baslatmayi dener.
    .OUTPUTS
        [bool] - istenen durum saglandiysa $true.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Name,

        [Parameter(Mandatory = $true)]
        [ValidateSet("Automatic", "Manual", "Disabled")]
        [string]$StartupType,

        [switch]$Stop,

        [switch]$Start,

        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    $service = Get-Service -Name $Name -ErrorAction SilentlyContinue
    if (-not $service) {
        # Servis bu Windows surumunde yoksa bu bir BASARISIZLIK DEGILDIR; atlanir.
        Write-WinUtilLog -Component "Updates" -Message "$Name servisi bu sistemde bulunmuyor; atlandi."
        return $true
    }

    if ($isDryRun) {
        Write-WinUtilLog -Component "Updates" -Message "[DryRun] $Name servisi $StartupType yapilacak."
        return $true
    }

    if ($Stop) {
        try {
            Stop-Service -Name $Name -Force -ErrorAction Stop
        } catch {
            # Durdurulamamak olumcul degildir: baslangic turu yine de yazilabilir ve
            # yeniden baslatmada etkili olur. Yalnizca kayda gecirilir.
            Write-WinUtilLog -Component "Updates" -Message "$Name servisi durdurulamadi (baslangic turu yine de ayarlanacak): $($_.Exception.Message)"
        }
    }

    # Hangi servisin "korumali" oldugu Windows surumune gore DEGISIR; sabit bir liste
    # tutmak tahmine dayanir ve eskir. Bunun yerine once normal yol (SCM) denenir,
    # reddedilirse kayit defterine dusulur. Boylece WaaSMedicSvc gibi SCM'nin
    # reddettigi servisler de calisir, digerlerinde davranis degismez.
    $startupValues = @{ Automatic = 2; Manual = 3; Disabled = 4 }

    $applied = $false
    try {
        Set-Service -Name $Name -StartupType $StartupType -ErrorAction Stop
        $applied = $true
    } catch {
        Write-WinUtilLog -Component "Updates" -Message "$Name servisi Set-Service ile ayarlanamadi, kayit defteri denenecek: $($_.Exception.Message)"
    }

    if (-not $applied) {
        $servicePath = "HKLM:\SYSTEM\CurrentControlSet\Services\$Name"
        try {
            if (-not (Test-Path -LiteralPath $servicePath)) {
                throw "Servis kayit anahtari yok: $servicePath"
            }
            Set-ItemProperty -LiteralPath $servicePath -Name "Start" -Type DWord -Value $startupValues[$StartupType] -ErrorAction Stop

            # YAZDIGINI DOGRULA: korumali servislerde yazma sessizce etkisiz kalabilir.
            $written = (Get-ItemProperty -LiteralPath $servicePath -Name "Start" -ErrorAction Stop).Start
            if ([int]$written -ne $startupValues[$StartupType]) {
                throw "Deger dogrulanamadi (beklenen $($startupValues[$StartupType]), okunan $written)."
            }
            $applied = $true
            Write-WinUtilLog -Component "Updates" -Message "$Name korumali servis; baslangic turu kayit defterinden $StartupType yapildi."
        } catch {
            Write-WinUtilLog -Component "Updates" -Message "$Name servisinin baslangic turu $StartupType yapilamadi: $($_.Exception.Message)"
            return $false
        }
    }

    if ($Start) {
        try {
            Start-Service -Name $Name -ErrorAction Stop
        } catch {
            # Baslatilamamak baslangic turunun yazildigi gercegini degistirmez; yeniden
            # baslatmada devreye girer. Kayda gecirilir ama basarisizlik sayilmaz.
            Write-WinUtilLog -Component "Updates" -Message "$Name servisi simdi baslatilamadi (yeniden baslatmada etkinlesir): $($_.Exception.Message)"
        }
    }

    return $applied
}
