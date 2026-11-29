function Get-KaanCanaryDecoyPlan {
    <#
    .SYNOPSIS
        Lists where Canary Sentry places its decoys and where it keeps its records.
    .DESCRIPTION
        Each decoy sits at the path RedLine, Vidar and Lumma read for a program's secrets:
        Telegram's tdata, wallet files and Chromium cookie stores. A decoy is planted only
        when that program is not installed (AppRoot is missing), so a real profile, cookie
        database or wallet is never written to.

        VaultDir holds the manifest Invoke-KaanStealerHunter checks and the audit policy
        backup Invoke-KaanCanarySentry -Decommission restores. It is a hardened ProgramData
        folder (Set-KaanSecureDirectory): -Decommission deletes files as administrator from what
        the manifest says, so a standard user must not be able to write it. The manifest is per
        user (decoy paths are in that user's profile); the audit backup is machine-wide.

        LegacyVaultDir is %USERPROFILE%\.kaan_canary_vault, where earlier versions kept both; it
        is still read so existing decoys can be removed, under the same path checks.
    .OUTPUTS
        PSCustomObject: VaultDir, ManifestFile, AuditBackupFile, LegacyVaultDir, LegacyManifestFile,
        LegacyAuditBackupFile, Decoys (Name, Path, AppRoot, Root), LegacyRoots
    #>
    [CmdletBinding()]
    param()

    $appData = [Environment]::GetFolderPath([Environment+SpecialFolder]::ApplicationData)
    $localAppData = [Environment]::GetFolderPath([Environment+SpecialFolder]::LocalApplicationData)
    $legacyVaultDir = Join-Path ([Environment]::GetFolderPath([Environment+SpecialFolder]::UserProfile)) '.kaan_canary_vault'
    $vaultDir = Join-Path $env:ProgramData 'KaanToolbox\state\canary'
    $userSid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value

    # Root: the profile folder the decoy lives under; folders above it are never created or removed
    $decoys = @(
        @{ Name = 'AppData passwords'; Root = $appData; AppRoot = "$appData\passwords.txt"; Path = "$appData\passwords.txt" },
        @{ Name = 'AppData wallet backup'; Root = $appData; AppRoot = "$appData\wallet_backup.json"; Path = "$appData\wallet_backup.json" },
        @{ Name = 'Telegram tdata'; Root = $appData; AppRoot = "$appData\Telegram Desktop"; Path = "$appData\Telegram Desktop\tdata\key_datas" },
        @{ Name = 'Exodus'; Root = $appData; AppRoot = "$appData\Exodus"; Path = "$appData\Exodus\exodus.wallet\seed.seco" },
        @{ Name = 'Electrum'; Root = $appData; AppRoot = "$appData\Electrum"; Path = "$appData\Electrum\wallets\default_wallet" },
        @{ Name = 'Atomic Wallet'; Root = $appData; AppRoot = "$appData\atomic"; Path = "$appData\atomic\Local Storage\leveldb\000003.log" },
        @{ Name = 'Chrome cookies'; Root = $localAppData; AppRoot = "$localAppData\Google\Chrome"; Path = "$localAppData\Google\Chrome\User Data\Default\Network\Cookies" },
        @{ Name = 'Brave cookies'; Root = $localAppData; AppRoot = "$localAppData\BraveSoftware\Brave-Browser"; Path = "$localAppData\BraveSoftware\Brave-Browser\User Data\Default\Network\Cookies" },
        @{ Name = 'Yandex cookies'; Root = $localAppData; AppRoot = "$localAppData\Yandex\YandexBrowser"; Path = "$localAppData\Yandex\YandexBrowser\User Data\Default\Network\Cookies" },
        @{ Name = 'Opera cookies'; Root = $appData; AppRoot = "$appData\Opera Software\Opera Stable"; Path = "$appData\Opera Software\Opera Stable\Network\Cookies" },
        @{ Name = 'Discord tokens'; Root = $appData; AppRoot = "$appData\Discord"; Path = "$appData\Discord\Local Storage\leveldb\000005.ldb" },
        @{ Name = 'Discord Canary tokens'; Root = $appData; AppRoot = "$appData\discordcanary"; Path = "$appData\discordcanary\Local Storage\leveldb\000005.ldb" },
        @{ Name = 'FileZilla credentials'; Root = $appData; AppRoot = "$appData\FileZilla"; Path = "$appData\FileZilla\sitemanager.xml" },
        @{ Name = 'WinSCP sessions'; Root = $appData; AppRoot = "$appData\WinSCP"; Path = "$appData\WinSCP\WinSCP.ini" },
        @{ Name = 'Total Commander FTP'; Root = $appData; AppRoot = "$appData\GHISLER"; Path = "$appData\GHISLER\wcx_ftp.ini" }
    )

    [pscustomobject]@{
        VaultDir              = $vaultDir
        ManifestFile          = Join-Path $vaultDir ("canary_manifest_{0}.json" -f $userSid)
        AuditBackupFile       = Join-Path $vaultDir 'audit_filesystem_original.json'
        LegacyVaultDir        = $legacyVaultDir
        LegacyManifestFile    = Join-Path $legacyVaultDir 'canary_manifest.json'
        LegacyAuditBackupFile = Join-Path $legacyVaultDir 'audit_filesystem_original.json'
        Decoys                = @($decoys | ForEach-Object { [pscustomobject]$_ })
        # Before this plan the decoys lived in these folders; -Decommission still removes them
        LegacyRoots     = @("$appData\KaanDecoy", "$localAppData\KaanDecoy")
    }
}
