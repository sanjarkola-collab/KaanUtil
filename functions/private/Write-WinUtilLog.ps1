function Write-WinUtilLog {
    <#

    .SYNOPSIS
        Writes a timestamped WinUtil log entry to the active session log.

    .DESCRIPTION
        Called from the interface thread and from every job body. When Start-Transcript owns the
        active session log, entries go through the host so the transcript records them without a
        competing file write. Standalone callers use a named mutex to serialize direct appends.

        An ERROR entry written inside a job worker counts against that job, so a step that fails
        without throwing still ends the job with its error count rather than a checkmark.

    .PARAMETER Message
        The message to write.

    .PARAMETER Level
        The severity level for the log entry. SUCCESS is an INFO entry that reads as a success.

    .PARAMETER Component
        The WinUtil component producing the log entry.

    .PARAMETER Echo
        Also show the entry on the console in the colour of its level, whether or not the file
        takes it. Write-KaanUiLog uses this: Kaan handlers report their progress on the console.

    #>
    param (
        [Parameter(Mandatory = $true)]
        [string]$Message,

        [ValidateSet("INFO", "SUCCESS", "WARN", "ERROR", "DEBUG")]
        [string]$Level = "INFO",

        [string]$Component = "WinUtil",

        # Continuation of an error already counted, such as a stack frame
        [switch]$Detail,

        [switch]$Echo
    )

    # UI performance diagnostics are useful to developers but are too noisy for the release
    # transcript. Compile.ps1 stamps local builds so DEBUG output cannot leak into CI artifacts.
    $syncRef = if (Test-Path 'variable:sync') { $sync } elseif (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) } else { $null }

    $isLocalCompile = if ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary])) {
        $syncRef['IsLocalCompile'] -eq $true
    } elseif ($null -ne $syncRef -and $null -ne $syncRef.PSObject.Properties['IsLocalCompile']) {
        $syncRef.IsLocalCompile -eq $true
    } else {
        $false
    }

    if ($Level -eq "DEBUG" -and -not $isLocalCompile) {
        return
    }

    $loggedErrors = $null
    if ($null -ne $syncRef) {
        if ($syncRef -is [System.Collections.IDictionary]) {
            $loggedErrors = $syncRef['LoggedErrors']
        } elseif ($null -ne $syncRef.PSObject.Properties['LoggedErrors']) {
            $loggedErrors = $syncRef.LoggedErrors
        }
    }

    if ($Level -eq "ERROR" -and -not $Detail -and $null -ne $loggedErrors) {
        $null = $loggedErrors.Add("[$Component] $Message")
    }

    # Global scope is per runspace, so this counter only ever sees errors logged by the
    # runspace that owns it: a job worker reads its own, and a tweak on the UI thread reads the
    # UI thread's
    if ($Level -eq "ERROR" -and -not $Detail) {
        $prevErrCount = [int](Get-Variable -Name 'WinUtilJobErrorCount' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
        Set-Variable -Name 'WinUtilJobErrorCount' -Scope Global -Value ($prevErrCount + 1)
    }

    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss.fff"
    $line = "[$timestamp] [$Level] [$Component] $Message"
    $hostColour = switch ($Level) {
        "SUCCESS" { "Green" }
        "WARN"    { "Yellow" }
        "ERROR"   { "Red" }
        "DEBUG"   { "DarkGray" }
        default   { "Cyan" }
    }
    # Set once the line has reached the host, so an echoed entry is never printed twice
    $shownOnHost = $false

    try {
        $logPath = $null
        $transcriptPath = $null
        if ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary]) -and $syncRef.ContainsKey("logPath")) {
            $logPath = $syncRef['logPath']
        }

        if ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary]) -and $syncRef.ContainsKey("transcriptPath")) {
            $transcriptPath = $syncRef['transcriptPath']
        }

        if ([string]::IsNullOrWhiteSpace($logPath) -and -not [string]::IsNullOrWhiteSpace($transcriptPath)) {
            $logPath = $transcriptPath
        }

        if ([string]::IsNullOrWhiteSpace($logPath) -and $null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary]) -and $syncRef.ContainsKey("winutildir")) {
            $logDirectory = Join-Path $syncRef['winutildir'] "logs"
            $logPath = Join-Path $logDirectory "winutil_$(Get-Date -Format "yyyy-MM-dd_HH-mm-ss").log"
            $syncRef['logPath'] = $logPath
        }

        $cachedLogPath = if (Test-Path 'variable:script:WinUtilLogPath') { $script:WinUtilLogPath } else { $null }
        if ([string]::IsNullOrWhiteSpace($logPath) -and -not [string]::IsNullOrWhiteSpace($env:LocalAppData)) {
            if ([string]::IsNullOrWhiteSpace($cachedLogPath)) {
                $logDirectory = Join-Path (Join-Path $env:LocalAppData "winutil") "logs"
                $script:WinUtilLogPath = Join-Path $logDirectory "winutil_$(Get-Date -Format "yyyy-MM-dd_HH-mm-ss").log"
                $cachedLogPath = $script:WinUtilLogPath
            }
            $logPath = $cachedLogPath
        }

        if ([string]::IsNullOrWhiteSpace($logPath)) {
            return
        }

        # The transcript owns this file and records whatever reaches the host. Appending to it
        # as well fails with a sharing violation.
        if (-not [string]::IsNullOrWhiteSpace($transcriptPath) -and $logPath -eq $transcriptPath) {
            if ($Echo) { Write-Host $line -ForegroundColor $hostColour } else { Write-Host $line }
            $shownOnHost = $true
            return
        }

        $logDirectory = Split-Path -Path $logPath -Parent
        if (-not (Test-Path $logDirectory)) {
            New-Item -Path $logDirectory -ItemType Directory -Force | Out-Null
        }

        $mutex = [System.Threading.Mutex]::new($false, "WinUtilSessionLog")
        $held = $false
        try {
            try {
                $held = $mutex.WaitOne(2000)
            } catch [System.Threading.AbandonedMutexException] {
                # A thread died holding the mutex; ownership transfers to us either way
                $held = $true
            }

            if (-not $held) {
                # Writing anyway is what interleaves lines, and the wait only times out when
                # contention is at its worst
                if ($Echo) { Write-Host $line -ForegroundColor $hostColour } else { Write-Host $line }
                $shownOnHost = $true
                return
            }

            Add-Content -Path $logPath -Value $line -Encoding UTF8 -ErrorAction Stop
        } catch [System.IO.IOException] {
            if ($Echo) { Write-Host $line -ForegroundColor $hostColour } else { Write-Host $line }
            $shownOnHost = $true
        } finally {
            if ($held) { $mutex.ReleaseMutex() }
            $mutex.Dispose()
        }
    } catch {
        Write-Warning "Unable to write WinUtil log entry: $($_.Exception.Message)"
    } finally {
        if ($Echo -and -not $shownOnHost) {
            Write-Host $line -ForegroundColor $hostColour
        }
    }
}
