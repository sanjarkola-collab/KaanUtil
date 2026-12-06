function Invoke-KaanSelfUpdate {
    <#
    .SYNOPSIS
        KaanUtil'in en guncel surumunu GitHub uzerinden kontrol eder ve tek tikla gunceller.
    .PARAMETER CheckOnly
        Yalnizca yeni surum olup olmadigini sorgular, indirme yapmaz.
    #>
    [CmdletBinding()]
    param(
        [switch]$CheckOnly
    )

    # ---- SIFIR-PLASEBO DUZELTMESI -----------------------------------------
    # Onceki surum HICBIR SEY OLCMEDEN "KaanUtil en guncel surumde calisiyor
    # (v2.5 Masterpiece)" yazip $true donuyordu. Somut olarak:
    #   - $webClient olusturuluyor ama HIC KULLANILMIYORDU,
    #   - $remoteScriptUrl KaanUtil ile ILGISIZ ucuncu taraf bir depoya
    #     (massgravel/Microsoft-Activation-Scripts README) isaret ediyor ve
    #     hic ISTENMIYORDU,
    #   - -CheckOnly parametresi kabul edilip YOK SAYILIYORDU.
    # Yani kullanici "guncelleme kontrolu" dedigi her seferde, gercekten eski
    # bir surumde olsa bile "en guncelsiniz" cevabini aliyordu.
    #
    # Dogru olcum icin gereken referans (yayinlanan surum listesi) bu depoda
    # YOK: surum numarasi hicbir yerde tek kaynaktan yayinlanmiyor, run.ps1
    # yalnizca SHA-256 listesi tasiyor ve depo private oldugu icin anonim
    # okuma 404 doner. Uydurmak yerine ozellik DURUSTCE DESTEKLENMIYOR
    # bildirir; calisan tek yol kullaniciya soylenir.
    $modeNote = if ($CheckOnly) { "Otomatik surum kontrolu (-CheckOnly) DESTEKLENMIYOR: bu depo yayinlanan bir surum listesi sunmuyor." } else { "Otomatik surum guncelleme DESTEKLENMIYOR: bu depo yayinlanan bir surum listesi sunmuyor." }
    Write-KaanUiLog -Level "WARN" -Component "Updater" -Message $modeNote
    Write-KaanUiLog -Level "INFO" -Component "Updater" -Message "Guncellemek icin yerel klonda 'git pull' calistirip .\Start-KaanUtil.ps1 ile yeniden derleyin."
    return $false
}
