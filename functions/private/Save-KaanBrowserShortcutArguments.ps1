function Get-KaanBrowserShortcutStatePath {
    <#
    .SYNOPSIS
        Where the browser session shield keeps the original arguments of the shortcuts it cleaned.
    #>
    return "$env:ProgramData\KaanToolbox\state\browser-shortcuts.json"
}

function Save-KaanBrowserShortcutArguments {
    <#
    .SYNOPSIS
        Records a browser shortcut's arguments before -Harden strips them; the first record wins.
    .DESCRIPTION
        -Harden removes --remote-debugging-port, --disable-web-security and --load-extension from
        browser shortcuts. A developer's own shortcut can carry them on purpose, and the undo only
        restored the registry, so the arguments were gone for good. The record is written into a
        hardened folder, since the undo writes it back into shortcuts with admin rights.
    .OUTPUTS
        [bool] $true when the original is on record (now or from an earlier run).
    #>
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param(
        [Parameter(Mandatory)][string]$LinkPath,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Arguments,
        [string]$StatePath = (Get-KaanBrowserShortcutStatePath)
    )

    try {
        if (-not (Set-KaanSecureDirectory -Path (Split-Path -Parent $StatePath) -Component "BrowserShield")) { return $false }
        $records = [System.Collections.Generic.List[object]]::new()
        if (Test-Path -LiteralPath $StatePath -PathType Leaf) {
            if (-not (Test-KaanTrustedStateFile -Path $StatePath)) { return $false }
            $parsed = Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
            foreach ($record in @($parsed)) { if ($null -ne $record) { $records.Add($record) } }
        }
        if (@($records | Where-Object { [string]::Equals([string]$_.LinkPath, $LinkPath, [StringComparison]::OrdinalIgnoreCase) }).Count -gt 0) {
            return $true
        }
        $records.Add([pscustomobject]@{ LinkPath = $LinkPath; Arguments = $Arguments })
        [IO.File]::WriteAllText($StatePath, (ConvertTo-Json -InputObject $records.ToArray() -Depth 3), (New-Object System.Text.UTF8Encoding($false)))
        return $true
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "BrowserShield" -Message "Kisayol argumanlari kaydedilemedi: $($_.Exception.Message)"
        return $false
    }
}

function Restore-KaanBrowserShortcutArguments {
    <#
    .SYNOPSIS
        Puts back the arguments Save-KaanBrowserShortcutArguments recorded.
    .DESCRIPTION
        Only a record whose owner is trusted is read, and only .lnk files that still point at a
        browser are written. The record is kept when a shortcut could not be restored.
    .OUTPUTS
        [bool] $true when every recorded shortcut is back (or there was nothing to restore).
    #>
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param(
        [switch]$DryRun,
        [string]$StatePath = (Get-KaanBrowserShortcutStatePath)
    )

    if (-not (Test-Path -LiteralPath $StatePath -PathType Leaf)) { return $true }
    if (-not (Test-KaanTrustedStateFile -Path $StatePath)) {
        Write-KaanUiLog -Level "ERROR" -Component "BrowserShield" -Message "Kisayol kaydi guvenilir degil (sahip); kisayollara dokunulmadi: $StatePath"
        return $false
    }
    try {
        $parsed = Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
        $records = @($parsed)
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "BrowserShield" -Message "Kisayol kaydi okunamadi: $($_.Exception.Message)"
        return $false
    }

    $browserExes = @('chrome.exe', 'msedge.exe', 'brave.exe', 'opera.exe', 'launcher.exe')
    $failed = 0
    $shell = $null
    foreach ($record in $records) {
        $linkPath = [string]$record.LinkPath
        if ($linkPath -notmatch '(?i)\.lnk$') { $failed++; continue }
        if ($DryRun) {
            Write-KaanUiLog -Level "INFO" -Component "BrowserShield" -Message "[DryRun] Kisayol argumanlari geri yazilacak: $linkPath"
            continue
        }
        if (-not (Test-Path -LiteralPath $linkPath -PathType Leaf)) {
            Write-KaanUiLog -Level "INFO" -Component "BrowserShield" -Message "Kisayol artik yok, atlandi: $linkPath"
            continue
        }
        try {
            if ($null -eq $shell) { $shell = New-Object -ComObject WScript.Shell }
            $shortcut = $shell.CreateShortcut($linkPath)
            if ($browserExes -notcontains (Split-Path ([string]$shortcut.TargetPath) -Leaf)) {
                Write-KaanUiLog -Level "WARN" -Component "BrowserShield" -Message "Kisayol artik bir tarayiciyi gostermiyor; dokunulmadi: $linkPath"
                $failed++
                continue
            }
            $shortcut.Arguments = [string]$record.Arguments
            $shortcut.Save()
        } catch {
            $failed++
            Write-KaanUiLog -Level "WARN" -Component "BrowserShield" -Message "Kisayol geri yazilamadi ($linkPath): $($_.Exception.Message)"
        }
    }

    if ($DryRun) { return $true }
    if ($failed -gt 0) { return $false }
    Remove-Item -LiteralPath $StatePath -Force -ErrorAction SilentlyContinue
    Write-KaanUiLog -Level "SUCCESS" -Component "BrowserShield" -Message "$(@($records).Count) tarayici kisayolunun argumanlari geri yazildi."
    return $true
}
