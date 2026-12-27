function Invoke-KaanSetDWordWithBackup {
    <#
    .SYNOPSIS
        Kayit defteri DWORD degerini ilk-yedek-kazanir ilkesiyle .reg olarak yedekler ve ayarlar.
    .DESCRIPTION
        Restore-KaanRegistryDwordBackup ile tam uyumlu calisir. Geri yukleme icin reg.exe import
        kullanilabilecegi gibi, ilk yedek yoksa olusturulur.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter(Mandatory = $true)]
        [string]$Name,

        [Parameter(Mandatory = $true)]
        [int64]$Value,

        [string]$ApplyMessage,
        [string]$RestoreMessage,
        [string]$BackupDirectory,
        [string]$Component = "Power",
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component $Component -Message "[DryRun] $Path\$Name = $Value ($ApplyMessage)"
        return $true
    }

    try {
        $backupRoot = if (Get-Command -Name 'Get-KaanUnifiedBackupRoot' -ErrorAction SilentlyContinue) {
                          Get-KaanUnifiedBackupRoot -BackupDirectory $BackupDirectory
                      } elseif (-not [string]::IsNullOrWhiteSpace($BackupDirectory)) {
                          $BackupDirectory
                      } elseif ($null -ne $sync -and $sync.winutildir) {
                          Join-Path $sync.winutildir 'backups'
                      } elseif (-not [string]::IsNullOrWhiteSpace($env:LocalAppData)) {
                          Join-Path $env:LocalAppData 'winutil\backups'
                      } else {
                          Join-Path $env:ProgramData 'KaanToolbox\backups'
                      }

        if (-not (Test-Path -LiteralPath $backupRoot -PathType Container)) {
            New-Item -Path $backupRoot -ItemType Directory -Force | Out-Null
        }

        $safeName = ($Name -creplace '[^A-Za-z0-9_.-]', '_')
        $sha256 = [System.Security.Cryptography.SHA256]::Create()
        try {
            $hashBytes = $sha256.ComputeHash([System.Text.Encoding]::UTF8.GetBytes("$Path|$Name"))
            $pathHash = ([System.BitConverter]::ToString($hashBytes) -replace '-', '').Substring(0, 8).ToLowerInvariant()
        } finally {
            $sha256.Dispose()
        }
        $existingBackup = Get-KaanOriginalBackupFile -BackupDirectory $backupRoot -Filter ("RegistryDword_{0}_{1}_*.reg" -f $safeName, $pathHash)

        if (-not $existingBackup) {
            $timestamp = (Get-Date).ToString("yyyyMMdd_HHmmss")
            $backupFile = Join-Path $backupRoot ("RegistryDword_{0}_{1}_{2}.reg" -f $safeName, $pathHash, $timestamp)

            $regPath = $Path -replace '^HKLM:\\?', 'HKEY_LOCAL_MACHINE\' -replace '^HKCU:\\?', 'HKEY_CURRENT_USER\' -replace '\\+$', ''

            $currentVal = $null
            if (Test-Path -LiteralPath $Path) {
                $prop = Get-ItemProperty -Path $Path -Name $Name -ErrorAction SilentlyContinue
                if ($null -ne $prop -and $null -ne $prop.$Name) {
                    $currentVal = $prop.$Name
                }
            }

            $sb = New-Object System.Text.StringBuilder
            [void]$sb.AppendLine("Windows Registry Editor Version 5.00")
            [void]$sb.AppendLine("")
            [void]$sb.AppendLine("[$regPath]")
            if ($null -ne $currentVal) {
                $hex = "{0:x8}" -f [int64]$currentVal
                [void]$sb.AppendLine("`"$Name`"=dword:$hex")
            } else {
                [void]$sb.AppendLine("`"$Name`"=-")
            }

            [System.IO.File]::WriteAllText($backupFile, $sb.ToString(), [System.Text.Encoding]::ASCII)
            Write-KaanUiLog -Level "INFO" -Component $Component -Message "Orijinal kayit defteri degeri yedeklendi: $safeName ($backupFile)"
        }

        # -ErrorAction Stop: a refused registry write is a non-terminating error, which this
        # catch would not see; the value was then reported as written and $true returned
        if (-not (Test-Path -LiteralPath $Path)) {
            New-Item -Path $Path -Force -ErrorAction Stop | Out-Null
        }

        Set-ItemProperty -Path $Path -Name $Name -Type DWord -Value $Value -Force -ErrorAction Stop | Out-Null

        $msg = if ($ApplyMessage) { $ApplyMessage } else { "$Path\$Name = $Value" }
        if (-not [string]::IsNullOrWhiteSpace($RestoreMessage)) {
            Write-KaanUiLog -Level "DEBUG" -Component $Component -Message "Geri yukleme bilgisi: $RestoreMessage"
        }
        Write-KaanUiLog -Level "SUCCESS" -Component $Component -Message $msg
        return $true
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component $Component -Message "Kayit defteri yazma hatasi ($Path\$Name): $($_.Exception.Message)"
        return $false
    }
}

function Invoke-SetDWordWithBackup {
    param($Path, $Name, $Value)
    Invoke-KaanSetDWordWithBackup -Path $Path -Name $Name -Value $Value
}
