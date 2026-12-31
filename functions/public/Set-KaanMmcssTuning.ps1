function Set-KaanMmcssTuning {
    <#
    .SYNOPSIS
        MMCSS 'Games' gorev profilini rekabetci oyunlar icin ayarlar.
    .DESCRIPTION
        HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games
        altindaki dort degerin TEK yazicisidir. Set-KaanGamingLatency, Optimize-KaanNetworkLatency
        ve Set-KaanAudioLatencyTuning bu degerleri kendileri yazmaz; bu fonksiyonu cagirir.

            Priority            = 6     (Windows varsayilani 2)
            Scheduling Category = High  (Windows varsayilani Medium)
            SFIO Priority       = High  (Windows varsayilani Normal)
            GPU Priority        = 8     (Windows varsayilani 8)

        GPU Priority, MMCSS belgesinde "henuz kullanilmiyor" diye gecer; 8 yazilir ki baska bir
        aracin degistirdigi deger varsayilana donsun. SystemResponsiveness bu fonksiyonda DEGILDIR:
        tek sahibi WPFTweaksMmcssResponsiveness (Set-KaanMmcssResponsiveness).

        Ayar yalniz kendini MMCSS'e 'Games' gorevi olarak kaydeden thread'leri etkiler; bir oyunun
        (CS2, Valorant) bunu yapip yapmadigi oyuna baglidir ve burada olculmemistir.

        Onceki degerler Set-KaanPolicyBundle ile yedeklenir (ilk yedek kazanir).
        Restore-KaanMmcssTuning Windows fabrika degerlerini geri yazar.
    .PARAMETER DryRun
        Sistemi degistirmeden yazilacak degerleri gunluge yazar.
    .OUTPUTS
        [bool]
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    $sysPath   = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile'
    $gamesPath = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games'

    # SystemResponsiveness = 10: Windows'un kabul ettigi en dusuk deger (AtlasOS / Microsoft belgesi).
    $values = @(
        @{ Path = $sysPath;   Name = 'SystemResponsiveness'; Type = 'DWord';  Value = 10 },
        @{ Path = $gamesPath; Name = 'GPU Priority';         Type = 'DWord';  Value = 8 },
        @{ Path = $gamesPath; Name = 'Priority';             Type = 'DWord';  Value = 6 },
        @{ Path = $gamesPath; Name = 'Scheduling Category';  Type = 'String'; Value = 'High' },
        @{ Path = $gamesPath; Name = 'SFIO Priority';        Type = 'String'; Value = 'High' }
    )

    Write-KaanUiLog -Level "INFO" -Component "MMCSS" -Message "MMCSS 'Games' gorev profili rekabetci oyun degerlerine ayarlaniyor (DryRun=$isDryRun)..."
    return [bool](Set-KaanPolicyBundle -BundleName "MmcssGameTuning" -Values $values -Component "MMCSS" -DryRun:$isDryRun)
}
