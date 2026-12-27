function Install-KaanApplication {
    <#
    .SYNOPSIS
        Winget paket yöneticisini kullanarak belirtilen uygulamayı sessizce kurar.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [Parameter(Mandatory = $true)]
        [string]$PackageId,

        [string]$Name = "",

        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    $displayName = if (-not [string]::IsNullOrWhiteSpace($Name)) { $Name } else { $PackageId }

    $upstreamManifest = Get-KaanUpstreamManifest -PackageId $PackageId
    if ($null -ne $upstreamManifest) {
        return (Install-KaanUpstreamTool -PackageId $PackageId -DryRun:$isDryRun)
    }

    Write-KaanUiLog -Level "INFO" -Component "Winget" -Message "Uygulama kurulumu başlatılıyor: $displayName ($PackageId)..."

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "Winget" -Message "[DryRun] Kurulum simüle edildi: $displayName ($PackageId)"
        return $true
    }

    # Winget binary tespiti
    $wingetExe = Get-KaanTrustedWingetPath

    if (-not $wingetExe) {
        Write-KaanUiLog -Level "ERROR" -Component "Winget" -Message "Sistemde winget.exe bulunamadı! Lütfen App Installer'ı güncelleyin."
        return $false
    }

    # "msstore:<UrunKimligi>" depo genelinde kullanilan bir sozlesmedir
    # (Install-WinUtilProgramWinget, ISO yuku, paket onbellegi ve rozet
    # guncelleyici bu oneki tanir). Burada soyulmazsa winget kimligi
    # "msstore:XP8..." olarak arar ve kurulum her zaman basarisiz olur.
    $resolvedId = $PackageId
    $wingetSource = "winget"
    if ($resolvedId.StartsWith("msstore:", [System.StringComparison]::OrdinalIgnoreCase)) {
        $resolvedId = $resolvedId.Substring("msstore:".Length)
        $wingetSource = "msstore"
    }

    # DEGISKEN ADI '$args' OLAMAZ - '$args' bir OTOMATIK DEGISKENDIR.
    #
    # Buraya yazilan deger, asagidaki scriptblock .GetNewClosure() ile kapatilsa
    # BILE kaybolur: scriptblock '& $installAction' ile CAGRILDIGINDA PowerShell
    # o cagri icin kendi BOS $args dizisini olusturur ve closure'daki degeri
    # GOLGELER. Olculdu (PS 5.1 ve 7):
    #     function T { $args='install --id Foo'; $sb={"[$args]"}.GetNewClosure(); & $sb }
    #     -> INSIDE=[]  Uzunluk=0
    #     (ayni test $cmdArgs adiyla -> INSIDE=[install --id Foo])
    #
    # Sonucu: winget.exe ARGUMANSIZ calisiyor, yardim metnini basiyor ve
    # CIKIS KODU 0 donuyor; asagidaki "-eq 0" kosulu tutuyor ve fonksiyon
    # "Kurulum basariyla tamamlandi" deyip $true donuyordu. Yani HICBIR PAKET
    # KURULMADAN her kurulum basarili sayiliyordu.
    $wingetArguments = "install --id `"$resolvedId`" --source $wingetSource --exact --silent --accept-package-agreements --accept-source-agreements --disable-interactivity"

    # winget kaynak katalogunu SQLite uzerinde tutar ve es zamanli yazmayi
    # DESTEKLEMEZ. Bu TUI yolu ile GUI runspace havuzu ayni anda calisabilir;
    # kilit olmadan iki cagri carpisip 0x8a15000f / 0x80071a90 hatasi verir.
    # Invoke-KaanWithWingetLock, Install-WinUtilProgramWinget ile AYNI
    # adlandirilmis mutex'i kullanir, boylece iki yol birbirini serilestirir.
    # Kilit yardimcisi YOKSA kurulum ENGELLENMEZ, kilitsiz (eski) davranisa
    # dusulur. Bu, yardimcinin kendi tasarim ilkesiyle ayni: serilestirme bir
    # iyilestirmedir, kurulum icin ON KOSUL degildir. Ayrica fonksiyonun tek
    # basina dot-source edildigi baglamlarda (sozlesme testleri) sert bagimlilik
    # olusturmaz.
    # 30 minutes: an IDE or office suite takes well over the former 5, and a timeout reports failure
    # for an install that is still going on
    $installAction = { Invoke-KaanElevatedProcess -FilePath $wingetExe -ArgumentList $wingetArguments -TimeoutSeconds 1800 }.GetNewClosure()
    $result = if (Get-Command Invoke-KaanWithWingetLock -ErrorAction SilentlyContinue) {
        Invoke-KaanWithWingetLock -Action $installAction
    } else {
        & $installAction
    }

    if ($result.ExitCode -eq 0 -or $result.ExitCode -eq 3010) {
        Write-KaanUiLog -Level "SUCCESS" -Component "Winget" -Message "Kurulum başarıyla tamamlandı: $displayName"
        return $true
    } elseif ($result.ExitCode -eq -1978335189) { # Zaten kurulu
        Write-KaanUiLog -Level "SUCCESS" -Component "Winget" -Message "Uygulama zaten sistemde kurulu: $displayName"
        return $true
    } else {
        Write-KaanUiLog -Level "ERROR" -Component "Winget" -Message "Kurulum başarısız oldu ($displayName, ExitCode: $($result.ExitCode)): $($result.StdErr)"
        return $false
    }
}
