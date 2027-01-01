function ConvertTo-KaanNormalizedRegistryPath {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory = $true)][string]$Path)

    $p = $Path -replace '^Microsoft\.PowerShell\.Core\\Registry::', '' -replace '^Registry::', ''
    $p = $p -replace '^HKEY_LOCAL_MACHINE\\', 'HKLM:\' -replace '^HKEY_CURRENT_USER\\', 'HKCU:\'
    $p = $p -replace '^HKEY_USERS\\(S-1-5-21-[^\\]+)\\', 'HKCU:\' -replace '^HKU:\\(S-1-5-21-[^\\]+)\\', 'HKCU:\'
    $p = $p -replace '^HKEY_USERS\\', 'HKU:\'
    return $p.TrimEnd('\').ToUpperInvariant()
}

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

    $composite = ("{0}|{1}" -f (ConvertTo-KaanNormalizedRegistryPath -Path $Path), $Name.ToUpperInvariant())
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
        Crysis motorunun bir registry yazmasini, ayni degere yazan diger Crysis yazmalarina
        karsi seri hale getirir.
    .DESCRIPTION
        Bu kilidi Crysis motoru alir: Set-KaanRegistry ve Invoke-KaanDeclarativeTweak.
        Iki Crysis yazmasi ayri runspace'lerde ayni (Path, Name) degerine ulastiginda
        "oku -> yedekle -> yaz" dizisi ic ice gecebilir; gec yazan kazanir ama erken yazanin
        aldigi YEDEK zaten degismis degeri kaydeder ve geri alma yanlis degeri yukler. Deger
        basina isimlendirilmis mutex bunu engeller.

        tweaks.json motoru (Set-WinUtilRegistry) bu kilidi ALMAZ. Iki motorun ayni degere
        yazmasini yapilandirma engeller: her registry degerinin tek sahibi vardir ve ortak
        deger yalniz ayni ExclusiveGroup icinde olabilir (pester/kaan-config.Tests.ps1 denetler;
        ayni gruptan iki secim Get-KaanSelectionPlan ile reddedilir).

        Ayrica $sync.KaanRegistryOwners uzerinde son yazan sahibi tutulur; baska bir Crysis
        ayari ayni degeri ezdiginde bu SESSIZ kalmaz, uyari olarak gunluge duser.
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
            $syncLocked = $false
            if ($sync -is [System.Collections.IDictionary] -and $null -ne $sync.SyncRoot) {
                [System.Threading.Monitor]::Enter($sync.SyncRoot)
                $syncLocked = $true
            }
            try {
                if (-not $sync.ContainsKey("KaanRegistryOwners") -or $null -eq $sync.KaanRegistryOwners) {
                    $sync.KaanRegistryOwners = [System.Collections.Hashtable]::Synchronized(@{})
                }
            } finally {
                if ($syncLocked) { [System.Threading.Monitor]::Exit($sync.SyncRoot) }
            }
            $ownerKey = ("{0}|{1}" -f (ConvertTo-KaanNormalizedRegistryPath -Path $Path), $Name.ToUpperInvariant())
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
        Ayarlar arasindaki catismalari yapilandirmadan cikarir.
    .DESCRIPTION
        Iki tur catisma dondurulur:

          Registry  Iki ayar ayni Path|Name degerine FARKLI degerler yazar. Ayni degeri yazan iki
                    ayar catismaz; hangisi once calisirsa calissin sonuc aynidir. Ayni
                    ExclusiveGroup'taki ayarlar burada sayilmaz: o gruptan yalniz tek secime
                    Get-KaanSelectionPlan izin verir.
          Declared  Ayarin "Conflicts" listesi. crysistweaks.json _meta'ya gore bilgi amaclidir;
                    plan bunlari dusurmez, yalniz gunluge yazar.

        tweaks.json, crysistweaks.json ve crysisconfig.json'daki "registry" bloklari taranir.
        Combobox ayarinin "Values" tablosu secime gore degisir; baska bir yazici her zaman
        ondan farkli sayilir.
    .OUTPUTS
        [hashtable] ayar -> [hashtable] rakip -> 'Registry' | 'Declared'. Anahtarlar buyuk/kucuk
        harf duyarsiz ve kulturden bagimsizdir.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param()

    $ignoreCase = [System.StringComparer]::OrdinalIgnoreCase
    $map = [System.Collections.Generic.Dictionary[string, object]]::new($ignoreCase)
    if ($null -eq $sync -or $null -eq $sync.configs) {
        return $map
    }

    $addPair = {
        param($Left, $Right, $Kind)
        foreach ($pair in @(@($Left, $Right), @($Right, $Left))) {
            $from = [string]$pair[0]
            $to = [string]$pair[1]
            if (-not $map.ContainsKey($from)) {
                $map[$from] = [System.Collections.Generic.Dictionary[string, object]]::new($ignoreCase)
            }
            # Registry is the stronger finding and is never turned back into Declared
            if ($Kind -eq 'Registry' -or -not $map[$from].ContainsKey($to)) {
                $map[$from][$to] = $Kind
            }
        }
    }

    $configNames = @('tweaks', 'crysistweaks', 'crysisconfig')

    # Path|Name -> every entry writing it, with the value it writes and its ExclusiveGroup
    $targets = [System.Collections.Generic.Dictionary[string, object]]::new($ignoreCase)
    foreach ($configName in $configNames) {
        $config = $sync.configs.$configName
        if ($null -eq $config) { continue }

        foreach ($entry in $config.PSObject.Properties) {
            if ($entry.Name.StartsWith('_', [System.StringComparison]::Ordinal)) { continue }
            $group = [string]$entry.Value.ExclusiveGroup

            foreach ($item in @($entry.Value.registry)) {
                if ($null -eq $item) { continue }
                $path = [string]$item.Path
                $name = [string]$item.Name
                if ([string]::IsNullOrWhiteSpace($path) -or [string]::IsNullOrWhiteSpace($name)) { continue }

                $type = if ([string]::IsNullOrWhiteSpace([string]$item.Type)) { 'DWORD' } else { ([string]$item.Type).ToUpperInvariant() }
                $signature = if ($null -ne $item.PSObject.Properties['Value']) {
                    "$type=$([string]$item.Value)"
                } else {
                    # A combobox (Values) or an entry without a fixed value writes whatever is
                    # picked at run time, so it matches no other writer
                    "$type~$($entry.Name)"
                }

                $targetKey = ("{0}|{1}" -f (ConvertTo-KaanNormalizedRegistryPath -Path $path), $name.ToUpperInvariant())
                if (-not $targets.ContainsKey($targetKey)) {
                    $targets[$targetKey] = New-Object System.Collections.Generic.List[object]
                }
                $targets[$targetKey].Add([pscustomobject]@{ Owner = [string]$entry.Name; Signature = $signature; Group = $group })
            }
        }
    }

    foreach ($writers in $targets.Values) {
        if ($writers.Count -lt 2) { continue }
        for ($i = 0; $i -lt $writers.Count; $i++) {
            for ($j = $i + 1; $j -lt $writers.Count; $j++) {
                $left = $writers[$i]
                $right = $writers[$j]
                if ([string]::Equals($left.Owner, $right.Owner, [System.StringComparison]::OrdinalIgnoreCase)) { continue }
                if (-not [string]::IsNullOrWhiteSpace($left.Group) -and
                    [string]::Equals($left.Group, $right.Group, [System.StringComparison]::OrdinalIgnoreCase)) { continue }
                # The same value written twice ends in the same state whichever runs first
                if ([string]::Equals($left.Signature, $right.Signature, [System.StringComparison]::Ordinal)) { continue }
                & $addPair $left.Owner $right.Owner 'Registry'
            }
        }
    }

    foreach ($configName in $configNames) {
        $config = $sync.configs.$configName
        if ($null -eq $config) { continue }
        foreach ($entry in $config.PSObject.Properties) {
            if ($entry.Name.StartsWith('_', [System.StringComparison]::Ordinal)) { continue }
            foreach ($conflict in @($entry.Value.Conflicts)) {
                if ([string]::IsNullOrWhiteSpace([string]$conflict)) { continue }
                & $addPair $entry.Name ([string]$conflict) 'Declared'
            }
        }
    }

    return $map
}


function Resolve-KaanSelectionConflicts {
    <#
    .SYNOPSIS
        Ayni registry degerine farkli degerler yazan iki ayarin ayni calistirmada uygulanmasini onler.
    .DESCRIPTION
        Secim sirasinda ONCE gelen korunur. Sonra gelen ve onunla 'Registry' turunde catisan
        ayar bu calistirmanin planindan cikarilir ve gunluge WARN olarak yazilir; sessizce
        dusurulmez. 'Declared' (bilgi amacli) catismalar plani degistirmez, INFO olarak yazilir.

        Secim listeleri ve onay kutulari DEGISTIRILMEZ: plan yalniz bu calistirmayi etkiler,
        kullanicinin secimi oldugu gibi kalir.

        Bos ve yinelenen anahtarlar atlanir.
    .PARAMETER SelectedKeys
        Uygulanmak uzere secilmis anahtarlar, secim sirasinda.
    .PARAMETER Component
        Gunluk satirlarinin bileseni.
    .OUTPUTS
        [string[]] Plana giren anahtarlar, secim sirasinda.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param(
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][AllowNull()][string[]]$SelectedKeys,
        [string]$Component = "ConflictGuard"
    )

    $kept = New-Object System.Collections.Generic.List[string]
    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $conflictMap = Get-KaanDeclaredTweakConflicts

    foreach ($key in @($SelectedKeys)) {
        if ([string]::IsNullOrWhiteSpace($key)) { continue }
        $key = $key.Trim()
        if (-not $seen.Add($key)) { continue }

        $rivals = $conflictMap[$key]
        $droppedFor = $null
        if ($null -ne $rivals) {
            foreach ($winner in $kept) {
                if (-not $rivals.ContainsKey($winner)) { continue }
                if ($rivals[$winner] -eq 'Registry') {
                    $droppedFor = $winner
                    break
                }
                Write-WinUtilLog -Level "INFO" -Component $Component -Message "'$key' ve '$winner' ortak ayarlara dokunur (Conflicts); bu degerleri sonra calisan belirler."
            }
        }

        if ($null -ne $droppedFor) {
            Write-WinUtilLog -Level "WARN" -Component $Component -Message "'$key' bu calistirmanin planindan cikarildi: '$droppedFor' ayni registry degerine farkli bir deger yaziyor; secimde once gelen korundu."
            continue
        }
        $kept.Add($key)
    }

    return $kept.ToArray()
}


function Get-KaanSelectionPlan {
    <#
    .SYNOPSIS
        Secili ayarlarin calistirma planini kurar; sistemi degistirmez.
    .DESCRIPTION
        CrysisTweaks ve CrysisConfig secimlerinin uygulama on kontroludur (arayuzde
        Invoke-WPFCrysisApply cagirir). Tweaks sekmesi yolu bunu cagirmaz; anahtar etiketleri
        ve cakisan kayit defteri yazicilari icin tweaks.json yalnizca okunur.

          Exclusive     Ayni ExclusiveGroup'tan birden fazla ayar secildi. Cagiran plani
                        CALISTIRMAMALI: ard arda calisan iki ayardan sonuncusu digerini geri alir
                        (DNS profilleri, GoodbyeDPI profilleri, Pagefile ayarla/sifirla, Canary
                        kur/kaldir, Sysmon kural setleri, duvar kagidi ayarla/sifirla).
          Dropped       Resolve-KaanSelectionConflicts'in bu calistirmadan cikardigi ayarlar.
          Ordered       Calisma sirasi. CrysisConfig'te 'DNS' etiketli ayarlar once, 'DPI'
                        etiketliler sonra, digerleri en son calisir: GoodbyeDPI DNS'ten once
                        kurulursa servis eski cozumleyiciyle ayaga kalkar ve VPN bekcisi yanlis
                        durumla eslesir. Ayni asamadakiler secim sirasini korur; diger
                        yapilandirmalarin sirasi hic degismez.
          Irreversible  Risk alani 'irreversible' olan ayarlar, Ordered sirasinda. Onayi cagiran
                        ister.
          Unknown       Hicbir yapilandirmada bulunamayan anahtarlar. Plandan cikarilmaz; eski
                        adlari isleyicinin kendisi cozer.
          Labels        Anahtar -> arayuzdeki ad, mesajlar icin.
    .PARAMETER SelectedKeys
        Secili anahtarlar, secim sirasinda.
    .PARAMETER Component
        Gunluk satirlarinin bileseni.
    .OUTPUTS
        [pscustomobject] Ordered, Exclusive, Dropped, Irreversible, Unknown, Labels
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][AllowNull()][string[]]$SelectedKeys,
        [string]$Component = "Plan"
    )

    $ignoreCase = [System.StringComparer]::OrdinalIgnoreCase
    $entryOf = [System.Collections.Generic.Dictionary[string, object]]::new($ignoreCase)
    $labels = [System.Collections.Generic.Dictionary[string, object]]::new($ignoreCase)
    $seen = [System.Collections.Generic.HashSet[string]]::new($ignoreCase)
    $unique = New-Object System.Collections.Generic.List[string]
    $unknown = New-Object System.Collections.Generic.List[string]

    foreach ($key in @($SelectedKeys)) {
        if ([string]::IsNullOrWhiteSpace($key)) { continue }
        $key = $key.Trim()
        if (-not $seen.Add($key)) { continue }
        $unique.Add($key)

        $found = $null
        if ($null -ne $sync -and $null -ne $sync.configs) {
            foreach ($sourceName in @('tweaks', 'crysistweaks', 'crysisconfig')) {
                $config = $sync.configs.$sourceName
                if ($null -eq $config) { continue }
                $property = $config.PSObject.Properties[$key]
                if ($null -ne $property -and -not $property.Name.StartsWith('_', [System.StringComparison]::Ordinal)) {
                    $found = [pscustomobject]@{ Source = $sourceName; Entry = $property.Value }
                    break
                }
            }
        }

        $label = $key
        if ($null -eq $found) {
            $unknown.Add($key)
        } else {
            $entryOf[$key] = $found
            $content = [string](@($found.Entry.Content) | Select-Object -First 1)
            if (-not [string]::IsNullOrWhiteSpace($content)) { $label = $content }
        }
        $labels[$key] = $label
    }

    if ($unknown.Count -gt 0) {
        Write-WinUtilLog -Level "INFO" -Component $Component -Message "Yapilandirmada bulunamayan anahtarlar isleyiciye oldugu gibi verilecek: $($unknown -join ', ')"
    }

    # Two entries of one ExclusiveGroup undo each other, whichever order they run in
    $groupMembers = [System.Collections.Generic.Dictionary[string, object]]::new($ignoreCase)
    $groupOrder = New-Object System.Collections.Generic.List[string]
    foreach ($key in $unique) {
        $found = $entryOf[$key]
        if ($null -eq $found) { continue }
        $group = [string]$found.Entry.ExclusiveGroup
        if ([string]::IsNullOrWhiteSpace($group)) { continue }
        if (-not $groupMembers.ContainsKey($group)) {
            $groupMembers[$group] = New-Object System.Collections.Generic.List[string]
            $groupOrder.Add($group)
        }
        $groupMembers[$group].Add($key)
    }

    $exclusive = New-Object System.Collections.Generic.List[object]
    foreach ($group in $groupOrder) {
        $members = $groupMembers[$group]
        if ($members.Count -lt 2) { continue }
        $memberLabels = New-Object System.Collections.Generic.List[string]
        foreach ($member in $members) { $memberLabels.Add([string]$labels[$member]) }
        $exclusive.Add([pscustomobject]@{
            Group  = $group
            Keys   = $members.ToArray()
            Labels = $memberLabels.ToArray()
        })
    }

    $kept = @(Resolve-KaanSelectionConflicts -SelectedKeys $unique.ToArray() -Component $Component)
    $keptSet = [System.Collections.Generic.HashSet[string]]::new([string[]]$kept, $ignoreCase)
    $dropped = New-Object System.Collections.Generic.List[string]
    foreach ($key in $unique) {
        if (-not $keptSet.Contains($key)) { $dropped.Add($key) }
    }

    # DNS first, then DPI, then everything else; a stable sort keeps the selection order inside
    # each phase. Only CrysisConfig carries these phases.
    $ranked = New-Object System.Collections.Generic.List[object]
    for ($index = 0; $index -lt $kept.Count; $index++) {
        $key = [string]$kept[$index]
        $phase = 3
        $found = $entryOf[$key]
        if ($null -ne $found -and $found.Source -eq 'crysisconfig') {
            $tags = @(@($found.Entry.Tags) | ForEach-Object { [string]$_ })
            if ($tags -contains 'DNS') {
                $phase = 1
            } elseif ($tags -contains 'DPI') {
                $phase = 2
            }
        }
        $ranked.Add([pscustomobject]@{ Key = $key; Phase = $phase; Index = $index })
    }

    $ordered = New-Object System.Collections.Generic.List[string]
    if ($ranked.Count -gt 0) {
        foreach ($item in @($ranked | Sort-Object -Property Phase, Index)) { $ordered.Add([string]$item.Key) }
    }

    $irreversible = New-Object System.Collections.Generic.List[string]
    foreach ($key in $ordered) {
        $found = $entryOf[$key]
        if ($null -ne $found -and [string]$found.Entry.Risk -eq 'irreversible') { $irreversible.Add($key) }
    }

    return [pscustomobject]@{
        Ordered      = $ordered.ToArray()
        Exclusive    = $exclusive.ToArray()
        Dropped      = $dropped.ToArray()
        Irreversible = $irreversible.ToArray()
        Unknown      = $unknown.ToArray()
        Labels       = $labels
    }
}
function Set-KaanRegistryGuard {
    <#
    .SYNOPSIS
        Primary entrypoint and coordinator for Kaan registry concurrency guard and conflict resolution.
    .DESCRIPTION
        Orchestrates cross-runspace named mutex synchronization for registry modifications and
        resolves conflicting registry writes between declarative and tweaks.json settings.
        When called with -Path, -Name, and -Write, executes Invoke-KaanGuardedRegistryWrite.
        When called with -SelectedKeys, resolves conflicting selections via Resolve-KaanSelectionConflicts
        or returns an execution plan via Get-KaanSelectionPlan.
        When called without arguments, initializes the synchronized registry ownership tracker.
    .PARAMETER Path
        Registry key path to guard.
    .PARAMETER Name
        Registry value name to guard.
    .PARAMETER Owner
        Identifier of the tweak or component performing the write. Default: 'Bilinmeyen'.
    .PARAMETER Write
        ScriptBlock to execute safely under the named registry mutex.
    .PARAMETER TimeoutSeconds
        Lock acquisition timeout in seconds (1-300, default: 30).
    .PARAMETER SelectedKeys
        List of selected tweak keys to evaluate for conflicts.
    .PARAMETER GetPlan
        Switch to generate and return a full execution plan for the selected keys.
    .PARAMETER Component
        Logging component name for conflict messages.
    .OUTPUTS
        Result of the guarded scriptblock, conflict-resolved string array, plan object, or boolean.
    #>
    [CmdletBinding(DefaultParameterSetName = 'Init')]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [Parameter(ParameterSetName = 'GuardedWrite', Mandatory = $true)]
        [string]$Path,

        [Parameter(ParameterSetName = 'GuardedWrite', Mandatory = $true)]
        [string]$Name,

        [Parameter(ParameterSetName = 'GuardedWrite')]
        [string]$Owner = "Bilinmeyen",

        [Parameter(ParameterSetName = 'GuardedWrite', Mandatory = $true)]
        [scriptblock]$Write,

        [Parameter(ParameterSetName = 'GuardedWrite')]
        [ValidateRange(1, 300)]
        [int]$TimeoutSeconds = 30,

        [Parameter(ParameterSetName = 'ResolveConflicts', Mandatory = $true)]
        [AllowEmptyCollection()]
        [string[]]$SelectedKeys,

        [Parameter(ParameterSetName = 'ResolveConflicts')]
        [switch]$GetPlan,

        [Parameter(ParameterSetName = 'ResolveConflicts')]
        [string]$Component = "RegistryGuard"
    )

    if ($PSCmdlet.ParameterSetName -eq 'GuardedWrite' -or ($Path -and $Name -and $Write)) {
        return (Invoke-KaanGuardedRegistryWrite `
            -Path $Path `
            -Name $Name `
            -Owner $Owner `
            -Write $Write `
            -TimeoutSeconds $TimeoutSeconds)
    }

    if ($PSCmdlet.ParameterSetName -eq 'ResolveConflicts' -or $null -ne $SelectedKeys) {
        if ($GetPlan) {
            return (Get-KaanSelectionPlan -SelectedKeys $SelectedKeys -Component $Component)
        }
        return (Resolve-KaanSelectionConflicts -SelectedKeys $SelectedKeys -Component $Component)
    }

    if ($null -ne $sync) {
        $syncLocked = $false
        if ($sync -is [System.Collections.IDictionary] -and $null -ne $sync.SyncRoot) {
            [System.Threading.Monitor]::Enter($sync.SyncRoot)
            $syncLocked = $true
        }
        try {
            if (-not $sync.ContainsKey("KaanRegistryOwners") -or $null -eq $sync.KaanRegistryOwners) {
                $sync.KaanRegistryOwners = [System.Collections.Hashtable]::Synchronized(@{})
            }
        } finally {
            if ($syncLocked) { [System.Threading.Monitor]::Exit($sync.SyncRoot) }
        }
    }
    return $true
}
