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
        Inspects persistent scopes (MachinePolicy, UserPolicy, CurrentUser, LocalMachine).
        Never overrides GPO policies (MachinePolicy/UserPolicy) and never downgrades AllSigned.
        Only updates CurrentUser to RemoteSigned when the effective persistent policy is Undefined or Restricted.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory = $true)]
        [string]$ShellExe,
        [string]$ShellLabel = 'PowerShell'
    )

    if ([string]::IsNullOrWhiteSpace($ShellExe) -or -not (Test-Path -LiteralPath $ShellExe -PathType Leaf)) {
        return $false
    }

    $inspectCmd = "Get-ExecutionPolicy -List | ForEach-Object { '{0}={1}' -f `$_.Scope, `$_.ExecutionPolicy }"
    $lines = @(& $ShellExe -NoProfile -NonInteractive -Command $inspectCmd 2>$null)
    if ($LASTEXITCODE -ne 0 -or $lines.Count -eq 0) {
        Write-WinUtilLog -Level "WARN" -Component "Feature" -Message "$ShellLabel ExecutionPolicy okunamadi; politika degistirilmedi."
        return $false
    }

    $scopes = @{}
    foreach ($line in $lines) {
        $text = ([string]$line).Trim()
        $eqIdx = $text.IndexOf('=')
        if ($eqIdx -gt 0) {
            $scopes[$text.Substring(0, $eqIdx).Trim()] = $text.Substring($eqIdx + 1).Trim()
        }
    }

    $machinePolicy = if ($scopes.ContainsKey('MachinePolicy')) { [string]$scopes['MachinePolicy'] } else { 'Undefined' }
    $userPolicy    = if ($scopes.ContainsKey('UserPolicy'))    { [string]$scopes['UserPolicy'] }    else { 'Undefined' }
    $currentUser   = if ($scopes.ContainsKey('CurrentUser'))   { [string]$scopes['CurrentUser'] }   else { 'Undefined' }
    $localMachine  = if ($scopes.ContainsKey('LocalMachine'))  { [string]$scopes['LocalMachine'] }  else { 'Undefined' }

    if ($machinePolicy -ne 'Undefined' -or $userPolicy -ne 'Undefined') {
        $gpoActive = if ($machinePolicy -ne 'Undefined') { "MachinePolicy=$machinePolicy" } else { "UserPolicy=$userPolicy" }
        Write-WinUtilLog -Level "WARN" -Component "Feature" -Message "$ShellLabel ExecutionPolicy Grup Ilkesi tarafindan yonetiliyor ($gpoActive); politika degistirilmedi."
        return $false
    }

    $effectivePersistent = if ($currentUser -ne 'Undefined') { $currentUser } else { $localMachine }
    if ($effectivePersistent -in @('Undefined', 'Restricted')) {
        if (-not $PSCmdlet.ShouldProcess($ShellLabel, "Set CurrentUser ExecutionPolicy from $effectivePersistent to RemoteSigned")) {
            return $false
        }
        $null = & $ShellExe -NoProfile -NonInteractive -Command 'Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser -Force' 2>$null
        if ($LASTEXITCODE -eq 0) {
            Write-WinUtilLog -Component "Feature" -Message "$ShellLabel CurrentUser ExecutionPolicy '$effectivePersistent' -> 'RemoteSigned' olarak guncellendi (yeni kabukta profilin yuklenmesi icin)."
            return $true
        }
        Write-WinUtilLog -Level "WARN" -Component "Feature" -Message "$ShellLabel CurrentUser ExecutionPolicy RemoteSigned yapilamadi (cikis kodu: $LASTEXITCODE)."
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
    $profilePath = (& $pwshPath -NoProfile -NonInteractive -Command '$PROFILE' | Select-Object -First 1)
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
