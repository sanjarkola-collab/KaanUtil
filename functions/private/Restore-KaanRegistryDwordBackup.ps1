function Restore-KaanRegistryDwordBackup {
    <#
    .SYNOPSIS
        Restores the oldest .reg backup created by Invoke-SetDWordWithBackup.
    .DESCRIPTION
        Uses the first-backup-wins rollback contract. After a successful import,
        the backup file is retired via Set-KaanBackupFileRestored so the next
        apply can capture a fresh original state.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][ValidateNotNullOrEmpty()][string]$Name,
        [string]$BackupDirectory,
        [switch]$DryRun,
        [string]$Component = 'Registry'
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    $backupRoot = if (-not [string]::IsNullOrWhiteSpace($BackupDirectory)) { $BackupDirectory }
                  elseif ($null -ne $sync -and $sync.winutildir) { Join-Path $sync.winutildir 'backups' }
                  else { Join-Path $env:ProgramData 'KaanToolbox\backups' }

    if (-not (Test-Path -LiteralPath $backupRoot -PathType Container)) {
        Write-KaanUiLog -Level 'INFO' -Component $Component -Message ("Registry DWORD yedek dizini yok, atlandi: {0}" -f $backupRoot)
        return $true
    }

    $safeName = ($Name -replace '[^A-Za-z0-9_.-]', '_')
    $backup = Get-KaanOriginalBackupFile -BackupDirectory $backupRoot -Filter ("RegistryDword_{0}_*.reg" -f $safeName)
    if (-not $backup) {
        Write-KaanUiLog -Level 'INFO' -Component $Component -Message ("Registry DWORD yedegi yok, atlandi: {0}" -f $Name)
        return $true
    }

    if ($isDryRun) {
        Write-KaanUiLog -Level 'INFO' -Component $Component -Message ("[DryRun] Registry DWORD yedegi geri yuklenecek: {0}" -f $backup.FullName)
        return $true
    }

    $regExe = Join-Path $env:SystemRoot 'System32\reg.exe'
    if (-not (Test-Path -LiteralPath $regExe -PathType Leaf)) {
        Write-KaanUiLog -Level 'ERROR' -Component $Component -Message ("reg.exe bulunamadi: {0}" -f $regExe)
        return $false
    }

    $res = Invoke-KaanNativeTool -FilePath $regExe -Arguments @('import', $backup.FullName) `
        -Component $Component -What ("reg import ({0})" -f $Name)
    if (-not $res.Success) {
        Write-KaanUiLog -Level 'ERROR' -Component $Component -Message ("Registry DWORD yedegi geri yuklenemedi: {0}" -f $backup.FullName)
        return $false
    }

    Set-KaanBackupFileRestored -Path $backup.FullName -Component $Component | Out-Null
    Write-KaanUiLog -Level 'SUCCESS' -Component $Component -Message ("Registry DWORD yedegi geri yuklendi: {0}" -f $Name)
    return $true
}
