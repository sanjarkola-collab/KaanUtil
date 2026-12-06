function Show-KaanCustomBatchMenu {
    <#
    .SYNOPSIS
        Kullanıcının dilediği modülleri işaretleyip tek seferde toplu çalıştırmasını sağlayan interaktif seçim sihirbazı.
    #>
    [CmdletBinding()]
    param()

    # ANAHTARLAR DIZE OLMAK ZORUNDA - TAM SAYI OLURSA MENU KAYIYOR.
    #
    # [ordered] bir System.Collections.Specialized.OrderedDictionary uretir.
    # Bu tipin indeksleyicisine TAM SAYI verilirse Item(int index) asiri
    # yuklemesine baglanir, Item(object key)'e DEGIL - yani KONUMSAL erisim
    # yapar. Olculdu (PS 5.1 ve PS 7'de ayni):
    #     $o = [ordered]@{ 1 = @{Key='Dns'}; 2 = @{Key='Debloat'} ... }
    #     $o.Contains(1) -> True        (anahtar VAR)
    #     $o[1].Key      -> 'Debloat'   (ama ANAHTAR 1 degil, INDEKS 1 = anahtar 2)
    #     $o[0].Key      -> 'Dns'
    #     $o[9]          -> $null       (9 elemanli sozlukte indeks 9 ARALIK DISI)
    #
    # Sonuclari:
    #   - [1] satirindaki kutu, modul 2'nin islemini kontrol ediyordu
    #   - modul 1 (NextDNS DoH) HICBIR ZAMAN calistirilamiyordu
    #   - [9] (%TEMP% temizligi) $null geldigi icin adi bos gorunuyor ve
    #     '9' ya da 'T' yazmak "The property 'Enabled' cannot be found"
    #     istisnasi firlatiyordu
    # Dize anahtar Item(object key)'e gider ve karisiklik ortadan kalkar.
    $options = [ordered]@{
        '1' = @{ Name = "Cloudflare DoH (DoHPolicy=2 / Fallback Acik)"; Enabled = $true; Key = "PublicDns" }
        '2' = @{ Name = "Windows 11 Reklam, Telemetry ve Bing Temizligi"; Enabled = $true; Key = "Debloat" }
        '3' = @{ Name = "Windows 10 Klasik Sag Tik Menusu"; Enabled = $true; Key = "ContextMenu" }
        '4' = @{ Name = "Defender ASR Saldiri Yuzeyi Azaltma (Tier 1 & 2)"; Enabled = $true; Key = "Asr" }
        '5' = @{ Name = "LSA Bellek Korumasi (RunAsPPL / LSASS Koruma)"; Enabled = $true; Key = "Lsa" }
        '6' = @{ Name = "Riskli Defender Muafiyetlerini Temizleme"; Enabled = $true; Key = "Exclusions" }
        '7' = @{ Name = "GoodbyeDPI-Turkey Servisi (Balanced Mod)"; Enabled = $true; Key = "GoodbyeDpi" }
        '8' = @{ Name = "Ag Gecikmesi & NIC Guc Tasarrufu Kapatma"; Enabled = $true; Key = "Network" }
        '9' = @{ Name = "Gecici Dosyalar ve Onbellek Temizligi (%TEMP%)"; Enabled = $true; Key = "CleanTemp" }
    }

    while ($true) {
        Show-KaanBanner -SubTitle "🎯 Ozel Secim ve Toplu Uygulama Sihirbazi"

        Write-Host "  Uygulanacak modulleri acip kapatmak icin numaralarini girin:`n" -ForegroundColor Cyan

        foreach ($k in $options.Keys) {
            $item = $options[$k]
            $statusMark = if ($item.Enabled) { "[X]" } else { "[ ]" }
            $statusColor = if ($item.Enabled) { "Green" } else { "DarkGray" }
            
            Write-Host "  " -NoNewline
            Write-Host $statusMark -NoNewline -ForegroundColor $statusColor
            Write-Host " [$k] $($item.Name)" -ForegroundColor $(if ($item.Enabled) { "White" } else { "Gray" })
        }

        Write-Host "`n-----------------------------------------------------------------------------------" -ForegroundColor DarkGray
        Write-Host "  [U] ⚡ SECILENLERI SIMDI UYGULA" -ForegroundColor Green
        Write-Host "  [T] Tumunu Sec / Kaldir" -ForegroundColor Yellow
        Write-Host "  [0] Ana Menuye Don" -ForegroundColor Red
        Write-Host "-----------------------------------------------------------------------------------" -ForegroundColor DarkGray

        $inputVal = Read-Host "  Islem seciniz veya degistirmek istediginiz numaralari girin (orn: 1,3,7)"

        if ([string]::IsNullOrWhiteSpace($inputVal) -or $inputVal -eq "0") {
            return
        }

        if ($inputVal -imatch "^(U|uygula|apply)$") {
            Write-Host "`n  Secilen moduller toplu olarak uygulaniyor..." -ForegroundColor Cyan
            
            # SONUC IZLENIR. Onceki surumde asagidaki "basariyla tamamlandi"
            # satiri KOSULSUZ yaziliyordu: dokuz modulun dokuzu da basarisiz
            # donse bile kullanici yesil basari mesaji goruyordu.
            # Durum bir NESNEDE tutulur, ayri degiskenlerde DEGIL.
            # Ic ice tanimli bir fonksiyonda '$script:sayac++' YANLIS kapsama
            # yazar (betik/modul kapsami, kapsayan fonksiyonun yereli degil).
            # Nesne uzerinde '$state.Ran++' ise degiskeni OKUYUP ozelligine
            # yazdigi icin dogru calisir.
            $state = @{ Ran = 0; Failed = (New-Object System.Collections.Generic.List[string]) }

            function Invoke-KaanBatchStep {
                param([string]$Label, [scriptblock]$Body, [hashtable]$State)
                $State.Ran++
                try {
                    $result = & $Body
                    # Fonksiyonlarin cogu [bool] doner; $false ACIK basarisizliktir.
                    # Deger dondurmeyen adimlar basarisiz SAYILMAZ.
                    $flags = @(@($result) | Where-Object { $_ -is [bool] })
                    if ($flags.Count -gt 0 -and @($flags | Where-Object { -not $_ }).Count -gt 0) {
                        [void]$State.Failed.Add($Label)
                    }
                } catch {
                    Write-Host "     HATA: $($_.Exception.Message)" -ForegroundColor Red
                    [void]$State.Failed.Add($Label)
                }
            }

            if ($options['1'].Enabled) {
                Write-Host "  -> Cloudflare DoH ayarlaniyor..." -ForegroundColor Cyan
                Invoke-KaanBatchStep -Label "Cloudflare DoH" -State $state -Body {
                    Set-KaanNextDnsDoH -Provider "Cloudflare" -DoHPolicy 2 -AllowFallbackToUdp $true -DryRun:$sync.DryRun
                }
            }
            if ($options['2'].Enabled) {
                Write-Host "  -> Debloat tweakleri uygulaniyor..." -ForegroundColor Cyan
                $deb = @("DisableTelemetry", "DisableWin11Ads", "DisableDeliveryOptimization")
                foreach ($tw in $deb) {
                    Invoke-KaanBatchStep -Label "Debloat/$tw" -State $state -Body { Invoke-KaanTweak -TweakId $tw -DryRun:$sync.DryRun }.GetNewClosure()
                }
                Invoke-KaanBatchStep -Label "Debloat/DisableBingSearch" -State $state -Body { Undo-KaanTweak -TweakId "WPFToggleBingSearch" -DryRun:$sync.DryRun }
            }
            if ($options['3'].Enabled) {
                Write-Host "  -> Klasik sag tik uygulaniyor..." -ForegroundColor Cyan
                Invoke-KaanBatchStep -Label "ClassicContextMenu" -State $state -Body { Invoke-KaanTweak -TweakId "ClassicContextMenu" -DryRun:$sync.DryRun }
                Invoke-KaanBatchStep -Label "ExplorerTweaks" -State $state -Body { Invoke-KaanTweak -TweakId "ExplorerTweaks" -DryRun:$sync.DryRun }
            }
            if ($options['4'].Enabled) {
                Write-Host "  -> Defender ASR kurallari uygulaniyor..." -ForegroundColor Cyan
                $asrKeys = @("BlockLsassCredentialTheft", "BlockObfuscatedScripts", "BlockScriptDownloadedExe", "BlockOfficeChildProcesses", "BlockOfficeMacroWin32Api", "BlockOfficeCodeInjection")
                Invoke-KaanBatchStep -Label "Defender ASR" -State $state -Body { Invoke-KaanEndpointHardening -AsrRuleKeys $asrKeys -DryRun:$sync.DryRun }.GetNewClosure()
            }
            if ($options['5'].Enabled) {
                Write-Host "  -> LSA bellek korumasi aciliyor..." -ForegroundColor Cyan
                Invoke-KaanBatchStep -Label "LSA RunAsPPL" -State $state -Body { Invoke-KaanEndpointHardening -AsrRuleKeys @() -EnableLsaProtection -DryRun:$sync.DryRun }
            }
            if ($options['6'].Enabled) {
                Write-Host "  -> Defender muafiyetleri temizleniyor..." -ForegroundColor Cyan
                Invoke-KaanBatchStep -Label "Riskli muafiyet temizligi" -State $state -Body { Invoke-KaanEndpointHardening -AsrRuleKeys @() -ClearRiskyExclusions -DryRun:$sync.DryRun }
            }
            if ($options['7'].Enabled) {
                Write-Host "  -> GoodbyeDPI kuruluyor..." -ForegroundColor Cyan
                # "Balanced" ValidateSet'te YOK; toplu islem bu adimda istisnayla kiriliyordu.
                Invoke-KaanBatchStep -Label "GoodbyeDPI" -State $state -Body { Install-KaanGoodbyeDpi -Profile "Auto-Select" -EnableVpnGuard -DryRun:$sync.DryRun }
            }
            if ($options['8'].Enabled) {
                Write-Host "  -> Ag gecikmesi optimize ediliyor..." -ForegroundColor Cyan
                Invoke-KaanBatchStep -Label "NIC guc tasarrufu" -State $state -Body { Invoke-KaanTweak -TweakId "DisableNicPowerSaving" -DryRun:$sync.DryRun }
                # Optimize-KaanNetworkLatency [bool] doner: basarisiz bir alt adim bu adimi da basarisiz sayar
                Invoke-KaanBatchStep -Label "Ag gecikmesi" -State $state -Body { Optimize-KaanNetworkLatency -DryRun:$sync.DryRun }
            }
            if ($options['9'].Enabled) {
                Write-Host "  -> Gecici dosyalar temizleniyor..." -ForegroundColor Cyan
                Invoke-KaanBatchStep -Label "%TEMP% temizligi" -State $state -Body { Invoke-KaanTweak -TweakId "CleanTempFiles" -DryRun:$sync.DryRun }
            }

            if ($state.Ran -eq 0) {
                Write-Host "`n  Hicbir modul secili degil; islem yapilmadi." -ForegroundColor Yellow
            } elseif ($state.Failed.Count -gt 0) {
                Write-Host ("`n  KISMI BASARI: {0}/{1} adim tamamlandi, {2} adim BASARISIZ." -f ($state.Ran - $state.Failed.Count), $state.Ran, $state.Failed.Count) -ForegroundColor Red
                Write-Host ("  Basarisiz: {0}" -f (@($state.Failed) -join ', ')) -ForegroundColor Red
            } else {
                Write-Host ("`n  Secilen tum yapilandirmalar basariyla tamamlandi ({0} adim)." -f $state.Ran) -ForegroundColor Green
            }
            Read-Host "  Devam etmek icin ENTER tusuna basin..."
            return
        } elseif ($inputVal -imatch "^(T|tum|all)$") {
            $allState = -not $options['1'].Enabled
            foreach ($k in @($options.Keys)) { $options[$k].Enabled = $allState }
        } else {
            # Anahtarlar DIZE oldugu icin arama da dize ile yapilir.
            $picks = @($inputVal -split "[, ]" | Where-Object { $_ -match "^[0-9]{1,9}$" })
            foreach ($pick in $picks) {
                $key = [string]([int]$pick)   # "01" -> "1" normalize
                if ($options.Contains($key)) {
                    $options[$key].Enabled = -not $options[$key].Enabled
                } else {
                    Write-Host "  Gecersiz numara: $pick (gecerli: 1-9)" -ForegroundColor Yellow
                    Start-Sleep -Milliseconds 700
                }
            }
        }
    }
}
