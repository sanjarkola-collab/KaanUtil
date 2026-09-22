function Get-KaanRegistryLockName {
    <#
    .SYNOPSIS
        Bir registry degeri icin surec genelinde benzersiz mutex adi uretir.
    .DESCRIPTION
        Mutex adlari ters bolu ("\") karakterini yalniz namespace ayiricisi olarak
        kabul eder; registry yollari ise ters bolu doludur. Bu yuzden Path|Name
        cifti SHA-256 ile ozetlenip ada donusturulur.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Name
    )

    $composite = ("{0}|{1}" -f $Path, $Name).ToUpperInvariant()
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $bytes = $sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($composite))
    } finally {
        $sha.Dispose()
    }
    return "Local\KaanReg_" + ([BitConverter]::ToString($bytes) -replace '-', '').Substring(0, 32)
}


function Invoke-KaanGuardedRegistryWrite {
    <#
    .SYNOPSIS
        Bir registry yazmasini, ayni degere yazan diger motorlara karsi seri hale getirir.
    .DESCRIPTION
        GOREV 3 (Conflict Guard). tweaks.json motoru (Set-WinUtilRegistry) ve Crysis
        motoru (Set-KaanRegistry) ayni (Path, Name) ciftini hedefleyebiliyor - olculen
        dort ornek: TailoredExperiencesWithDiagnosticDataEnabled, DisableAIFeatures,
        AdvertisingInfo\Enabled ve Search\BingSearchEnabled.

        Iki motor ayri runspace'lerde calistiginda "oku -> yedekle -> yaz" dizisi
        ic ice gecebiliyor; sonuc: gec yazan kazaniyor ama erken yazanin aldigi
        YEDEK zaten degistirilmis degeri kaydediyor, dolayisiyla geri alma yanlis
        degeri geri yukluyor. Deger basina isimlendirilmis mutex bunu engeller.

        Ayrica $sync.KaanRegistryOwners uzerinde son yazan sahibi tutulur; farkli bir
        motor ayni degeri ezdiginde bu SESSIZ kalmaz, uyari olarak gunluge duser.
    .PARAMETER Owner
        Yazmayi yapan ayarin anahtari (orn. WPFTweaksTelemetry). Sahiplik gunlugu icin.
    .PARAMETER Write
        Kilit altinda calistirilacak asil yazma blogu. Donus degeri aynen aktarilir.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Name,
        [string]$Owner = "Bilinmeyen",
        [Parameter(Mandatory = $true)][scriptblock]$Write,
        [ValidateRange(1, 300)][int]$TimeoutSeconds = 30
    )

    $lockName = Get-KaanRegistryLockName -Path $Path -Name $Name
    $mutex = New-Object System.Threading.Mutex($false, $lockName)
    $lockHeld = $false

    try {
        try {
            $lockHeld = $mutex.WaitOne([TimeSpan]::FromSeconds($TimeoutSeconds))
        } catch [System.Threading.AbandonedMutexException] {
            # Onceki sahip kilidi birakmadan coktu. Kilit yine de bize gecti:
            # yazmayi reddetmek yerine devam ederiz, ancak durum kayda gecer.
            $lockHeld = $true
            Write-KaanUiLog -Level "WARN" -Component "RegistryGuard" -Message "Onceki yazici kilidi birakmadan sonlandi ($Path\$Name); kilit devralindi."
        }

        if (-not $lockHeld) {
            Write-KaanUiLog -Level "ERROR" -Component "RegistryGuard" -Message "$Path\$Name icin yazma kilidi $TimeoutSeconds saniyede alinamadi; yazma atlandi ($Owner)."
            return $false
        }

        if ($null -ne $sync) {
            if (-not $sync.ContainsKey("KaanRegistryOwners") -or $null -eq $sync.KaanRegistryOwners) {
                $sync.KaanRegistryOwners = [System.Collections.Hashtable]::Synchronized(@{})
            }
            $ownerKey = ("{0}|{1}" -f $Path, $Name).ToUpperInvariant()
            $previousOwner = [string]$sync.KaanRegistryOwners[$ownerKey]
            if (-not [string]::IsNullOrWhiteSpace($previousOwner) -and $previousOwner -ne $Owner) {
                Write-KaanUiLog -Level "WARN" -Component "RegistryGuard" -Message "Cakisan yazma: $Path\$Name daha once '$previousOwner' tarafindan ayarlanmisti, simdi '$Owner' eziyor."
            }
            $sync.KaanRegistryOwners[$ownerKey] = $Owner
        }

        return & $Write
    } finally {
        if ($lockHeld) {
            try {
                $mutex.ReleaseMutex()
            } catch {
                Write-KaanUiLog -Level "WARN" -Component "RegistryGuard" -Message "Yazma kilidi birakilamadi ($Path\$Name): $($_.Exception.Message)"
            }
        }
        $mutex.Dispose()
    }
}


function Get-KaanDeclaredTweakConflicts {
    <#
    .SYNOPSIS
        crysistweaks.json'daki "Conflicts" bildirimlerinden cift yonlu catisma haritasi kurar.
    .OUTPUTS
        [hashtable] anahtar -> catisan anahtarlarin kumesi (HashSet[string]).
    #>
    [CmdletBinding()]
    param()

    $map = @{}
    if ($null -eq $sync -or $null -eq $sync.configs -or $null -eq $sync.configs.crysistweaks) {
        return $map
    }

    $addPair = {
        param($left, $right)
        foreach ($pair in @(@($left, $right), @($right, $left))) {
            $from = [string]$pair[0]
            $to = [string]$pair[1]
            if (-not $map.ContainsKey($from)) {
                $map[$from] = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
            }
            [void]$map[$from].Add($to)
        }
    }

    foreach ($configName in @('crysistweaks', 'crysisconfig', 'tweaks')) {
        $config = $sync.configs.$configName
        if ($null -eq $config) { continue }
        foreach ($entry in $config.PSObject.Properties) {
            if ($entry.Name -like '_*') { continue }
            foreach ($conflict in @($entry.Value.Conflicts)) {
                if ([string]::IsNullOrWhiteSpace([string]$conflict)) { continue }
                & $addPair $entry.Name ([string]$conflict)
            }
        }
    }

    # --- Bildirilmemis catismalari OTOMATIK turet ---------------------------
    # Artik TUM yapilandirmalardaki (crysistweaks, crysisconfig, tweaks) registry
    # hedefleri (Path|Name) taranir ve ayni hedefi yazan her anahtar cifti otomatik
    # olarak catisma sayilir.
    $targets = @{}
    foreach ($configName in @('crysistweaks', 'crysisconfig', 'tweaks')) {
        $config = $sync.configs.$configName
        if ($null -eq $config) { continue }

        foreach ($entry in $config.PSObject.Properties) {
            if ($entry.Name -like '_*') { continue }
            foreach ($item in @($entry.Value.registry)) {
                if ($null -eq $item) { continue }
                $path = [string]$item.Path
                $name = [string]$item.Name
                if ([string]::IsNullOrWhiteSpace($path) -or [string]::IsNullOrWhiteSpace($name)) { continue }

                $targetKey = "$path|$name".ToLowerInvariant()
                if (-not $targets.ContainsKey($targetKey)) {
                    $targets[$targetKey] = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
                }
                [void]$targets[$targetKey].Add($entry.Name)
            }
        }
    }

    foreach ($owners in $targets.Values) {
        if ($owners.Count -lt 2) { continue }
        $list = @($owners)
        for ($i = 0; $i -lt $list.Count; $i++) {
            for ($j = $i + 1; $j -lt $list.Count; $j++) {
                & $addPair $list[$i] $list[$j]
            }
        }
    }

    return $map
}


function Resolve-KaanSelectionConflicts {
    <#
    .SYNOPSIS
        Ayni registry degerini hedefleyen iki ayarin AYNI calistirmada uygulanmasini engeller.
    .DESCRIPTION
        GOREV 3'un $sync.selectedTweaks tarafi. Bir uygulama plani hem bir Crysis
        ayarini hem de onunla catisan bir tweaks.json ayarini iceriyorsa, ikisi ayni
        degeri farkli degerlere yazar ve sonuc calistirma sirasina gore degisir
        (yarissiz ama belirsiz sonuc).

        Cozum: Crysis ayari onceliklidir (daha genis kapsamli ve geri alinabilir
        durumu kendisi yedekler); catisan tweaks.json esi PLANDAN CIKARILIR ve
        $sync.selectedTweaks ile onay kutusu bu gercegi yansitacak sekilde guncellenir.
        Cikarilan her oge gunluge yazilir - sessizce dusurulmez.
    .PARAMETER SelectedKeys
        Uygulanmak uzere secilmis anahtarlar.
    .OUTPUTS
        [string[]] Catismasi giderilmis anahtar listesi.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][string[]]$SelectedKeys
    )

    $conflictMap = Get-KaanDeclaredTweakConflicts
    if ($conflictMap.Count -eq 0) { return $SelectedKeys }

    $crysisKeys = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    if ($null -ne $sync -and $null -ne $sync.configs) {
        foreach ($cfgName in @('crysistweaks', 'crysisconfig')) {
            if ($sync.configs.$cfgName) {
                foreach ($entry in $sync.configs.$cfgName.PSObject.Properties) {
                    if ($entry.Name -notlike '_*') { [void]$crysisKeys.Add($entry.Name) }
                }
            }
        }
    }

    $selectedSet = [System.Collections.Generic.HashSet[string]]::new([string[]]$SelectedKeys, [StringComparer]::OrdinalIgnoreCase)
    $dropped = [System.Collections.Generic.List[string]]::new()

    foreach ($key in $SelectedKeys) {
        if (-not $crysisKeys.Contains($key)) { continue }
        if (-not $conflictMap.ContainsKey($key)) { continue }
        foreach ($rival in $conflictMap[$key]) {
            if ($crysisKeys.Contains($rival)) { continue }   # iki Crysis ayari birbirini elemez
            if ($selectedSet.Contains($rival) -and -not $dropped.Contains($rival)) {
                $dropped.Add($rival)
                Write-KaanUiLog -Level "WARN" -Component "ConflictGuard" -Message "'$rival' plandan cikarildi: '$key' ile ayni registry degerlerini hedefliyor ve Crysis ayari onceliklidir."
            }
        }
    }

    # --- 2. gecis: HER IKI TARAFI DA Crysis DISI olan catismalar --------------
    # Yukaridaki dongu yalnizca bir tarafi Crysis olan catismalari cozuyor
    # ("if (-not $crysisKeys.Contains($key)) { continue }"). Bu yuzden
    # tweaks.json <-> tweaks.json catismalari haritada TURETILIYOR ama hicbir
    # zaman UYGULANMIYORDU. Olculen ornek: WPFTweaksIPv46 (32),
    # WPFTweaksTeredo (1) ve WPFTweaksDisableIPv6 (255) ucu de ayni
    # HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip6\Parameters\DisabledComponents
    # degerini FARKLI degerlere yaziyor; ucu birden secildiginde hepsi plana
    # giriyor ve sonuc son yazana gore degisiyordu (deger bir BITMASK oldugu
    # icin kullanici 33 beklerken 255 alabiliyordu). Ayrica birini geri almak
    # <RemoveEntry> ile degeri tamamen sildigi icin digerlerinin ayarini da
    # sessizce yok ediyordu.
    #
    # Oncelik kurali SECIM SIRASIDIR: listede ONCE gelen korunur, sonraki
    # rakipler dusurulur. Deterministiktir ve dusen her oge gunluge yazilir.
    $keptNonCrysis = [System.Collections.Generic.List[string]]::new()
    foreach ($key in $SelectedKeys) {
        if ($crysisKeys.Contains($key)) { continue }
        if ($dropped.Contains($key)) { continue }
        if (-not $conflictMap.ContainsKey($key)) { continue }

        $isLoser = $false
        foreach ($winner in $keptNonCrysis) {
            if ($conflictMap[$key].Contains($winner)) {
                $dropped.Add($key)
                Write-KaanUiLog -Level "WARN" -Component "ConflictGuard" -Message "'$key' plandan cikarildi: '$winner' ile ayni registry degerini hedefliyor; secimde once gelen korundu."
                $isLoser = $true
                break
            }
        }
        if (-not $isLoser) { $keptNonCrysis.Add($key) }
    }

    if ($dropped.Count -eq 0) { return $SelectedKeys }

    foreach ($rival in $dropped) { [void]$selectedSet.Remove($rival) }

    # $sync.selectedTweaks ve onay kutusu gercek durumu yansitmali.
    if ($null -ne $sync -and $null -ne $sync.selectedTweaks) {
        foreach ($rival in $dropped) {
            while ($sync.selectedTweaks.Contains($rival)) { [void]$sync.selectedTweaks.Remove($rival) }
        }
        if (Get-Command Update-KaanUiDispatch -ErrorAction SilentlyContinue) {
            Update-KaanUiDispatch -Action {
                foreach ($rival in $dropped) {
                    $control = $sync[$rival]
                    if ($null -ne $control -and $null -ne $control.PSObject.Properties['IsChecked']) {
                        $control.IsChecked = $false
                    }
                }
            }.GetNewClosure()
        }
    }

    return @($SelectedKeys | Where-Object { $selectedSet.Contains($_) })
}
