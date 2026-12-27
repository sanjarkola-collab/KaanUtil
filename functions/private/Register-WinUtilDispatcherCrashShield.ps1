function Register-WinUtilDispatcherCrashShield {
    <#
        .SYNOPSIS
            Keeps WinUtil open when an interface handler throws

        .DESCRIPTION
            Every click, timer tick and dispatcher post runs on the window's dispatcher. An
            exception none of them catches reaches the dispatcher's message loop, ShowDialog
            rethrows it, and the whole PowerShell session ends: the window just disappears. This
            logs such an exception to the session log (winutil_*.log) with its script stack and
            marks it handled, so the dispatcher carries on with the next message.

        .PARAMETER Dispatcher
            The window's dispatcher.
    #>
    param(
        [Parameter(Mandatory)]
        [System.Windows.Threading.Dispatcher]$Dispatcher
    )

    $Dispatcher.add_UnhandledException({
        param($eventSender, $failure)
        $null = $eventSender
        Invoke-WinUtilDispatcherCrashShield -Failure $failure
    })
}

function Invoke-WinUtilDispatcherCrashShield {
    <#
        .SYNOPSIS
            Logs one unhandled interface exception and lets the window carry on

        .PARAMETER Failure
            The DispatcherUnhandledExceptionEventArgs of the failure.
    #>
    param(
        [Parameter(Mandatory)]
        $Failure
    )

    $sync.UIUnhandledErrors = [int]$sync.UIUnhandledErrors + 1

    # This runs on the failing dispatcher; anything it throws would escape after all, so the
    # logging is attempted and a failure of the log itself only reaches the console
    try {
        # A loop that fails on every pass would otherwise fill the log; the count keeps going
        if ($sync.UIUnhandledErrors -le 50) {
            $exception = $Failure.Exception
            $record = $null
            foreach ($candidate in @($exception, $exception.InnerException)) {
                if ($candidate -is [System.Management.Automation.IContainsErrorRecord]) {
                    $record = $candidate.ErrorRecord
                    break
                }
            }
            if ($null -eq $record) {
                $record = [System.Management.Automation.ErrorRecord]::new($exception, 'DispatcherUnhandledException', [System.Management.Automation.ErrorCategory]::NotSpecified, $null)
            }
            Write-WinUtilErrorRecord -ErrorRecord $record -Component "UI" -Context "Yakalanmamis arayuz hatasi, uygulama acik kaldi (#$($sync.UIUnhandledErrors))"
        }
    } catch {
        Write-Host "UI : yakalanmamis arayuz hatasi kaydedilemedi: $($_.Exception.Message)" -ForegroundColor Red
    }

    $Failure.Handled = $true
}
