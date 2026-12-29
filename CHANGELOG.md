# Changelog

Tüm önemli değişiklikler bu dosyada belgelenir.

## [v26.12.29] - 2026-12-29 (Yayın Onayı Bekliyor)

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
