function Invoke-KaanAiDebloat {
    <#
    .SYNOPSIS
        Windows 11 Recall, Copilot, Paint/Notepad/Edge/Office/Chrome AI, 2026 Deep De-AI
        ozelliklerini ve OFGB reklamlarini tek merkezi katalogdan kapatir.
    .DESCRIPTION
        Tum yazmalar TEK bir ilke demeti ("AiDebloat") uzerinden yapilir ve politika
        tanimlari Get-KaanAiPolicyCatalog (Invoke-KaanWindowsPolish ile ortak kaynak)
        uzerinden okunur. Set-KaanPolicyBundle her degerin onceki durumunu yedekler
        ve deger yoksa '__ABSENT__' isaretler; Undo-KaanAiDebloat eksiksiz geri doner.
    .PARAMETER DisableRecall
        Windows AI / Recall anlik goruntu ve veri analizi ilkelerini kapatir.
    .PARAMETER DisableCopilot
        Windows Copilot servisini, sag tik baglamlarini ve gorev cubugu dugmesini kapatir.
    .PARAMETER DisableAppAi
        Paint, Notepad, Edge, Office Copilot, WritingAssistant ve Chrome AI ilkelerini kapatir.
    .PARAMETER DisableDeepAi
        2026 Deep De-AI: Gaming Copilot, Settings Search AI, Photos/Snipping AI,
        Input Insights ve AI Voice/Studio Effects ilkelerini kapatir.
    .PARAMETER DisableOfgbAds
        Kilit ekrani, baslat menusu ve ayarlardaki oneri/reklam yuzeylerini kapatir.
    .PARAMETER ValuesOnly
        Hicbir sey yazmadan demetin deger listesini dondurur; Undo-KaanAiDebloat bunu demet tanimi
        olarak Restore-KaanPolicyBundle -Values'a verir.
    .OUTPUTS
        [bool]; -ValuesOnly ile deger listesi.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [switch]$DisableRecall,
        [switch]$DisableCopilot,
        [switch]$DisableAppAi,
        [switch]$DisableDeepAi,
        [switch]$DisableOfgbAds,
        [switch]$ValuesOnly,
        [switch]$DryRun
    )

    if (-not (Get-Command -Name 'Get-KaanAiPolicyCatalog' -ErrorAction SilentlyContinue)) {
        $catPath = if ($PSScriptRoot) { Join-Path (Split-Path -Parent $PSScriptRoot) 'private\Get-KaanAiPolicyCatalog.ps1' } else { $null }
        if ($catPath -and (Test-Path -LiteralPath $catPath -PathType Leaf)) { . $catPath }
    }

    $doDisableRecall  = if ($PSBoundParameters.ContainsKey('DisableRecall'))  { [bool]$DisableRecall }  else { $true }
    $doDisableCopilot = if ($PSBoundParameters.ContainsKey('DisableCopilot')) { [bool]$DisableCopilot } else { $true }
    $doDisableAppAi   = if ($PSBoundParameters.ContainsKey('DisableAppAi'))   { [bool]$DisableAppAi }   else { $true }
    $doDisableDeepAi  = if ($PSBoundParameters.ContainsKey('DisableDeepAi'))  { [bool]$DisableDeepAi }  else { $true }
    $doDisableOfgbAds = if ($PSBoundParameters.ContainsKey('DisableOfgbAds')) { [bool]$DisableOfgbAds } else { $true }

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    if (-not $ValuesOnly) {
        Write-KaanUiLog -Level "INFO" -Component "Debloat" -Message "Windows 11 birlesik 2026 AI, Recall, Copilot, Deep De-AI ve Reklam temizligi baslatiliyor..."
    }

    $values = New-Object System.Collections.Generic.List[object]
    $seenKeys = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $sections = New-Object System.Collections.Generic.List[string]

    $appendSection = {
        param([string]$SecName, [string]$Label)
        foreach ($entry in @(Get-KaanAiPolicyCatalog -Section $SecName)) {
            $dedupKey = ("{0}|{1}" -f ([string]$entry.Path).TrimEnd('\'), [string]$entry.Name)
            if ($seenKeys.Add($dedupKey)) {
                $values.Add($entry)
            }
        }
        $sections.Add($Label)
    }

    if ($doDisableRecall)  { & $appendSection 'Recall'          'Windows AI Recall ve Click-to-Do' }
    if ($doDisableCopilot) { & $appendSection 'Copilot'         'Windows Copilot' }
    if ($doDisableAppAi)   {
        & $appendSection 'AppAi'    'Paint, Notepad, Edge ve Office AI'
        & $appendSection 'ChromeAi' 'Google Chrome AI'
    }
    if ($doDisableDeepAi)  { & $appendSection 'DeepAiExtended'  '2026 Deep De-AI (Gaming/Settings/Photos/Snipping/Input/Voice)' }
    if ($doDisableOfgbAds) { & $appendSection 'OfgbAdsExtended' 'Kilit ekrani, ayarlar ve baslat menusu reklamlari' }

    if ($ValuesOnly) { return $values.ToArray() }

    if ($values.Count -eq 0) {
        Write-KaanUiLog -Level "WARN" -Component "Debloat" -Message "Hicbir AI/reklam bolumu secilmedi; degisiklik yapilmadi."
        return $false
    }

    $result = Set-KaanPolicyBundle -BundleName "AiDebloat" -Values $values.ToArray() -Component "Debloat" -DryRun:$isDryRun
    if ($result -is [bool] -and -not $result) {
        Write-KaanUiLog -Level "ERROR" -Component "Debloat" -Message "AI ve reklam ayarlari uygulanamadi; hicbir degisiklik kalici olmayabilir."
        return $false
    }

    foreach ($section in $sections) {
        Write-KaanUiLog -Level "SUCCESS" -Component "Debloat" -Message "$section devre disi birakildi."
    }
    Write-KaanUiLog -Level "SUCCESS" -Component "Debloat" -Message "Windows 11 AI & Gizlilik optimizasyonu basariyla tamamlandi! ($($values.Count) ayar)"
    return $true
}
