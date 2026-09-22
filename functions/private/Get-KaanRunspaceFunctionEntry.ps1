function Get-KaanRunspaceFunctionEntry {
    <#
    .SYNOPSIS
        Arka plan runspace oturumuna aktarilacak fonksiyon girdilerini uretir.
    .DESCRIPTION
        TEK DOGRULUK KAYNAGI. Depoda IKI runspace baslaticisi vardir ve ikisi de
        ayni $sync.runspace yuvasini doldurur:
          - Initialize-WinUtilRunspacePool  (headless / -Config yolu)
          - Initialize-KaanRunspacePool     (GUI yolu, Add_ContentRendered)

        Bu ikisinin fonksiyon filtreleri SURUKLENMISTI ve sonucu olculdu:

          'winutil|WPF|Kaan' deseni            -> 351 fonksiyon
          '^(Install|Invoke|...)-Kaan' deseni  -> 237 fonksiyon
          FARK                                 -> 114 fonksiyon KAYIP

        Kaybedilenler arasinda arka plan islerinin dogrudan cagirdigi
        Set-WinUtilTweaksProgressIndicator, Invoke-WinUtilTweaks, Write-WinUtilLog,
        Invoke-WinUtilCurrentSystem, Install-WinUtilProgramWinget ve fiili whitelist'e
        girmeyen Kaan fonksiyonlari (Measure-KaanPingTarget, New-KaanResult,
        Restore-KaanStateSnapshot, Save-KaanDnsState) vardi.

        GUI yolunda havuzu ONCE Initialize-KaanRunspacePool kurdugu icin (satir 143
        yalnizca `if ($Config)` headless dalinda calisir) DAR filtre kazaniyordu.
        Invoke-WPFRunspace'in cagirdigi Initialize-WinUtilRunspacePool ise havuz
        zaten Opened oldugu icin ilk satirinda erken donuyor ve dogru kumeyi ASLA
        yuklemiyordu.

        Olculen calisma zamani sonucu (gercek RunspacePool ile):
            Invoke-KaanDummy                   -> KAAN-OK
            Set-WinUtilTweaksProgressIndicator -> "The term ... is not recognized"

        Yani GUI'de bir tweak calistirildiginda pipeline coker, hicbir tweak
        uygulanmaz ve hata yalnizca $sync.RunspaceErrors'a dusup GUI'de gorunmez.

        Filtreyi burada TEK yerde tutmak iki baslaticinin yeniden ayrismasini onler;
        tests/Test-KaanRunspaceFunctionSet.Mock.ps1 bunu ayrica kilitler.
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
