# @deprecated - Bu dosya aktif havuz baslaticilari tarafindan cagrilmayan eski bir koddur.
# Havuz oturum durumu New-WinUtilSessionState uzerinden tum fonksiyonlari eksiksiz aktarir.
function Get-KaanRunspaceFunctionEntry {
    <#
    .SYNOPSIS
        [DEPRECATED] Arka plan runspace oturumuna aktarilacak fonksiyon girdilerini uretir.
    .DESCRIPTION
        Fonksiyon girdilerinin filtresi. Havuzu acan TEK yol Initialize-WinUtilRunspacePool'dur
        (GUI: Start-WinUtilUserInterface ve Invoke-WPFRunspace; headless / -Config yolu:
        scripts\main.ps1); oturum durumunu New-WinUtilSessionState kurar. Initialize-KaanRunspacePool
        yalnizca bu baslaticiya yonlenen ince bir yonlendiricidir ve bu fonksiyonu cagirmaz.
        Su anda bu fonksiyonu cagiran bir havuz baslaticisi yoktur.

        Eskiden GUI yolunda havuzu Initialize-KaanRunspacePool dar bir filtreyle kuruyordu ve
        iki baslaticinin fonksiyon filtreleri SURUKLENMISTI; sonucu olculdu:

          'winutil|WPF|Kaan' deseni            -> 351 fonksiyon
          '^(Install|Invoke|...)-Kaan' deseni  -> 237 fonksiyon
          FARK                                 -> 114 fonksiyon KAYIP

        Kaybedilenler arasinda arka plan islerinin dogrudan cagirdigi
        Set-WinUtilTweaksProgressIndicator, Invoke-WinUtilTweaks, Write-WinUtilLog,
        Invoke-WinUtilCurrentSystem, Install-WinUtilProgramWinget ve fiili whitelist'e
        girmeyen Kaan fonksiyonlari (Measure-KaanPingTarget, New-KaanResult,
        Restore-KaanStateSnapshot, Save-KaanDnsState) vardi.

        Olculen calisma zamani sonucu (gercek RunspacePool ile):
            Invoke-KaanDummy                   -> KAAN-OK
            Set-WinUtilTweaksProgressIndicator -> "The term ... is not recognized"

        Yani dar bir kumeyle bir tweak calistirildiginda pipeline coker, hicbir tweak
        uygulanmaz ve hata yalnizca $sync.RunspaceErrors'a dusup GUI'de gorunmez.
        Bu fonksiyonun ada gore sectigi kume, New-WinUtilSessionState'in aktardigi kumeden
        (yerlesik olmayan TUM fonksiyonlar) dardir; ornegin Show-CustomDialog adi desene
        uymaz. Havuzun oturum durumu bu kumeye DARALTILMAMALIDIR.
    .OUTPUTS
        [System.Management.Automation.Runspaces.SessionStateFunctionEntry[]]
    #>
    [CmdletBinding()]
    param(
        # Aktarilamayan fonksiyonlarin adlarini toplar; cagiran taraf bunu loglar.
        [Parameter()]
        [System.Collections.Generic.List[string]]$SkippedFunctions
    )

    # DESEN GENIS OLMALIDIR. Kaan is akislari WinUtil yardimcilarini (ve tersi)
    # cagirir; iki aileden birini dislamak arka plan islerini "komut bulunamadi"
    # ile dusurur. Fiil bazli bir whitelist KULLANILMAZ - yeni bir fiil
    # (Measure-, New-, Restore-, Save-, Register-, Enable-...) eklendiginde
    # sessizce disarida kalir.
    $entries = New-Object System.Collections.Generic.List[System.Management.Automation.Runspaces.SessionStateFunctionEntry]

    foreach ($function in @(Get-ChildItem function:\ | Where-Object { $_.Name -imatch 'winutil|WPF|Kaan|SecureCore' })) {
        try {
            $definition = Get-Content "function:\$($function.Name)" -ErrorAction Stop
            $entries.Add((New-Object System.Management.Automation.Runspaces.SessionStateFunctionEntry -ArgumentList $function.Name, $definition))
        } catch {
            # Sessizce yutulamaz: aktarilamayan bir fonksiyon, arka plan islemi onu
            # cagirdiginda "terim taninmiyor" hatasina donusur ve sebebi gorunmez olur.
            if ($null -ne $SkippedFunctions) {
                $SkippedFunctions.Add(("{0} ({1})" -f $function.Name, $_.Exception.Message))
            }
        }
    }

    return $entries.ToArray()
}
