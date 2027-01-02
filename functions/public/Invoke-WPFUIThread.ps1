function Test-WinUtilUIAlive {
    <#
        .SYNOPSIS
            Whether there is a window that can still be posted to

        .DESCRIPTION
            False for a headless run, and for a window closed over running work: a shut down
            dispatcher accepts posts and discards them.
    #>

    $syncRef = if (Test-Path 'variable:sync') { $sync } elseif (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) } else { $null }
    if ($null -eq $syncRef) { return $false }
    $form = if ($syncRef -is [System.Collections.IDictionary]) { $syncRef['Form'] } elseif ($null -ne $syncRef.PSObject.Properties['Form']) { $syncRef.Form } else { $null }
    if ($null -eq $form) { return $false }
    $dispatcher = if ($form -is [System.Collections.IDictionary]) { $form['Dispatcher'] } elseif ($null -ne $form.PSObject.Properties['Dispatcher']) { $form.Dispatcher } else { $null }
    if ($null -eq $dispatcher) { return $false }
    $hasShutdown = if ($dispatcher -is [System.Collections.IDictionary]) { $dispatcher['HasShutdownStarted'] } elseif ($null -ne $dispatcher.PSObject.Properties['HasShutdownStarted']) { $dispatcher.HasShutdownStarted } else { $false }
    return (-not $hasShutdown)
}

function Test-WinUtilDispatcherShutdownException {
    param([System.Exception]$Exception)

    while ($null -ne $Exception) {
        if ($Exception -is [System.OperationCanceledException] -or
            $Exception -is [System.InvalidOperationException]) {
            return $true
        }
        $Exception = $Exception.InnerException
    }

    return $false
}

function Get-WinUtilUIDispatchFallbackBridge {
    <#
        .SYNOPSIS
            Returns the compiled delegate bridge used when $sync.UIDispatchDelegate is absent
    #>
    [CmdletBinding()]
    param()

    $bridgeType = 'WinUtil.UiDispatchFallbackBridge' -as [type]
    if ($null -eq $bridgeType) {
        $compileLock = [type][System.Management.Automation.PSObject]
        [System.Threading.Monitor]::Enter($compileLock)
        try {
            $bridgeType = 'WinUtil.UiDispatchFallbackBridge' -as [type]
            if ($null -eq $bridgeType) {
                $source = @'
using System;
using System.Collections;
using System.Collections.ObjectModel;
using System.Management.Automation;
using System.Management.Automation.Runspaces;

namespace WinUtil {
    public sealed class UiDispatchWorkItem {
        public string Body;
        public IDictionary Parameters;
        public object SyncRef;
        public bool PropagateErrors;

        public object Run() {
            return UiDispatchFallbackBridge.ExecuteWork(Body, Parameters, SyncRef, PropagateErrors);
        }
    }

    public static class UiDispatchFallbackBridge {
        private const string WrapperScript = @"
param(
    [string]$__WinUtilBody,
    [System.Collections.IDictionary]$__WinUtilParams,
    $__WinUtilSyncRef,
    [bool]$__WinUtilLogErrors
)
if ($null -ne $__WinUtilSyncRef -and -not (Test-Path 'variable:sync') -and -not (Test-Path 'variable:global:sync')) {
    $sync = $__WinUtilSyncRef
}
$__prevCulture = [System.Threading.Thread]::CurrentThread.CurrentCulture
$__prevUiCulture = [System.Threading.Thread]::CurrentThread.CurrentUICulture
[System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::InvariantCulture
[System.Threading.Thread]::CurrentThread.CurrentUICulture = [System.Globalization.CultureInfo]::InvariantCulture
try {
    $__WinUtilSb = [scriptblock]::Create($__WinUtilBody)
    if ($null -ne $__WinUtilParams -and $__WinUtilParams.Count -gt 0) {
        & $__WinUtilSb @__WinUtilParams
    } else {
        & $__WinUtilSb
    }
} catch {
    if ($__WinUtilLogErrors) {
        if (Get-Command -Name 'Write-WinUtilErrorRecord' -ErrorAction SilentlyContinue) {
            Write-WinUtilErrorRecord -ErrorRecord $_ -Component 'UI' -Context 'Interface work'
        } else {
            [System.Console]::Error.WriteLine('Invoke-WPFUIThread async fallback error: ' + $_.Exception.ToString())
        }
        return
    }
    throw
} finally {
    try { [System.Threading.Thread]::CurrentThread.CurrentCulture = $__prevCulture } catch { }
    try { [System.Threading.Thread]::CurrentThread.CurrentUICulture = $__prevUiCulture } catch { }
}
";

        public static object InvokeOnCurrentThread(object workObj) {
            var item = workObj as UiDispatchWorkItem;
            if (item != null) {
                return ExecuteWork(item.Body, item.Parameters, item.SyncRef, item.PropagateErrors);
            }
            var work = workObj as IDictionary;
            if (work == null) return null;

            string body = work["Body"] as string;
            var parameters = work["Parameters"] as IDictionary;
            object syncRef = work["SyncRef"];
            bool propagate = work.Contains("PropagateErrors") && work["PropagateErrors"] is bool && (bool)work["PropagateErrors"];
            return ExecuteWork(body, parameters, syncRef, propagate);
        }

        public static object ExecuteWork(string body, IDictionary parameters, object syncRef, bool propagate) {
            if (string.IsNullOrEmpty(body)) return null;
            bool logErrors = !propagate;

            Runspace currentRs = Runspace.DefaultRunspace;
            if (currentRs != null && currentRs.RunspaceStateInfo.State == RunspaceState.Opened) {
                if (currentRs.RunspaceAvailability == RunspaceAvailability.Busy) {
                    using (PowerShell ps = PowerShell.Create(RunspaceMode.CurrentRunspace)) {
                        return Execute(ps, body, parameters, syncRef, logErrors);
                    }
                }
                if (currentRs.RunspaceAvailability == RunspaceAvailability.Available &&
                    (currentRs.ThreadOptions == PSThreadOptions.ReuseThread || currentRs.ThreadOptions == PSThreadOptions.UseCurrentThread)) {
                    using (PowerShell ps = PowerShell.Create()) {
                        ps.Runspace = currentRs;
                        return Execute(ps, body, parameters, syncRef, logErrors);
                    }
                }
            }

            using (Runspace rs = RunspaceFactory.CreateRunspace()) {
                rs.ThreadOptions = PSThreadOptions.UseCurrentThread;
                rs.Open();
                if (syncRef != null) {
                    rs.SessionStateProxy.SetVariable("sync", syncRef);
                }
                using (PowerShell ps = PowerShell.Create()) {
                    ps.Runspace = rs;
                    return Execute(ps, body, parameters, syncRef, logErrors);
                }
            }
        }

        private static object Execute(PowerShell ps, string body, IDictionary parameters, object syncRef, bool logErrors) {
            ps.AddScript(WrapperScript, true)
              .AddParameter("__WinUtilBody", body)
              .AddParameter("__WinUtilParams", parameters)
              .AddParameter("__WinUtilSyncRef", syncRef)
              .AddParameter("__WinUtilLogErrors", logErrors);

            Collection<PSObject> results = ps.Invoke();
            if (ps.HadErrors && ps.Streams != null && ps.Streams.Error != null && ps.Streams.Error.Count > 0) {
                for (int ei = 0; ei < ps.Streams.Error.Count; ei++) {
                    var err = ps.Streams.Error[ei];
                    if (err != null) {
                        System.Console.Error.WriteLine("Invoke-WPFUIThread fallback stream error: " + err.ToString());
                    }
                }
            }
            if (results == null || results.Count == 0) return null;
            if (results.Count == 1) {
                return results[0] == null ? null : results[0].BaseObject;
            }
            var arr = new object[results.Count];
            for (int i = 0; i < results.Count; i++) {
                arr[i] = results[i] == null ? null : results[i].BaseObject;
            }
            return arr;
        }
    }
}
'@
                $bridgeRefs = @([PSObject].Assembly.Location, [System.Console].Assembly.Location) | Select-Object -Unique
                Add-Type -TypeDefinition $source -ReferencedAssemblies $bridgeRefs
                $bridgeType = 'WinUtil.UiDispatchFallbackBridge' -as [type]
            }
        } finally {
            [System.Threading.Monitor]::Exit($compileLock)
        }
    }

    return $bridgeType
}

function Invoke-WPFUIThread {
    <#
        .SYNOPSIS
            Runs a scriptblock on the interface thread

        .DESCRIPTION
            Controls may only be touched from the thread that owns the window.

            The body is handed over as text and rebuilt in the interface runspace rather than
            marshalled as a scriptblock: a scriptblock keeps the session state it was written in,
            and running one across runspaces costs roughly twenty times as much per command. So
            values come in through Parameters rather than captured from the caller's scope.

            A no-op once the window is gone, so a job outliving the interface finishes quietly.

        .PARAMETER ScriptBlock
            The work to run on the interface thread. Declare a param block for anything it needs.

        .PARAMETER Parameters
            Values passed to the body by name.

        .PARAMETER Async
            Post and return instead of waiting. For progress and log updates, which must never
            stall the caller.

        .PARAMETER PassThru
            Return what the body produced. Off by default so a caller that only wanted a control
            updated gets no stray output.
    #>
    param(
        [Parameter(Mandatory, Position = 0)]
        [scriptblock]$ScriptBlock,

        [hashtable]$Parameters = @{},

        [switch]$Async,

        [switch]$PassThru
    )

    if (-not (Test-WinUtilUIAlive)) {
        return
    }
    $syncRef = if (Test-Path 'variable:sync') { $sync } elseif (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) } else { $null }
    $form = if ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary])) { $syncRef['Form'] } elseif ($null -ne $syncRef -and $null -ne $syncRef.PSObject.Properties['Form']) { $syncRef.Form } else { $null }
    $dispatcher = if ($null -ne $form -and ($form -is [System.Collections.IDictionary])) { $form['Dispatcher'] } elseif ($null -ne $form -and $null -ne $form.PSObject.Properties['Dispatcher']) { $form.Dispatcher } else { $null }

    if (-not $Async -and $null -ne $dispatcher -and $dispatcher.CheckAccess()) {
        $inlineResult = & $ScriptBlock @Parameters
        if ($PassThru) { return $inlineResult }
        return
    }

    $executor = if ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary])) { $syncRef['UIDispatchDelegate'] } elseif ($null -ne $syncRef -and $null -ne $syncRef.PSObject.Properties['UIDispatchDelegate']) { $syncRef.UIDispatchDelegate } else { $null }
    if ($null -eq $executor) {
        # No interface runspace delegate to hand the work to. A ScriptBlock-backed delegate created
        # on a worker runspace retains runspace affinity and executes on the worker thread instead
        # of the Dispatcher STA thread once the worker returns to its pool, so bind directly to a
        # static CLR method that executes the body in a runspace bound to the Dispatcher thread.
        $bridgeType = Get-WinUtilUIDispatchFallbackBridge
        $workItem = [WinUtil.UiDispatchWorkItem]::new()
        $workItem.Body = $ScriptBlock.ToString()
        $workItem.Parameters = $Parameters
        $workItem.SyncRef = $syncRef
        $workItem.PropagateErrors = (-not $Async)

        if ($Async) {
            $bridgeMethod = $bridgeType.GetMethod('InvokeOnCurrentThread')
            $asyncDelegate = [System.Delegate]::CreateDelegate([System.Windows.Threading.DispatcherOperationCallback], $bridgeMethod)
            try {
                $null = $dispatcher.BeginInvoke([Windows.Threading.DispatcherPriority]::Background, $asyncDelegate, $workItem)
            } catch {
                $shutdownFailure = Test-WinUtilDispatcherShutdownException -Exception $_.Exception
                if ($shutdownFailure -and -not (Test-WinUtilUIAlive)) { return }
                throw
            }
            return
        }

        $syncDelegate = [System.Delegate]::CreateDelegate([System.Func[object]], $workItem, 'Run')
        try {
            $fallbackResult = $dispatcher.Invoke($syncDelegate)
        } catch {
            $shutdownFailure = Test-WinUtilDispatcherShutdownException -Exception $_.Exception
            if ($shutdownFailure -and -not (Test-WinUtilUIAlive)) { return }
            throw
        }
        if ($PassThru) { return $fallbackResult }
        return
    }

    $work = @{
        Body = $ScriptBlock.ToString()
        Parameters = $Parameters
        # A synchronous caller is waiting for a required UI handoff and must see its failure.
        # Fire-and-forget posts have nobody to receive an exception, so the delegate only logs it.
        PropagateErrors = -not $Async
    }

    if ($Async) {
        try {
            $null = $dispatcher.BeginInvoke([Windows.Threading.DispatcherPriority]::Background, $executor, $work)
        } catch {
            $shutdownFailure = Test-WinUtilDispatcherShutdownException -Exception $_.Exception
            if ($shutdownFailure -and -not (Test-WinUtilUIAlive)) { return }
            throw
        }
        return
    }

    try {
        $result = $dispatcher.Invoke($executor, @($work))
    } catch {
        $shutdownFailure = Test-WinUtilDispatcherShutdownException -Exception $_.Exception
        if ($shutdownFailure -and -not (Test-WinUtilUIAlive)) { return }
        throw
    }
    if ($PassThru) { return $result }
}
