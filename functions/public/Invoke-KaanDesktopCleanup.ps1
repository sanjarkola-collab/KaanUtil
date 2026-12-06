function Invoke-KaanDesktopCleanup {
    <#
    .SYNOPSIS
        Kurulum sirasinda olusan IZINSIZ masaustu kisayollarini anlik goruntu karsilastirmasiyla temizler.
    .DESCRIPTION
        Bircok kurucu, sessiz kurulumda bile masaustune kisayol birakir. Bu
        fonksiyon kurulum ONCESI bir anlik goruntu alir, kurulum SONRASI
        karsilastirir ve YALNIZCA arada olusan .lnk dosyalarini siler.

        GUVENLIK SINIRLARI (kasitli ve daraltilmis):
          - Yalnizca ".lnk" uzantili dosyalar silinir.
          - Yalnizca IKI dizinde islem yapilir: kullanici Masaustu ve
            %PUBLIC%\Desktop. Baska hicbir yol kabul edilmez.
          - Yalnizca anlik goruntude BULUNMAYAN dosyalar silinir; kullanicinin
            kendi kisayollari asla dokunulmaz.
          - Anlik goruntu YOKSA HICBIR SEY SILINMEZ. Referanssiz calistirma,
            masaustundeki her kisayolu "yeni" sayip silerdi - bu yikici hata
            acikca engellenir.
          - -DryRun silinecekleri yalnizca listeler.

        Anlik goruntu %ProgramData%\KaanToolbox\state\desktop-lnk-snapshot.json
        dosyasinda tutulur; boylece kurulum ile temizlik ayri oturumlarda da
        eslesebilir.
    .PARAMETER Snapshot
        Mevcut masaustu kisayollarinin anlik goruntusunu alir ve kaydeder.
    .PARAMETER RemoveNew
        Kayitli anlik goruntuden SONRA olusmus kisayollari kaldirir.
    .PARAMETER KeepSnapshot
        Temizlik sonrasi anlik goruntu dosyasini SILMEZ (art arda kurulumlar icin).
    .PARAMETER DryRun
        Hicbir dosya silmeden ne yapilacagini raporlar.
    .OUTPUTS
        [pscustomobject] Mode, Total, Removed, Skipped, Items
    #>
    [CmdletBinding(DefaultParameterSetName = 'Snapshot')]
    param(
        [Parameter(ParameterSetName = 'Snapshot')][switch]$Snapshot,
        [Parameter(ParameterSetName = 'Remove')][switch]$RemoveNew,
        [Parameter(ParameterSetName = 'Remove')][switch]$KeepSnapshot,
        [switch]$DryRun,
        [ValidateNotNullOrEmpty()]
        [string]$StatePath = "$env:ProgramData\KaanToolbox\state\desktop-lnk-snapshot.json"
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    # Izin verilen TEK iki dizin. Liste disi hicbir yol islenmez.
    $desktopRoots = @(
        [Environment]::GetFolderPath('Desktop'),
        (Join-Path $env:PUBLIC 'Desktop')
    ) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) -and (Test-Path -LiteralPath $_ -PathType Container) } |
        Select-Object -Unique

    function Get-KaanDesktopLnk {
        $found = [System.Collections.Generic.List[string]]::new()
        foreach ($root in $desktopRoots) {
            try {
                foreach ($file in @(Get-ChildItem -LiteralPath $root -Filter *.lnk -File -Force -ErrorAction Stop)) {
                    $found.Add($file.FullName)
                }
            } catch {
                Write-KaanUiLog -Level "WARN" -Component "DesktopCleanup" -Message "Masaustu taranamadi ($root): $($_.Exception.Message)"
            }
        }
        return $found.ToArray()
    }

    # ---------------- Anlik goruntu ----------------
    if (-not $RemoveNew -and ($PSCmdlet.ParameterSetName -eq 'Snapshot' -or $Snapshot)) {
        $current = @(Get-KaanDesktopLnk)

        if ($isDryRun) {
            Write-KaanUiLog -Level "INFO" -Component "DesktopCleanup" -Message "[DryRun] $($current.Count) masaustu kisayolu anlik goruntuye alinacakti."
            return [pscustomobject]@{ Mode = 'Snapshot'; Total = $current.Count; Removed = 0; Skipped = 0; Items = $current }
        }

        try {
            $directory = Split-Path -Parent $StatePath
            if (-not (Test-Path -LiteralPath $directory -PathType Container)) {
                New-Item -ItemType Directory -Path $directory -Force -ErrorAction Stop | Out-Null
            }
            ([pscustomobject]@{
                Version   = 1
                TakenAt   = (Get-Date).ToString('o')
                Shortcuts = $current
            } | ConvertTo-Json -Depth 4) | Set-Content -LiteralPath $StatePath -Encoding UTF8 -ErrorAction Stop
        } catch {
            Write-KaanUiLog -Level "ERROR" -Component "DesktopCleanup" -Message "Anlik goruntu kaydedilemedi: $($_.Exception.Message)"
            return [pscustomobject]@{ Mode = 'Snapshot'; Total = $current.Count; Removed = 0; Skipped = 0; Items = @() }
        }

        Write-KaanUiLog -Level "SUCCESS" -Component "DesktopCleanup" -Message "$($current.Count) masaustu kisayolu anlik goruntuye alindi."
        return [pscustomobject]@{ Mode = 'Snapshot'; Total = $current.Count; Removed = 0; Skipped = 0; Items = $current }
    }

    # ---------------- Yeni olusanlari kaldir ----------------
    if (-not (Test-Path -LiteralPath $StatePath -PathType Leaf)) {
        # REFERANSSIZ SILME YASAK: anlik goruntu yoksa her kisayol "yeni"
        # sayilir ve masaustu tamamen bosaltilirdi.
        Write-KaanUiLog -Level "WARN" -Component "DesktopCleanup" -Message "Anlik goruntu YOK; hicbir kisayol silinmedi. Once -Snapshot calistirin."
        return [pscustomobject]@{ Mode = 'RemoveNew'; Total = 0; Removed = 0; Skipped = 0; Items = @() }
    }

    try {
        $saved = Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "DesktopCleanup" -Message "Anlik goruntu okunamadi; silme yapilmadi: $($_.Exception.Message)"
        return [pscustomobject]@{ Mode = 'RemoveNew'; Total = 0; Removed = 0; Skipped = 0; Items = @() }
    }

    # Karsilastirma ORDINAL yapilir. tr-TR'de kulture duyarli karsilastirma
    # "I/i" yuzunden yanlis eslesme uretebilir ve kullanicinin kendi kisayolu
    # "yeni" sanilip SILINEBILIRDI.
    $before = [System.Collections.Generic.HashSet[string]]::new(
        [string[]]@($saved.Shortcuts), [StringComparer]::OrdinalIgnoreCase)

    $after = @(Get-KaanDesktopLnk)
    $new = @($after | Where-Object { -not $before.Contains($_) })

    if ($new.Count -eq 0) {
        Write-KaanUiLog -Level "SUCCESS" -Component "DesktopCleanup" -Message "Yeni masaustu kisayolu olusmamis; temizlenecek bir sey yok."
        if (-not $KeepSnapshot -and -not $isDryRun) { Remove-Item -LiteralPath $StatePath -Force -ErrorAction SilentlyContinue }
        return [pscustomobject]@{ Mode = 'RemoveNew'; Total = $after.Count; Removed = 0; Skipped = 0; Items = @() }
    }

    if ($isDryRun) {
        foreach ($lnk in $new) {
            Write-KaanUiLog -Level "INFO" -Component "DesktopCleanup" -Message "[DryRun] Silinecekti: $(Split-Path -Leaf $lnk)"
        }
        return [pscustomobject]@{ Mode = 'RemoveNew'; Total = $after.Count; Removed = 0; Skipped = $new.Count; Items = $new }
    }

    $removed = 0
    $skipped = 0
    foreach ($lnk in $new) {
        # Ikinci savunma katmani: silmeden ONCE yolun izin verilen bir masaustu
        # dizininde ve .lnk oldugu YENIDEN dogrulanir.
        $parent = Split-Path -Parent $lnk
        $inAllowedRoot = @($desktopRoots | Where-Object { [string]::Equals($_, $parent, [StringComparison]::OrdinalIgnoreCase) }).Count -gt 0
        if (-not $inAllowedRoot -or -not $lnk.EndsWith('.lnk', [StringComparison]::OrdinalIgnoreCase)) {
            $skipped++
            Write-KaanUiLog -Level "WARN" -Component "DesktopCleanup" -Message "Kapsam disi yol atlandi: $lnk"
            continue
        }
        try {
            Remove-Item -LiteralPath $lnk -Force -ErrorAction Stop
            $removed++
            Write-KaanUiLog -Level "INFO" -Component "DesktopCleanup" -Message "Kisayol silindi: $(Split-Path -Leaf $lnk)"
        } catch {
            $skipped++
            Write-KaanUiLog -Level "WARN" -Component "DesktopCleanup" -Message "Kisayol silinemedi ($(Split-Path -Leaf $lnk)): $($_.Exception.Message)"
        }
    }

    if (-not $KeepSnapshot) { Remove-Item -LiteralPath $StatePath -Force -ErrorAction SilentlyContinue }

    Write-KaanUiLog -Level "SUCCESS" -Component "DesktopCleanup" -Message "Masaustu temizligi: $removed silindi, $skipped atlandi."
    return [pscustomobject]@{ Mode = 'RemoveNew'; Total = $after.Count; Removed = $removed; Skipped = $skipped; Items = $new }
}
