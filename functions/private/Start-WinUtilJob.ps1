function Start-WinUtilJob {
    <#
        .SYNOPSIS
            Runs a long operation off the UI thread with the shared progress, taskbar, log and
            error handling applied around it

        .DESCRIPTION
            One job at a time. Owns the busy flag, the progress bar, the taskbar item, the
            console banner and the log lines for the job's lifetime. The body does the work and
            calls Step-WinUtilJob; it must not print a banner or set the busy flag itself. A body
            that throws is caught and the interface restored in a finally, so a failure cannot
            leave the UI stuck busy.

        .PARAMETER Name
            Log component and progress text, for example Install.

        .PARAMETER ScriptBlock
            The work. Receives Parameters as named parameters.

        .PARAMETER Parameters
            Values passed to the body by name.

        .PARAMETER Description
            Progress text shown while the job starts. Defaults to the job name.

        .PARAMETER DisableAppList
            Greys out the app list for the duration, for jobs that change what is installed.

        .EXAMPLE
            Start-WinUtilJob -Name "Install" -Parameters @{ Packages = $packages } -ScriptBlock {
                param($Packages)
                Step-WinUtilJob -Status "Installing" -Percent 10
            }
    #>
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [Parameter(Mandatory)]
        [string]$Name,

        [Parameter(Mandatory)]
        [scriptblock]$ScriptBlock,

        [hashtable]$Parameters = @{},

        [string]$Description,

        [switch]$DisableAppList
    )

    $isShuttingDown = if ($sync -is [System.Collections.IDictionary]) { $sync['ShuttingDown'] -or $sync['FinishInConsole'] } elseif ($null -ne $sync) { $sync.ShuttingDown -or $sync.FinishInConsole } else { $false }
    if ($isShuttingDown) {
        Write-WinUtilLog -Level "WARN" -Component $Name -Message "Refused to start $Name, WinUtil is closing."
        return $null
    }

    # A nested job runs inline: the outer already owns the slot and the reporting, so claiming
    # again would refuse it and skip its work. Feature installs arrive twice, from feature.json
    # and from Invoke-WPFFeatureInstall.
    if ((Test-Path 'variable:global:WinUtilIsJobWorker') -and (Get-Variable -Name 'WinUtilIsJobWorker' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)) {
        & $ScriptBlock @Parameters
        return $null
    }

    if ($null -eq $sync) {
        return $null
    }

    # Locked: a headless or scheduled caller is not serialised by the dispatcher, where
    # test-then-assign lets two jobs both own the slot. The token identifies the run, so a worker
    # still unwinding cannot release a slot the next job holds.
    $jobToken = [guid]::NewGuid().ToString()
    $blockedBy = $null
    [System.Threading.Monitor]::Enter($sync.SyncRoot)
    try {
        $activeJob = if ($sync -is [System.Collections.IDictionary]) { $sync['ActiveJob'] } else { $sync.ActiveJob }
        if ($activeJob) {
            $blockedBy = $activeJob
        } else {
            if ($sync -is [System.Collections.IDictionary]) {
                $sync['ActiveJob'] = $Name
                $sync['ActiveJobToken'] = $jobToken
                $sync['LastJobResult'] = $null
            } else {
                $sync.ActiveJob = $Name
                $sync.ActiveJobToken = $jobToken
                $sync.LastJobResult = $null
            }
        }
    } finally {
        [System.Threading.Monitor]::Exit($sync.SyncRoot)
    }

    if ($blockedBy) {
        Show-WinUtilMessage -Message "$blockedBy hala calisiyor. Baska bir islem baslatmadan once bitmesini bekleyin." -Title "KaanUtil" -Button "OK" -Icon "Warning" | Out-Null
        return $null
    }

    $label = if ($Description) { $Description } else { $Name }
    try {
        $stepTimings = if ($sync -is [System.Collections.IDictionary]) { $sync['StepTimings'] } else { $sync.StepTimings }
        $timingStartIndex = if ($stepTimings) { $stepTimings.Count } else { 0 }

        Write-WinUtilLog -Component $Name -Message "$Name job started."
        Write-WinUtilJobBanner -Message $label
        Step-WinUtilJob -Status "$label..." -Percent 0 -State "Normal" -Overlay "logo"

        if ($DisableAppList -and (Test-WinUtilUIAlive)) {
            Invoke-WPFUIThread -ScriptBlock {
                $itemsControl = if ($sync -is [System.Collections.IDictionary]) { $sync['ItemsControl'] } else { $sync.ItemsControl }
                if ($null -ne $itemsControl) { $itemsControl.IsEnabled = $false }
            }
        }

        # Rebuilt from its text inside the runspace: a scriptblock carries the session state it was
        # defined in, and recreating it there binds it to the worker. The handle is only checked
        # for $null, never printed: it would put an IAsyncResult table on the console on every
        # button press.
        $handle = Invoke-WPFRunspace -ParameterList @(
            ("JobName", $Name),
            ("JobLabel", $label),
            ("JobBody", $ScriptBlock.ToString()),
            ("JobParameters", $Parameters),
            ("JobRestoresAppList", [bool]$DisableAppList),
            ("JobToken", $jobToken),
            ("TimingStartIndex", $timingStartIndex)
        ) -ScriptBlock {
        param($JobName, $JobLabel, $JobBody, $JobParameters, $JobRestoresAppList, $JobToken, $TimingStartIndex)
        $null = $JobRestoresAppList, $JobToken

        # Windows PowerShell 5.1 gives every pipeline on a $Host pool the host's culture, so the
        # pin from start.ps1 never reaches a job: under tr-TR 'X.SUPERONLINE.NET' -match
        # 'superonline' was false here while true on PowerShell 7. A startup script or a separate
        # statement is reset before the next pipeline; the pin holds only inside this scriptblock.
        [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::InvariantCulture
        [System.Threading.Thread]::CurrentThread.CurrentUICulture = [System.Globalization.CultureInfo]::InvariantCulture

        # Marks this runspace as the one doing the work, so the errors it logs count against this
        # job and not against whoever asked for it
        Set-Variable -Name 'WinUtilIsJobWorker' -Scope Global -Value ($true)
        Set-Variable -Name 'WinUtilJobErrorCount' -Scope Global -Value (0)
        Set-Variable -Name 'WinUtilJobWarningCount' -Scope Global -Value (0)

        $jobClock = [System.Diagnostics.Stopwatch]::StartNew()
        $slotState = @{ Released = $false }
        $releaseSlotOnce = {
            if ($slotState.Released) { return }
            $slotState.Released = $true

            $jobResult = [pscustomobject]@{
                Token = $JobToken
                Errors = (Get-Variable -Name 'WinUtilJobErrorCount' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
                Warnings = (Get-Variable -Name 'WinUtilJobWarningCount' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
            }

            Set-Variable -Name 'WinUtilIsJobWorker' -Scope Global -Value ($false)
            Set-Variable -Name 'WinUtilJobErrorCount' -Scope Global -Value (0)
            Set-Variable -Name 'WinUtilJobWarningCount' -Scope Global -Value (0)

            $stillOwns = $false
            [System.Threading.Monitor]::Enter($sync.SyncRoot)
            try {
                $currentActiveToken = if ($sync -is [System.Collections.IDictionary]) { $sync['ActiveJobToken'] } else { $sync.ActiveJobToken }
                $stillOwns = $currentActiveToken -eq $JobToken
                if ($stillOwns) {
                    if ($sync -is [System.Collections.IDictionary]) {
                        $sync['LastJobResult'] = $jobResult
                    } else {
                        $sync.LastJobResult = $jobResult
                    }
                }
            } finally {
                [System.Threading.Monitor]::Exit($sync.SyncRoot)
            }

            if ($stillOwns) {
                try {
                    if ($JobRestoresAppList -and (Test-WinUtilUIAlive)) {
                        Invoke-WPFUIThread -ScriptBlock {
                            $itemsControl = if ($sync -is [System.Collections.IDictionary]) { $sync['ItemsControl'] } else { $sync.ItemsControl }
                            if ($null -ne $itemsControl) { $itemsControl.IsEnabled = $true }
                        }
                    }
                } catch {
                    Write-WinUtilLog -Level "WARN" -Component $JobName -Message "Could not restore the app list after $JobName finished: $($_.Exception.Message)"
                } finally {
                    $null = Clear-WinUtilActiveJob -Token $JobToken
                }
            } else {
                Write-WinUtilLog -Level "WARN" -Component $JobName -Message "$JobName unwound after another job had started; leaving its state alone."
            }
        }
        try {
            $body = [scriptblock]::Create($JobBody)

            # A worker's warning and error streams buffer on a PowerShell object nobody reads.
            # Merging them into the output stream is what gets them to the log.
            & $body @JobParameters 2>&1 3>&1 | ForEach-Object {
                if ($_ -is [System.Management.Automation.WarningRecord]) {
                    Set-Variable -Name 'WinUtilJobWarningCount' -Scope Global -Value ([int](Get-Variable -Name 'WinUtilJobWarningCount' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) + 1)
                    Write-WinUtilLog -Level "WARN" -Component $JobName -Message $_.Message
                } elseif ($_ -is [System.Management.Automation.ErrorRecord]) {
                    Write-WinUtilErrorRecord -ErrorRecord $_ -Component $JobName -Context "Non-terminating error"
                }
            }

            $jobClock.Stop()

            # A step can fail without throwing, for example a registry write refused by policy.
            # The counter belongs to this worker runspace, so unrelated UI errors cannot change
            # this job's result while it is running.
            $newErrors = (Get-Variable -Name 'WinUtilJobErrorCount' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
            $newWarnings = (Get-Variable -Name 'WinUtilJobWarningCount' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
            Write-WinUtilTimingSummary -Scope $JobName -TotalMilliseconds $jobClock.ElapsedMilliseconds -StartIndex $TimingStartIndex

            if ($newErrors -gt 0) {
                Write-WinUtilLog -Level "WARN" -Component $JobName -Message "$JobName job finished in $($jobClock.ElapsedMilliseconds) ms with $newErrors error(s)."
                Write-WinUtilJobBanner -Message "$JobLabel $newErrors hata ile bitti, gunluge bakin" -Level "ERROR"
                Step-WinUtilJob -Status "$JobName $newErrors hata ile bitti" -Percent 100 -State "Paused" -Overlay "warning"
            } elseif ($newWarnings -gt 0) {
                Write-WinUtilLog -Level "WARN" -Component $JobName -Message "$JobName job finished in $($jobClock.ElapsedMilliseconds) ms with $newWarnings warning(s)."
                Write-WinUtilJobBanner -Message "$JobLabel $newWarnings uyari ile bitti, gunluge bakin" -Level "WARN"
                Step-WinUtilJob -Status "$JobName $newWarnings uyari ile bitti" -Percent 100 -State "Paused" -Overlay "warning"
            } else {
                Write-WinUtilLog -Component $JobName -Message "$JobName job finished in $($jobClock.ElapsedMilliseconds) ms."
                Write-WinUtilJobBanner -Message "$JobLabel tamamlandi"
                Step-WinUtilJob -Status "$JobName tamamlandi" -Percent 100 -State "None" -Overlay "checkmark"
            }
            & $releaseSlotOnce
        } catch {
            $jobClock.Stop()
            # A leaf that logs before rethrowing marks that exact exception. Preserve the outer
            # context and stack without counting it twice; unrelated earlier errors do not qualify.
            $errorAlreadyReported = $_.Exception.Data["WinUtilErrorReported"] -eq $true
            Write-WinUtilErrorRecord -ErrorRecord $_ -Component $JobName -Context "$JobName failed after $($jobClock.ElapsedMilliseconds) ms" -DetailOnly:$errorAlreadyReported
            Write-WinUtilTimingSummary -Scope $JobName -TotalMilliseconds $jobClock.ElapsedMilliseconds -StartIndex $TimingStartIndex
            Write-WinUtilJobBanner -Message "$JobLabel basarisiz: $($_.Exception.Message)" -Level "ERROR"
            Step-WinUtilJob -Status "$JobName basarisiz" -Percent 100 -State "Error" -Overlay "warning"
            & $releaseSlotOnce
        } finally {
            # Idempotent fallback in case a failure occurred before reaching the completion/catch release.
            & $releaseSlotOnce
        }
        }

        # ShuttingDown can flip between the check above and Invoke-WPFRunspace, which then
        # returns $null instead of throwing. Treat that as a failed start so the cleanup below
        # releases the slot, the app list and the progress state.
        if ($null -eq $handle) {
            throw "$Name was not scheduled (WinUtil is closing)."
        }
    } catch {
        $scheduleError = $_
        try {
            Write-WinUtilErrorRecord -ErrorRecord $scheduleError -Component $Name -Context "Could not schedule $Name"
            $errResult = [pscustomobject]@{ Token = $jobToken; Errors = 1; Warnings = 0 }
            if ($sync -is [System.Collections.IDictionary]) { $sync['LastJobResult'] = $errResult } else { $sync.LastJobResult = $errResult }
            Write-WinUtilJobBanner -Message "$label baslatilamadi" -Level "ERROR"
            Step-WinUtilJob -Status "$Name baslatilamadi" -Percent 100 -State "Error" -Overlay "warning"
        } catch {
            Write-WinUtilLog -Level "WARN" -Component $Name -Message "Could not report that $Name failed to start: $($_.Exception.Message)"
        } finally {
            try {
                if ($DisableAppList -and (Test-WinUtilUIAlive)) {
                    Invoke-WPFUIThread -ScriptBlock {
                        $itemsControl = if ($sync -is [System.Collections.IDictionary]) { $sync['ItemsControl'] } else { $sync.ItemsControl }
                        if ($null -ne $itemsControl) { $itemsControl.IsEnabled = $true }
                    }
                }
            } catch {
                Write-WinUtilLog -Level "WARN" -Component $Name -Message "Could not restore the app list after $Name failed to start: $($_.Exception.Message)"
            } finally {
                $null = Clear-WinUtilActiveJob -Token $jobToken
            }
        }
    }
}

function Clear-WinUtilActiveJob {
    <#
        .SYNOPSIS
            Releases the active job slot, clearing its name and its token together

        .DESCRIPTION
            A token left set still matches a later run and blocks new work.

        .PARAMETER Token
            Release only if this run still owns the slot. Omit to release unconditionally.
    #>
    param([string]$Token)

    if ($null -eq $sync) {
        return $false
    }

    [System.Threading.Monitor]::Enter($sync.SyncRoot)
    try {
        $activeToken = if ($sync -is [System.Collections.IDictionary]) { $sync['ActiveJobToken'] } else { $sync.ActiveJobToken }
        if (-not $Token -or $activeToken -eq $Token) {
            if ($sync -is [System.Collections.IDictionary]) {
                $sync['ActiveJobToken'] = $null
                $sync['ActiveJob'] = $null
            } else {
                $sync.ActiveJobToken = $null
                $sync.ActiveJob = $null
            }
            return $true
        }
        return $false
    } finally {
        [System.Threading.Monitor]::Exit($sync.SyncRoot)
    }
}
