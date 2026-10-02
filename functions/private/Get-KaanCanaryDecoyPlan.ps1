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
        backup Invoke-KaanCanarySentry -Decommission restores.
    .OUTPUTS
        PSCustomObject: VaultDir, ManifestFile, AuditBackupFile, Decoys (Name, Path, AppRoot)
    #>
    [CmdletBinding()]
    param()

    $appData = [Environment]::GetFolderPath([Environment+SpecialFolder]::ApplicationData)
    $localAppData = [Environment]::GetFolderPath([Environment+SpecialFolder]::LocalApplicationData)
    $vaultDir = Join-Path ([Environment]::GetFolderPath([Environment+SpecialFolder]::UserProfile)) '.kaan_canary_vault'

    $decoys = @(
        @{ Name = 'Telegram tdata'; AppRoot = "$appData\Telegram Desktop"; Path = "$appData\Telegram Desktop\tdata\key_datas" },
        @{ Name = 'Exodus'; AppRoot = "$appData\Exodus"; Path = "$appData\Exodus\exodus.wallet\seed.seco" },
        @{ Name = 'Electrum'; AppRoot = "$appData\Electrum"; Path = "$appData\Electrum\wallets\default_wallet" },
        @{ Name = 'Atomic Wallet'; AppRoot = "$appData\atomic"; Path = "$appData\atomic\Local Storage\leveldb\000003.log" },
        @{ Name = 'Chrome cookies'; AppRoot = "$localAppData\Google\Chrome"; Path = "$localAppData\Google\Chrome\User Data\Default\Network\Cookies" },
        @{ Name = 'Brave cookies'; AppRoot = "$localAppData\BraveSoftware\Brave-Browser"; Path = "$localAppData\BraveSoftware\Brave-Browser\User Data\Default\Network\Cookies" },
        @{ Name = 'Yandex cookies'; AppRoot = "$localAppData\Yandex\YandexBrowser"; Path = "$localAppData\Yandex\YandexBrowser\User Data\Default\Network\Cookies" },
        @{ Name = 'Opera cookies'; AppRoot = "$appData\Opera Software\Opera Stable"; Path = "$appData\Opera Software\Opera Stable\Network\Cookies" },
        @{ Name = 'Discord tokens'; AppRoot = "$appData\Discord"; Path = "$appData\Discord\Local Storage\leveldb\000005.ldb" },
        @{ Name = 'Discord Canary tokens'; AppRoot = "$appData\discordcanary"; Path = "$appData\discordcanary\Local Storage\leveldb\000005.ldb" },
        @{ Name = 'FileZilla credentials'; AppRoot = "$appData\FileZilla"; Path = "$appData\FileZilla\sitemanager.xml" },
        @{ Name = 'WinSCP sessions'; AppRoot = "$appData\WinSCP"; Path = "$appData\WinSCP\WinSCP.ini" },
        @{ Name = 'Total Commander FTP'; AppRoot = "$appData\GHISLER"; Path = "$appData\GHISLER\wcx_ftp.ini" }
    )

    [pscustomobject]@{
        VaultDir        = $vaultDir
        ManifestFile    = Join-Path $vaultDir 'canary_manifest.json'
        AuditBackupFile = Join-Path $vaultDir 'audit_filesystem_original.json'
        Decoys          = @($decoys | ForEach-Object { [pscustomobject]$_ })
        # Before this plan the decoys lived in these folders; -Decommission still removes them
        LegacyRoots     = @("$appData\KaanDecoy", "$localAppData\KaanDecoy")
    }
}
