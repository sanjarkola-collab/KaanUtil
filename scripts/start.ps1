<#
.NOTES
    Engine         : KaanUtil Pro Core
    Developer      : Kaan (@Diab0)
    Platform       : Windows 10 & 11 Optimization & Security Suite
    Version        : #{replaceme}

    Parameters     : the only argument contract of the compiled script. Start-KaanUtil.ps1 and
                     KaanUtil-Baslat.cmd forward to it and reflect these names; unknown names
                     and stray positional values fail parameter binding instead of being dropped.
      -Config <path|url>  import a selection file and apply it without a window
      -Preset <name>      apply a preset from config/preset.json without a window
      -OnlyApps <a,b>     install only these apps (catalog key or winget id)
      -ApplyAll           apply the recommended bundle (with -Preset/-Config: confirm that run)
      -Undo               revert the recorded parts of the recommended bundle
      -Action <name>      one fast path, see $script:KaanValidActions below
      -Terminal / -TUI    console dashboard instead of the window
      -Gui                the window (default)
      -DryRun             log what would change, change nothing ($sync.DryRun)
      -Offline            no network; skips the connectivity probe
      -Unattended         never prompt (headless runs only; also skips the key wait that keeps
                          an elevated child's console open)
    Exit codes     : 0 success, 1 failure, 2 nothing selected, 4 invalid argument.
                     An unknown parameter name or a stray positional value fails PowerShell's
                     own binding before any line of this script runs: a direct
                     'powershell -File KaanUtil.ps1' call then exits 1. Start-KaanUtil.ps1 and
                     KaanUtil-Baslat.cmd reflect the parameters first and return 4 for those.
                     -Action values and conflicting modes are checked here, before elevation.
                     -Preset and -OnlyApps names need preset.json and the app catalog, which
                     are embedded after this file, so scripts/main.ps1 checks them after
                     elevation (still exit 4).
#>

[CmdletBinding(PositionalBinding = $false)]
param (
    [string]$Config,
    # Checked against config/preset.json at run time (scripts/main.ps1). A fixed list here
    # drifted from that file and refused Normal, Gaming, Easy and every Kaan preset.
    [string]$Preset,
    [switch]$Offline,
    [switch]$DryRun,
    [string]$Action,
    [switch]$Terminal,
    [switch]$TUI,
    [switch]$Gui,
    [switch]$ApplyAll,
    [switch]$Undo,
    [string[]]$OnlyApps,
    [switch]$Unattended,
    [switch]$Silent,
    [string]$ImportConfig,
    [string]$ExportConfig
)

# Alias ImportConfig to Config if provided; treat -Preset GUI as default window mode
if (-not [string]::IsNullOrWhiteSpace($ImportConfig) -and [string]::IsNullOrWhiteSpace($Config)) {
    $Config = $ImportConfig
    $PSBoundParameters['Config'] = $Config
}
if ([string]::Equals(([string]$Preset).Trim(), 'GUI', [StringComparison]::OrdinalIgnoreCase)) {
    $Preset = ""
    [void]$PSBoundParameters.Remove('Preset')
}
if ($Silent) {
    $Unattended = $true
    $PSBoundParameters['Unattended'] = $true
}

# Compare, parse and format the same way on every Windows locale: under tr-TR 'I' does not
# lower-case to 'i', and fi-FI writes times with '.'. Runspaces created with $Host keep the
# host culture on Windows PowerShell 5.1, so the interface thread pins it again (main.ps1).
[System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::InvariantCulture
[System.Threading.Thread]::CurrentThread.CurrentUICulture = [System.Globalization.CultureInfo]::InvariantCulture
[System.Globalization.CultureInfo]::DefaultThreadCurrentCulture = [System.Globalization.CultureInfo]::InvariantCulture
[System.Globalization.CultureInfo]::DefaultThreadCurrentUICulture = [System.Globalization.CultureInfo]::InvariantCulture

# TLS 1.2 (and 1.3 where the runtime has it) for every download in this process: Windows
# PowerShell 5.1 can default to older protocols that GitHub and the package CDNs refuse.
# SecurityProtocol is AppDomain-wide, so runspaces inherit it. -bor keeps the flags already
# set, and a failure here never stops startup.
try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    if ([enum]::GetNames([Net.SecurityProtocolType]) -contains 'Tls13') {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls13
    }
} catch {
    Write-Verbose ("TLS 1.2/1.3 protokol ayari atlandi: " + $_.Exception.Message)
}

function Test-WinUtilOwnsFileProcess {
    <#
        .SYNOPSIS
            Whether the current process was launched with this script as its file target
    #>
    param(
        [string]$ScriptPath = $PSCommandPath,
        [string[]]$CommandLineArgs = [Environment]::GetCommandLineArgs()
    )

    if ([string]::IsNullOrWhiteSpace($ScriptPath)) { return $false }

    $hostOptionKinds = [ordered]@{
        Command           = "Command"
        EncodedCommand    = "Command"
        CommandWithArgs   = "Command"
        File              = "File"
        ConfigurationFile = "Value"
        ConfigurationName = "Value"
        CustomPipeName    = "Value"
        ExecutionPolicy   = "Value"
        InputFormat       = "Value"
        Interactive       = "Switch"
        Login             = "Switch"
        MTA               = "Switch"
        NoLogo            = "Switch"
        NonInteractive    = "Switch"
        NoProfile         = "Switch"
        NoProfileLoadTime = "Switch"
        OutputFormat      = "Value"
        PSConsoleFile     = "Value"
        SettingsFile      = "Value"
        SSHServerMode     = "Switch"
        STA               = "Switch"
        Version           = "Value"
        WindowStyle       = "Value"
        WorkingDirectory  = "Value"
        NoExit            = "NoExit"
    }
    $hostOptionAliases = @{
        c = "Command"; cwa = "Command"; e = "Command"; ec = "Command"; f = "File"
        noe = "NoExit"
        config = "Value"; ConfigName = "Value"; CustomPipe = "Value"; ep = "Value"; ex = "Value"
        i = "Switch"; Input = "Value"; In = "Value"; if = "Value"
        Output = "Value"; Out = "Value"; of = "Value"
        Settings = "Value"; Window = "Value"; w = "Value"; Working = "Value"; wd = "Value"
    }

    function Get-WinUtilHostOptionKind {
        param([string]$Argument)

        if ([string]::IsNullOrWhiteSpace($Argument) -or -not $Argument.StartsWith("-")) {
            return $null
        }

        $optionName = $Argument.TrimStart("-")
        if ($hostOptionAliases.ContainsKey($optionName)) {
            return $hostOptionAliases[$optionName]
        }

        # pwsh accepts any unambiguous prefix of a host option, such as -WorkingD.
        $matchingOptions = @($hostOptionKinds.Keys | Where-Object {
            $_.StartsWith($optionName, [StringComparison]::OrdinalIgnoreCase)
        })
        $matchingKinds = @($matchingOptions | ForEach-Object { $hostOptionKinds[$_] } | Select-Object -Unique)
        if ($matchingKinds.Count -eq 1) {
            return $matchingKinds[0]
        }

        return $null
    }

    :hostArguments for ($index = 1; $index -lt $CommandLineArgs.Count; $index++) {
        $optionKind = Get-WinUtilHostOptionKind -Argument $CommandLineArgs[$index]
        switch ($optionKind) {
            "Command" { return $false }
            "NoExit" { return $false }
            "Switch" { continue hostArguments }
            "File" {
                if ($index + 1 -ge $CommandLineArgs.Count) { return $false }
                $fileTarget = $CommandLineArgs[$index + 1]
                if ([string]::IsNullOrWhiteSpace($fileTarget) -or $fileTarget -eq "-") {
                    return $false
                }

                return [string]::Equals(
                    [IO.Path]::GetFullPath($fileTarget),
                    [IO.Path]::GetFullPath($ScriptPath),
                    [StringComparison]::OrdinalIgnoreCase
                )
            }
            "Value" {
                $index++
                continue hostArguments
            }
        }

        if ($CommandLineArgs[$index].StartsWith("-")) {
            continue
        }

        return [string]::Equals(
            [IO.Path]::GetFullPath($CommandLineArgs[$index]),
            [IO.Path]::GetFullPath($ScriptPath),
            [StringComparison]::OrdinalIgnoreCase
        )
    }

    return $false
}

# A headless script launched with powershell.exe/pwsh.exe -File owns its process and must set
# that process's exit code. An invoked or in-memory script must return without closing its caller.
$script:WinUtilIsFileProcess = Test-WinUtilOwnsFileProcess

# KaanUtil-Baslat.cmd falls back to output\KaanUtil.ps1 directly only when Start-KaanUtil.ps1 is missing.
if ($env:KAANUTIL_FROM_CMD -eq '1') {
    $rawCmdFromLauncher = [string]$env:KAANUTIL_RAW_CMDLINE
    $selfCmdFromLauncher = [string]$env:SELF_CMD
    Remove-Item -LiteralPath Env:\KAANUTIL_FROM_CMD, Env:\KAANUTIL_RAW_CMDLINE, Env:\KAANUTIL_ARG_COUNT, Env:\SELF_CMD -ErrorAction SilentlyContinue
    if (-not [string]::IsNullOrWhiteSpace($rawCmdFromLauncher)) {
        $tailCheck = $rawCmdFromLauncher.Trim()
        $matchedAfter = $null
        foreach ($cand in @($selfCmdFromLauncher, $(if ($selfCmdFromLauncher) { [IO.Path]::GetFileName($selfCmdFromLauncher) } else { $null }), 'KaanUtil-Baslat.cmd', 'KaanUtil-Baslat')) {
            if ([string]::IsNullOrWhiteSpace($cand)) { continue }
            $idx = $tailCheck.IndexOf($cand, [StringComparison]::OrdinalIgnoreCase)
            if ($idx -ge 0) {
                $after = $idx + $cand.Length
                if ($after -lt $tailCheck.Length -and $tailCheck[$after] -eq '"') { $after++ }
                $matchedAfter = $tailCheck.Substring($after).Trim(' ', "`t", '"')
                break
            }
        }
        if (-not [string]::IsNullOrWhiteSpace($matchedAfter)) {
            Write-Host "[HATA] Komut satiri bayraklari Start-KaanUtil.ps1 gerektirir." -ForegroundColor Red
            $global:LASTEXITCODE = 4
            if ($script:WinUtilIsFileProcess) { exit 4 }
            return 4
        }
    }
}

#===========================================================================
# Argument checks that need no configuration run before elevation, so a mistyped -Action or a
# mode conflict costs no UAC prompt. -Preset and -OnlyApps are checked in scripts/main.ps1,
# after elevation: preset.json and the app catalog are embedded after this file.
#===========================================================================

# The fast paths scripts/main.ps1 dispatches. This is the only list: the launchers forward
# -Action unchanged and rely on this check.
$script:KaanValidActions = @(
    'QuickTweak', 'CpuParking', 'MemoryPurge', 'UpdateDNS', 'DPIBypass',
    'RestorePoint', 'DiagReport', 'InstallApps',
    'KaanSuite', 'KaanSuiteUndo', 'CrysisDaye', 'CrysisDayeUndo'
)

$kaanArgumentErrors = New-Object System.Collections.Generic.List[string]
if ($PSBoundParameters.ContainsKey('Action')) {
    $kaanActionMatch = @($script:KaanValidActions | Where-Object {
        [string]::Equals($_, ([string]$Action).Trim(), [StringComparison]::OrdinalIgnoreCase)
    })
    if ($kaanActionMatch.Count -eq 1) {
        $Action = $kaanActionMatch[0]
        if ([string]::Equals($Action, 'CrysisDaye', [StringComparison]::OrdinalIgnoreCase)) {
            Write-Warning "[UYARI] -Action CrysisDaye kullanimdan kalkacaktir; yerine -Action KaanSuite kullanin."
            $Action = 'KaanSuite'
        } elseif ([string]::Equals($Action, 'CrysisDayeUndo', [StringComparison]::OrdinalIgnoreCase)) {
            Write-Warning "[UYARI] -Action CrysisDayeUndo kullanimdan kalkacaktir; yerine -Action KaanSuiteUndo kullanin."
            $Action = 'KaanSuiteUndo'
        }
    } else {
        $kaanArgumentErrors.Add(("Gecersiz -Action degeri: '{0}'. Gecerli degerler: {1}" -f $Action, ($script:KaanValidActions -join ', ')))
    }
}

$kaanHasPreset = -not [string]::IsNullOrWhiteSpace($Preset)
$kaanHasOnlyConfig = -not [string]::IsNullOrWhiteSpace($Config)
$kaanHasExportConfig = -not [string]::IsNullOrWhiteSpace($ExportConfig)
$kaanHasConfig = $kaanHasOnlyConfig -or $kaanHasExportConfig
$kaanHasOnlyApps = @($OnlyApps | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }).Count -gt 0
$kaanWantsTerminal = [bool]($Terminal -or $TUI)

# One run mode per launch. Precedence only decides which name the conflict message uses.
$script:KaanRunMode = if ($PSBoundParameters.ContainsKey('Action')) { 'Action' }
    elseif ($Undo) { 'Undo' }
    elseif ($kaanHasPreset -or $kaanHasConfig -or $kaanHasOnlyApps) { 'Selection' }
    elseif ($ApplyAll) { 'ApplyAll' }
    elseif ($kaanWantsTerminal) { 'Terminal' }
    else { 'Gui' }

$kaanConflicts = New-Object System.Collections.Generic.List[string]
switch ($script:KaanRunMode) {
    'Action' {
        if ($kaanHasPreset) { $kaanConflicts.Add('-Preset') }
        if ($kaanHasOnlyConfig) { $kaanConflicts.Add('-Config') }
        if ($kaanHasExportConfig) { $kaanConflicts.Add('-ExportConfig') }
        if ($kaanHasOnlyApps -and $Action -ne 'InstallApps') { $kaanConflicts.Add('-OnlyApps') }
        if ($ApplyAll) { $kaanConflicts.Add('-ApplyAll') }
        if ($Undo) { $kaanConflicts.Add('-Undo') }
        if ($kaanWantsTerminal) { $kaanConflicts.Add('-Terminal') }
        if ($Gui) { $kaanConflicts.Add('-Gui') }
        if ($Action -eq 'InstallApps' -and $Unattended -and -not $kaanHasOnlyApps) {
            $kaanArgumentErrors.Add("-Action InstallApps -Unattended icin -OnlyApps gerekir (etkilesimli menu sorusuz calisamaz).")
        }
    }
    'Undo' {
        if ($kaanHasPreset) { $kaanConflicts.Add('-Preset') }
        if ($kaanHasOnlyConfig) { $kaanConflicts.Add('-Config') }
        if ($kaanHasExportConfig) { $kaanConflicts.Add('-ExportConfig') }
        if ($kaanHasOnlyApps) { $kaanConflicts.Add('-OnlyApps') }
        if ($ApplyAll) { $kaanConflicts.Add('-ApplyAll') }
        if ($kaanWantsTerminal) { $kaanConflicts.Add('-Terminal') }
        if ($Gui) { $kaanConflicts.Add('-Gui') }
    }
    'Selection' {
        if ($kaanWantsTerminal) { $kaanConflicts.Add('-Terminal') }
        if ($Gui) { $kaanConflicts.Add('-Gui') }
    }
    'ApplyAll' {
        if ($kaanWantsTerminal) { $kaanConflicts.Add('-Terminal') }
        if ($Gui) { $kaanConflicts.Add('-Gui') }
    }
    'Terminal' {
        if ($Gui) { $kaanConflicts.Add('-Gui') }
    }
}
if ($kaanConflicts.Count -gt 0) {
    $kaanModeName = switch ($script:KaanRunMode) {
        'Action' { "-Action $Action" }
        'Selection' { '-Preset/-Config/-OnlyApps' }
        default { "-$($script:KaanRunMode)" }
    }
    $kaanArgumentErrors.Add(("{0} ile birlikte kullanilamaz: {1}" -f $kaanModeName, ($kaanConflicts -join ', ')))
}
if ($Unattended -and ($script:KaanRunMode -eq 'Gui' -or $script:KaanRunMode -eq 'Terminal')) {
    $kaanArgumentErrors.Add("-Unattended yalnizca pencere acmayan calismalarla kullanilir (-Action, -Preset, -Config, -OnlyApps, -ApplyAll, -Undo).")
}

if ($kaanArgumentErrors.Count -gt 0) {
    foreach ($kaanArgumentError in $kaanArgumentErrors) {
        Write-Host "[KaanUtil] $kaanArgumentError" -ForegroundColor Red
    }
    $global:LASTEXITCODE = 4
    if ($env:WINUTIL_HEADLESS_CHILD -eq "1" -or $script:WinUtilIsFileProcess) { exit 4 }
    return 4
}

# A run that opens no window has a caller waiting for its outcome
$script:KaanIsHeadless = $script:KaanRunMode -ne 'Gui' -and $script:KaanRunMode -ne 'Terminal'

$PARAM_OFFLINE = $false
if ($Offline) {
    $PARAM_OFFLINE = $true
}

if ($ExecutionContext.SessionState.LanguageMode -ne 'FullLanguage') {
    Write-Host "KaanUtil bu sistemde calisamiyor: PowerShell dil kipi guvenlik ilkesiyle kisitlanmis (FullLanguage degil)." -ForegroundColor Red
    $global:LASTEXITCODE = 1
    if ($env:WINUTIL_HEADLESS_CHILD -eq "1" -or $script:WinUtilIsFileProcess) { exit 1 }
    return 1
}

function New-WinUtilElevationCommand {
    <#
        .SYNOPSIS
            Encodes the relaunch target and bound parameters as data for an elevated child
    #>
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [string]$ScriptPath,
        [hashtable]$Parameters = @{},
        [switch]$Headless
    )

    $launchData = @{
        ScriptPath = $ScriptPath
        Parameters = $Parameters
        Headless = [bool]$Headless
    }
    $serializedLaunch = [System.Management.Automation.PSSerializer]::Serialize($launchData)
    $launchPayload = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($serializedLaunch))

    # Only base64 is embedded in executable text. User-controlled values are deserialized and
    # splatted as parameter data in the child, so quotes in Config cannot become PowerShell code.
    $bootstrap = @"
`$launchXml = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('$launchPayload'))
`$launch = [System.Management.Automation.PSSerializer]::Deserialize(`$launchXml)
`$invokeParameters = `$launch.Parameters
if (`$launch.Headless) { `$env:WINUTIL_HEADLESS_CHILD = '1' }
if (`$launch.ScriptPath) {
    & `$launch.ScriptPath @invokeParameters
} else {
    throw "KaanUtil betik yolu bulunamadi. Lutfen yerel calistirin."
}
"@

    return [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($bootstrap))
}

function Resolve-WinUtilLaunchPath {
    <#
        .SYNOPSIS
            Absolute form of a path-like launch argument (-Config); URLs, rooted paths and ~ are left alone
        .DESCRIPTION
            A relative path means relative to where the caller was. KaanUtil-Baslat.cmd works from
            its own folder and passes the caller's folder in KAANUTIL_CALLER_CWD; otherwise the
            current location is the caller's. The elevated child starts in another folder, so the
            path has to be absolute before it is forwarded.
    #>
    param([string]$Path)

    if ([string]::IsNullOrWhiteSpace($Path) -or $Path -cmatch '^[A-Za-z][A-Za-z0-9+.-]*://' -or
        $Path.StartsWith('~') -or [IO.Path]::IsPathRooted($Path)) {
        return $Path
    }
    $baseDirectory = $env:KAANUTIL_CALLER_CWD
    if ([string]::IsNullOrWhiteSpace($baseDirectory) -or -not [IO.Directory]::Exists($baseDirectory)) {
        $location = Get-Location
        if ($location.Provider.Name -ne 'FileSystem') { return $Path }
        $baseDirectory = $location.ProviderPath
    }
    return [IO.Path]::GetFullPath((Join-Path $baseDirectory $Path))
}

function Get-WinUtilElevationDirectory {
    <#
        .SYNOPSIS
            The folder the elevated child should start in, or $null to let Windows pick (System32)
        .DESCRIPTION
            The current location, so the child sees what this process sees. A mapped network drive
            (pushd of a UNC launcher folder) does not exist in the elevated logon session.
    #>
    $location = Get-Location
    if ($location.Provider.Name -ne 'FileSystem') { return $null }
    $directory = $location.ProviderPath
    if ([string]::IsNullOrWhiteSpace($directory) -or $directory.StartsWith('\\') -or -not [IO.Directory]::Exists($directory)) { return $null }
    try {
        if ((New-Object System.IO.DriveInfo ([IO.Path]::GetPathRoot($directory))).DriveType -eq [IO.DriveType]::Network) { return $null }
    } catch {
        return $null
    }
    return $directory
}

if ($PSBoundParameters.ContainsKey('Config')) {
    $Config = Resolve-WinUtilLaunchPath -Path $Config
    $PSBoundParameters['Config'] = $Config
}
if ($PSBoundParameters.ContainsKey('ExportConfig')) {
    $ExportConfig = Resolve-WinUtilLaunchPath -Path $ExportConfig
    $PSBoundParameters['ExportConfig'] = $ExportConfig
}

if (!([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Output "KaanUtil Pro yonetici (Administrator) olarak calistirilmalidir. Yeniden baslatiliyor..."
    $elevationParameters = @{}
    foreach ($parameter in $PSBoundParameters.GetEnumerator()) {
        $elevationParameters[$parameter.Key] = if ($parameter.Value -is [switch]) {
            [bool]$parameter.Value
        } else {
            $parameter.Value
        }
    }

    # The elevated child runs the host this process runs in, by full path. Looking "pwsh" up on
    # PATH would elevate whatever pwsh.exe a user-writable PATH folder offers first, and would
    # ignore a KAANUTIL_PS5=1 launch that deliberately chose Windows PowerShell 5.1.
    $powershellCmd = Join-Path $PSHOME $(if ($PSVersionTable.PSEdition -eq 'Core') { 'pwsh.exe' } else { 'powershell.exe' })
    if (-not (Test-Path -LiteralPath $powershellCmd -PathType Leaf)) {
        $powershellCmd = Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell\v1.0\powershell.exe'
    }
    # Without -WorkingDirectory an elevated child starts in System32, where a relative path fails
    $kaanElevationDirectory = Get-WinUtilElevationDirectory
    $kaanElevationStart = @{}
    if ($kaanElevationDirectory) { $kaanElevationStart['WorkingDirectory'] = $kaanElevationDirectory }

    # A headless caller is waiting on this process for an outcome, so the elevated run has to be
    # waited on and its code handed back. A terminal tab is skipped for the same reason: the
    # exit code of wt.exe is its own, not the run's.
    if ($script:KaanIsHeadless) {
        # A declined UAC prompt throws, which would leave $elevated null and exit 0: the caller
        # waiting on this process would read that as a successful run
        try {
            $elevationCommand = New-WinUtilElevationCommand -ScriptPath $PSCommandPath -Parameters $elevationParameters -Headless
            $elevated = Start-Process $powershellCmd -ArgumentList @("-ExecutionPolicy", "Bypass", "-NoProfile", "-EncodedCommand", $elevationCommand) -Verb RunAs -Wait -PassThru -ErrorAction Stop @kaanElevationStart
            $elevatedCode = [int]$elevated.ExitCode
        } catch {
            Write-Host "Yonetici yetkisi reddedildi veya alinamadi: $($_.Exception.Message)" -ForegroundColor Red
            $global:LASTEXITCODE = 1
            if ($script:WinUtilIsFileProcess) { exit 1 }
            return 1
        } finally {
            if ($elevated -is [System.IDisposable]) { $elevated.Dispose() }
        }
        $global:LASTEXITCODE = $elevatedCode
        if ($script:WinUtilIsFileProcess) { exit $elevatedCode }
        return $elevatedCode
    }

    $wtCommand = $null
    $wtCandidates = @()
    if ($env:LOCALAPPDATA) { $wtCandidates += (Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\wt.exe') }
    $wtCandidates += (Join-Path ([Environment]::SystemDirectory) 'wt.exe')
    foreach ($wtCand in $wtCandidates) {
        if (Test-Path -LiteralPath $wtCand -PathType Leaf) {
            try {
                $wtSig = Get-AuthenticodeSignature -LiteralPath $wtCand -ErrorAction Stop
                if ($wtSig.Status -eq 'Valid' -and $wtSig.SignerCertificate -and [regex]::IsMatch([string]$wtSig.SignerCertificate.Subject, '(?:^|,\s*)CN=Microsoft Corporation(?:,|$)', ([System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant))) {
                    $wtCommand = [pscustomobject]@{ Source = $wtCand }
                    break
                }
            } catch { $null = $_ }
        }
    }
    $processCmd = if ($wtCommand -and -not [string]::IsNullOrWhiteSpace($wtCommand.Source)) { $wtCommand.Source } else { "$powershellCmd" }
    $elevationCommand = New-WinUtilElevationCommand -ScriptPath $PSCommandPath -Parameters $elevationParameters

    # The window runs in the elevated process; this one only reports whether it was started.
    # 'return', not 'break': a break outside a loop unwinds into the caller (Start-KaanUtil.ps1
    # or the launcher's binder) and ends it before it can report an exit code.
    $kaanElevationCode = 0
    try {
        if ($wtCommand -and $processCmd -eq $wtCommand.Source) {
            Start-Process $processCmd -ArgumentList "`"$powershellCmd`" -ExecutionPolicy Bypass -NoProfile -EncodedCommand $elevationCommand" -Verb RunAs -ErrorAction Stop @kaanElevationStart
        } else {
            Start-Process $processCmd -ArgumentList @("-ExecutionPolicy", "Bypass", "-NoProfile", "-EncodedCommand", $elevationCommand) -Verb RunAs -ErrorAction Stop @kaanElevationStart
        }
    } catch {
        Write-Host "Yonetici yetkisi alinamadi veya reddedildi: $($_.Exception.Message)" -ForegroundColor Red
        $kaanElevationCode = 1
    }

    $global:LASTEXITCODE = $kaanElevationCode
    if ($script:WinUtilIsFileProcess) { exit $kaanElevationCode }
    return
}

# Variable to sync between runspaces
$sync = [Hashtable]::Synchronized(@{})
$sync.version = "#{replaceme}"
$sync.IsLocalCompile = "#{islocalcompile}" -eq "true"
$sync.configs = @{}
$sync.Buttons = [System.Collections.Generic.List[PSObject]]::new()
$sync.preferences = @{}
# Name of the job currently running, or $null when idle. Owned by Start-WinUtilJob.
$sync.ActiveJob = $null
# Serializes worker-pool startup with recycling and shutdown.
$sync.RunspacePoolLock = [object]::new()
# Serializes the speculative and UI-thread taskbar overlay renderers.
$sync.AssetRenderLock = [object]::new()
$sync.RenderedAssetCache = [Hashtable]::Synchronized(@{})
# Every step recorded by Measure-WinUtilStep, from any thread
$sync.StepTimings = [System.Collections.ArrayList]::Synchronized([System.Collections.ArrayList]::new())
# Every error logged, so a job can report that something went wrong even when it did not throw
$sync.LoggedErrors = [System.Collections.ArrayList]::Synchronized([System.Collections.ArrayList]::new())
$sync.StartedAt = Get-Date
$sync.selectedAppx = [System.Collections.Generic.List[string]]::new()
$sync.selectedApps = [System.Collections.Generic.List[string]]::new()
$sync.selectedTweaks = [System.Collections.Generic.List[string]]::new()
$sync.selectedToggles = [System.Collections.Generic.List[string]]::new()
$sync.selectedFeatures = [System.Collections.Generic.List[string]]::new()
$sync.selectedCrysisConfigs = [System.Collections.Generic.List[string]]::new()
$sync.selectedCrysisTweaks = [System.Collections.Generic.List[string]]::new()
$sync.currentTab = "Install"

# Launch switches every function reads through $sync, including those rebuilt in runspaces
$sync.DryRun = [bool]$DryRun
$sync.Unattended = [bool]$Unattended
$sync.KaanRunMode = $script:KaanRunMode
# -Offline is the user's word; scripts/main.ps1 may also set Offline after a connectivity probe
$sync.Offline = [bool]$PARAM_OFFLINE
$sync.OfflineSource = if ($PARAM_OFFLINE) { "Parameter" } else { $null }

# The folder that holds config\ and assets\. The compiled script lives in <root>\output, so
# its parent is the root there; a copy run from anywhere else uses its own folder. Functions
# resolve local files from this value: $PSScriptRoot is empty inside the runspaces.
$sync.KaanRoot = $null
$kaanScriptDirectory = if (-not [string]::IsNullOrWhiteSpace($PSScriptRoot)) {
    $PSScriptRoot
} elseif (-not [string]::IsNullOrWhiteSpace($PSCommandPath)) {
    Split-Path -Parent $PSCommandPath
} else {
    $null
}
if ($kaanScriptDirectory) {
    $kaanScriptDirectory = [IO.Path]::GetFullPath($kaanScriptDirectory)
    $kaanScriptParent = Split-Path -Parent $kaanScriptDirectory
    if ($kaanScriptParent -and [string]::Equals((Split-Path -Leaf $kaanScriptDirectory), "output", [StringComparison]::OrdinalIgnoreCase)) {
        $sync.KaanRoot = $kaanScriptParent
    } else {
        $sync.KaanRoot = $kaanScriptDirectory
    }
}

$dateTime = "{0}_{1}" -f (Get-Date -Format "yyyy-MM-dd_HH-mm-ss-fff"), $PID
$winutildir = "$env:LocalAppData\winutil"
$sync.winutildir = $winutildir

$logdir = "$winutildir\logs"
# Start-Transcript fails outright when the directory is missing, which is every first run
if (-not (Test-Path $logdir)) {
    New-Item -ItemType Directory -Path $logdir -Force | Out-Null
} else {
    # T009: Log rotation (delete logs older than 30 days)
    try {
        Get-ChildItem -LiteralPath $logdir -Filter "winutil_*.log" -ErrorAction SilentlyContinue |
            Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-30) } |
            Remove-Item -Force -ErrorAction SilentlyContinue
    } catch {
        Write-Verbose ("Eski gunluk temizligi atlandi: " + $_.Exception.Message)
    }
}
# Keep console output and structured entries in the path reported to the user. Write-WinUtilLog
# writes through the host while this transcript owns the file, avoiding competing file handles.
$sync.logPath = "$logdir\winutil_$dateTime.log"
$sync.transcriptPath = $sync.logPath
Start-Transcript -Path $sync.transcriptPath -Append -NoClobber | Out-Null

if ([Environment]::UserInteractive -and -not [Console]::IsOutputRedirected -and -not $script:KaanIsHeadless) {
    try {
        if ($null -ne $Host -and $null -ne $Host.UI -and $null -ne $Host.UI.RawUI) {
            $Host.UI.RawUI.WindowTitle = if ($sync.DryRun) { "KaanUtil Pro [DryRun]" } else { "KaanUtil Pro" }
        }
        Clear-Host
    } catch {
        Write-Verbose ("Konsol basligi veya temizleme atlandi: " + $_.Exception.Message)
    }
}
