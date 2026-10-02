function Get-WinUtilPowerShell7Path {
    $commands = @(Get-Command pwsh -CommandType Application -ErrorAction SilentlyContinue)
    if ($commands.Count -gt 0) {
        foreach ($cmd in $commands) {
            $src = if ($cmd.Source) { $cmd.Source } else { $cmd.Path }
            if ($src -and (Test-Path -LiteralPath $src)) { return $src }
        }
    }

    foreach ($candidate in @(
            "$env:ProgramFiles\PowerShell\7\pwsh.exe",
            "$env:LOCALAPPDATA\Microsoft\WindowsApps\pwsh.exe")) {
        if (Test-Path -LiteralPath $candidate) { return $candidate }
    }

    return $null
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

    Write-WinUtilLog -Component "Feature" -Message "KaanUtil PowerShell profili kuruldu: $($targetProfiles -join ', '). Kullanmak icin yeni bir PowerShell penceresi acin."
    return $true
}
