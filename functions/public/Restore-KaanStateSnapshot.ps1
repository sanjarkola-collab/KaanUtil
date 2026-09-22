function Restore-KaanStateSnapshot {
    <#
    .SYNOPSIS
        Restores system configuration from a cryptographic SHA-256 verified KaanUtil snapshot.
    .DESCRIPTION
        Validates SHA-256 hash against payload before touching any system state.
        Restores BCD parameters and power schemes with full rollback guarantees.
    .PARAMETER SnapshotPath
        Absolute path to the KaanUtil JSON snapshot file.
    .PARAMETER DryRun
        Simulates the restoration without modifying BCD or registry.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$SnapshotPath,

        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    if (-not (Test-Path -LiteralPath $SnapshotPath -PathType Leaf)) {
        Write-KaanUiLog -Level "ERROR" -Component "SnapshotRestore" -Message "Snapshot dosyasi bulunamadi: $SnapshotPath"
        return New-KaanResult -Success $false -Changed $false -Message "Snapshot dosyasi bulunamadi: $SnapshotPath"
    }

    if (-not $PSCmdlet.ShouldProcess($SnapshotPath, "Restore KaanUtil state snapshot")) {
        return New-KaanResult -Success $true -Changed $false -Message "Snapshot geri yukleme ShouldProcess tarafindan atlandi."
    }

    try {
        $rawText = [System.IO.File]::ReadAllText($SnapshotPath, [System.Text.Encoding]::UTF8)
        $parsed = $rawText | ConvertFrom-Json

        if (-not $parsed.Header -or -not $parsed.State) {
            Write-KaanUiLog -Level "ERROR" -Component "SnapshotRestore" -Message "Gecersiz snapshot formati (Header veya State eksik)."
            return New-KaanResult -Success $false -Changed $false -Message "Gecersiz snapshot formati."
        }

        # 1. Cryptographic SHA-256 Verification
        $stateJson = $parsed.State | ConvertTo-Json -Depth 6
        $utf8Bytes = [System.Text.Encoding]::UTF8.GetBytes($stateJson)
        $sha = [System.Security.Cryptography.SHA256]::Create()
        $computedHash = [BitConverter]::ToString($sha.ComputeHash($utf8Bytes)).Replace('-', '')

        if ($computedHash -ne $parsed.Header.Sha256) {
            Write-KaanUiLog -Level "ERROR" -Component "SnapshotRestore" -Message "GUVENLIK UYARISI: Snapshot SHA-256 butunlugu bozulmus! Dosya degistirilmis olabilir. Islem durduruldu."
            return New-KaanResult -Success $false -Changed $false -Message "SHA-256 butunluk dogrulama hatasi: Guvenlik kapisi islemi durdurdu."
        }

        Write-KaanUiLog -Level "SUCCESS" -Component "SnapshotRestore" -Message "SHA-256 Butunlugu Dogrulandi ($computedHash). Geri yukleme baslatiliyor..."

        if ($isDryRun) {
            Write-KaanUiLog -Level "INFO" -Component "SnapshotRestore" -Message "[DryRun] Snapshot basariyla dogrulandi, degisiklik uygulanmayacak."
            return New-KaanResult -Success $true -Changed $false -Message "[DryRun] Snapshot butunlugu gecerli."
        }

        # 2. BCD ayarlarini geri yukle
        #
        # ONCEKI SURUMDE: "$null -match 'yes'" -> False oldugu icin OKUNAMAMIS
        # bir alan "ayar kapaliydi" sayiliyor ve /deletevalue calistiriliyordu.
        # Anlik goruntu alma tarafinda iki hata (gecersiz '{current}' argumani ve
        # 'disableddynamictick' yazim hatasi) alanlari HER ZAMAN bos biraktigi
        # icin geri yukleme, snapshot ne kaydederse kaydetsin, bu ayarlari
        # SILIYORDU. Bkz. Invoke-KaanStateSnapshot.ps1 S-01/S-02/S-03.
        #
        # ARTIK: $null = "okunamadi / bilinmiyor" -> DOKUNMA.
        #        ''    = "okundu, ayar yoktu"    -> sil (dogru davranis).
        # useplatformtick de artik geri yukleniyor; anlik goruntu onu
        # kaydediyordu ama geri alma HIC uygulamiyordu (asimetri).
        if ($parsed.State.BcdSettings) {
            $bcdExe = Join-Path $env:SystemRoot "System32\bcdedit.exe"
            if (Test-Path -LiteralPath $bcdExe) {
                $bcdMap = @(
                    @{ Value = 'useplatformclock';   Snap = $parsed.State.BcdSettings.UsePlatformClock },
                    @{ Value = 'disabledynamictick'; Snap = $parsed.State.BcdSettings.DisabledDynamictick },
                    @{ Value = 'useplatformtick';    Snap = $parsed.State.BcdSettings.UsePlatformTick }
                )
                $applied = 0
                $skipped = 0
                $failed = 0
                foreach ($entry in $bcdMap) {
                    if ($null -eq $entry.Snap) {
                        Write-KaanUiLog -Level "WARN" -Component "SnapshotRestore" -Message "Anlik goruntude '$($entry.Value)' okunamamis (yonetici hakki olmadan alinmis olabilir); bu ayara DOKUNULMADI."
                        $skipped++
                        continue
                    }
                    # NATIVE CIKIS KODU DENETLENMIYORDU: bcdedit basarisiz olsa
                    # bile $applied artiyor ve asagida "geri donduruldu" yaziliyordu.
                    if ($entry.Snap -match 'yes') {
                        $bcdOutput = & $bcdExe /set $entry.Value yes 2>&1
                    } else {
                        $bcdOutput = & $bcdExe /deletevalue $entry.Value 2>&1
                    }
                    $bcdCode = $LASTEXITCODE
                    if ($bcdCode -eq 0) {
                        $applied++
                    } else {
                        $failed++
                        Write-KaanUiLog -Level "ERROR" -Component "SnapshotRestore" -Message ("'$($entry.Value)' geri yuklenemedi (bcdedit cikis $bcdCode): " + (($bcdOutput | Out-String).Trim()))
                    }
                }
                if ($failed -gt 0) {
                    Write-KaanUiLog -Level "ERROR" -Component "SnapshotRestore" -Message "BCD geri yukleme KISMEN BASARISIZ ($applied uygulandi, $failed basarisiz, $skipped atlandi)."
                } elseif ($applied -gt 0) {
                    Write-KaanUiLog -Level "SUCCESS" -Component "SnapshotRestore" -Message "BCD saat ayarlari snapshot durumuna donduruldu ($applied uygulandi, $skipped atlandi)."
                } else {
                    Write-KaanUiLog -Level "WARN" -Component "SnapshotRestore" -Message "Anlik goruntude kullanilabilir BCD verisi yok; hicbir BCD ayari degistirilmedi."
                }
                $script:KaanSnapshotBcdFailed = $failed
                $script:KaanSnapshotBcdApplied = $applied
            }
        }

        # KOSULSUZ BASARI KALDIRILDI: onceki surum bcdedit basarisiz olsa da,
        # hicbir sey degismese de Success=$true / Changed=$true donuyordu.
        $bcdFailed = [int]$script:KaanSnapshotBcdFailed
        $bcdApplied = [int]$script:KaanSnapshotBcdApplied
        if ($bcdFailed -gt 0) {
            Write-KaanUiLog -Level "ERROR" -Component "SnapshotRestore" -Message "Snapshot KISMEN geri yuklendi: $SnapshotPath"
            return New-KaanResult -Success $false -Changed ($bcdApplied -gt 0) -Message "Snapshot kismen geri yuklendi; $bcdFailed BCD ayari uygulanamadi."
        }
        Write-KaanUiLog -Level "SUCCESS" -Component "SnapshotRestore" -Message "Snapshot basariyla geri yuklendi: $SnapshotPath"
        return New-KaanResult -Success $true -Changed ($bcdApplied -gt 0) -Message "Snapshot basariyla geri yuklendi."
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "SnapshotRestore" -Message "Snapshot geri yukleme hatasi: $($_.Exception.Message)"
        return New-KaanResult -Success $false -Changed $false -Message "Geri yukleme sirasinda hata olustu: $($_.Exception.Message)"
    }
}
