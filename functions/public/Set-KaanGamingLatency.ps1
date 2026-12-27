function Set-KaanGamingLatency {
    <#
    .SYNOPSIS
        E-Spor sifir-gecikme (Zero-Ping), MMCSS ve DPC/ISR oncelik ayarlarini uygular veya geri alir.
    .DESCRIPTION
        MMCSS, on plan onceligi, TCP genel ayarlari ve NIC kesme moderasyonunu guvenle uygular:
        - SystemResponsiveness = 10 (MMCSS ag kuyruk gecikmesini optimize eder)
        - Games Task (Set-KaanMmcssTuning): GPU Priority = 8, Priority = 6, Scheduling Category = High, SFIO Priority = High
        - Win32PrioritySeparation = 0x26 & TCP/NIC gecikme iyilestirmeleri
    .PARAMETER Undo
        Degisiklikleri orijinal Windows varsayilanlarina geri dondurur.
    .OUTPUTS
        [bool]
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [switch]$Undo,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    $bundleName = "GamingLatency_MMCSS"

    # SystemResponsiveness -> Set-KaanMmcssResponsiveness
    # Win32PrioritySeparation -> Set-KaanForegroundPriority
    $values = @()

    if ($Undo) {
        Write-KaanUiLog -Level "INFO" -Component "Gaming" -Message "E-Spor MMCSS ve gecikme ayarlari geri aliniyor..."
        $ok = $true
        if (Get-Command Restore-KaanPolicyBundle -ErrorAction SilentlyContinue) {
            $bundleBackup = if (Get-Command Get-KaanTrustedBackupFile -ErrorAction SilentlyContinue) {
                Get-KaanTrustedBackupFile -Filter "Policy_${bundleName}_*.json" -Component "Gaming"
            } else { $null }
            if ($null -ne $bundleBackup) {
                if (-not (Restore-KaanPolicyBundle -BundleName $bundleName -Values $values -Component "Gaming" -DryRun:$isDryRun)) { $ok = $false }
            }
        }

        if (Get-Command Set-KaanMmcssResponsiveness -ErrorAction SilentlyContinue) {
            if (Test-KaanActionFailed (Set-KaanMmcssResponsiveness -Undo -DryRun:$isDryRun)) { $ok = $false }
        }
        if (Get-Command Set-KaanForegroundPriority -ErrorAction SilentlyContinue) {
            if (Test-KaanActionFailed (Set-KaanForegroundPriority -Undo -DryRun:$isDryRun)) { $ok = $false }
        }
        if (-not (Restore-KaanMmcssTuning -DryRun:$isDryRun)) { $ok = $false }

        foreach ($alt in @('Set-KaanTcpGlobalTuning', 'Set-KaanNicLatencyTuning')) {
            if (-not (Get-Command $alt -ErrorAction SilentlyContinue)) { continue }
            $altSonuc = & $alt -Undo -DryRun:$isDryRun
            if ($altSonuc -is [bool] -and -not $altSonuc) {
                Write-KaanUiLog -Level "WARN" -Component "Gaming" -Message "$alt geri alinamadi; ayrinti icin gunluge bakin."
                $ok = $false
            }
        }

        if ($ok) {
            Write-KaanUiLog -Level "SUCCESS" -Component "Gaming" -Message "E-Spor MMCSS, TCP ve NIC ayarlari basariyla geri alindi."
        }
        return $ok
    }

    Write-KaanUiLog -Level "INFO" -Component "Gaming" -Message "E-Spor & MMCSS gecikme ayarlari uygulaniyor..."

    $result = $true
    if ($result -and (Get-Command Set-KaanMmcssResponsiveness -ErrorAction SilentlyContinue)) {
        if (Test-KaanActionFailed (Set-KaanMmcssResponsiveness -DryRun:$isDryRun)) { $result = $false }
    }
    if ($result -and (Get-Command Set-KaanForegroundPriority -ErrorAction SilentlyContinue)) {
        if (Test-KaanActionFailed (Set-KaanForegroundPriority -DryRun:$isDryRun)) { $result = $false }
    }
    if ($result) { $result = Set-KaanMmcssTuning -DryRun:$isDryRun }
    if ($result) {
        # TCP & NIC gecikme alt modullerini de tetikle; ikisi de basarisizligi $false olarak bildirir
        foreach ($subStep in @('Set-KaanTcpGlobalTuning', 'Set-KaanNicLatencyTuning')) {
            if (Test-KaanActionFailed (& $subStep -DryRun:$isDryRun)) {
                Write-KaanUiLog -Level "WARN" -Component "Gaming" -Message "$subStep uygulanamadi; ayrinti icin gunluge bakin."
                $result = $false
            }
        }
        if ($result) {
            Write-KaanUiLog -Level "SUCCESS" -Component "Gaming" -Message "E-Spor MMCSS, GPU onceligi ve sifir-gecikme ag ayarlari uygulandi!"
        }
    }
    return $result
}
