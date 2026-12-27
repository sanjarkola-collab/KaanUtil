function Install-KaanRuntimes {
    <#
    .SYNOPSIS
        Tüm oyunlar ve uygulamalar için gerekli Visual C++ 2015-2022, DirectX, .NET ve OpenAL çalışma zamanlarını tek tıkla kurar.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-Host "`n[RUNTIMES] Temel Oyun & Sistem Calisma Zamanlari (Visual C++, DirectX, .NET) Kuruluyor..." -ForegroundColor Cyan

    $runtimes = @(
        "Microsoft.VCRedist.2015+.x64",
        "Microsoft.VCRedist.2015+.x86",
        "Microsoft.DirectX",
        "Microsoft.DotNet.DesktopRuntime.8",
        "Microsoft.DotNet.DesktopRuntime.9",
        "CreativeTechnology.OpenAL"
    )

    # The summary used to say every runtime was installed whatever winget returned
    $failed = [System.Collections.Generic.List[string]]::new()
    foreach ($pkgId in $runtimes) {
        $installed = Install-KaanApplication -PackageId $pkgId -DryRun:$isDryRun
        if (Test-KaanActionFailed $installed) { $failed.Add($pkgId) }
    }

    if ($failed.Count -gt 0) {
        Write-Host ("[RUNTIMES] {0}/{1} calisma zamani kurulamadi: {2}" -f $failed.Count, $runtimes.Count, ($failed -join ', ')) -ForegroundColor Red
        return $false
    }
    $doneText = if ($isDryRun) { "[DryRun] Tum calisma zamanlari icin kurulum simule edildi." } else { "[RUNTIMES] Tum calisma zamanlari kuruldu veya zaten kuruluydu." }
    Write-Host $doneText -ForegroundColor Green
    return $true
}
