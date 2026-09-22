function Install-KaanRuntimes {
    <#
    .SYNOPSIS
        Tüm oyunlar ve uygulamalar için gerekli Visual C++ 2015-2022, DirectX, .NET ve OpenAL çalışma zamanlarını tek tıkla kurar.
    #>
    [CmdletBinding()]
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

    foreach ($pkgId in $runtimes) {
        Install-KaanApplication -PackageId $pkgId -DryRun:$isDryRun
    }

    Write-Host "[RUNTIMES] Tum calisma zamanlari basariyla kuruldu!" -ForegroundColor Green
}
