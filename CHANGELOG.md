# Changelog

Tüm önemli değişiklikler bu dosyada belgelenir.

## [v26.12.30] - 2026-12-30

### Eklenenler
- **6 Bloklu AST `arsenik-cli` Senkronizasyonu (`v1.3.0` / `cba48a3`)**:
  - `tools/Sync-KaanProfile.ps1` ve `tools/Test-KaanProfileSync.ps1` 6 deterministik bloğa (`CORE`, `SYSTEM`, `TOOLS`, `SPEEDTEST`, `DNS`, `DIAGNOSTICS`; toplam **216** fonksiyon, **8** `#region`, **8** load-time statement, **0** yineleme) genişletildi.
  - `CORE` bloğu eklendi: `Format-KaanProfileSize`, `which`, `touch`, `grep`, `venv`, `gs`..`gundo`, `view`, `mkcd`, `tree`, `fz`, `ep`, zero-process Git rozetleri (`Get-ArsenikGitBranch`: `|MERGING`/`|REBASING`/`|CHERRY`) ve OSC 9;9 CWD `prompt`.
  - `SYSTEM` bloğu genişletildi: `guncelle`, `guncelle-tam`, `guncelle-sistem`, `wau`, `Get-KaanProfileNativeSudo`, `su` (KaanUtil `driverguncelle` sarmalayıcısı korundu).
  - `assets/KaanProfile.ps1` Region [2] `Initialize-KaanProfileReadLine`: `PSReadLine` `-AddToHistoryHandler` sır-sızıntı koruması, `-HistoryNoDuplicates`, `Alt+Left/RightArrow`, `Ctrl+Backspace` ve `F2` (`2.2+`).
  - Modüler `speedtest` (`Get-ArsenikSpeedComparison`, `Export-ArsenikSpeedReport`, `-CompareLast`, Markdown/CSV dışa aktarma) ve `otokapat -Test -Json` eşitlendi.
- **2026+ Windows AI / Gizlilik / Güvenlik & Sistem Doktoru**:
  - MIT **Raphire/Win11Debloat** `#1004`: `Get-KaanAiPolicyCatalog.ps1` içine `CopilotCoworkToolActionsEnabled`, `RemixAvailability`, `BlueprintGWAAvailability` (`0`).
  - MIT **Raphire/Win11Debloat** `#1000/#1001/#1002` & **HotCakeX/Harden-Windows-Security**: `config/kaantweaks.json` Order 34 (`AddressBarTrendingSuggestEnabled`, `ShowPDFDefaultRecommendationsEnabled`) ve Orders 37–39 (`WPFTweaksDisableOfficeCopilot`, `WPFTweaksDisableCloudSearch`, `WPFTweaksHardenLlmnrMulticast`); tümü tek-sahip ve LIFO geri alınabilir.
  - MIT **farag2/Sophia-Script-for-Windows** ilhamlı `Invoke-KaanSystemDoctor.ps1`: salt okunur `FirmwareMode` (`UEFI`/`Legacy`/`Unknown`), `SecureBootEnabled` ve `CryptSvc`/`UsoSvc` kontrolü.
- **Katalog, Yerelleştirme & Çevrimdışı Varlıklar**:
  - `config/applications.json`: **150** yeni doğrulanmış bare Scoop ID (`ScoopInstaller/Main` & `Extras`, toplam **161/395** aktif).
  - `config/locales/{tr-TR,en-US}.json`: 6 anahtardan 11 simetrik bölüme (`dialogs`, `warnings`, `status`, `filters`, `shortcuts`) genişletildi + `pester/locales-parity.Tests.ps1`.
  - `assets/offline/manifest.json`: `stevenblack-hosts.zip` (`4,708,529` B) ve `HardeningKitty.zip` (`1,282,048` B, sabit commit `da097607`) güncellendi.
- **CI/CD & Çapraz-Repo Drift Otomasyonu**:
  - `.github/workflows/unittests.yaml`: `arsenik-cli` checkout'undan `continue-on-error` kaldırıldı; `test-winps51` Windows PowerShell 5.1 sözleşme testi işi eklendi.
  - `.github/workflows/ci-release.yml`: `arsenik-cli` checkout'undan `continue-on-error` kaldırıldı.
  - `.github/workflows/sync-arsenik-profile.yml`: haftalık + `workflow_dispatch` otomatik drift tespit ve doğrulamalı PR akışı eklendi.
- **Test & CI Genişletmeleri**: `pester/locales-parity.Tests.ps1` (`Get-KaanLocalizedString` dahil), `pester/nextdns-helpers.Tests.ps1`, `pester/monolith-helpers.Tests.ps1`, `pester/public-audits-and-guards.Tests.ps1` (14 önceden testsiz public fonksiyon) eklendi; `Get-KaanTrimPolicyAudit.ps1` `tr-TR` güvenli hale getirildi; `tools/Test-KaanProfileSync.ps1` ve `unittests.yaml` (`test-winps51`) WinPS 5.1 `RemoteException` korumasıyla düzeltildi; `.github/workflows/build.yml` içine deterministik WinPS 5.1 == PS 7+ `Compile.ps1 -Release` ve `KaanUtil_Release.zip < 2 MB` kapıları eklendi.

### Değiştirilenler (Refactor & Paket Bütçesi)
- **`Compile.ps1` + `Resolve-KaanBundledScript.ps1`**: `RAW:` birebir here-string gömme + AST güvenli yorum sıkıştırma (yalnızca `functions\**\*.ps1`, `config\*.json` bayt-özdeş) ve **184** kayıpsız PNG ikon optimizasyonu ile `output/KaanUtil_Release.zip` **1,856.3 KB (`1.81 MB`) -> 1,506.0 KB (`1.47 MB`)** (`-350.3 KB` / `-18.9%`) seviyesine indirildi.
- **5 Monolit Dosya Bölme**: `Invoke-WPFUIElements.ps1` -> `Build-KaanUiElementHelpers.ps1`; `Invoke-KaanNextDnsApi.ps1` -> `Get-KaanNextDnsConfig.ps1` + `Show-KaanNextDnsConfigDialog.ps1`; `Invoke-WPFButton.ps1` -> `Invoke-KaanButtonHelpers.ps1`; `Save-KaanTweakBackup.ps1` -> `ConvertTo-KaanRegExportContent.ps1` + `KaanRevertTransaction.ps1`; `Invoke-KaanWindowsPolish.ps1` -> `Invoke-KaanPolicyLedger.ps1`.

## [v26.12.29] - 2026-12-29

### Eklenenler
- **Yeni Geri Alınabilir Gizlilik & Sertleştirme Tweak'leri** (`config/kaantweaks.json`, Orders 29–36):
  - Clean-room **AtlasOS v0.6.2** (GPL-3.0 -> temiz oda yeniden yazım): `WPFTweaksAtlasFaultTolerantHeap`, `WPFTweaksAtlasTimerCoalescing`, `WPFTweaksAtlasDisableSleepStudyAndAppArchiving`, `WPFTweaksAtlasHardenRemoteAssistance`.
  - MIT **builtbybel/CrapFixer**, **HotCakeX/Harden-Windows-Security**, **farag2/Sophia-Script-for-Windows**: `WPFTweaksCrapFixerAutoRunHardening`, `WPFTweaksCrapFixerEdgeHardening`, `WPFTweaksCrapFixerSpeechAndNarratorPrivacy`, `WPFTweaksWin11StartMorePinsLayout`.
- **2026 Derin AI Temizliği** (`functions/private/Get-KaanAiPolicyCatalog.ps1`):
  - MIT **zoicware/RemoveWindowsAI** kaynaklı 17 yeni politika anahtarı (`AllowRecallExport`, `DisableAgentConnectors`, `DisableAgentWorkspaces`, `DisableRemoteAgentConnectors`, `LetAppsAccessSystemAIModels`, `LetAppsAccessForegroundText`, `SetCopilotHardwareKey`, `DisableCopilotPinScreen`, `AutoStartDelayEnabled`, `IsCompanionWindowAvailable`, `AgentActivationEnabled`, `InsightsEnabled`, `AllowBrowsingWithCopilot`, `CopilotNewTabPageEnabled`, `M365LinksAutoOpenCopilotEnabled`, `CopilotAddressBarSuggestionsEnabled`, `disabletraining`).
- **Sistem Doktoru** (`functions/public/Invoke-KaanSystemDoctor.ps1`, MIT **farag2/Sophia-Script-for-Windows** ilhamlı):
  - Salt okunur bekleyen yeniden başlatma tespiti (`RebootReasons`: CBS, Windows Update, PendingFileRenameOperations, DISM 3010) ve Birleşik Yazma Filtresi (`UwfProtected` / `uwfvol`) uyarısı.
- **arsenik-cli Tam AST Senkronizasyonu** (`assets/KaanProfile.ps1`, `tools/Sync-KaanProfile.ps1`, `tools/Test-KaanProfileSync.ps1`):
  - 5 deterministik blok (`SYSTEM`, `TOOLS`, `SPEEDTEST`, `DNS`, `DIAGNOSTICS`) ile Speedtest v3.6 (`Get-ArsenikSpeedProfileCatalog`, `Get-ArsenikSpeedProfileVerdict`, `hiz-profil -List`, CGNAT tespiti, `Show-ArsenikSpeedHistory -ProfileFilter -Json`), `zd`, `dosya-hash`, `profil-bench`, `env-bul`, `git-ozet` eşitlendi.
- **Boyut Optimizasyonu**:
  - `assets/wallpaper.jpg` (`1920x1080` korunarak progressive optimize edildi) ile `KaanUtil_Release.zip` `< 2 MB` bütçesi için geniş boşluk sağlandı.

### Düzeltilenler
- `WPFTweaksAtlasHardenRemoteAssistance` `fAllowFullControl` `OriginalValue` değeri canlı Windows 11 varsayılanı `1` olarak düzeltildi.
- Temiz `-NoProfile` CI runner hataları: `pester/profile-commands.Tests.ps1` (`Get-KaanUtilRoot`) ve `pester/profile-system.Tests.ps1` (`ports`).
- `.github/workflows/ci-release.yml`: `softprops/action-gh-release` `v3.1.0 -> v3.1.1` (Dependabot PR #14 ile uyumlu).

## [v26.12.28] - 2026-12-28
- 5 bloklu AST `Sync-KaanProfile.ps1` / `Test-KaanProfileSync.ps1`, Win11Debloat 2026 tweak'leri (Orders 25–28), WPF High-DPI & `#AARRGGBB` / DWM önbelleği / `Ctrl+Shift+T`, `SystemDoctor` DISM `3010` / WMI doğrulama, `OrphanAudit` ve `StealerSentryV2` iyileştirmeleri, 116 PNG optimizasyonu, çevrimdışı varlık manifesti yenilemesi, `Compile.ps1` deterministik Base64.

## [v26.12.20] - 2026-12-20
- Önceki genel kararlı sürüm.
