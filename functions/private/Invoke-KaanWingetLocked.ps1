function Invoke-KaanWithWingetLock {
    <#
    .SYNOPSIS
        Verilen blogu, winget kurulumlari icin ADLANDIRILMIS bir Mutex altinda tek sirali calistirir.
    .DESCRIPTION
        SORUN:
        winget kaynak katalogunu SQLite (source.db) uzerinde tutar ve es zamanli
        yazmayi DESTEKLEMEZ. KaanUtil kurulumlari runspace havuzunda paralel
        aktigi icin iki is ayni anda "winget install" cagirdiginda veritabani
        kilitlenir. Belirtiler:
            0x8a15000f                                            (kaynak kilidi)
            0x80071a90  "another installation is already in progress"  (MSI kilidi)
            "database is locked"

        ESKI DAVRANIS: kilit yalnizca hata OLUSTUKTAN SONRA fark ediliyordu.
        N is carpisip basarisiz oluyor, geri cekilip yeniden deniyordu - bir
        "retry firtinasi". Bosa denemeler, uzayan sure ve deneme hakki
        bitince KALICI basarisizlik. Paralellik hiz kazandirmiyor, kaybettiriyordu.

        YENI DAVRANIS: yalnizca winget cagrisi serilestirilir. Indirme, surum
        sorgusu, imza dogrulama ve durum raporlama es zamanli akmaya devam eder.

        ADLANDIRMA: "Global\" on eki, arac iki ayri oturumda (or. kullanici
        oturumu + zamanlanmis gorev) ayni anda calissa bile serilestirir. Ad
        olusturulamazsa yerel isim alanina DUSULUR; hicbir kosulda kurulum
        ENGELLENMEZ - en kotu ihtimalle eski (kilitsiz) davranisa donulur.

        TERK EDILMIS MUTEX: kilidi tutan runspace beklenmedik sekilde olurse
        .NET AbandonedMutexException firlatir. Bu bir HATA DEGILDIR: kilit BIZE
        gecmistir ve birakma sorumlulugu artik bizdedir. Yok saymak kilidi
        kalici olarak dusururdu.
    .PARAMETER Action
        Kilit altinda calistirilacak blok. Donus degeri aynen aktarilir.
    .PARAMETER TimeoutMinutes
        Kilit bekleme ust siniri. Sure asilirsa islem KILITSIZ yine de calisir
        (kurulumu tamamen engellemek daha kotu bir sonuctur), durum gunluge duser.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][scriptblock]$Action,
        [ValidateRange(1, 180)][int]$TimeoutMinutes = 30
    )

    $mutex = $null
    foreach ($mutexName in @('Global\KaanUtil_WingetInstall', 'Local\KaanUtil_WingetInstall')) {
        try { $mutex = New-Object System.Threading.Mutex($false, $mutexName); break }
        catch { $mutex = $null }
    }
    if ($null -eq $mutex) {
        Write-KaanUiLog -Level "WARN" -Component "Winget" -Message "Kurulum kilidi olusturulamadi; serilestirmesiz (eski) davranisa donuluyor."
    }

    $held = $false
    try {
        if ($null -ne $mutex) {
            try {
                $held = $mutex.WaitOne([TimeSpan]::FromMinutes($TimeoutMinutes))
                if (-not $held) {
                    Write-KaanUiLog -Level "WARN" -Component "Winget" -Message "Kurulum kilidi $TimeoutMinutes dakikada alinamadi; kilitsiz devam ediliyor."
                }
            } catch [System.Threading.AbandonedMutexException] {
                $held = $true
                Write-KaanUiLog -Level "WARN" -Component "Winget" -Message "Onceki kurulum kilidi birakmadan sonlandi; kilit devralindi."
            } catch {
                $held = $false
                Write-KaanUiLog -Level "WARN" -Component "Winget" -Message "Kurulum kilidi alinamadi: $($_.Exception.Message)"
            }
        }

        return (& $Action)
    } finally {
        if ($held -and $null -ne $mutex) {
            try { $mutex.ReleaseMutex() } catch {
                Write-KaanUiLog -Level "WARN" -Component "Winget" -Message "Kurulum kilidi birakilamadi: $($_.Exception.Message)"
            }
        }
        if ($null -ne $mutex) {
            try { $mutex.Dispose() } catch {
                # Dispose basarisizligi islemi etkilemez (kilit zaten birakildi),
                # ancak SESSIZ yutulmaz: tekrarlanirsa tanitici bir isarettir.
                Write-KaanUiLog -Level "DEBUG" -Component "Winget" -Message "Kurulum kilidi serbest birakilamadi (Dispose): $($_.Exception.Message)"
            }
        }
    }
}


function Invoke-KaanWingetLocked {
    <#
    .SYNOPSIS
        winget.exe'yi kilit altinda calistirir ve GECICI kilit hatalarinda yeniden dener.
    .DESCRIPTION
        Invoke-KaanWithWingetLock uzerine kurulu, cikti yakalayan ve yalnizca
        KILIT belirtilerinde yeniden deneyen sarmalayici. Kilit disi hatalarda
        (or. paket bulunamadi) yeniden denemek anlamsizdir ve yalnizca zaman
        kaybettirir; bu yuzden dongu hemen kirilir.
    .PARAMETER WingetPath
        Get-KaanTrustedWingetPath ile cozulmus IMZALI winget.exe yolu.
    .PARAMETER Arguments
        winget'e gecirilecek arguman dizisi.
    .PARAMETER MaxAttempts
        Kilit hatasinda toplam deneme sayisi (varsayilan 3).
    .PARAMETER RetryDelaySeconds
        Denemeler arasi bekleme (varsayilan 8 sn).
    .PARAMETER TimeoutMinutes
        Mutex bekleme ust siniri (varsayilan 30 dk).
    .PARAMETER DryRun
        Hicbir sey calistirmadan ne yapilacagini bildirir.
    .OUTPUTS
        [pscustomobject] Success, ExitCode, Output, Attempts, LockContended
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$WingetPath,
        [Parameter(Mandatory = $true)][string[]]$Arguments,
        [ValidateRange(1, 10)][int]$MaxAttempts = 3,
        [ValidateRange(1, 120)][int]$RetryDelaySeconds = 8,
        [ValidateRange(1, 180)][int]$TimeoutMinutes = 30,
        [switch]$DryRun
    )

    $null = $WingetPath
    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "Winget" -Message "[DryRun] winget $($Arguments -join ' ')"
        return [pscustomobject]@{ Success = $true; ExitCode = 0; Output = ''; Attempts = 0; LockContended = $false }
    }

    # Yalnizca bu belirtiler GECICIDIR ve yeniden denemeyi hak eder.
    $lockPattern = '0x8a15000f|0x80071a90|another installation is already in progress|database is locked|source data is corrupted'

    $output = ''
    $exitCode = -1
    $attempts = 0
    $lockContended = $false

    # Windows PowerShell 5.1 Start-Process -ArgumentList <dizi> ogeleri TIRNAKLAMADAN
    # birlestirir; bosluklu bir yol (or. C:\Users\John Doe\...) winget'e parcalanmis
    # ulasirdi. Satir kilit blogundan ONCE kurulur: GetNewClosure kapsami yardimci
    # fonksiyonu gormez, degiskeni ise yakalar.
    $argumentLine = ConvertTo-KaanProcessArgumentString -Argument $Arguments

    for ($attempt = 1; $attempt -le $MaxAttempts; $attempt++) {
        $attempts = $attempt

        # Cikti YAKALANMALIDIR: kilit hatasini gercek basarisizliktan ancak
        # winget'in metnine bakarak ayirt edebiliriz. Start-Process cikti
        # dondurmedigi icin gecici dosyalara yonlendirilir; adlar GUID'lidir
        # (ongorulebilir ad sembolik bag / on-olusturma saldirisina acik olurdu).
        $stdOut = Join-Path $env:TEMP ("kaan_wg_{0}.out" -f [Guid]::NewGuid().ToString('N'))
        $stdErr = Join-Path $env:TEMP ("kaan_wg_{0}.err" -f [Guid]::NewGuid().ToString('N'))

        $runResult = Invoke-KaanWithWingetLock -TimeoutMinutes $TimeoutMinutes -Action ({
            try {
                $process = Start-Process -FilePath $WingetPath -ArgumentList $argumentLine -NoNewWindow -Wait -PassThru `
                                         -RedirectStandardOutput $stdOut -RedirectStandardError $stdErr
                [pscustomobject]@{ Code = $process.ExitCode; Text = '' }
            } catch {
                [pscustomobject]@{ Code = -999; Text = $_.Exception.Message }
            }
        }).GetNewClosure()

        $exitCode = $runResult.Code
        $output = @(
            $runResult.Text,
            (Get-Content -LiteralPath $stdOut -Raw -ErrorAction SilentlyContinue),
            (Get-Content -LiteralPath $stdErr -Raw -ErrorAction SilentlyContinue)
        ) -join "`n"

        Remove-Item -LiteralPath $stdOut -Force -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $stdErr -Force -ErrorAction SilentlyContinue

        if ($exitCode -eq 0) { break }

        if ($output -match $lockPattern) {
            $lockContended = $true
            if ($attempt -lt $MaxAttempts) {
                Write-KaanUiLog -Level "WARN" -Component "Winget" -Message "winget kilit hatasi (deneme $attempt/$MaxAttempts); $RetryDelaySeconds sn sonra tekrar denenecek."
                Start-Sleep -Seconds $RetryDelaySeconds
                continue
            }
        }

        break
    }

    return [pscustomobject]@{
        Success       = ($exitCode -eq 0)
        ExitCode      = $exitCode
        Output        = $output
        Attempts      = $attempts
        LockContended = $lockContended
    }
}
