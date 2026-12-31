function Restore-KaanMmcssTuning {
    <#
    .SYNOPSIS
        MMCSS 'Games' gorev profilini Windows fabrika degerlerine dondurur.
    .DESCRIPTION
        Set-KaanMmcssTuning'in geri almasi. Yedekteki onceki degerleri degil, Windows 10/11'in
        kurulumda yazdigi degerleri geri yazar: daha once baska bir aracla (veya eski bir
        KaanUtil surumuyle) degistirilmis bir profil de boylece varsayilana doner.

            GPU Priority        = 8
            Priority            = 2
            Scheduling Category = Medium
            SFIO Priority       = Normal

        Basarili geri yuklemeden sonra Set-KaanMmcssTuning'in yedegi '.restored' olarak emekliye
        ayrilir; bir sonraki uygulama taze bir onceki durum yakalar.
    .PARAMETER DryRun
        Sistemi degistirmeden yazilacak degerleri gunluge yazar.
    .OUTPUTS
        [bool]
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    $sysPath   = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile'
    $gamesPath = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games'

    $defaults = @(
        @{ Path = $sysPath;   Name = 'SystemResponsiveness'; Type = 'DWord';  Value = 20 },
        @{ Path = $gamesPath; Name = 'GPU Priority';         Type = 'DWord';  Value = 8 },
        @{ Path = $gamesPath; Name = 'Priority';             Type = 'DWord';  Value = 2 },
        @{ Path = $gamesPath; Name = 'Scheduling Category';  Type = 'String'; Value = 'Medium' },
        @{ Path = $gamesPath; Name = 'SFIO Priority';        Type = 'String'; Value = 'Normal' }
    )

    Write-KaanUiLog -Level "INFO" -Component "MMCSS" -Message "MMCSS 'Games' gorev profili geri yukleniyor (DryRun=$isDryRun)..."

    $backup = Get-KaanTrustedBackupFile -Filter 'Policy_MmcssGameTuning_*.json' -Component "MMCSS"
    if ($backup -and (Test-Path -LiteralPath $backup.FullName -PathType Leaf) -and (Get-Command -Name Restore-KaanPolicyBundle -ErrorAction SilentlyContinue)) {
        $restored = Restore-KaanPolicyBundle -BundleName "MmcssGameTuning" -Values $defaults -Defaults $defaults -Component "MMCSS" -DryRun:$isDryRun
        if ($restored) {
            Write-KaanUiLog -Level "SUCCESS" -Component "MMCSS" -Message "MMCSS 'Games' gorev profili yedekten geri yuklendi."
        }
        return [bool]$restored
    }

    $failed = 0
    foreach ($item in $defaults) {
        $written = Set-KaanRegistry -Path $item.Path -Name $item.Name -Type $item.Type -Value $item.Value -Owner "WPFTweaksMmcssGameTuning" -DryRun:$isDryRun
        if (-not $written) { $failed++ }
    }

    if ($failed -gt 0) {
        Write-KaanUiLog -Level "ERROR" -Component "MMCSS" -Message "MMCSS geri alma TAMAMLANAMADI: $failed / $($defaults.Count) deger yazilamadi."
        return $false
    }
    if ($isDryRun) { return $true }

    if ($backup) {
        Set-KaanBackupFileRestored -Path $backup.FullName -Component "MMCSS" | Out-Null
    }

    Write-KaanUiLog -Level "SUCCESS" -Component "MMCSS" -Message "MMCSS 'Games' gorev profili Windows varsayilanlarina dondu (Priority 2, Medium, Normal)."
    return $true
}
