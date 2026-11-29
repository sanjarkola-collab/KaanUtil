function Get-KaanRepoHubPath {
    <#
    .SYNOPSIS
        Yerel GitHub depo hub'indaki bir depoyu (veya icindeki dosyayi) tasinabilir sekilde cozer.
    .DESCRIPTION
        Kod tabaninda hub'a tek bir sabit yol vardi:

            "<Masaustu>\kaanrepobesle\sysmon-config\sysmonconfig-export.xml"

        Bu iki nedenle kirilgandi:
          1. Kullanici adi gomulu - baska makinede calismaz.
          2. KLASOR ADINA guveniyor. Olculdu: StevenBlack/hosis deposu hub'da
             "StevenBlack-hosts" adiyla duruyor, depo adi ise "hosts". Klasor adi
             eslestirmesi bu depoyu BULAMAZ.

        Bu fonksiyon once klasor adini dener, bulamazsa her deponun .git\config
        dosyasindaki ORIGIN adresinden owner/repo cikarip eslestirir. Sonuc surec
        omru boyunca onbelleklenir (129 depo icin disk taramasi bir kez yapilir).
    .PARAMETER Repo
        "owner/repo" veya yalniz "repo" (or. "SwiftOnSecurity/sysmon-config" ya da "sysmon-config").
    .PARAMETER RelativePath
        Depo icindeki dosya/klasor yolu. Verilirse ve YOKSA $null doner.
    .OUTPUTS
        [string] Tam yol veya bulunamazsa $null.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$Repo,
        [string]$RelativePath
    )

    # ---- Hub kokunu coz ----
    $roots = New-Object Collections.Generic.List[string]
    if (-not [string]::IsNullOrWhiteSpace($env:KAAN_REPO_HUB)) { $roots.Add($env:KAAN_REPO_HUB) }
    if ($null -ne $sync -and $sync.ContainsKey('KaanRepoHub') -and -not [string]::IsNullOrWhiteSpace([string]$sync.KaanRepoHub)) {
        $roots.Add([string]$sync.KaanRepoHub)
    }
    # Kullanici adi GOMULMEZ; profilden turetilir.
    $desktop = [Environment]::GetFolderPath('Desktop')
    if (-not [string]::IsNullOrWhiteSpace($desktop)) { $roots.Add((Join-Path $desktop 'kaanrepobesle')) }
    if (-not [string]::IsNullOrWhiteSpace($env:USERPROFILE)) { $roots.Add((Join-Path $env:USERPROFILE 'Desktop\kaanrepobesle')) }
    if ($null -ne $sync -and $sync.winutildir) { $roots.Add((Join-Path $sync.winutildir 'repos')) }

    $hubRoot = $null
    foreach ($candidate in $roots) {
        if (-not [string]::IsNullOrWhiteSpace($candidate) -and [IO.Directory]::Exists($candidate)) { $hubRoot = $candidate; break }
    }
    if ($null -eq $hubRoot) { return $null }

    $repoName = $Repo
    $slug = $null
    if ($Repo -match '^([^/]+)/(.+)$') { $slug = $Repo; $repoName = $Matches[2] }

    # ---- 1) Klasor adiyla dogrudan ----
    $direct = Join-Path $hubRoot $repoName
    if ([IO.Directory]::Exists($direct)) {
        if ([string]::IsNullOrWhiteSpace($RelativePath)) { return $direct }
        $full = Join-Path $direct $RelativePath
        if ([IO.File]::Exists($full) -or [IO.Directory]::Exists($full)) { return $full }
    }

    # ---- 2) Origin adresinden (onbellekli) ----
    if ($null -eq $script:KaanRepoHubIndex -or $script:KaanRepoHubIndexRoot -ne $hubRoot) {
        $script:KaanRepoHubIndex = @{}
        $script:KaanRepoHubIndexRoot = $hubRoot
        foreach ($dir in ([IO.Directory]::GetDirectories($hubRoot))) {
            $cfg = Join-Path $dir '.git\config'
            if (-not [IO.File]::Exists($cfg)) { continue }
            try { $text = [IO.File]::ReadAllText($cfg) } catch { continue }
            $m = [regex]::Match($text, 'url\s*=\s*\S*github\.com[:/]+([^/\s]+)/([^/\s]+?)(\.git)?\s*$', ([System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::Multiline -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant))
            if (-not $m.Success) { continue }
            $foundSlug = ("{0}/{1}" -f $m.Groups[1].Value, $m.Groups[2].Value).ToLowerInvariant()
            $foundName = $m.Groups[2].Value.ToLowerInvariant()
            if (-not $script:KaanRepoHubIndex.ContainsKey($foundSlug)) { $script:KaanRepoHubIndex[$foundSlug] = $dir }
            if (-not $script:KaanRepoHubIndex.ContainsKey($foundName)) { $script:KaanRepoHubIndex[$foundName] = $dir }
        }
    }

    $key = if ($slug) { $slug.ToLowerInvariant() } else { $repoName.ToLowerInvariant() }
    if (-not $script:KaanRepoHubIndex.ContainsKey($key)) { return $null }
    $repoPath = $script:KaanRepoHubIndex[$key]

    if ([string]::IsNullOrWhiteSpace($RelativePath)) { return $repoPath }
    $resolved = Join-Path $repoPath $RelativePath
    if ([IO.File]::Exists($resolved) -or [IO.Directory]::Exists($resolved)) { return $resolved }
    return $null
}
