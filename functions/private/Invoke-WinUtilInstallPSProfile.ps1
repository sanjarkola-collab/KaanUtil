function Get-WinUtilPowerShell7Path {
    $commands = @(Get-Command pwsh -CommandType Application -ErrorAction SilentlyContinue)
    if ($commands.Count -gt 0) {
        foreach ($cmd in $commands) {
            $src = if ($cmd.Source) { $cmd.Source } else { $cmd.Path }
            if ($src -and (Test-Path -LiteralPath $src)) { return $src }
        }
    }

    $candidates = [System.Collections.Generic.List[string]]::new()
    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($rootDir in @($env:ProgramW6432, $env:ProgramFiles)) {
        if (-not [string]::IsNullOrWhiteSpace($rootDir)) {
            $p = Join-Path $rootDir 'PowerShell\7\pwsh.exe'
            if ($seen.Add($p)) { $candidates.Add($p) }
        }
    }
    if (-not [string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) {
        $storePwsh = Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\pwsh.exe'
        if ($seen.Add($storePwsh)) { $candidates.Add($storePwsh) }
    }

    foreach ($candidate in $candidates) {
        if (Test-Path -LiteralPath $candidate) { return $candidate }
    }

    return $null
}

function Set-WinUtilProfileExecutionPolicy {
    <#
    .SYNOPSIS
        Ensures persistent CurrentUser execution policy allows local profile scripts on fresh Windows installs.
    .DESCRIPTION
        Inspects persistent scopes (MachinePolicy, UserPolicy, CurrentUser, LocalMachine) via
        UTF-16LE -EncodedCommand to avoid WinPS 5.1 quoting issues. Never overrides GPO policies
        (MachinePolicy/UserPolicy) and never downgrades AllSigned or looser persistent policies.
        Clears inherited PSExecutionPolicyPreference in the child process and handles
        ExecutionPolicyOverride safely, then re-inspects to verify CurrentUser became RemoteSigned.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [Parameter(Mandatory = $true)]
        [string]$ShellExe,
        [string]$ShellLabel = 'PowerShell'
    )

    if ([string]::IsNullOrWhiteSpace($ShellExe) -or -not (Test-Path -LiteralPath $ShellExe -PathType Leaf)) {
        return $false
    }

    # Prevent PS 7.4+ native-command error preference from turning child shell non-zero exit codes
    # into terminating NativeCommandExitException before our $LASTEXITCODE checks run.
    $PSNativeCommandUseErrorActionPreference = $false

    $requiredScopes = @('MachinePolicy', 'UserPolicy', 'CurrentUser', 'LocalMachine')
    $encodeCommand = {
        param([string]$ScriptText)
        [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($ScriptText))
    }

    $inspectScript = "Get-ExecutionPolicy -List | ForEach-Object { '{0}={1}' -f `$_.Scope, `$_.ExecutionPolicy }"
    $inspectEncoded = & $encodeCommand $inspectScript

    $readPersistentScopes = {
        $global:LASTEXITCODE = 0
        $rawLines = @(& $ShellExe -NoLogo -NoProfile -NonInteractive -EncodedCommand $inspectEncoded 2>$null)
        if ($LASTEXITCODE -ne 0 -or $rawLines.Count -eq 0) {
            return $null
        }

        $dict = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        foreach ($line in $rawLines) {
            $text = ([string]$line).Trim()
            $eqIdx = $text.IndexOf('=')
            if ($eqIdx -gt 0) {
                $scopeKey = $text.Substring(0, $eqIdx).Trim()
                $scopeVal = $text.Substring($eqIdx + 1).Trim()
                if (-not [string]::IsNullOrWhiteSpace($scopeKey) -and -not [string]::IsNullOrWhiteSpace($scopeVal)) {
                    $dict[$scopeKey] = $scopeVal
                }
            }
        }

        foreach ($reqScope in $requiredScopes) {
            if (-not $dict.ContainsKey($reqScope)) {
                return $null
            }
        }

        return $dict
    }

    $scopes = & $readPersistentScopes
    if ($null -eq $scopes) {
        Write-WinUtilLog -Level "WARN" -Component "Feature" -Message "$ShellLabel ExecutionPolicy okunamadi (4 kalici kapsam dogrulanamadi); politika degistirilmedi."
        return $false
    }

    $machinePolicy = [string]$scopes['MachinePolicy']
    $userPolicy    = [string]$scopes['UserPolicy']
    $currentUser   = [string]$scopes['CurrentUser']
    $localMachine  = [string]$scopes['LocalMachine']

    $isUndefined = {
        param([string]$Value)
        [string]::Equals($Value, 'Undefined', [System.StringComparison]::OrdinalIgnoreCase)
    }

    if (-not (& $isUndefined $machinePolicy) -or -not (& $isUndefined $userPolicy)) {
        $gpoActive = if (-not (& $isUndefined $machinePolicy)) { "MachinePolicy=$machinePolicy" } else { "UserPolicy=$userPolicy" }
        Write-WinUtilLog -Level "WARN" -Component "Feature" -Message "$ShellLabel ExecutionPolicy Grup Ilkesi tarafindan yonetiliyor ($gpoActive); politika degistirilmedi."
        return $false
    }

    $effectivePersistent = if (-not (& $isUndefined $currentUser)) { $currentUser } else { $localMachine }
    if ([string]::Equals($effectivePersistent, 'Undefined', [System.StringComparison]::OrdinalIgnoreCase) -or
        [string]::Equals($effectivePersistent, 'Restricted', [System.StringComparison]::OrdinalIgnoreCase)) {
        if (-not $PSCmdlet.ShouldProcess($ShellLabel, "Set CurrentUser ExecutionPolicy from $effectivePersistent to RemoteSigned")) {
            return $false
        }

        $setScript = @'
[Environment]::SetEnvironmentVariable('PSExecutionPolicyPreference', $null, 'Process')
try {
    Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser -Force -ErrorAction Stop
} catch {
    if ($_.FullyQualifiedErrorId -notlike 'ExecutionPolicyOverride*') {
        throw
    }
}
'@
        $setEncoded = & $encodeCommand $setScript
        $global:LASTEXITCODE = 0
        $null = & $ShellExe -NoLogo -NoProfile -NonInteractive -EncodedCommand $setEncoded 2>$null
        $setExitCode = $LASTEXITCODE
        if ($setExitCode -ne 0) {
            Write-WinUtilLog -Level "WARN" -Component "Feature" -Message "$ShellLabel CurrentUser ExecutionPolicy RemoteSigned yapilamadi (cikis kodu: $setExitCode)."
            return $false
        }

        $postScopes = & $readPersistentScopes
        if ($null -ne $postScopes -and [string]::Equals([string]$postScopes['CurrentUser'], 'RemoteSigned', [System.StringComparison]::OrdinalIgnoreCase)) {
            Write-WinUtilLog -Component "Feature" -Message "$ShellLabel CurrentUser ExecutionPolicy '$effectivePersistent' -> 'RemoteSigned' olarak guncellendi ve dogrulandi (yeni kabukta profilin yuklenmesi icin)."
            return $true
        }

        $observedCurrent = if ($null -ne $postScopes) { [string]$postScopes['CurrentUser'] } else { '<okunamadi>' }
        Write-WinUtilLog -Level "WARN" -Component "Feature" -Message "$ShellLabel CurrentUser ExecutionPolicy guncelleme sonrasi dogrulanamadi (beklenen: RemoteSigned, gozlenen: $observedCurrent)."
        return $false
    }

    Write-WinUtilLog -Component "Feature" -Message "$ShellLabel kalici ExecutionPolicy korundu ($effectivePersistent)."
    return $false
}

function Invoke-WinUtilInstallPSProfile {
    <#
    .SYNOPSIS
        Installs the KaanUtil PowerShell profile (assets\KaanProfile.ps1) as the PowerShell 7 profile
    .DESCRIPTION
        The profile ships with KaanUtil and is found through Resolve-KaanBundledScript, so nothing
        is downloaded and executed. The previous version piped the upstream WinUtil project's
        profile setup.ps1 from GitHub into Invoke-Expression: whatever that upstream branch
        held at click time ran with the user's rights, and the
        profile it installed was not the KaanProfile the rest of KaanUtil (ISO payload, docs)
        describes.

        An existing profile that is not already this one is moved to '<profile>.bak' the first
        time; Invoke-WinUtilUninstallPSProfile restores it. When a '.bak' already exists (an
        earlier install kept the original), the profile being replaced is kept next to it with a
        timestamp instead of being overwritten.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param (
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    if ($isDryRun) {
        Write-WinUtilLog -Component "Feature" -Message "[DryRun] KaanUtil PowerShell 7 profil kurulumu simule edildi."
        return $true
    }

    $sourcePath = Resolve-KaanBundledScript -Name 'KaanProfile.ps1'
    if ([string]::IsNullOrWhiteSpace($sourcePath)) {
        throw "KaanProfile.ps1 bulunamadi: KaanUtil klasorunde yok ve derlenmis pakete gomulmemis."
    }

    $pwshPath = Get-WinUtilPowerShell7Path
    if (-not $pwshPath) {
        Step-WinUtilJob -Status "Installing PowerShell 7" -State "Indeterminate"
        Write-WinUtilLog -Component "Feature" -Message "PowerShell 7 not found, installing it first."

        Install-WinUtilWinget
        Install-WinUtilProgramWinget -Action Install -Programs @("Microsoft.PowerShell") | Out-Null

        # WinGet updates the persisted PATH, not this already-running process. Resolve the
        # standard install locations as well as the current PATH before deciding it failed.
        $pwshPath = Get-WinUtilPowerShell7Path
        if (-not $pwshPath) {
            throw "PowerShell 7 could not be installed, so the profile cannot be set up."
        }
    }

    Step-WinUtilJob -Status "Installing the KaanUtil profile" -State "Indeterminate"

    # Same resolution as Invoke-WinUtilUninstallPSProfile, so install and removal agree on the file.
    $profilePath = (& $pwshPath -NoLogo -NoProfile -NonInteractive -Command '$PROFILE' | Select-Object -First 1)
    if ([string]::IsNullOrWhiteSpace($profilePath)) {
        throw "Could not determine the PowerShell 7 profile path."
    }
    $profilePath = ([string]$profilePath).Trim()

    $targetProfiles = @($profilePath)
    $ps5Path = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'WindowsPowerShell\Microsoft.PowerShell_profile.ps1'
    if ($targetProfiles -notcontains $ps5Path) {
        $targetProfiles += $ps5Path
    }

    $content = [IO.File]::ReadAllBytes($sourcePath)
    $sha256 = [System.Security.Cryptography.SHA256]::Create()
    try {
        $expectedHash = [BitConverter]::ToString($sha256.ComputeHash($content))

        foreach ($target in $targetProfiles) {
            if (Test-Path -LiteralPath $target -PathType Leaf) {
                $currentHash = [BitConverter]::ToString($sha256.ComputeHash([IO.File]::ReadAllBytes($target)))
                if ([string]::Equals($currentHash, $expectedHash, [StringComparison]::Ordinal)) {
                    Write-WinUtilLog -Component "Feature" -Message "KaanUtil PowerShell profili zaten kurulu: $target"
                    continue
                }

                $backupPath = "$target.bak"
                if (-not (Test-Path -LiteralPath $backupPath)) {
                    Move-Item -LiteralPath $target -Destination $backupPath -Force -ErrorAction Stop
                    Write-WinUtilLog -Component "Feature" -Message "Mevcut profil yedeklendi: $backupPath"
                } else {
                    # The '.bak' holds the profile from before the first install; do not overwrite it.
                    $keptPath = "$target.{0}.bak" -f (Get-Date -Format "yyyyMMdd-HHmmss")
                    Move-Item -LiteralPath $target -Destination $keptPath -Force -ErrorAction Stop
                    Write-WinUtilLog -Level "WARN" -Component "Feature" -Message "Degistirilen profil ayrica saklandi (kaldirma islemi $backupPath dosyasini geri yukler): $keptPath"
                }
            } else {
                $profileDirectory = Split-Path -Path $target -Parent
                if (-not (Test-Path -LiteralPath $profileDirectory -PathType Container)) {
                    New-Item -Path $profileDirectory -ItemType Directory -Force -ErrorAction Stop | Out-Null
                }
            }

            [IO.File]::WriteAllBytes($target, $content)
            $writtenHash = [BitConverter]::ToString($sha256.ComputeHash([IO.File]::ReadAllBytes($target)))
            if (-not [string]::Equals($writtenHash, $expectedHash, [StringComparison]::Ordinal)) {
                throw "KaanUtil profili yazildi ama icerik dogrulanamadi: $target"
            }
        }
    } finally {
        $sha256.Dispose()
    }

    # Ensure persistent CurrentUser ExecutionPolicy allows local profiles to load on fresh Windows installs
    # without overriding Group Policy (MachinePolicy/UserPolicy) or weakening AllSigned.
    try {
        $null = Set-WinUtilProfileExecutionPolicy -ShellExe $pwshPath -ShellLabel 'PowerShell 7'
    } catch {
        Write-WinUtilLog -Level "WARN" -Component "Feature" -Message "PowerShell 7 ExecutionPolicy denetimi atlandi: $($_.Exception.Message)"
    }
    $ps5Exe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    if (Test-Path -LiteralPath $ps5Exe -PathType Leaf) {
        try {
            $null = Set-WinUtilProfileExecutionPolicy -ShellExe $ps5Exe -ShellLabel 'Windows PowerShell 5.1'
        } catch {
            Write-WinUtilLog -Level "WARN" -Component "Feature" -Message "Windows PowerShell 5.1 ExecutionPolicy denetimi atlandi: $($_.Exception.Message)"
        }
    }

    Write-WinUtilLog -Component "Feature" -Message "KaanUtil PowerShell profili kuruldu: $($targetProfiles -join ', '). Kullanmak icin yeni bir PowerShell penceresi acin."
    return $true
}
