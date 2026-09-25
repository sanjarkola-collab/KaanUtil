function Write-KaanUiLog {
    <#
    .SYNOPSIS
        Kaan islemlerinin gunluk satirini oturum gunlugune ve renkli olarak konsola yazar.
    .DESCRIPTION
        Write-WinUtilLog'un Kaan yuzudur; tek bir gunluk yolu vardir. Satir, WinUtil'in
        zaman damgali oturum gunlugune (%LocalAppData%\winutil\logs\winutil_*.log) gider:
        Start-Transcript o dosyanin sahibiyken satir konsol uzerinden transkripte duser ve
        dosyaya ayrica Add-Content yapilmaz (paylasim ihlali verir).

        ERROR satiri bir is (job) calisani icinde yazildiginda o isin hata sayacina eklenir;
        boylece hata bildirip $false donduren bir adim isi "tamamlandi" isaretiyle bitiremez.

        Konsol rengi seviyeye gore: SUCCESS yesil, WARN sari, ERROR kirmizi, DEBUG gri.
    .PARAMETER Message
        Gunluk metni.
    .PARAMETER Level
        INFO, SUCCESS, WARN, ERROR veya DEBUG. DEBUG yalniz yerel derlemelerde yazilir.
    .PARAMETER Component
        Satiri ureten bilesen.
    #>
    param(
        [Parameter(Mandatory = $true)]
        [string]$Message,

        [ValidateSet("INFO", "SUCCESS", "WARN", "ERROR", "DEBUG")]
        [string]$Level = "INFO",

        [string]$Component = "KaanUtil"
    )

    Write-WinUtilLog -Message $Message -Level $Level -Component $Component -Echo
}
