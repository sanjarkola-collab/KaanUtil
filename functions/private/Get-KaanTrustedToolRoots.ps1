function Get-KaanTrustedToolRoots {
    <#
    .SYNOPSIS
        Mesru gelistirme ve kullanici araclarinin kok dizinlerini dondurur.
    .DESCRIPTION
        KaanUtil'in guvenlik ve temizlik fonksiyonlari, kullanici klasorunden
        calisan imzasiz ikilileri "supheli" saydigi icin mesru araclari kirabiliyordu.
        Ozellikle:

        - Defender ASR kurali 01443614, kullanici klasorune kurulan IDE ve
          gelistirici araclarini (VS Code, Electron guncelleyicileri vb.)
          engelleyebilir.
        - Invoke-KaanStealerSentry, %TEMP% altinda calisan ve imzasi 'Valid'
          olmayan surecleri denetler; gelistirici araclari ve yerel CLI
          ortamlari mesru arac dizinlerinden ayirt edilmelidir.
        - CleanTempFiles, %TEMP% agacini yas filtresi ve kilit denetimi olmadan
          siler; calisan IDE oturum verileri bunun altindadir.
        - Invoke-KaanRansomwareShield, Controlled Folder Access'i izin listesi
          TANIMLAMADAN Enabled yapar; CFA, Microsoft'un guvenilir listesinde
          olmayan her surecin Masaustu/Belgeler'e yazmasini reddeder.

        Bu fonksiyon TEK DOGRULUK KAYNAGIDIR: yollar dinamik olarak ortam
        degiskenlerinden turetilir (sabit kullanici adi YOKTUR) ve yalnizca
        diskte GERCEKTEN var olanlar dondurulur.

        KAPSAM KURALI: yalnizca kurulum/urun dizinleri listelenir. %TEMP%'in
        KENDISI ASLA guvenilir sayilmaz - orasi gercekten dropper'larin
        calistigi yerdir; guven, arac dizinlerine verilir, gecici dizine degil.
    .PARAMETER IncludeUserData
        Arac kurulum dizinlerine ek olarak yapilandirma/veri dizinlerini de dondurur
        (ASR muafiyeti gibi dosya tabanli senaryolar icin).
    .OUTPUTS
        [string[]] - var olan, benzersiz, tam yollar.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param(
        [switch]$IncludeUserData
    )

    $localAppData = [Environment]::GetFolderPath([Environment+SpecialFolder]::LocalApplicationData)
    $roamingAppData = [Environment]::GetFolderPath([Environment+SpecialFolder]::ApplicationData)
    $userProfile = [Environment]::GetFolderPath([Environment+SpecialFolder]::UserProfile)
    $programFiles = [Environment]::GetFolderPath([Environment+SpecialFolder]::ProgramFiles)
    $programFilesX86 = [Environment]::GetFolderPath([Environment+SpecialFolder]::ProgramFilesX86)

    $candidates = New-Object System.Collections.Generic.List[string]

    function Add-KaanCandidate {
        param([string]$Base, [string]$Child)
        if ([string]::IsNullOrWhiteSpace($Base)) { return }
        $full = if ([string]::IsNullOrWhiteSpace($Child)) { $Base } else { Join-Path $Base $Child }
        $candidates.Add($full)
    }

    # --- Gelistirme araclari ve IDE'ler (kullanici kapsamli kurulumlar) ---
    foreach ($child in @(
            'Programs\Microsoft VS Code', 'Programs\Git', 'Programs\nodejs',
            'JetBrains', 'Programs\Python', 'pnpm', 'Yarn'
        )) {
        Add-KaanCandidate -Base $localAppData -Child $child
    }

    # --- Paket yoneticisi genel bin dizinleri ---
    Add-KaanCandidate -Base $roamingAppData -Child 'npm'
    Add-KaanCandidate -Base $userProfile -Child '.local\bin'
    Add-KaanCandidate -Base $userProfile -Child 'go\bin'
    Add-KaanCandidate -Base $userProfile -Child '.cargo\bin'
    Add-KaanCandidate -Base $userProfile -Child '.dotnet\tools'
    Add-KaanCandidate -Base $userProfile -Child 'scoop'

    # --- Makine kapsamli gelistirme araclari ---
    foreach ($base in @($programFiles, $programFilesX86)) {
        foreach ($child in @('Git', 'nodejs', 'Docker', 'PowerShell', 'Microsoft VS Code', 'JetBrains', 'Python')) {
            Add-KaanCandidate -Base $base -Child $child
        }
    }

    if ($IncludeUserData) {
        Add-KaanCandidate -Base $userProfile -Child '.vscode'
        Add-KaanCandidate -Base $roamingAppData -Child 'Code'
    }

    $resolved = New-Object System.Collections.Generic.List[string]
    $seen = New-Object System.Collections.Generic.HashSet[string]
    foreach ($candidate in $candidates) {
        if ([string]::IsNullOrWhiteSpace($candidate)) { continue }
        if (-not (Test-Path -LiteralPath $candidate -PathType Container)) { continue }
        try {
            $full = [IO.Path]::GetFullPath($candidate).TrimEnd('\')
        } catch {
            continue
        }
        if ($seen.Add($full.ToLowerInvariant())) { $resolved.Add($full) }
    }

    return [string[]]$resolved
}

function Test-KaanTrustedToolPath {
    <#
    .SYNOPSIS
        Verilen yolun mesru bir gelistirme araci dizini ALTINDA olup
        olmadigini soyler.
    .DESCRIPTION
        Alt dizin karsilastirmasi DIZIN SINIRINA saygi gosterir: "C:\X\Ollama2"
        yolu "C:\X\Ollama" kokunun altinda SAYILMAZ. Duz StartsWith kullanmak
        bu yanlis eslemeyi yapardi.
    .OUTPUTS
        [bool]
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Path,

        [string[]]$TrustedRoots
    )

    if ([string]::IsNullOrWhiteSpace($Path)) { return $false }
    if ($null -eq $TrustedRoots) { $TrustedRoots = @(Get-KaanTrustedToolRoots) }
    if ($TrustedRoots.Count -eq 0) { return $false }

    try {
        $full = [IO.Path]::GetFullPath($Path)
    } catch {
        return $false
    }

    foreach ($root in $TrustedRoots) {
        $normalizedRoot = $root.TrimEnd('\')
        if ([string]::Equals($full.TrimEnd('\'), $normalizedRoot, [StringComparison]::OrdinalIgnoreCase)) { return $true }
        # Dizin siniri: kokun ARDINDAN ters bolu gelmelidir.
        if ($full.StartsWith($normalizedRoot + '\', [StringComparison]::OrdinalIgnoreCase)) { return $true }
    }

    return $false
}
