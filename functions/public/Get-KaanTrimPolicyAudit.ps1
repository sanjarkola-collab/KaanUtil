function Get-KaanTrimPolicyAudit {
    <#
    .SYNOPSIS
        Windows NTFS ve ReFS TRIM bildirim politikasini salt okunur denetler.
    .NOTES
        Politika degeri, depolama aygitinin TRIM komutunu fiilen uyguladigini garanti etmez.
    #>
    [CmdletBinding()]
    param([switch]$DryRun)

    if ($DryRun) {
        Write-KaanUiLog -Level "INFO" -Component "TrimAudit" -Message "[DryRun] NTFS/ReFS DisableDeleteNotify politikasi salt okunur sorgulanacak."
        return [pscustomobject]@{
            Audit = "TrimPolicy"
            Mode = "DryRun"
            Success = $true
            Policies = @()
            RawOutput = @()
            Errors = @()
        }
    }

    $errors = New-Object System.Collections.Generic.List[string]
    $rawOutput = @()
    $policyValues = [ordered]@{ NTFS = $null; ReFS = $null }

    $fsutilPath = Join-Path ([Environment]::SystemDirectory) "fsutil.exe"
    if (Test-Path -LiteralPath $fsutilPath -PathType Leaf) {
        try {
            $rawOutput = @(& $fsutilPath behavior query DisableDeleteNotify 2>&1 | ForEach-Object { [string]$_ })
            foreach ($line in $rawOutput) {
                if ($line -match '(?i)\b(NTFS|ReFS)\s+DisableDeleteNotify\s*=\s*([0-9]+)') {
                    $fileSystem = if ($matches[1] -ieq "NTFS") { "NTFS" } else { "ReFS" }
                    $policyValues[$fileSystem] = [int]$matches[2]
                }
            }
        } catch {
            $errors.Add("fsutil TRIM sorgusu tamamlanamadi: $($_.Exception.Message)")
        }
    } else {
        $errors.Add("fsutil.exe kullanilabilir degil.")
    }

    try {
        $fileSystemPolicy = Get-ItemProperty -LiteralPath "HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem" -ErrorAction Stop
        if ($null -eq $policyValues.NTFS -and $fileSystemPolicy.PSObject.Properties["NtfsDisableDeleteNotify"]) {
            $policyValues.NTFS = [int]$fileSystemPolicy.NtfsDisableDeleteNotify
        }
        if ($null -eq $policyValues.ReFS -and $fileSystemPolicy.PSObject.Properties["RefsDisableDeleteNotify"]) {
            $policyValues.ReFS = [int]$fileSystemPolicy.RefsDisableDeleteNotify
        }
    } catch {
        $errors.Add("Dosya sistemi politika kaydi okunamadi: $($_.Exception.Message)")
    }

    $policies = foreach ($fileSystem in @("NTFS", "ReFS")) {
        $value = $policyValues[$fileSystem]
        [pscustomobject]@{
            FileSystem = $fileSystem
            DisableDeleteNotify = $value
            TrimNotificationEnabled = if ($null -eq $value) { $null } else { $value -eq 0 }
            Interpretation = if ($null -eq $value) {
                "Belirlenemedi"
            } elseif ($value -eq 0) {
                "TRIM silme bildirimi politikada etkin"
            } elseif ($value -eq 1) {
                "TRIM silme bildirimi politikada devre disi"
            } else {
                "Beklenmeyen politika degeri: $value"
            }
        }
    }

    foreach ($policy in $policies) {
        Write-KaanUiLog -Level $(if ($policy.TrimNotificationEnabled -eq $false) { "WARN" } else { "INFO" }) -Component "TrimAudit" -Message "$($policy.FileSystem): $($policy.Interpretation). Bu deger aygit destegini garanti etmez."
    }
    foreach ($auditError in $errors) {
        Write-KaanUiLog -Level "WARN" -Component "TrimAudit" -Message $auditError
    }

    return [pscustomobject]@{
        Audit = "TrimPolicy"
        Mode = "ReadOnly"
        Success = (@($policies | Where-Object { $null -ne $_.DisableDeleteNotify }).Count -gt 0)
        CheckedAt = Get-Date
        Policies = @($policies)
        RawOutput = @($rawOutput)
        Errors = $errors.ToArray()
    }
}
