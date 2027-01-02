function Show-KaanSessionLogDialog {
    <#
    .SYNOPSIS
        Displays the active KaanUtil session log, warnings, and errors in a scrollable dialog.
    .DESCRIPTION
        Reads the active session log file using FileShare.ReadWrite so an active Start-Transcript
        never causes a sharing violation. Returns structured summary data when -PassThru is used.
    #>
    [CmdletBinding()]
    param(
        [int]$MaxLines = 160,
        [ValidateSet('All', 'Warn', 'Error')]
        [string]$Level = 'All',
        [string]$Filter = '',
        [switch]$PassThru
    )

    $sanitizeMarkup = {
        param([string]$Text)
        if ([string]::IsNullOrEmpty($Text)) { return '' }
        return [regex]::Replace($Text, '<(?=(?:a\s+href=|/?b>))', [string][char]0x2039, ([System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant))
    }

    $syncRef = if (Test-Path 'variable:sync') { $sync } elseif (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) } else { $null }
    $isDict = ($null -ne $syncRef -and $syncRef -is [System.Collections.IDictionary])

    $getSyncValue = {
        param([string]$Key)
        if ($null -eq $syncRef) { return $null }
        if ($isDict) {
            if ($syncRef.Contains($Key)) { return $syncRef[$Key] }
            return $null
        }
        if ($null -ne $syncRef.PSObject.Properties[$Key]) { return $syncRef.$Key }
        return $null
    }

    $logPath = & $getSyncValue 'logPath'
    if ([string]::IsNullOrWhiteSpace([string]$logPath)) {
        $logPath = & $getSyncValue 'transcriptPath'
    }
    if ([string]::IsNullOrWhiteSpace([string]$logPath)) {
        $winutilDir = & $getSyncValue 'winutildir'
        $candidateDirs = @()
        if (-not [string]::IsNullOrWhiteSpace([string]$winutilDir)) {
            $candidateDirs += (Join-Path ([string]$winutilDir) 'logs')
        }
        if (-not [string]::IsNullOrWhiteSpace($env:LocalAppData)) {
            $candidateDirs += (Join-Path (Join-Path $env:LocalAppData 'winutil') 'logs')
        }
        foreach ($dir in $candidateDirs) {
            if (Test-Path -LiteralPath $dir -PathType Container) {
                $newest = Get-ChildItem -LiteralPath $dir -Filter 'winutil_*.log' -File -ErrorAction SilentlyContinue |
                    Sort-Object LastWriteTime -Descending |
                    Select-Object -First 1
                if ($null -ne $newest) {
                    $logPath = $newest.FullName
                    break
                }
            }
        }
    }

    $lines = @()
    if (-not [string]::IsNullOrWhiteSpace([string]$logPath) -and (Test-Path -LiteralPath $logPath -PathType Leaf)) {
        try {
            $stream = [System.IO.FileStream]::new([string]$logPath, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
            try {
                $reader = [System.IO.StreamReader]::new($stream, [System.Text.Encoding]::UTF8, $true)
                try {
                    $rawText = $reader.ReadToEnd()
                } finally {
                    $reader.Dispose()
                }
            } finally {
                $stream.Dispose()
            }
            if (-not [string]::IsNullOrEmpty($rawText)) {
                $lines = @($rawText -split "\r?\n" | Where-Object { -not [string]::IsNullOrEmpty($_) })
            }
        } catch {
            $lines = @("Günlük dosyası okunamadı ($logPath): $($_.Exception.Message)")
        }
    }

    $loggedErrors = @(& $getSyncValue 'LoggedErrors' | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
    $warnCount = @($lines | Where-Object { $_ -match '\[WARN\]' }).Count
    $errorLineCount = @($lines | Where-Object { $_ -match '\[ERROR\]' }).Count
    $effectiveErrorCount = [Math]::Max($loggedErrors.Count, $errorLineCount)

    $filteredLines = @($lines)
    if ($Level -eq 'Warn') {
        $filteredLines = @($filteredLines | Where-Object { $_ -match '\[WARN\]|\[ERROR\]' })
    } elseif ($Level -eq 'Error') {
        $filteredLines = @($filteredLines | Where-Object { $_ -match '\[ERROR\]' })
    }
    if (-not [string]::IsNullOrEmpty($Filter)) {
        $filteredLines = @($filteredLines | Where-Object { $_.IndexOf($Filter, [System.StringComparison]::OrdinalIgnoreCase) -ge 0 })
    }

    $tailLines = @(if ($filteredLines.Count -gt $MaxLines) {
        $filteredLines | Select-Object -Last $MaxLines
    } else {
        $filteredLines
    })

    $pathDisplay = if ([string]::IsNullOrWhiteSpace([string]$logPath)) { "Henüz oturum günlüğü oluşturulmadı." } else { [string]$logPath }
    $sb = [System.Text.StringBuilder]::new()
    [void]$sb.AppendLine("<b>Oturum Özeti</b>")
    [void]$sb.AppendLine("• Günlük Dosyası: $(& $sanitizeMarkup $pathDisplay)")
    [void]$sb.AppendLine("• Toplam Satır: $($lines.Count) | Uyarı: $warnCount | Hata: $effectiveErrorCount")
    if ($Level -ne 'All' -or -not [string]::IsNullOrEmpty($Filter)) {
        $filterInfo = if (-not [string]::IsNullOrEmpty($Filter)) { " | Arama: $(& $sanitizeMarkup $Filter)" } else { '' }
        [void]$sb.AppendLine("• Filtre: $Level$filterInfo (Eşleşen: $($filteredLines.Count))")
    }
    if ($loggedErrors.Count -gt 0) {
        [void]$sb.AppendLine("")
        [void]$sb.AppendLine("<b>Son Oturum Hataları</b>")
        foreach ($errItem in ($loggedErrors | Select-Object -Last 10)) {
            [void]$sb.AppendLine("• $(& $sanitizeMarkup ([string]$errItem))")
        }
    }
    [void]$sb.AppendLine("")
    [void]$sb.AppendLine("<b>Son $($tailLines.Count) Günlük Satırı</b>")
    if ($tailLines.Count -eq 0) {
        if ($Level -ne 'All' -or -not [string]::IsNullOrEmpty($Filter)) {
            [void]$sb.AppendLine("Filtreyle eşleşen günlük satırı bulunamadı.")
        } else {
            [void]$sb.AppendLine("Henüz kaydedilmiş günlük satırı yok.")
        }
    } else {
        foreach ($l in $tailLines) {
            [void]$sb.AppendLine((& $sanitizeMarkup ([string]$l)))
        }
    }
    $reportText = $sb.ToString().TrimEnd()

    $form = & $getSyncValue 'Form'
    $hasLiveUi = ($null -ne $form -and $form -is [System.Windows.Window] -and $form.IsVisible)
    if ($hasLiveUi) {
        if (Get-Command -Name 'Show-KaanCustomDialog' -ErrorAction SilentlyContinue) {
            Show-KaanCustomDialog -Title "KaanUtil - Canlı Oturum Günlüğü" -Message $reportText -Width 720 -Height 500 -EnableScroll $true | Out-Null
        } elseif (Get-Command -Name 'Show-WinUtilMessage' -ErrorAction SilentlyContinue) {
            Show-WinUtilMessage -Message $reportText -Title "KaanUtil - Canlı Oturum Günlüğü" -Button "OK" -Icon "Information" | Out-Null
        }
    }

    if ($PassThru) {
        return [pscustomobject]@{
            LogPath      = [string]$logPath
            TotalLines   = $lines.Count
            WarningCount = $warnCount
            ErrorCount   = $effectiveErrorCount
            SummaryText  = $reportText
        }
    }
}
