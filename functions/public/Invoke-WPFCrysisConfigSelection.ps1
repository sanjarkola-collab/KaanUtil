function Get-KaanCrysisConfigEntries {
    <#
    .SYNOPSIS
        crysisconfig.json ogelerini ust veri anahtarlari haric dondurur.
    .OUTPUTS
        [pscustomobject[]] Key, Content, Category, Panel, Order, ExclusiveGroup, Type
    #>
    [CmdletBinding()]
    param()

    if ($null -eq $sync -or $null -eq $sync.configs -or $null -eq $sync.configs.crysisconfig) { return @() }

    $entries = New-Object System.Collections.Generic.List[object]
    foreach ($property in $sync.configs.crysisconfig.PSObject.Properties) {
        if ([string]$property.Name -like '_*') { continue }
        $value = $property.Value
        $parsedOrder = 9999
        if (-not [int]::TryParse([string]$value.Order, [ref]$parsedOrder)) { $parsedOrder = 9999 }

        $entries.Add([pscustomobject]@{
            Key            = [string]$property.Name
            Content        = if ($value.Content -is [array]) { [string]$value.Content[0] } else { [string]$value.Content }
            Category       = [string]$value.Category
            Panel          = [string]$value.Panel
            Order          = $parsedOrder
            ExclusiveGroup = [string]$value.ExclusiveGroup
            Description    = [string]$value.Description
            Type           = if ([string]::IsNullOrWhiteSpace([string]$value.Type)) { 'Checkbox' } else { [string]$value.Type }
        })
    }

    return $entries.ToArray()
}

function Get-KaanCrysisConfigPlan {
    <#
    .SYNOPSIS
        Secili CrysisConfig ogelerini calistirma sirasina dizer ve catismalari raporlar.
    .DESCRIPTION
        Ayni ExclusiveGroup icinden birden fazla oge secilmisse (or. iki farkli
        GoodbyeDPI profili) bu bir kullanici hatasidir: ikisi ard arda uygulanirsa
        yalniz sonuncusu gecerli olur ve arada gereksiz servis kurulup silinir.
        Boyle bir durumda plan URETILMEZ, catisma listesi dondurulur.
    .OUTPUTS
        [pscustomobject] Ordered (calisma sirasi), Conflicts (catisan gruplar), Unknown
    #>
    [CmdletBinding()]
    param([AllowNull()][string[]]$SelectedKeys)

    $catalog = @{}
    foreach ($entry in @(Get-KaanCrysisConfigEntries)) { $catalog[$entry.Key] = $entry }

    $known = New-Object System.Collections.Generic.List[object]
    $unknown = New-Object System.Collections.Generic.List[string]

    foreach ($key in @($SelectedKeys | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Unique)) {
        if ($catalog.ContainsKey($key)) { $known.Add($catalog[$key]) } else { $unknown.Add([string]$key) }
    }

    $conflicts = New-Object System.Collections.Generic.List[object]
    foreach ($group in ($known | Where-Object { -not [string]::IsNullOrWhiteSpace($_.ExclusiveGroup) } | Group-Object ExclusiveGroup)) {
        if ($group.Count -gt 1) {
            $conflicts.Add([pscustomobject]@{
                Group = [string]$group.Name
                Items = @($group.Group | ForEach-Object { $_.Content })
            })
        }
    }

    # YURUTME SIRASI, GORUNTU SIRASINDAN AYRIDIR.
    # Kategoriler arayuzde "01__Turkiye ISS Sansur Asma (GoodbyeDPI)" ve
    # "02__Siber & Ag Duzeltmeleri" seklinde numaralandigi icin duz
    # "Sort-Object Category" DPI kurulumunu DNS yapilandirmasindan ONCE
    # calistiriyordu. Dogru sira DNS -> DPI'dir: GoodbyeDPI baslatildiktan sonra
    # DNS'i degistirmek, servisin eski cozumleyiciyle ayaga kalkmasina ve VPN
    # bekcisinin yanlis durumla eslesmesine yol acar.
    # Asagidaki agirlik YALNIZCA calistirma sirasini belirler; kategori basliklari
    # ve arayuzdeki gorunum degismez.
    $phaseWeight = {
        param($Entry)
        $category = [string]$Entry.Category
        if ($category -match 'Siber\s*&\s*Ag|DNS')      { return 1 }   # once DNS/ag
        if ($category -match 'GoodbyeDPI|Sansur')        { return 2 }   # sonra DPI
        return 3                                                        # digerleri
    }

    $ordered = @($known |
        Sort-Object @{ Expression = { & $phaseWeight $_ } }, Category, Order, Content)

    return [pscustomobject]@{
        Ordered   = $ordered
        Conflicts = $conflicts.ToArray()
        Unknown   = $unknown.ToArray()
    }
}

function Update-KaanCrysisConfigSelectionSummary {
    <#
    .SYNOPSIS
        Alt durum cubugundaki secim sayacini gunceller.
    #>
    [CmdletBinding()]
    param()

    $count = if ($null -ne $sync -and $null -ne $sync.selectedConfigs) { $sync.selectedConfigs.Count } else { 0 }

    # "WPFCrysisConfigSelectionCount" XAML'de TANIMLI DEGIL: bu blok her zaman
    # $null kontrolune takilip sessizce hicbir sey yapmiyordu, yani secim sayaci
    # kullaniciya HIC gosterilmiyordu. Arayuzdeki gercek oge WPFCrysisConfigStatusText.
    Update-KaanUiDispatch {
        if ($sync.WPFCrysisConfigStatusText) {
            $sync.WPFCrysisConfigStatusText.Text = if ($count -gt 0) { "Secili yapilandirma: $count" } else { "Secili yapilandirma yok." }
        }
    }.GetNewClosure()
}

function Set-KaanCrysisConfigFilter {
    <#
    .SYNOPSIS
        CrysisConfig panelini kategori cipi ve arama metnine gore filtreler.
    .DESCRIPTION
        Onceki surum Border cocuklarinin ".Text" ozelligini okumaya calisiyordu;
        Invoke-WPFUIElements ise Border -> DockPanel -> StackPanel hiyerarsisi
        uretir ve hicbirinde Text yoktur. Sonuc: "Tumu" disindaki her cip TUM
        paneli gizliyor, arama kutusu da ayni sekilde her seyi siliyordu.

        Bu surum kontrolleri crysisconfig.json ust verisiyle eslestirir:
        her ogenin gorunurlugu kendi Category/Content/Description alanindan
        hesaplanir, kategori basliklari da altinda gorunur oge kalmadiysa gizlenir.
    #>
    [CmdletBinding()]
    param(
        [AllowNull()][string]$Category,
        [AllowNull()][string]$SearchText
    )

    if ($null -eq $sync -or $null -eq $sync.crysisconfigpanel) { return }

    $needle = if ($null -ne $SearchText) { $SearchText.Trim() } else { "" }
    $categoryVisibleCount = @{}

    foreach ($entry in @(Get-KaanCrysisConfigEntries)) {
        $control = $sync[$entry.Key]
        if ($null -eq $control) { continue }

        $categoryMatch = [string]::IsNullOrWhiteSpace($Category) -or ($entry.Category -like "*$Category*")
        $searchMatch = [string]::IsNullOrWhiteSpace($needle) -or
                       ($entry.Content -like "*$needle*") -or
                       ($entry.Description -like "*$needle*") -or
                       ($entry.Key -like "*$needle*")
        $visible = $categoryMatch -and $searchMatch

        # Onay kutusu yatay bir StackPanel, ToggleButton ise dogrudan dikey
        # kapsayicinin cocugudur. Yanlis ogeyi gizlemek tum sutunu yok eder,
        # bu yuzden yalniz ogeye OZEL sarmalayici gizlenir.
        $target = $control
        $parent = $control.Parent
        if ($parent -is [System.Windows.Controls.StackPanel] -and $parent.Orientation -eq [System.Windows.Controls.Orientation]::Horizontal) {
            $target = $parent
        } elseif ($parent -is [System.Windows.Controls.DockPanel]) {
            $target = $parent
        }

        $target.Visibility = if ($visible) { [System.Windows.Visibility]::Visible } else { [System.Windows.Visibility]::Collapsed }

        if (-not $categoryVisibleCount.ContainsKey($entry.Category)) { $categoryVisibleCount[$entry.Category] = 0 }
        if ($visible) { $categoryVisibleCount[$entry.Category]++ }
    }

    foreach ($categoryName in $categoryVisibleCount.Keys) {
        $label = $sync[$categoryName]
        if ($null -eq $label -or -not ($label -is [System.Windows.Controls.Label])) { continue }
        $label.Visibility = if ($categoryVisibleCount[$categoryName] -gt 0) { [System.Windows.Visibility]::Visible } else { [System.Windows.Visibility]::Collapsed }
    }
}

function Clear-WPFCrysisConfigSelection {
    <#
    .SYNOPSIS
        CrysisConfig panelindeki tum onay kutusu secimlerini kaldirir.
    #>
    [CmdletBinding()]
    param()

    foreach ($entry in @(Get-KaanCrysisConfigEntries | Where-Object { $_.Type -eq 'Checkbox' })) {
        $control = $sync[$entry.Key]
        if ($control -is [System.Windows.Controls.CheckBox]) { $control.IsChecked = $false }
    }

    if ($null -ne $sync.selectedConfigs) { $sync.selectedConfigs.Clear() }
    Update-KaanCrysisConfigSelectionSummary

    Update-KaanUiDispatch {
        if ($sync.WPFCrysisConfigStatusText) {
            $sync.WPFCrysisConfigStatusText.Text = "Secim temizlendi."
            $sync.WPFCrysisConfigStatusText.Foreground = "#9AA4B2"
        }
    }
}

function Invoke-WPFCrysisConfigSelectedActions {
    <#
    .SYNOPSIS
        CrysisConfig panelinde secili tum ogeleri arka planda sirayla calistirir.
    .DESCRIPTION
        WinUtil mantigi: kullanici istedigi kutulari isaretler, tek dugmeyle
        hepsi uygulanir. Islem sirasi kategori ve JSON'daki Order alanina gore
        belirlenir; boylece "DNS'i ayarla" gibi on kosullar "DPI profilini kur"
        adimindan once calisir.

        Ayni ExclusiveGroup'tan birden fazla oge secilmisse hicbir sey
        calistirilmaz ve kullaniciya hangi ogelerin catistigi soylenir.
    #>
    [CmdletBinding()]
    param()

    if ($sync.ProcessRunning -or $sync.Win11ISOProcessRunning) {
        Write-KaanUiLog -Level "WARN" -Component "CrysisConfig" -Message "Devam eden islem bitmeden yeni bir yapilandirma plani baslatilamaz."
        return
    }

    $plan = Get-KaanCrysisConfigPlan -SelectedKeys ([string[]]@($sync.selectedConfigs))

    if ($plan.Ordered.Count -eq 0) {
        [System.Windows.MessageBox]::Show(
            "Once CrysisConfig panelinden en az bir kutucuk isaretleyin.",
            "KaanUtil",
            [System.Windows.MessageBoxButton]::OK,
            [System.Windows.MessageBoxImage]::Information
        ) | Out-Null
        return
    }

    if ($plan.Conflicts.Count -gt 0) {
        $detail = ($plan.Conflicts | ForEach-Object { "- $($_.Group): " + ($_.Items -join " / ") }) -join "`r`n"
        [System.Windows.MessageBox]::Show(
            "Ayni gruptan yalniz BIR oge secilebilir. Asagidaki secimler birbiriyle catisiyor:`r`n`r`n$detail",
            "KaanUtil - catisan secim",
            [System.Windows.MessageBoxButton]::OK,
            [System.Windows.MessageBoxImage]::Warning
        ) | Out-Null
        Write-KaanUiLog -Level "WARN" -Component "CrysisConfig" -Message "Catisan secim nedeniyle plan calistirilmadi: $($plan.Conflicts.Group -join ', ')"
        return
    }

    $planKeys = @($plan.Ordered | ForEach-Object { $_.Key })
    $planLabels = @($plan.Ordered | ForEach-Object { $_.Content })

    $sync.ProcessRunning = $true
    Set-WinUtilTweaksProgressIndicator -Visible $true -Label "Yapilandirma plani baslatiliyor ($($planKeys.Count) oge)..." -Percent 0

    try {
        Invoke-WPFRunspace -OperationName "CrysisConfig selected actions" -ResetProcessRunning -ParameterList @(("planKeys", $planKeys), ("planLabels", $planLabels)) -ScriptBlock {
            param($planKeys, $planLabels)

            $failed = [System.Collections.Generic.List[string]]::new()
            try {
                for ($index = 0; $index -lt $planKeys.Count; $index++) {
                    $key = [string]$planKeys[$index]
                    $label = [string]$planLabels[$index]
                    Set-WinUtilTweaksProgressIndicator -Visible $true -Label "Uygulaniyor: $label" -Percent (($index / [Math]::Max($planKeys.Count, 1)) * 100)

                    try {
                        $actionOutput = @(Invoke-KaanCrysisConfigAction -ActionKey $key -DryRun:($sync.DryRun -eq $true))
                        if (@($actionOutput | Where-Object { $_ -is [bool] -and -not $_ }).Count -gt 0) {
                            $failed.Add($label)
                        }
                    } catch {
                        Write-KaanUiLog -Level "ERROR" -Component "CrysisConfig" -Message "Islem basarisiz ($key): $($_.Exception.Message)"
                        $failed.Add($label)
                    }
                }

                Set-WinUtilTweaksProgressIndicator -Visible $true -Label "Yapilandirma plani tamamlandi" -Percent 100

                if ($failed.Count -gt 0) {
                    $failedText = $failed -join ", "
                    Write-KaanUiLog -Level "WARN" -Component "CrysisConfig" -Message "$($planKeys.Count) ogeden $($failed.Count) tanesi basarisiz: $failedText"
                    Update-KaanUiDispatch {
                        if ($sync.WPFCrysisConfigStatusText) {
                            $sync.WPFCrysisConfigStatusText.Text = "$($failed.Count) oge basarisiz oldu; gunlugu inceleyin."
                            $sync.WPFCrysisConfigStatusText.Foreground = "#FF5555"
                        }
                    }.GetNewClosure()
                } else {
                    Write-KaanUiLog -Level "SUCCESS" -Component "CrysisConfig" -Message "$($planKeys.Count) yapilandirma ogesi basariyla tamamlandi."
                    Update-KaanUiDispatch {
                        if ($sync.WPFCrysisConfigStatusText) {
                            $sync.WPFCrysisConfigStatusText.Text = "Secili $($planKeys.Count) yapilandirma basariyla uygulandi."
                            $sync.WPFCrysisConfigStatusText.Foreground = "#39FF14"
                        }
                    }.GetNewClosure()
                }
            } catch {
                Write-KaanUiLog -Level "ERROR" -Component "CrysisConfig" -Message $_.Exception.Message
                Set-WinUtilTweaksProgressIndicator -Visible $true -Label "Yapilandirma plani basarisiz" -Percent 100
                Update-KaanUiDispatch {
                    if ($sync.WPFCrysisConfigStatusText) {
                        $sync.WPFCrysisConfigStatusText.Text = "Yapilandirma plani basarisiz oldu; gunlugu inceleyin."
                        $sync.WPFCrysisConfigStatusText.Foreground = "#FF5555"
                    }
                }
            } finally {
                $sync.ProcessRunning = $false
            }
        } | Out-Null
    } catch {
        $sync.ProcessRunning = $false
        Write-KaanUiLog -Level "ERROR" -Component "CrysisConfig" -Message "Arka plan islemi baslatilamadi: $($_.Exception.Message)"
        Set-WinUtilTweaksProgressIndicator -Visible $true -Label "Yapilandirma plani baslatilamadi" -Percent 100
        Update-KaanUiDispatch {
            if ($sync.WPFCrysisConfigStatusText) {
                $sync.WPFCrysisConfigStatusText.Text = "Yapilandirma plani baslatilamadi."
                $sync.WPFCrysisConfigStatusText.Foreground = "#FF5555"
            }
        }
    }
}

function Invoke-WPFCrysisConfigSelection {
    <#
    .SYNOPSIS
        CrysisConfig panelindeki secim islemlerini yonetir.
    #>
    [CmdletBinding()]
    param(
        [ValidateSet("Apply", "Clear", "Summary", "")]
        [string]$Action = "Apply"
    )

    switch ($Action) {
        "Clear"   { Clear-WPFCrysisConfigSelection }
        "Summary" { Update-KaanCrysisConfigSelectionSummary }
        default   { Invoke-WPFCrysisConfigSelectedActions }
    }
}

