@echo off
rem ============================================================================
rem  KAAN WINDOWS TOOLBOX & SECURITY SUITE (KAANUTIL) - SERTLESTIRILMIS BASLATICI
rem
rem  KODLAMA: Bu dosya ASCII kalmali ve BOM ICERMEMELIDIR. cmd.exe toplu is
rem  dosyalarini bayt bayt okur; UTF-8 cok baytli bir karakter dosya konumunu
rem  kaydirip ayristirmayi ortasindan bozar. Duzgun Turkce metin PowerShell
rem  tarafinda uretilir - orada konsol API'si Unicode'u dogru isler.
rem
rem  Otomasyon (menu ATLANIR):
rem    KaanUtil-Baslat.cmd -DryRun
rem    KaanUtil-Baslat.cmd -Gui -Offline
rem    KaanUtil-Baslat.cmd -Terminal
rem    KaanUtil-Baslat.cmd -Preset Normal -ApplyAll
rem    KaanUtil-Baslat.cmd -DryRun -ApplyAll
rem    KaanUtil-Baslat.cmd -QuickTweak -DryRun
rem    KaanUtil-Baslat.cmd -CrysisDaye -DryRun
rem  Hizli komuttan (ilk arguman) SONRAKI her arguman hedefe aynen iletilir;
rem  hedefin tanimlamadigi bir arguman 4 ile reddedilir, sessizce dusmez.
rem
rem  Cikis kodlari (otomasyon/CI icin):
rem    0  temiz
rem    1  genel / onkosul hatasi
rem    4  gecersiz arguman
rem    Diger kodlar KaanUtil'den aynen aktarilir (2 secim yok, 3 derleme hatasi,
rem    1223 UAC iptal, 740 yukseltme basarisiz).
rem
rem  Ortam degiskenleri:
rem    KAANUTIL_PS5=1   -> PowerShell 7 yerine Windows PowerShell 5.1 kullan
rem    KAANUTIL_LOG=0   -> baslatici logunu kapat (varsayilan: acik)
rem ============================================================================

rem ============================================================================
rem  ADIM 1: Argumanlar GECIKMELI GENISLETME KAPALIYKEN yakalanir.
rem  EnableDelayedExpansion acikken "%*" icindeki !...! blogu YUTULUR:
rem  "-A=b!c!d" => "-A=bd" (sessiz veri kaybi). Once ham deger alinir.
rem ============================================================================
setlocal EnableExtensions DisableDelayedExpansion

rem Miras alinan SystemRoot/ProgramData/ProgramFiles/ComSpec degerleri guvenilir
rem degildir. __APPDIR__, komut uzantilari acikken CALISAN cmd.exe'nin dizinini
rem verir; ayni adli miras ortam degiskeni once temizlenmezse bu dinamik degeri
rem golgeler. Ilk PowerShell cagrisindan ONCE tum makine kokleri buradan kurulur.
set "__APPDIR__="
set "CMDAPPDIR=%__APPDIR__%"
call :INIT_TRUSTED_ENV "%CMDAPPDIR%"
if errorlevel 1 goto :EARLY_ENV_FATAL
goto :TRUSTED_ENV_READY

:EARLY_ENV_FATAL
echo.
echo   [HATA] Guvenilir Windows calisma ortami kurulamadi.
echo   [SEBEP] %ENV_INIT_ERROR%
echo   [BILGI] Baslatici hicbir PowerShell kodu calistirmadan durduruldu.
echo.
exit /b 1

:TRUSTED_ENV_READY
rem BETIK YOLLARI SHIFT'TEN ONCE YAKALANIR (olculdu): ciplak 'shift' %0'i da
rem kaydirir, yani arguman dongusunden SONRA "%~dp0" artik betigin dizinini degil
rem CALISMA DIZININI verir. Argumanla cagrildiginda launcher Start-KaanUtil.ps1'i
rem yanlis dizinde arayip "bulunamadi" ile cikiyordu.
set "LAUNCHER_DIR=%~dp0"
set "PS1=%~dp0Start-KaanUtil.ps1"
set "PS1_FALLBACK=%~dp0output\KaanUtil.ps1"

rem Bu betigin tam yolu ve CAGIRANIN calisma dizini de BURADA yakalanir: ilki shift'ten, ikisi
rem de pushd'den (asagida %CD%'yi baslatici dizinine cevirir) ve EnableDelayedExpansion'dan
rem ONCE olmali. Delayed expansion aciksa 'set "X=%~f0"' yoldaki '!' karakterini YUTAR
rem (LAUNCHER_DIR ile ayni sinif). REQUIRE_ADMIN bunlari yukseltilmis surece aktarir.
rem KAANUTIL_CALLER_CWD gercek bir ortam degiskenidir ve hedef betiklere de gecer: gorece
rem bir -Config yolu launcher klasorune (pushd sonrasi calisma dizini) degil cagiranin
rem klasorune gore cozulur (scripts\start.ps1, Resolve-WinUtilLaunchPath).
set "SELF_CMD=%~f0"
set "KAANUTIL_CALLER_CWD=%CD%"

rem %* bir SET satirina genisletilmez: dis tirnaklar SET'in tirnagini kapatip
rem &, | veya > karakterlerini ikinci bir CMD komutuna donusturebilir. Argumanlar
rem delayed expansion kapaliyken tek tek %~1 ile yakalanir, sonra SHIFT edilir.
set "KAANUTIL_ARG_COUNT=0"
set "FIRSTARG="
:CAPTURE_CLI_ARG
if not "%~1"=="" goto :CAPTURE_CLI_TAKE
rem Bos arguman (""): %~1 bos arguman ile arguman SONU ayirt edilemez. Arkasinda dolu bir
rem arguman varsa bu bir bitis SAYILMAZ (eskiden '"" -DryRun' sessizce atlanip menu aciliyordu);
rem reddedilir. En sondaki bos arguman zararsizdir ve dusurulur.
if "%~2%~3%~4%~5%~6%~7%~8%~9"=="" goto :CAPTURE_CLI_DONE
echo   [HATA] Bos arguman kabul edilmez: bir arguman yalnizca tirnak cifti.
exit /b 4
:CAPTURE_CLI_TAKE
set /a KAANUTIL_ARG_COUNT+=1
if %KAANUTIL_ARG_COUNT% GTR 64 goto :TOO_MANY_CLI_ARGS
set "KAANUTIL_ARG_%KAANUTIL_ARG_COUNT%=%~1"
if %KAANUTIL_ARG_COUNT% EQU 1 set "FIRSTARG=%~1"
shift
goto :CAPTURE_CLI_ARG
:TOO_MANY_CLI_ARGS
echo   [HATA] En fazla 64 komut satiri argumani kabul edilir.
exit /b 4
:CAPTURE_CLI_DONE
if %KAANUTIL_ARG_COUNT% GTR 0 set "CLI_MODE=1"

rem Betik dizini '!' icerebilir; yollar yukarida delayed expansion ACILMADAN
rem yakalandi, boylece !DEGISKEN! ile acildiginda unlem yeniden taranmaz.
setlocal EnableDelayedExpansion

rem ============================================================================
rem  NOBETCI: GECIKMELI GENISLETME GERCEKTEN ACILDI MI?
rem  'setlocal EnableDelayedExpansion' komut uzantilari kapali bir kabukta
rem  (orn. 'cmd /e:off') SESSIZCE ETKISIZ KALIR. O durumda :RUN satiri literal
rem  "!PSEXE!" adli bir program arar, PS1 HIC calismaz ve cikis kodu son
rem  komuttan gelir - otomasyon "basarili" sanir. Sessiz bozulmayi gurultulu
rem  bir redde cevirmek icin kapi.
rem ============================================================================
set "_DX=ok"
if not "!_DX!"=="ok" (
    echo.
    echo   [HATA] Gecikmeli genisletme etkinlestirilemedi.
    echo   [SEBEP] Bu kabukta komut uzantilari kapali gorunuyor ^(orn. cmd /e:off^).
    echo   [BILGI] Betik bu durumda PowerShell'i HIC calistiramaz; sessizce yanlis
    echo           is yapmamak icin durduruldu.
    echo   [COZUM] Normal bir komut isteminden ya da dosyaya cift tiklayarak calistirin.
    echo.
    exit /b 1
)
set "_DX="

title KaanUtil Pro - Baslatici
set "SEP=----------------------------------------------------------------"

rem UTF-8 KOD SAYFASI. Bu satir olmadan PowerShell tarafinin urettigi Turkce
rem metin (s, g, i, u, o, c) konsolda bozuk gorunuyordu. chcp, PATH'ten degil
rem :INIT_TRUSTED_ENV'in dogruladigi fiziksel System32'den cagrilir. Konsol
rem yoksa (yonlendirilmis cikti) sessizce atlanir.
"%SYS%\chcp.com" 65001 >nul 2>&1

rem VT100 / ANSI RENKLERI: cmd.exe (Windows 10 1511+) kendi ciktisi icin VT
rem islemesini kendisi acar; PowerShell konaklari da kendi ciktilari icin acar.
rem Baslatici bu yuzden HKCU\Console\VirtualTerminalLevel YAZMAZ: kalici bir
rem kullanici kayit defteri degisikligiydi ve -DryRun bilinmeden once calisiyordu.

set "ESC="
for /f "delims=" %%E in ('"%PS51%" -NoProfile -NoLogo -Command "[char]27" 2^>nul') do set "ESC=%%E"

rem Depo disina cikarilmis tek dosya dagitimda Start-KaanUtil.ps1 bulunmaz.
if not exist "!PS1!" set "PS1=!PS1_FALLBACK!"
if not exist "!PS1!" (
    echo.
    echo   [HATA] KaanUtil baslatici betigi bulunamadi.
    echo          Beklenen: !LAUNCHER_DIR!Start-KaanUtil.ps1
    echo          veya    : !PS1_FALLBACK!
    echo.
    if not defined CLI_MODE pause
    exit /b 1
)

rem TASINABILIRLIK: 'cd /d' UNC yollarinda ("\\sunucu\pay") CALISMAZ. 'pushd' UNC
rem yolu icin gecici surucu harfi baglar, 'popd' onu geri birakir. Bu yuzden
rem pushd'den SONRAKI HER CIKIS YOLUNDA popd cagrilir - aksi halde gecici surucu
rem SIZAR ve oturum boyunca asili kalir.
pushd "!LAUNCHER_DIR!" 2>nul || (
    echo.
    echo   [HATA] Calisma dizini ayarlanamadi: !LAUNCHER_DIR!
    echo   [BILGI] Ag paylasimi kullaniyorsaniz erisim iznini kontrol edin.
    echo.
    if not defined CLI_MODE pause
    exit /b 1
)

set "LOGDIR="
if defined LocalAppData set "LOGDIR=!LocalAppData!\KaanUtil\Logs"

rem ============================================================================
rem  PowerShell secimi: once imzali NATIVE pwsh (PS7), yoksa Windows PowerShell 5.1
rem  5.1'e sabitlemek icin:  set KAANUTIL_PS5=1
rem ============================================================================
set "PSEXE="
set "PSLABEL="
if "%KAANUTIL_PS5%"=="1" goto :PS_FALLBACK

rem PATH/WindowsApps adayi KULLANILMAZ: kullanici-yazilabilir PATH sahte pwsh.exe
rem calistirabilir. 64 bit sistemde ProgramW6432 native dizindir. Aday, sabit
rem PS5.1 ile Microsoft Authenticode imzasi dogrulanmadan ASLA calistirilmaz.
set "PWSH_CANDIDATE="
if defined ProgramW6432 if exist "!ProgramW6432!\PowerShell\7\pwsh.exe" set "PWSH_CANDIDATE=!ProgramW6432!\PowerShell\7\pwsh.exe"
if not defined ProgramW6432 if defined ProgramFiles if exist "!ProgramFiles!\PowerShell\7\pwsh.exe" set "PWSH_CANDIDATE=!ProgramFiles!\PowerShell\7\pwsh.exe"
if defined PWSH_CANDIDATE call :VERIFY_PWSH_SIGNATURE
set "PWSH_CANDIDATE="

rem Imzali aday eski bir pwsh 6.x ise sessizce 5.1'e dusulur.
if defined PSEXE (
    set "PSMAJOR="
    for /f "delims=" %%V in ('""!PSEXE!" -NoProfile -NoLogo -Command "$PSVersionTable.PSVersion.Major" 2^>nul"') do set "PSMAJOR=%%V"
    call :CHECK_PSMAJOR
)

if defined PSEXE set "PSLABEL=PowerShell 7+"
if defined PSEXE goto :PS_SECILDI

:PS_FALLBACK
set "PSEXE=%PS51%"
set "PSLABEL=Windows PowerShell 5.1"
if not exist "!PSEXE!" (
    echo.
    echo   [HATA] Sistemde calistirilabilir bir PowerShell bulunamadi.
    echo          Beklenen: %PS51%
    echo.
    if not defined CLI_MODE pause
    popd
    exit /b 1
)
:PS_SECILDI

call :LOG "BASLADI  host=!PSLABEL!"

rem --- Arguman verildiyse dogrudan calistir (menu atlanir) ---
rem CIKIS KODU AKTARIMI: '%RC%' BURADA KULLANILAMAZ. CMD bir 'if (...)' blogunun
rem TAMAMINI tek seferde ayristirir; %RC% o anda, yani 'call :RUN' HENUZ
rem CALISMADAN genisletilir ve satir ciplak 'exit /b' haline gelir - otomasyon
rem hatalari HIC gorulmezdi. '!RC!' de cozmez: endlocal calistiktan SONRA RC
rem mevcut degildir. FOR degiskeni endlocal'i asarak yasar.
if not "!FIRSTARG!"=="" (
    call :CHECK_FAST_PATH
    if not defined FAST_PATH_HANDLED call :RUN
    call :LOG "BITTI    rc=!RC!"
    rem UAC ile acilan yonetici penceresi (KAANUTIL_ELEVATED_CHILD) sonucu okunmadan
    rem kapanmasin. UAC bir insan gerektirir; otomasyon zaten yonetici kabugundan
    rem calisir ve bu dala hic girmez.
    if "!KAANUTIL_ELEVATED_CHILD!"=="1" (
        echo.
        echo   Pencereyi kapatmak icin bir tusa basin...
        pause >nul
    )
    popd
    rem NOBETCI: 'for %%R in (!RC!)' BOS kumede HIC calismaz ve akis asagidaki
    rem :MAIN etiketine DUSER - otomasyon cagrisinda menu acilip surec girdi
    rem bekleyerek asili kalirdi. RC her zaman sayisal olmali.
    if not defined RC set "RC=1"
    for %%R in (!RC!) do (endlocal & endlocal & exit /b %%R)
)
goto :MAIN

rem ============================================================================
rem  HIZLI HIZMET KOMUTLARI (FAST-PATH ACTIONS)
rem ============================================================================
:CHECK_FAST_PATH
if /i "!FIRSTARG!"=="-CrysisDaye" goto :FAST_CRYSISDAYE
if /i "!FIRSTARG!"=="-CrysisDayi" goto :FAST_CRYSISDAYI
if /i "!FIRSTARG!"=="-InstallApps" goto :FAST_INSTALLAPPS
if /i "!FIRSTARG!"=="-Verify" goto :FAST_VERIFY
if /i "!FIRSTARG!"=="-Build" goto :FAST_BUILD
if /i "!FIRSTARG!"=="-QuickTweak" goto :FAST_QUICKTWEAK
if /i "!FIRSTARG!"=="-CpuParking" goto :FAST_CPUPARKING
if /i "!FIRSTARG!"=="-MemoryPurge" goto :FAST_MEMORYPURGE
if /i "!FIRSTARG!"=="-UpdateDNS" goto :FAST_UPDATEDNS
if /i "!FIRSTARG!"=="-DPIBypass" goto :FAST_DPIBYPASS
if /i "!FIRSTARG!"=="-StealerScan" goto :FAST_STEALERSCAN
if /i "!FIRSTARG!"=="-PersistenceScan" goto :FAST_PERSISTENCESCAN
if /i "!FIRSTARG!"=="-SecurityDashboard" goto :FAST_SECURITYDASHBOARD
if /i "!FIRSTARG!"=="-RestorePoint" goto :FAST_RESTOREPOINT
if /i "!FIRSTARG!"=="-DiagReport" goto :FAST_DIAGREPORT
if /i "!FIRSTARG!"=="-Help" goto :FAST_HELP
if /i "!FIRSTARG!"=="-h" goto :FAST_HELP
if /i "!FIRSTARG!"=="-?" goto :FAST_HELP
if /i "!FIRSTARG!"=="/?" goto :FAST_HELP
goto :eof

:FAST_CRYSISDAYE
call :REQUIRE_ADMIN "-CrysisDaye"
if errorlevel 1 goto :ELEV_HANDLED
echo.
if defined ESC (echo !ESC![36m   [FAST-PATH]!ESC![0m CrysisDaye moduler sistem ve ag sertlestirmesi calistiriliyor...) else (echo   [FAST-PATH] CrysisDaye moduler sistem ve ag sertlestirmesi calistiriliyor...)
echo.
set "KAANUTIL_FWD_ACTION=CrysisDaye"
goto :FAST_FORWARD

rem Menu [4] buraya gelir. Kendi belirteci (-CrysisDayi) vardir: yonetici olmayan menu
rem REQUIRE_ADMIN ile bu belirteci yukseltilmis cocuga verir; -CrysisDaye verseydi cocuk
rem yine CrysisDaye.ps1'e giderdi. -CrysisDaye komutu tum anahtarlariyla CrysisDaye.ps1'de kalir.
:FAST_CRYSISDAYI
call :REQUIRE_ADMIN "-CrysisDayi"
if errorlevel 1 goto :ELEV_HANDLED
echo.
if defined ESC (echo !ESC![36m   [FAST-PATH]!ESC![0m CrysisDayi moduler optimizasyon ve guvenlik paketi calistiriliyor...) else (echo   [FAST-PATH] CrysisDayi moduler optimizasyon ve guvenlik paketi calistiriliyor...)
echo.
set "KAANUTIL_FWD_ACTION=CrysisDaye"
goto :FAST_FORWARD

:FAST_VERIFY
echo.
if defined ESC (echo !ESC![36m   [FAST-PATH]!ESC![0m Kod, JSON ve XAML butunluk taramasi calistiriliyor...) else (echo   [FAST-PATH] Kod, JSON ve XAML butunluk taramasi calistiriliyor...)
echo.
if not exist "!LAUNCHER_DIR!Test-KaanIntegrity.ps1" (
    echo   [HATA] Test-KaanIntegrity.ps1 bulunamadi.
    set "RC=1"
    goto :FAST_DONE
)
"!PSEXE!" -NoProfile -NoLogo -ExecutionPolicy Bypass -File "!LAUNCHER_DIR!Test-KaanIntegrity.ps1" >nul
set "RC=!ERRORLEVEL!"
if "!RC!"=="0" (echo   [TAMAM] Butunluk taramasi temiz.) else (echo   [HATA] Butunluk taramasi hata buldu. Ayrinti: powershell -File Test-KaanIntegrity.ps1)
goto :FAST_DONE

:FAST_BUILD
echo.
if defined ESC (echo !ESC![36m   [FAST-PATH]!ESC![0m KaanUtil derlemesi baslatiliyor ^(Compile.ps1^)...) else (echo   [FAST-PATH] KaanUtil derlemesi baslatiliyor ^(Compile.ps1^)...)
echo.
"!PSEXE!" -NoProfile -NoLogo -ExecutionPolicy Bypass -File "!LAUNCHER_DIR!Compile.ps1"
set "RC=!ERRORLEVEL!"
goto :FAST_DONE

:FAST_QUICKTWEAK
call :REQUIRE_ADMIN "-QuickTweak"
if errorlevel 1 goto :ELEV_HANDLED
echo.
if defined ESC (echo !ESC![36m   [FAST-PATH]!ESC![0m Onerilen sistem ve oyun ayarlari uygulaniyor ^(Gaming hazir ayari^)...) else (echo   [FAST-PATH] Onerilen sistem ve oyun ayarlari uygulaniyor ^(Gaming hazir ayari^)...)
echo.
set "KAANUTIL_FWD_ACTION=QuickTweak"
goto :FAST_FORWARD

:FAST_INSTALLAPPS
call :REQUIRE_ADMIN "-InstallApps"
if errorlevel 1 goto :ELEV_HANDLED
echo.
if defined ESC (echo !ESC![36m   [FAST-PATH]!ESC![0m KaanUtil uygulama kurulum yoneticisi aciliyor...) else (echo   [FAST-PATH] KaanUtil uygulama kurulum yoneticisi aciliyor...)
echo.
set "KAANUTIL_FWD_ACTION=InstallApps"
goto :FAST_FORWARD

:FAST_CPUPARKING
call :REQUIRE_ADMIN "-CpuParking"
if errorlevel 1 goto :ELEV_HANDLED
echo.
if defined ESC (echo !ESC![36m   [FAST-PATH]!ESC![0m CPU Core Unparking ve gecikme optimizasyonu calistiriliyor...) else (echo   [FAST-PATH] CPU Core Unparking ve gecikme optimizasyonu calistiriliyor...)
echo.
set "KAANUTIL_FWD_ACTION=CpuParking"
goto :FAST_FORWARD

:FAST_MEMORYPURGE
call :REQUIRE_ADMIN "-MemoryPurge"
if errorlevel 1 goto :ELEV_HANDLED
echo.
if defined ESC (echo !ESC![36m   [FAST-PATH]!ESC![0m RAM ve calisma seti onbellegi temizleniyor...) else (echo   [FAST-PATH] RAM ve calisma seti onbellegi temizleniyor...)
echo.
set "KAANUTIL_FWD_ACTION=MemoryPurge"
goto :FAST_FORWARD

:FAST_UPDATEDNS
call :REQUIRE_ADMIN "-UpdateDNS"
if errorlevel 1 goto :ELEV_HANDLED
echo.
if defined ESC (echo !ESC![36m   [FAST-PATH]!ESC![0m Kanonik NextDNS ^(ID: 23eaec^) DoH ayarlaniyor...) else (echo   [FAST-PATH] Kanonik NextDNS ^(ID: 23eaec^) DoH ayarlaniyor...)
echo.
set "KAANUTIL_FWD_ACTION=UpdateDNS"
goto :FAST_FORWARD

:FAST_DPIBYPASS
call :REQUIRE_ADMIN "-DPIBypass"
if errorlevel 1 goto :ELEV_HANDLED
echo.
if defined ESC (echo !ESC![36m   [FAST-PATH]!ESC![0m DPI atlatma servisi kuruluyor ve baslatiliyor...) else (echo   [FAST-PATH] DPI atlatma servisi kuruluyor ve baslatiliyor...)
echo.
set "KAANUTIL_FWD_ACTION=DPIBypass"
goto :FAST_FORWARD

:FAST_STEALERSCAN
call :REQUIRE_ADMIN "-StealerScan"
if errorlevel 1 goto :ELEV_HANDLED
echo.
if defined ESC (echo !ESC![36m   [FAST-PATH]!ESC![0m Bellek ici stealer ve canary taramasi baslatiliyor...) else (echo   [FAST-PATH] Bellek ici stealer ve canary taramasi baslatiliyor...)
echo.
set "KAANUTIL_FWD_ACTION=StealerScan"
goto :FAST_FORWARD

:FAST_PERSISTENCESCAN
call :REQUIRE_ADMIN "-PersistenceScan"
if errorlevel 1 goto :ELEV_HANDLED
echo.
if defined ESC (echo !ESC![36m   [FAST-PATH]!ESC![0m Kalicilik ^(persistence^) ve autorun taramasi baslatiliyor...) else (echo   [FAST-PATH] Kalicilik ^(persistence^) ve autorun taramasi baslatiliyor...)
echo.
set "KAANUTIL_FWD_ACTION=PersistenceScan"
goto :FAST_FORWARD

:FAST_SECURITYDASHBOARD
call :REQUIRE_ADMIN "-SecurityDashboard"
if errorlevel 1 goto :ELEV_HANDLED
echo.
if defined ESC (echo !ESC![36m   [FAST-PATH]!ESC![0m Guvenlik gosterge tablosu ve durus puani aliniyor...) else (echo   [FAST-PATH] Guvenlik gosterge tablosu ve durus puani aliniyor...)
echo.
set "KAANUTIL_FWD_ACTION=SecurityDashboard"
goto :FAST_FORWARD

:FAST_RESTOREPOINT
call :REQUIRE_ADMIN "-RestorePoint"
if errorlevel 1 goto :ELEV_HANDLED
echo.
if defined ESC (echo !ESC![36m   [FAST-PATH]!ESC![0m Windows Sistem Geri Yukleme Noktasi olusturuluyor...) else (echo   [FAST-PATH] Windows Sistem Geri Yukleme Noktasi olusturuluyor...)
echo.
set "KAANUTIL_FWD_ACTION=RestorePoint"
goto :FAST_FORWARD

:FAST_DIAGREPORT
call :REQUIRE_ADMIN "-DiagReport"
if errorlevel 1 goto :ELEV_HANDLED
echo.
if defined ESC (echo !ESC![36m   [FAST-PATH]!ESC![0m Kapsamli sistem tani raporu olusturuluyor...) else (echo   [FAST-PATH] Kapsamli sistem tani raporu olusturuluyor...)
echo.
set "KAANUTIL_FWD_ACTION=DiagReport"
goto :FAST_FORWARD

rem ----------------------------------------------------------------------------
rem  Hizli komut -> derlenmis KaanUtil '-Action <ad>' + ilk argumandan sonraki
rem  HER arguman (orn. -QuickTweak -DryRun -> -Action QuickTweak -DryRun).
rem  Derlenmis betik (scripts\start.ps1) KaanUtil'in tamamen yonetici olarak
rem  calismasini ister; yukaridaki REQUIRE_ADMIN ayni UAC'yi burada, bir kez sorar.
rem ----------------------------------------------------------------------------
:FAST_FORWARD
set "KAANUTIL_SCRIPT_PATH=!PS1!"
set "KAANUTIL_ARG_START=2"
call :BIND_AND_RUN
goto :FAST_DONE

:FAST_DONE
set "FAST_PATH_HANDLED=1"
goto :eof

:FAST_HELP
echo.
call :HEADER "YARDIM VE KOMUT SATIRI KULLANIMI"
echo.
echo   KULLANIM:
echo     KaanUtil-Baslat.cmd [secenekler]
echo.
echo   STANDART KIPLER:
echo     -Gui                 Grafik arayuzu baslatir ^(WPF Modern UI^)
echo     -Terminal            Konsol panosunu ^(TUI^) baslatir
echo     -Silent              Sessiz otomasyon modu ^(soru sormadan arka planda uygular^)
echo     -DryRun              Sistemi degistirmeden simule eder ^(guvenli test^)
echo     -Offline             Internet olmadan calisir; ag denemesi yapilmaz
echo     -Preset ^<ad^>         config\preset.json'daki hazir ayari penceresiz uygular
echo     -Config ^<dosya^>      Disa aktarilmis secim dosyasini penceresiz uygular
echo     -ImportConfig ^<yol^>  Config ile ayni; yapilandirma dosyasini ice aktarir
echo     -ExportConfig ^<yol^>  Secili yapilandirmayi JSON dosyasina aktarir
echo     -OnlyApps ^<a,b^>      Yalniz bu uygulamalari kurar ^(katalog anahtari veya winget kimligi^)
echo     -ApplyAll            Onerilen paketi uygular
echo     -Undo                Onerilen paketin kayitli kisimlarini geri alir
echo     -Unattended          Soru sormaz ^(yalniz penceresiz calismalarda^)
echo.
echo   HIZLI HIZMET KOMUTLARI ^(ilk arguman olmali; sonrakiler aynen iletilir^):
echo     -CrysisDaye          CrysisDaye sistem ve ag sertlestirmesini uygular
echo     -CrysisDayi          CrysisDayi moduler paketini uygular ^(menu secenegi 4^)
echo     -InstallApps         Uygulama kurulum yoneticisini acar ^(menu secenegi 5^)
echo     -QuickTweak          Onerilen sistem ve oyun ayarlarini ^(Gaming^) uygular
echo     -CpuParking          CPU Core Unparking ve gecikme optimizasyonu yapar
echo     -MemoryPurge         RAM ve calisma seti onbellegini guvenle temizler
echo     -UpdateDNS           Kanonik NextDNS ^(23eaec^) DoH profilini kurar
echo     -DPIBypass           GoodbyeDPI sansur atlatma servisini kurar
echo     -StealerScan         Bellek ici stealer ve canary taramasi yapar
echo     -PersistenceScan     Kalicilik ve WMI olay aboneliklerini denetler
echo     -SecurityDashboard   Guvenlik durus tablosunu ve 0-100 puanini gosterir
echo     -RestorePoint        Windows Sistem Geri Yukleme Noktasi olusturur
echo     -DiagReport          Masaustune detayli HTML sistem raporu uretir
echo     -Verify              Test-KaanIntegrity.ps1 butunluk taramasini calistirir
echo     -Build               Compile.ps1 ile output\KaanUtil.ps1 paketini derler
echo     -Help, -?            Bu yardim ekranini goruntuler
echo.
echo   ORNEK:
echo     KaanUtil-Baslat.cmd -Silent -Preset Gaming
echo     KaanUtil-Baslat.cmd -ExportConfig "C:\Yedek\ayarlarim.json"
echo     KaanUtil-Baslat.cmd -ImportConfig "C:\Yedek\ayarlarim.json" -Silent
echo     KaanUtil-Baslat.cmd -QuickTweak -DryRun
echo     KaanUtil-Baslat.cmd -CrysisDaye -DryRun
echo.
echo   ORTAM DEGISKENLERI:
echo     set KAANUTIL_PS5=1   Windows PowerShell 5.1'e zorlar
echo     set KAANUTIL_LOG=0   Baslatici gunlugunu devre disi birakir
echo.
set "RC=0"
goto :FAST_DONE

:REQUIRE_ADMIN
rem Cikis: 0 = zaten yonetici, cagiran devam eder. 1 = islem yonetici penceresinde
rem YAPILDI ya da yapilamadi; sonuc ELEV_RC'dedir ve cagiran ':ELEV_HANDLED'e gider.
rem Burada popd YAPILMAZ ve betik DURDURULMAZ: temizlik tek yerde, cagiranin
rem cikisinda yapilir (pushd/popd dengesi).
rem YUKSELTILMIS COCUK TEKRAR YUKSELTMEZ. Yonetici testi basarisiz olsa bile (ornegin Server
rem hizmeti kapaliyken 'net session' yoneticide de basarisiz olur) cocuk yeniden UAC istemez:
rem aksi halde her yukseltilmis cocuk bir yenisini acar ve UAC dongusu olusur.
if "%KAANUTIL_ELEVATED_CHILD%"=="1" (
    call :ADMIN_PROBE
    if errorlevel 1 call :LOG "UYARI yukseltilmis cocukta yonetici testi basarisiz; yeniden yukseltilmiyor"
    exit /b 0
)
call :ADMIN_PROBE
if not errorlevel 1 exit /b 0
if "%KAANUTIL_NO_ELEVATE%"=="1" exit /b 0
echo.
if defined ESC (echo !ESC![33m   [BILGI] Bu islem yonetici haklari gerektirir. UAC ile yukseltiliyor...!ESC![0m) else (echo   [BILGI] Bu islem yonetici haklari gerektirir. UAC ile yukseltiliyor...)
rem KOMUT SATIRINDAN gelindiyse TUM argumanlar (KAANUTIL_ARG_1..N) aktarilir; onceki surum
rem yalniz ilkini aktariyordu ("-QuickTweak -DryRun" yonetici penceresinde GERCEK calisiyordu).
rem Menuden gelindiyse yalniz hizli komutun kendisi (%~1) aktarilir.
set "ELEV_ARG=%~1"
set "ELEV_FROM_CLI="
if defined CLI_MODE set "ELEV_FROM_CLI=1"

rem CALISMA DIZINI ACIKCA DISA AKTARILIR - '%CD%' ALT SURECE GECMEZ.
rem '%CD%' cmd.exe'nin DINAMIK sozde degiskenidir; gercek bir ortam degiskeni
rem DEGILDIR ve cocuk sureclere miras kalmaz. PowerShell tarafinda $env:CD
rem bu yuzden NULL gelir ve Start-Process -WorkingDirectory PATLARDI.
rem KAANUTIL_CALLER_CWD (cagiranin dizini) ve SELF_CMD betigin basinda, pushd'den ve delayed
rem expansion'dan ONCE yakalanir; burada yeniden okunsalar launcher dizinini verir
rem ve yoldaki '!' karakteri yutulurdu. Temizlenmezler: menuden ikinci yukseltme gerekir.

rem YUKSELTMENIN SONUCU BEKLENIR VE AKTARILIR. Yonetici cmd.exe '/d /s /c' ile
rem acilir, KAANUTIL_ELEVATED_CHILD=1 ile bu betigi ayni argumanlarla calistirir ve
rem sonucu gosterdikten sonra kapanir; buradaki -Wait onun cikis kodunu alir.
rem Onceki surum beklemeden 'exit 0' yapiyordu: sonuc kayboluyor ve cagiranin
rem cmd penceresi kapaniyordu. Kodlar: 1223 UAC iptal, 740 yukseltme basarisiz,
rem 4 argument guvenle aktarilamiyor (", %% veya ^ iceriyor); diger her kod
rem yonetici penceresindeki islemin kendi sonucudur.
"!PS51!" -NoProfile -NoLogo -ExecutionPolicy Bypass -Command "$q=[char]34;$cmdPath=$env:SELF_CMD;$workDir=$env:KAANUTIL_CALLER_CWD;if([string]::IsNullOrWhiteSpace($workDir) -or -not (Test-Path -LiteralPath $workDir)){$workDir=Split-Path -Parent $cmdPath};$values=New-Object System.Collections.Generic.List[string];if($env:ELEV_FROM_CLI -eq '1'){$n=[int]$env:KAANUTIL_ARG_COUNT;for($i=1;$i -le $n;$i++){$values.Add([Environment]::GetEnvironmentVariable('KAANUTIL_ARG_'+$i))}}elseif(-not [string]::IsNullOrWhiteSpace($env:ELEV_ARG)){$values.Add($env:ELEV_ARG)};foreach($v in @($values)+@($cmdPath)){if($v -match '[\x22\x25\x5E\r\n]'){[Console]::Error.WriteLine('Yukseltmede guvenle aktarilamayan karakter: '+$v);exit 4}};$quoted=@($values | ForEach-Object { $q+$_+$q });$line='/d /s /c '+$q+'set '+$q+'KAANUTIL_ELEVATED_CHILD=1'+$q+' & call '+$q+$cmdPath+$q+' '+($quoted -join ' ')+$q;try{$p=Start-Process -FilePath $env:ComSpec -ArgumentList $line -Verb RunAs -WorkingDirectory $workDir -Wait -PassThru -ErrorAction Stop;exit $p.ExitCode}catch{$w=$_.Exception;$cancelled=$false;while($null -ne $w){if($w -is [ComponentModel.Win32Exception] -and $w.NativeErrorCode -eq 1223){$cancelled=$true};$w=$w.InnerException};if($cancelled){exit 1223};[Console]::Error.WriteLine($_.Exception.Message);exit 740}"
rem ERRORLEVEL ILK SATIRDA YAKALANIR. 'set "VAR="' komutu ERRORLEVEL'i SIFIRLAR
rem (olculdu: cmd /c exit 7 -> araya set girince !ERRORLEVEL! 0 okunur). Temizlik
rem satirlari once gelirse PowerShell'in cikis kodu KAYBOLUR.
set "ELEV_RC=!ERRORLEVEL!"
set "ELEV_ARG="
set "ELEV_FROM_CLI="
call :LOG "YUKSELTME rc=!ELEV_RC!"
exit /b 1

rem ============================================================================
rem  YUKSELTME SONUCU (ORTAK)
rem  'call :REQUIRE_ADMIN' 1 dondurdugunde cagri yerleri buraya atlar. Islem ya yonetici
rem  penceresinde yapildi ya da yapilamadi; burada yalnizca sonuc RC'ye aktarilip
rem  cagirana (CLI dagiticisi veya menu) donulur. popd burada YAPILMAZ.
rem ============================================================================
:ELEV_HANDLED
set "RC=!ELEV_RC!"
if not defined RC set "RC=1"
echo.
if "!RC!"=="1223" (
    echo   [IPTAL] Yonetici yetkisi verilmedi ^(UAC iptal edildi^). Hicbir sey calistirilmadi.
) else if "!RC!"=="740" (
    echo   [HATA] Yonetici yetkisiyle yeniden baslatilamadi.
    echo   [BILGI] Betigi sag tiklayip "Yonetici olarak calistir" ile deneyin.
) else (
    echo   [BILGI] Yonetici penceresindeki islem bitti. Cikis kodu: !RC!
)
goto :FAST_DONE

rem ============================================================================
rem  ANA MENU
rem ============================================================================
:MAIN
cls
call :HEADER "KONTROL PANELI"
echo.
if defined ESC (
    echo !ESC![1;36m   [1]!ESC![0m !ESC![1;37mGUI        !ESC![0m - Grafik Arayuzu Baslat ^(WPF Cockpit^)
    echo !ESC![1;33m   [2]!ESC![0m !ESC![1;37mTUI        !ESC![0m - Terminal Kipine Gec ^(Konsol Menusu^)
    echo !ESC![1;32m   [3]!ESC![0m !ESC![1;37mDRYRUN     !ESC![0m - Simulasyon Kipi ^(Guvenli Test^)
    echo !ESC![1;35m   [4]!ESC![0m !ESC![1;37mCRYSISDAYE !ESC![0m - CrysisDayi Moduler Optimizasyon ve Guvenlik Paketini Uygula
    echo !ESC![1;32m   [5]!ESC![0m !ESC![1;37mUYGULAMA   !ESC![0m - Secili Uygulamalari Winget ile Kur ^(Uygulama Yoneticisi^)
) else (
    echo    [1] GUI        - Grafik Arayuzu Baslat ^(WPF Cockpit^)
    echo    [2] TUI        - Terminal Kipine Gec ^(Konsol Menusu^)
    echo    [3] DRYRUN     - Simulasyon Kipi ^(Guvenli Test^)
    echo    [4] CRYSISDAYE - CrysisDayi Moduler Optimizasyon ve Guvenlik Paketini Uygula
    echo    [5] UYGULAMA   - Secili Uygulamalari Winget ile Kur ^(Uygulama Yoneticisi^)
)
echo.
set "SECIM="
set /p "SECIM=  Seciminiz [1, 2, 3, 4, 5] (Cikis icin 0 veya Enter): "
if "!SECIM!"=="1" goto :MENU_GUI
if "!SECIM!"=="2" goto :MENU_TERMINAL
if "!SECIM!"=="3" goto :MENU_DRYRUN
if "!SECIM!"=="4" goto :MENU_CRYSISDAYE
if "!SECIM!"=="5" goto :MENU_INSTALLAPPS
if "!SECIM!"=="0" goto :ASK_EXIT
if "!SECIM!"=="" goto :ASK_EXIT
if /i "!SECIM!"=="Q" goto :ASK_EXIT
rem Gizli gelistirici kisayollari
if /i "!SECIM!"=="V" goto :MENU_VERIFY
if /i "!SECIM!"=="B" goto :MENU_BUILD
if /i "!SECIM!"=="H" goto :MENU_HELP
rem Geriye donuk tus uyumlulugu (6-13).
rem [5] ARTIK Uygulama Kurulumu'na aittir (yukarida gorunur menude). CPU Parking
rem numarasiz kaldi; bu numaralar hicbir belgede gecmiyordu ve hepsinin komut
rem satiri karsiligi var: KaanUtil-Baslat.cmd -CpuParking
if "!SECIM!"=="6" goto :MENU_MEMORYPURGE
if "!SECIM!"=="7" goto :MENU_UPDATEDNS
if "!SECIM!"=="8" goto :MENU_DPIBYPASS
if "!SECIM!"=="9" goto :MENU_STEALERSCAN
if "!SECIM!"=="10" goto :MENU_PERSISTENCESCAN
if "!SECIM!"=="11" goto :MENU_SECURITYDASHBOARD
if "!SECIM!"=="12" goto :MENU_RESTOREPOINT
if "!SECIM!"=="13" goto :MENU_DIAGREPORT
echo   [UYARI] Gecersiz secim.
goto :MAIN

:MENU_GUI
set "MENUARGS=-Gui"
goto :MENU_RUN
:MENU_TERMINAL
set "MENUARGS=-Terminal"
goto :MENU_RUN
:MENU_DRYRUN
set "MENUARGS=-DryRun"
goto :MENU_RUN

:MENU_CRYSISDAYE
call :FAST_CRYSISDAYI
set "FAST_PATH_HANDLED="
echo.
echo   Devam etmek icin bir tusa basin...
pause >nul
goto :MAIN

:MENU_INSTALLAPPS
call :FAST_INSTALLAPPS
set "FAST_PATH_HANDLED="
echo.
echo   Devam etmek icin bir tusa basin...
pause >nul
goto :MAIN

:MENU_QUICKTWEAK
call :FAST_QUICKTWEAK
set "FAST_PATH_HANDLED="
echo.
echo   Devam etmek icin bir tusa basin...
pause >nul
goto :MAIN

:MENU_CPUPARKING
call :FAST_CPUPARKING
set "FAST_PATH_HANDLED="
echo.
echo   Devam etmek icin bir tusa basin...
pause >nul
goto :MAIN

:MENU_MEMORYPURGE
call :FAST_MEMORYPURGE
set "FAST_PATH_HANDLED="
echo.
echo   Devam etmek icin bir tusa basin...
pause >nul
goto :MAIN

:MENU_UPDATEDNS
call :FAST_UPDATEDNS
set "FAST_PATH_HANDLED="
echo.
echo   Devam etmek icin bir tusa basin...
pause >nul
goto :MAIN

:MENU_DPIBYPASS
call :FAST_DPIBYPASS
set "FAST_PATH_HANDLED="
echo.
echo   Devam etmek icin bir tusa basin...
pause >nul
goto :MAIN

:MENU_STEALERSCAN
call :FAST_STEALERSCAN
set "FAST_PATH_HANDLED="
echo.
echo   Devam etmek icin bir tusa basin...
pause >nul
goto :MAIN

:MENU_PERSISTENCESCAN
call :FAST_PERSISTENCESCAN
set "FAST_PATH_HANDLED="
echo.
echo   Devam etmek icin bir tusa basin...
pause >nul
goto :MAIN

:MENU_SECURITYDASHBOARD
call :FAST_SECURITYDASHBOARD
set "FAST_PATH_HANDLED="
echo.
echo   Devam etmek icin bir tusa basin...
pause >nul
goto :MAIN

:MENU_RESTOREPOINT
call :FAST_RESTOREPOINT
set "FAST_PATH_HANDLED="
echo.
echo   Devam etmek icin bir tusa basin...
pause >nul
goto :MAIN

:MENU_DIAGREPORT
call :FAST_DIAGREPORT
set "FAST_PATH_HANDLED="
echo.
echo   Devam etmek icin bir tusa basin...
pause >nul
goto :MAIN

:MENU_VERIFY
call :FAST_VERIFY
set "FAST_PATH_HANDLED="
echo.
echo   Devam etmek icin bir tusa basin...
pause >nul
goto :MAIN

:MENU_BUILD
call :FAST_BUILD
set "FAST_PATH_HANDLED="
echo.
echo   Devam etmek icin bir tusa basin...
pause >nul
goto :MAIN

:MENU_HELP
call :FAST_HELP
set "FAST_PATH_HANDLED="
echo.
echo   Devam etmek icin bir tusa basin...
pause >nul
goto :MAIN

:MENU_RUN
call :RUN
call :LOG "BITTI    rc=!RC!"
goto :MAIN

:ASK_EXIT
popd
endlocal & endlocal & exit /b 0

rem ============================================================================
rem  GUVENILIR ORTAM KURULUMU
rem  Miras alinan ortam degiskenlerine guvenilmez; makine kokleri fiziksel
rem  cmd.exe konumundan ve HKLM'nin native kayit defteri gorunumunden kurulur.
rem ============================================================================
:INIT_TRUSTED_ENV
set "ENV_INIT_ERROR="
set "CMDAPPDIR=%~1"
if not defined CMDAPPDIR goto :INIT_ENV_FAIL_CMDROOT
if "%CMDAPPDIR:~-1%"=="\" set "CMDAPPDIR=%CMDAPPDIR:~0,-1%"
for %%R in ("%CMDAPPDIR%\..") do set "WINROOT=%%~fR"
set "CMDROOT_OK="
if /i "%CMDAPPDIR%"=="%WINROOT%\System32" set "CMDROOT_OK=1"
if /i "%CMDAPPDIR%"=="%WINROOT%\SysWOW64" set "CMDROOT_OK=1"
if not defined CMDROOT_OK goto :INIT_ENV_FAIL_CMDROOT

set "SYS=%WINROOT%\System32"
if exist "%WINROOT%\Sysnative\cmd.exe" set "SYS=%WINROOT%\Sysnative"
set "PS51=%SYS%\WindowsPowerShell\v1.0\powershell.exe"
if not exist "%SYS%\cmd.exe" goto :INIT_ENV_FAIL_TOOLS
if not exist "%SYS%\reg.exe" goto :INIT_ENV_FAIL_TOOLS
if not exist "%SYS%\chcp.com" goto :INIT_ENV_FAIL_TOOLS
if not exist "%PS51%" goto :INIT_ENV_FAIL_TOOLS

rem FOR /F ('komut') alt kabugu %ComSpec% uzerinden acar. Kayit defteri sorgusu
rem oncesinde, miras alinan ComSpec yerine fiziksel cmd.exe konur.
set "SystemRoot=%WINROOT%"
set "windir=%WINROOT%"
set "ComSpec=%WINROOT%\System32\cmd.exe"

rem Program Files ve Common AppData, miras ortamdan degil HKLM'nin native
rem kayit defteri gorunumunden okunur.
set "NATIVEPF="
for /f "tokens=2,*" %%A in ('%SYS%\reg.exe query "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion" /v ProgramFilesDir /reg:64 2^>nul') do if /i "%%A"=="REG_SZ" set "NATIVEPF=%%B"
if not defined NATIVEPF for /f "tokens=2,*" %%A in ('%SYS%\reg.exe query "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion" /v ProgramFilesDir 2^>nul') do if /i "%%A"=="REG_SZ" set "NATIVEPF=%%B"
set "NATIVEPF86="
for /f "tokens=3,*" %%A in ('%SYS%\reg.exe query "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion" /v "ProgramFilesDir (x86)" /reg:64 2^>nul') do if /i "%%A"=="REG_SZ" set "NATIVEPF86=%%B"
set "CANONPD="
for /f "tokens=3,*" %%A in ('%SYS%\reg.exe query "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Shell Folders" /v "Common AppData" /reg:64 2^>nul') do if /i "%%A"=="REG_SZ" set "CANONPD=%%B"
if not defined CANONPD for /f "tokens=3,*" %%A in ('%SYS%\reg.exe query "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Shell Folders" /v "Common AppData" 2^>nul') do if /i "%%A"=="REG_SZ" set "CANONPD=%%B"
set "CANONLAD="
for /f "tokens=3,*" %%A in ('%SYS%\reg.exe query "HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Shell Folders" /v "Local AppData" 2^>nul') do if /i "%%A"=="REG_SZ" set "CANONLAD=%%B"

rem KULLANICI PROFILI DE MIRAS ORTAMDAN OKUNMAZ (olculdu). Belgeler klasoru
rem "User Shell Folders" altinda REG_EXPAND_SZ olarak "%USERPROFILE%\Documents"
rem tutulur ve SHGetFolderPath bunu SUREC ORTAMIYLA genisletir. Zehirlenmis bir
rem USERPROFILE, [Environment]::GetFolderPath(MyDocuments) cagrisini dogrudan
rem sahte bir yola dusuruyordu. Kanonik deger oturum acilisinda winlogon'un
rem yazdigi "Volatile Environment" anahtarindan alinir.
set "CANONUP="
for /f "tokens=2,*" %%A in ('%SYS%\reg.exe query "HKCU\Volatile Environment" /v USERPROFILE 2^>nul') do if /i "%%A"=="REG_SZ" set "CANONUP=%%B"
if not defined CANONUP if defined CANONLAD for %%R in ("%CANONLAD%\..\..") do set "CANONUP=%%~fR"
set "WIN_BUILD="
for /f "tokens=2,*" %%A in ('%SYS%\reg.exe query "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion" /v CurrentBuildNumber 2^>nul') do if /i "%%A"=="REG_SZ" set "WIN_BUILD=%%B"

if not defined NATIVEPF goto :INIT_ENV_FAIL_KNOWNFOLDER
if not defined CANONPD goto :INIT_ENV_FAIL_KNOWNFOLDER
for %%R in ("%NATIVEPF%") do set "NATIVEPF=%%~fR"
for %%R in ("%CANONPD%") do set "CANONPD=%%~fR"
if defined CANONLAD for %%R in ("%CANONLAD%") do set "CANONLAD=%%~fR"
if defined CANONUP for %%R in ("%CANONUP%") do set "CANONUP=%%~fR"
if defined NATIVEPF86 for %%R in ("%NATIVEPF86%") do set "NATIVEPF86=%%~fR"
if not exist "%NATIVEPF%\." goto :INIT_ENV_FAIL_KNOWNFOLDER
if not exist "%CANONPD%\." goto :INIT_ENV_FAIL_KNOWNFOLDER
if defined CANONLAD if not exist "%CANONLAD%\." set "CANONLAD="
if defined CANONUP if not exist "%CANONUP%\." set "CANONUP="

for %%R in ("%WINROOT%") do set "CANON_SYSTEMDRIVE=%%~dR"
set "SystemRoot=%WINROOT%"
set "windir=%WINROOT%"
set "SystemDrive=%CANON_SYSTEMDRIVE%"
set "ComSpec=%WINROOT%\System32\cmd.exe"
set "ProgramW6432=%NATIVEPF%"
set "ProgramFiles=%NATIVEPF%"
set "ProgramFiles(x86)="
if defined NATIVEPF86 set "ProgramFiles(x86)=%NATIVEPF86%"
set "ProgramData=%CANONPD%"
set "ALLUSERSPROFILE=%CANONPD%"
set "LocalAppData=%CANONLAD%"
if defined CANONUP set "USERPROFILE=%CANONUP%"
if defined CANONUP for %%R in ("%CANONUP%") do set "HOMEDRIVE=%%~dR"
if defined CANONUP for %%R in ("%CANONUP%") do set "HOMEPATH=%%~pnR"
if defined CANONUP set "APPDATA=%CANONUP%\AppData\Roaming"
if defined CANONUP if not exist "%APPDATA%\." set "APPDATA="
set "Path=%WINROOT%\System32;%WINROOT%;%WINROOT%\System32\Wbem;%WINROOT%\System32\WindowsPowerShell\v1.0;%NATIVEPF%\PowerShell\7"
set "PSModulePath=%NATIVEPF%\PowerShell\Modules;%NATIVEPF%\WindowsPowerShell\Modules;%WINROOT%\System32\WindowsPowerShell\v1.0\Modules"

rem .NET host/profiler degiskenleri imzali powershell.exe/pwsh.exe icine dahi
rem kod enjekte edebilir. Baslaticinin cocuk zincirine miras birakilmazlar.
set "DOTNET_STARTUP_HOOKS="
set "DOTNET_ADDITIONAL_DEPS="
set "DOTNET_SHARED_STORE="
set "DOTNET_HOST_PATH="
set "DOTNET_DiagnosticPorts="
set "DOTNET_DefaultDiagnosticPortSuspend="
set "DOTNET_EnableDiagnostics="
set "DOTNET_EnableDiagnostics_IPC="
set "DOTNET_EnableDiagnostics_Debugger="
set "DOTNET_EnableDiagnostics_Profiler="
set "DOTNET_BUNDLE_EXTRACT_BASE_DIR="
set "DOTNET_HOST_TRACE="
set "DOTNET_HOST_TRACEFILE="
set "DOTNET_HOST_TRACE_VERBOSITY="
set "DOTNET_ROOT="
set "DOTNET_ROOT_X64="
set "DOTNET_ROOT_X86="
set "DOTNET_ROOT(x86)="
set "COR_ENABLE_PROFILING="
set "COR_PROFILER="
set "COR_PROFILER_PATH="
set "COR_PROFILER_PATH_32="
set "COR_PROFILER_PATH_64="
set "CORECLR_ENABLE_PROFILING="
set "CORECLR_PROFILER="
set "CORECLR_PROFILER_PATH="
set "CORECLR_PROFILER_PATH_32="
set "CORECLR_PROFILER_PATH_64="
set "COMPLUS_EnableDiagnostics="
set "COREHOST_TRACE="
set "COREHOST_TRACEFILE="
set "COREHOST_TRACE_VERBOSITY="
set "__PSLockdownPolicy="
exit /b 0

:INIT_ENV_FAIL_CMDROOT
set "ENV_INIT_ERROR=Calisan cmd.exe, Windows System32/SysWOW64 kokunde degil."
exit /b 1
:INIT_ENV_FAIL_TOOLS
set "ENV_INIT_ERROR=Guvenilir native Windows araclari veya PowerShell 5.1 bulunamadi."
exit /b 1
:INIT_ENV_FAIL_KNOWNFOLDER
set "ENV_INIT_ERROR=HKLM makine klasorleri dogrulanamadi."
exit /b 1

rem --- Native PS7 adayinin Authenticode imzasini sabit PS5.1 ile dogrula ---
:VERIFY_PWSH_SIGNATURE
set "KAANUTIL_PWSH_CANDIDATE=!PWSH_CANDIDATE!"
"!PS51!" -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command "Import-Module $env:SystemRoot\System32\WindowsPowerShell\v1.0\Modules\Microsoft.PowerShell.Security\Microsoft.PowerShell.Security.psd1 -Force -ErrorAction Stop;$s=Get-AuthenticodeSignature -LiteralPath $env:KAANUTIL_PWSH_CANDIDATE -ErrorAction Stop;if($null -eq $s -or $s.Status -ne [System.Management.Automation.SignatureStatus]::Valid -or $null -eq $s.SignerCertificate){exit 1};$n=$s.SignerCertificate.GetNameInfo([System.Security.Cryptography.X509Certificates.X509NameType]::SimpleName,$false);if([StringComparer]::OrdinalIgnoreCase.Equals($n,'Microsoft Corporation')){exit 0};exit 1" >nul 2>&1
set "PWSH_SIG_RC=!ERRORLEVEL!"
set "KAANUTIL_PWSH_CANDIDATE="
if "!PWSH_SIG_RC!"=="0" set "PSEXE=!PWSH_CANDIDATE!"
if not "!PWSH_SIG_RC!"=="0" echo   [BILGI] Native PowerShell 7 Microsoft imzasi dogrulanamadi; 5.1 kullanilacak.
set "PWSH_SIG_RC="
goto :eof

rem --- pwsh surumu 7'den kucukse PSEXE temizlenir (cagiran 5.1'e duser) ---
rem Sayisal karsilastirma once RAKAM DOGRULAMASINDAN gecer: 'if X LSS 7' sayisal
rem olmayan bir degerle metin karsilastirmasina donusup yanlis sonuc verebilir.
:CHECK_PSMAJOR
if not defined PSMAJOR goto :PSMAJOR_BAD
set "_D=#!PSMAJOR!#"
for %%C in (0 1 2 3 4 5 6 7 8 9) do set "_D=!_D:%%C=!"
if not "!_D!"=="##" goto :PSMAJOR_BAD
if !PSMAJOR! GEQ 7 goto :eof
echo   [BILGI] Bulunan pwsh surumu !PSMAJOR!.x - en az 7.0 gerekli.
call :LOG "PS7 REDDEDILDI surum=!PSMAJOR!"
set "PSEXE="
goto :eof
:PSMAJOR_BAD
echo   [BILGI] pwsh surumu okunamadi; Windows PowerShell 5.1'e dusuluyor.
call :LOG "PS7 surum sorgusu basarisiz"
set "PSEXE="
goto :eof

rem --- Yonetici testi: cikis kodu 0 = yonetici belirteci var ---
rem 'net session' Server (LanmanServer) hizmetini ister; hizmet kapaliysa YONETICIDE DE
rem basarisiz olur ve yukseltme dongusune yol acardi. fltmc yalniz yonetici belirteci ister
rem (Filter Manager); yoksa 'net session'a dusulur.
:ADMIN_PROBE
if exist "%SYS%\fltMC.exe" (
    "%SYS%\fltMC.exe" >nul 2>&1
) else (
    "%SYS%\net.exe" session >nul 2>&1
)
exit /b %ERRORLEVEL%

rem ============================================================================
:HEADER
set "IS_ADMIN=0"
call :ADMIN_PROBE
if not errorlevel 1 set "IS_ADMIN=1"
if "%IS_ADMIN%"=="1" (set "ADMIN_LABEL=Yonetici") else (set "ADMIN_LABEL=Kisitli")

if defined ESC (
    echo !ESC![36m================================================================!ESC![0m
    echo    !ESC![1;36mKAAN WINDOWS TOOLBOX ^& SECURITY SUITE!ESC![0m  -  !ESC![32m%~1!ESC![0m
    if defined WIN_BUILD (
        echo    !ESC![90mSistem:!ESC![0m !ESC![37mWin Build !WIN_BUILD! ^(%PROCESSOR_ARCHITECTURE%^)!ESC![0m  !ESC![90mYetki:!ESC![0m !ESC![35m!ADMIN_LABEL!!ESC![0m  !ESC![90mMotor:!ESC![0m !ESC![33m!PSLABEL!!ESC![0m
    ) else (
        echo    !ESC![90mYetki:!ESC![0m !ESC![35m!ADMIN_LABEL!!ESC![0m  !ESC![90mMotor:!ESC![0m !ESC![33m!PSLABEL!!ESC![0m      !ESC![90m^(5.1: set KAANUTIL_PS5=1^)!ESC![0m
    )
    echo !ESC![36m================================================================!ESC![0m
) else (
    echo ================================================================
    echo    KAAN WINDOWS TOOLBOX ^& SECURITY SUITE  -  %~1
    if defined WIN_BUILD (
        echo    Sistem: Win Build !WIN_BUILD! ^(%PROCESSOR_ARCHITECTURE%^)  Yetki: !ADMIN_LABEL!  Motor: !PSLABEL!
    ) else (
        echo    Yetki: !ADMIN_LABEL!  Motor: !PSLABEL!      ^(5.1: set KAANUTIL_PS5=1^)
    )
    echo ================================================================
)
goto :eof

rem --- Log satiri (opsiyonel; KAANUTIL_LOG=0 ile kapatilir) ---
rem Kisisel veri yazilmaz: yalnizca zaman, host ve cikis kodu.
rem Arguman DEGERLERI bilerek loglanmaz: gizli veya kisisel yol icerebilir.
:LOG
if "%KAANUTIL_LOG%"=="0" goto :eof
if not defined LOGDIR goto :eof
if not exist "!LOGDIR!\." md "!LOGDIR!" >nul 2>&1
if not exist "!LOGDIR!\." goto :eof
rem Yazim ayri bir yordama alinir ve yonlendirme oraya uygulanir: mesaj metni
rem parantez icerdiginde tek satirlik '( ... ) >nul' blogu erken kapanip
rem "args was unexpected at this time" hatasina donusuyordu.
call :LOG_WRITE "%~1" >nul 2>&1
goto :eof
:LOG_WRITE
rem YONLENDIRME KOMUTTAN ONCE YAZILIR - SONRA DEGIL.
rem
rem Onceki bicim su idi:
rem     echo [%%DATE%% %%TIME%%] %%~1>>"!LOGDIR!\...log"
rem Burada '%%~1' ile '>>' ARASINDA BOSLUK YOKTUR. cmd, bir yonlendirme
rem operatorunun hemen solundaki TEK RAKAMI dosya tanitici (handle) numarasi
rem sayar. Mesaj metni bir rakamla bittiginde o rakam metinden KOPARILIR ve
rem yonlendirme O TANITICIYA yapilir.
rem
rem OLCUM (0-9 icin tek tek kosuldu):
rem     rc=1  -> tanitici 1 (stdout)  -> dosyaya yazildi ama '1' KAYBOLDU
rem     rc=0  -> tanitici 0 (stdin)   -> dosyaya HIC yazilmadi
rem     rc=2..9                        -> dosyaya HIC yazilmadi
rem     rc=1073807364 (cok basamakli) -> tam yazildi (yalnizca TEK rakam
rem                                      tanitici sayilir)
rem Ustelik cagri yeri 'call :LOG_WRITE "%%~1" >nul 2>&1' oldugu icin kaybolan
rem satirlar ekranda da gorunmuyordu: gunluk SESSIZCE eksik kaliyordu.
rem
rem Belirti: KaanUtil-Baslatici.log dosyasinda 'BASLADI' satirlari var ama
rem karsilik gelen 'BITTI rc=N' satirlari YOK. Yani kullaniciya "ayrinti icin
rem gunluge bakin" denen dosya, tam da hata aninda bos kaliyordu.
rem
rem Yonlendirmeyi basa almak bu ayristirmayi tamamen ortadan kaldirir.
rem OLCUM (duzeltmeden sonra): 0-9 dahil 13 satirin 13'u de TAM yazildi.
>>"!LOGDIR!\KaanUtil-Baslatici.log" echo [%DATE% %TIME%] %~1
goto :eof

rem ============================================================================
rem  CALISTIRMA
rem
rem  CLI yolunda argumanlar KOMUT SATIRINDA BIRLESTIRILMEZ. Degerler
rem  KAANUTIL_ARG_n ortam degiskenlerinden okunur; boylece "alpha beta&gamma!delta"
rem  gibi degerler cmd ayristirmasina hic ugramadan hedefe ulasir.
rem  Baglayici hedef betigin parametrelerini yansimayla cozer ve BILINMEYEN,
rem  YINELENEN veya EKSIK DEGERLI her arguman icin 4 dondurur - gecersiz bir
rem  arguman asla "calisti" gibi gorunmez.
rem ============================================================================
:RUN
echo.
echo   [CALISTIR] !PSLABEL! ^| !PS1!
echo.
call :LOG "CALISTIR"
if defined CLI_MODE (
    set "KAANUTIL_SCRIPT_PATH=!PS1!"
    set "KAANUTIL_FWD_ACTION="
    set "KAANUTIL_ARG_START=1"
    call :BIND_AND_RUN
) else (
    "!PSEXE!" -NoProfile -NoLogo -ExecutionPolicy Bypass -File "!PS1!" !MENUARGS!
    set "RC=!ERRORLEVEL!"
)
echo.
echo !SEP!
if "!RC!"=="0" (
    echo   [TAMAM] Islem bitti.  Cikis kodu: !RC!
) else (
    echo   [DIKKAT] Islem hata ile bitti.  Cikis kodu: !RC!
    if "!RC!"=="1" echo   [SEBEP] Genel / onkosul hatasi.
    if "!RC!"=="2" echo   [SEBEP] Uygulanacak secim yok.
    if "!RC!"=="3" echo   [SEBEP] Derleme basarisiz; eski paket calistirilmadi.
    if "!RC!"=="4" echo   [SEBEP] Gecersiz arguman. Hicbir degisiklik yapilmadi.
    if defined LOGDIR echo   [BILGI] Baslatici gunlugu: !LOGDIR!
)
echo !SEP!
rem OTOMASYON MODUNDA BEKLEME YOK: kosulsuz 'pause' otomasyon cagrisinin sonunda
rem TUS BEKLEMESINE yol acardi - vaadin tam tersi.
if "!FIRSTARG!"=="" (
    echo.
    echo   Devam etmek icin bir tusa basin...
    pause >nul
)
goto :eof

rem ============================================================================
rem  ARGUMAN BAGLAYICI
rem  Girdi (ortam): KAANUTIL_SCRIPT_PATH  hedef .ps1
rem                 KAANUTIL_ARG_START    iletilecek ilk KAANUTIL_ARG_n (1 = hepsi)
rem                 KAANUTIL_FWD_ACTION   bos degilse hedefe -Action <deger> eklenir
rem  Argumanlar KOMUT SATIRINDA BIRLESTIRILMEZ; KAANUTIL_ARG_n'den okunur, boylece
rem  "alpha beta&gamma!delta" gibi degerler cmd ayristirmasina ugramaz. Hedefin
rem  parametreleri yansimayla cozulur; BILINMEYEN, YINELENEN veya EKSIK DEGERLI her
rem  arguman 4 dondurur - gecersiz arguman asla "calisti" gibi gorunmez.
rem  'Stop' tercihi yalniz baglayicinin kendi yansima kodu icindir; hedef
rem  'Continue' ile calisir (-File ile ayni). Aksi halde hedefin 'Write-Error; exit 3'
rem  satiri firlatir ve 2/3/4 kodlari 1'e donusurdu.
rem ============================================================================
:BIND_AND_RUN
"!PSEXE!" -NoProfile -NoLogo -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop';$start=[int]$env:KAANUTIL_ARG_START;if($start -lt 1){$start=1};$n=[int]$env:KAANUTIL_ARG_COUNT;$a=New-Object System.Collections.Generic.List[string];for($i=$start;$i -le $n;$i++){$a.Add([Environment]::GetEnvironmentVariable(('KAANUTIL_ARG_'+$i)))};$cmd=Get-Command -Name $env:KAANUTIL_SCRIPT_PATH -CommandType ExternalScript -ErrorAction Stop;$m=@{};foreach($q in $cmd.Parameters.GetEnumerator()){$pm=$q.Value;$name=[string]$q.Key;$e=@($name,($pm.ParameterType -eq [Management.Automation.SwitchParameter]),$pm.ParameterType.IsArray);$m[$name.ToLowerInvariant()]=$e;foreach($alias in @($pm.Aliases)){if(-not [String]::IsNullOrWhiteSpace($alias)){$ak=$alias.ToLowerInvariant();if(-not $m.ContainsKey($ak)){$m[$ak]=$e}}}};$b=@{};$fa=$env:KAANUTIL_FWD_ACTION;if(-not [String]::IsNullOrWhiteSpace($fa)){if(-not $m.ContainsKey('action')){[Console]::Error.WriteLine('Hedef -Action tanimlamiyor.');exit 4};$b[$m['action'][0]]=$fa};$last=$null;for($i=0;$i -lt $a.Count;$i++){$raw=$a[$i];if($null -ne $last -and -not [String]::IsNullOrWhiteSpace($raw) -and -not $raw.StartsWith('-',[StringComparison]::Ordinal)){$b[$last]=[string]$b[$last]+','+$raw;continue};$last=$null;if([String]::IsNullOrWhiteSpace($raw)-or -not $raw.StartsWith('-',[StringComparison]::Ordinal)-or $raw -eq '-'){[Console]::Error.WriteLine('Beklenmeyen arguman: '+$raw);exit 4};$s=$raw.TrimStart('-');$sep=-1;foreach($ch in @(':','=')){$x=$s.IndexOf($ch,[StringComparison]::Ordinal);if($x -gt 0 -and ($sep -lt 0 -or $x -lt $sep)){$sep=$x}};$inline=$null;if($sep -gt 0){$inline=$s.Substring($sep+1);$s=$s.Substring(0,$sep)};$k=$s.ToLowerInvariant();if(-not $m.ContainsKey($k)){[Console]::Error.WriteLine('Taninmayan arguman: '+$raw);exit 4};$e=$m[$k];$name=$e[0];if($b.ContainsKey($name)){[Console]::Error.WriteLine('Yinelenen arguman: '+$raw);exit 4};if($e[1]){if($null -eq $inline){$b[$name]=$true}else{$v=$inline.ToLowerInvariant();if($v -in @('false','$false','0')){$b[$name]=$false}elseif($v -in @('true','$true','1')){$b[$name]=$true}else{exit 4}}}else{if($null -eq $inline){$i++;if($i -ge $a.Count){[Console]::Error.WriteLine('Deger eksik: '+$raw);exit 4};$inline=$a[$i]};$b[$name]=$inline;if($e[2]){$last=$name}}};$ErrorActionPreference='Continue';$global:LASTEXITCODE=$null;try{& $env:KAANUTIL_SCRIPT_PATH @b}catch [Management.Automation.ParameterBindingException]{[Console]::Error.WriteLine($_.Exception.Message);exit 4};$code=if($null -ne $LASTEXITCODE){[int]$LASTEXITCODE}elseif($?){0}else{1};exit $code"
set "RC=!ERRORLEVEL!"
set "KAANUTIL_SCRIPT_PATH="
set "KAANUTIL_FWD_ACTION="
set "KAANUTIL_ARG_START="
goto :eof
