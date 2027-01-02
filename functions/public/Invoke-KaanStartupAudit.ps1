function Invoke-KaanStartupAudit {
    <#
    .SYNOPSIS
        Read-only audit of Windows startup programs, Task Manager approval state, and digital signatures.
    .DESCRIPTION
        Inspects HKCU/HKLM Run and RunOnce keys and Startup folders, resolves Task Manager
        enabled/disabled state from StartupApproved keys, verifies file existence, and checks
        Authenticode signatures without modifying any registry key or file.
    #>
    [CmdletBinding()]
    param(
        [switch]$DryRun,
        [switch]$NoDialog
    )

    $null = $DryRun

    $resolveExePath = {
        param([string]$CommandLine)
        if ([string]::IsNullOrWhiteSpace($CommandLine)) { return $null }
        $expanded = [Environment]::ExpandEnvironmentVariables($CommandLine.Trim())
        if ($expanded.StartsWith('"', [System.StringComparison]::Ordinal)) {
            $endQuote = $expanded.IndexOf('"', 1)
            if ($endQuote -gt 1) {
                return $expanded.Substring(1, $endQuote - 1)
            }
        }
        $exeMatch = [regex]::Match($expanded, '^(.+?\.(?:exe|cmd|bat|ps1|vbs|msc|lnk))(?:\s|$)', ([System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant))
        if ($exeMatch.Success) {
            return $exeMatch.Groups[1].Value.Trim()
        }
        $firstToken = ($expanded -split '\s+', 2)[0]
        return $firstToken
    }

    $getStartupApproval = {
        param([string]$ApprovalPath, [string]$EntryName)
        if ([string]::IsNullOrWhiteSpace($ApprovalPath) -or [string]::IsNullOrWhiteSpace($EntryName)) { return $true }
        try {
            if (-not (Test-Path -LiteralPath $ApprovalPath)) { return $true }
            $props = Get-ItemProperty -LiteralPath $ApprovalPath -ErrorAction SilentlyContinue
            if ($null -eq $props -or $null -eq $props.PSObject.Properties[$EntryName]) { return $true }
            $bytes = [byte[]]$props.$EntryName
            if ($null -eq $bytes -or $bytes.Length -eq 0) { return $true }
            # Even first byte (0x02 / 0x06) = Enabled; odd (0x01 / 0x03 / 0x05 / 0x07) = Disabled in Task Manager
            return (($bytes[0] % 2) -eq 0)
        } catch {
            return $true
        }
    }

    $getSignatureState = {
        param([string]$FilePath)
        if ([string]::IsNullOrWhiteSpace($FilePath)) { return 'MissingFile' }
        $resolvedPath = $FilePath
        if (-not [System.IO.Path]::IsPathRooted($resolvedPath)) {
            $cmd = Get-Command -Name $resolvedPath -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($null -ne $cmd -and -not [string]::IsNullOrWhiteSpace($cmd.Source)) {
                $resolvedPath = $cmd.Source
            }
        }
        if (-not (Test-Path -LiteralPath $resolvedPath -PathType Leaf)) {
            return 'MissingFile'
        }
        try {
            $sig = Get-AuthenticodeSignature -LiteralPath $resolvedPath -ErrorAction Stop
            if ($null -eq $sig) { return 'NotSigned' }
            switch ($sig.Status) {
                'Valid'    { return 'Valid' }
                'NotSigned'{ return 'NotSigned' }
                default    { return 'Invalid' }
            }
        } catch {
            return 'NotSigned'
        }
    }

    $entries = [System.Collections.Generic.List[object]]::new()

    $runSources = @(
        @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run';             Scope = 'HKCU\Run';       Approval = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run' },
        @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\RunOnce';         Scope = 'HKCU\RunOnce';   Approval = '' },
        @{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run';             Scope = 'HKLM\Run';       Approval = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run' },
        @{ Path = 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run'; Scope = 'HKLM\Run32';     Approval = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run32' }
    )

    foreach ($src in $runSources) {
        if (-not (Test-Path -LiteralPath $src.Path)) { continue }
        $item = Get-ItemProperty -LiteralPath $src.Path -ErrorAction SilentlyContinue
        if ($null -eq $item) { continue }
        foreach ($prop in $item.PSObject.Properties) {
            if ($prop.Name -in @('PSPath', 'PSParentPath', 'PSChildName', 'PSDrive', 'PSProvider')) { continue }
            $cmdValue = [string]$prop.Value
            $exePath = & $resolveExePath $cmdValue
            $enabled = & $getStartupApproval $src.Approval $prop.Name
            $sigState = & $getSignatureState $exePath
            [void]$entries.Add([pscustomobject]@{
                Name      = $prop.Name
                Scope     = $src.Scope
                Command   = $cmdValue
                Target    = $exePath
                Enabled   = [bool]$enabled
                Signature = $sigState
            })
        }
    }

    $folderSources = @(
        @{ Dir = [Environment]::GetFolderPath('Startup');       Scope = 'Kullanıcı Başlangıç'; Approval = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\StartupFolder' },
        @{ Dir = [Environment]::GetFolderPath('CommonStartup'); Scope = 'Ortak Başlangıç';     Approval = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\StartupFolder' }
    )

    foreach ($fSrc in $folderSources) {
        if ([string]::IsNullOrWhiteSpace($fSrc.Dir) -or -not (Test-Path -LiteralPath $fSrc.Dir -PathType Container)) { continue }
        $files = Get-ChildItem -LiteralPath $fSrc.Dir -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -ne 'desktop.ini' }
        foreach ($f in $files) {
            $sigTarget = $f.FullName
            if ([string]::Equals($f.Extension, '.lnk', [StringComparison]::OrdinalIgnoreCase)) {
                try {
                    $wsh = New-Object -ComObject WScript.Shell
                    try {
                        $shortcut = $wsh.CreateShortcut($f.FullName)
                        if (-not [string]::IsNullOrWhiteSpace([string]$shortcut.TargetPath)) {
                            $sigTarget = [string]$shortcut.TargetPath
                        }
                    } finally {
                        try { [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($wsh) } catch { $null = $_ }
                    }
                } catch { $null = $_ }
            }
            $enabled = & $getSignatureState $sigTarget
            $isApproved = & $getStartupApproval $fSrc.Approval $f.Name
            [void]$entries.Add([pscustomobject]@{
                Name      = $f.Name
                Scope     = $fSrc.Scope
                Command   = $f.FullName
                Target    = $sigTarget
                Enabled   = [bool]$isApproved
                Signature = $enabled
            })
        }
    }

    $enabledEntries = @($entries | Where-Object { $_.Enabled })
    $disabledEntries = @($entries | Where-Object { -not $_.Enabled })
    $attentionEntries = @($entries | Where-Object { $_.Enabled -and $_.Signature -in @('NotSigned', 'Invalid', 'MissingFile') })

    $sb = [System.Text.StringBuilder]::new()
    [void]$sb.AppendLine("<b>Başlangıç Özeti</b>")
    [void]$sb.AppendLine("• Toplam Öğe: $($entries.Count) | Etkin: $($enabledEntries.Count) | Devre Dışı (Görev Yöneticisi): $($disabledEntries.Count)")
    [void]$sb.AppendLine("• Dikkat Gerektiren (Etkin + İmzasız/Eksik Dosya): $($attentionEntries.Count)")

    if ($attentionEntries.Count -gt 0) {
        [void]$sb.AppendLine("")
        [void]$sb.AppendLine("<b>Dikkat Gerektiren Başlangıç Öğeleri</b>")
        foreach ($a in $attentionEntries) {
            [void]$sb.AppendLine("• [$($a.Scope)] $($a.Name) — Durum: $($a.Signature) ($($a.Target))")
        }
    }

    if ($enabledEntries.Count -gt 0) {
        [void]$sb.AppendLine("")
        [void]$sb.AppendLine("<b>Etkin Başlangıç Öğeleri ($($enabledEntries.Count))</b>")
        foreach ($e in $enabledEntries) {
            [void]$sb.AppendLine("• [$($e.Scope)] $($e.Name) [İmza: $($e.Signature)]")
        }
    }

    if ($disabledEntries.Count -gt 0) {
        [void]$sb.AppendLine("")
        [void]$sb.AppendLine("<b>Devre Dışı Bırakılmış Öğeler ($($disabledEntries.Count))</b>")
        foreach ($d in $disabledEntries) {
            [void]$sb.AppendLine("• [$($d.Scope)] $($d.Name)")
        }
    }

    $summaryText = $sb.ToString().TrimEnd()

    if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
        Write-KaanUiLog -Level "INFO" -Component "StartupAudit" -Message "Başlangıç denetimi tamamlandı: $($entries.Count) öğe ($($enabledEntries.Count) etkin, $($disabledEntries.Count) devre dışı, $($attentionEntries.Count) dikkat gerektiren)."
    }

    if (-not $NoDialog) {
        $syncRef = if (Test-Path 'variable:sync') { $sync } elseif (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) } else { $null }
        $form = if ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary])) { $syncRef['Form'] } elseif ($null -ne $syncRef -and $null -ne $syncRef.PSObject.Properties['Form']) { $syncRef.Form } else { $null }
        $formVisible = $false
        if ($null -ne $form -and $form -is [System.Windows.Window]) {
            if ($null -ne $form.Dispatcher -and -not $form.Dispatcher.CheckAccess()) {
                if (Get-Command -Name 'Invoke-WPFUIThread' -ErrorAction SilentlyContinue) {
                    $formVisible = [bool](Invoke-WPFUIThread -PassThru -Parameters @{ Win = $form } -ScriptBlock { param($Win) [bool]$Win.IsVisible })
                }
            } else {
                $formVisible = [bool]$form.IsVisible
            }
        }
        if ($formVisible) {
            if (Get-Command -Name 'Invoke-WPFUIThread' -ErrorAction SilentlyContinue) {
                Invoke-WPFUIThread -Parameters @{ Msg = $summaryText } -ScriptBlock {
                    param($Msg)
                    if (Get-Command -Name 'Show-KaanCustomDialog' -ErrorAction SilentlyContinue) {
                        Show-KaanCustomDialog -Title "KaanUtil - Başlangıç Uygulamaları Denetimi" -Message $Msg -Width 720 -Height 500 -EnableScroll $true | Out-Null
                    }
                }
            } elseif (Get-Command -Name 'Show-KaanCustomDialog' -ErrorAction SilentlyContinue) {
                Show-KaanCustomDialog -Title "KaanUtil - Başlangıç Uygulamaları Denetimi" -Message $summaryText -Width 720 -Height 500 -EnableScroll $true | Out-Null
            }
        }
    }

    return [pscustomobject]@{
        TotalCount     = $entries.Count
        EnabledCount   = $enabledEntries.Count
        DisabledCount  = $disabledEntries.Count
        AttentionCount = $attentionEntries.Count
        Entries        = $entries.ToArray()
        SummaryText    = $summaryText
    }
}
