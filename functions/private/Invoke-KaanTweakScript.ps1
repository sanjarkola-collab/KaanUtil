function Invoke-KaanTweakScript {
    <#
    .SYNOPSIS
        Runs one InvokeScript/UndoScript text from a config entry and reports whether it worked.
    .DESCRIPTION
        The script runs the way the GUI runner (Invoke-WinUtilScript) runs it: the same scope
        and the same error preference, so a non-terminating error does not stop the rest of the
        script. Invoke-WinUtilScript returns nothing, so its output cannot be a verdict; this
        function decides itself. The step failed when the script throws or writes an error
        record (a PowerShell error or a line a native command wrote to stderr). Each error is
        logged; success is logged by the caller.
    .OUTPUTS
        [bool]
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [AllowEmptyString()]
        [string]$ScriptText,
        [string]$Name,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    if ([string]::IsNullOrWhiteSpace($ScriptText)) { return $true }

    $block = $null
    try {
        $block = [scriptblock]::Create($ScriptText)
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "Betik ayristirilamadi ($Name): $($_.Exception.Message)"
        return $false
    }

    if ($isDryRun) {
        $firstLine = @($ScriptText -split "`r?`n" | Where-Object { -not [string]::IsNullOrWhiteSpace($_) -and $_.Trim() -notlike '#*' } | Select-Object -First 1)
        $preview = if ($firstLine.Count -gt 0) { $firstLine[0].Trim() } else { "" }
        Write-KaanUiLog -Level "INFO" -Component "Tweaks" -Message "[DryRun] Betik calistirilacak ($Name): $preview"
        return $true
    }

    $errorRecords = @()
    try {
        # A native command that fails raises no error record; its exit code is read below
        $global:LASTEXITCODE = 0
        # 2>&1 turns every error record into output without changing the control flow.
        $errorRecords = @(& $block 2>&1 | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] })
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "Betik calistirilamadi ($Name): $($_.Exception.Message)"
        return $false
    }
    $exitCode = $global:LASTEXITCODE
    # winget's "already installed" and "no applicable upgrade" are no failure for a reinstall
    if ($null -ne $exitCode -and $exitCode -ne 0 -and $exitCode -notin @(-1978335189, -1978335135)) {
        Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "Betik ($Name) $exitCode cikis koduyla bitti."
        return $false
    }

    if ($errorRecords.Count -gt 0) {
        foreach ($record in @($errorRecords | Select-Object -First 5)) {
            Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "Betik hatasi ($Name): $($record.Exception.Message)"
        }
        if ($errorRecords.Count -gt 5) {
            Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "Betik ($Name) $($errorRecords.Count - 5) hata daha yazdi."
        }
        return $false
    }
    return $true
}
