function Invoke-KaanElevatedProcess {
    <#
    .SYNOPSIS
        Harici surecleri (native process) zaman asimi, standart cikti yakalama ve hata kontroluyle calistirir.
    #>
    param(
        [Parameter(Mandatory = $true)]
        [string]$FilePath,

        [string]$ArgumentList = "",

        [int]$TimeoutSeconds = 60,

        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "NativeProcess" -Message "[DryRun] Calistirilacak: $FilePath $ArgumentList"
        return [PSCustomObject]@{
            ExitCode = 0
            StdOut   = "[DryRun]"
            StdErr   = ""
            TimedOut = $false
        }
    }

    $process = $null
    try {
        $pinfo = New-Object System.Diagnostics.ProcessStartInfo
        $pinfo.FileName = $FilePath
        $pinfo.Arguments = $ArgumentList
        $pinfo.RedirectStandardOutput = $true
        $pinfo.RedirectStandardError = $true
        $pinfo.UseShellExecute = $false
        $pinfo.CreateNoWindow = $true

        $process = New-Object System.Diagnostics.Process
        $process.StartInfo = $pinfo

        [void]$process.Start()

        $stdOutTask = $process.StandardOutput.ReadToEndAsync()
        $stdErrTask = $process.StandardError.ReadToEndAsync()

        $exited = $process.WaitForExit($TimeoutSeconds * 1000)

        if (-not $exited) {
            try {
                # Process.Kill() on .NET Framework ends only this process: the installer winget
                # started (setup.exe, msiexec) kept running, and the next package then failed with
                # "another installation is in progress". taskkill /T ends the whole tree.
                $null = & (Join-Path $env:SystemRoot 'System32\taskkill.exe') /PID $process.Id /T /F 2>&1
                if (-not $process.WaitForExit(5000)) { $process.Kill() }
            } catch {
                Write-KaanUiLog -Level "WARN" -Component "NativeProcess" -Message "Zaman asimina ugrayan surec sonlandirilamadi ($FilePath): $($_.Exception.Message)"
            }
            Write-KaanUiLog -Level "WARN" -Component "NativeProcess" -Message "Surec zaman asimina ugradi ($TimeoutSeconds s): $FilePath"
            return [PSCustomObject]@{
                ExitCode = -1
                StdOut   = ""
                StdErr   = "Timeout"
                TimedOut = $true
            }
        }

        # A child that inherited the pipes keeps them open after this process exits; waiting for
        # its end here would hang past the timeout, so the output is taken only if it completed
        $stdout = if ($stdOutTask.Wait(5000)) { $stdOutTask.Result } else { "" }
        $stderr = if ($stdErrTask.Wait(5000)) { $stdErrTask.Result } else { "" }

        return [PSCustomObject]@{
            ExitCode = $process.ExitCode
            StdOut   = $stdout
            StdErr   = $stderr
            TimedOut = $false
        }
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "NativeProcess" -Message "Surec baslatma hatasi ($FilePath): $($_.Exception.Message)"
        return [PSCustomObject]@{
            ExitCode = -1
            StdOut   = ""
            StdErr   = $_.Exception.Message
            TimedOut = $false
        }
    } finally {
        if ($null -ne $process) { $process.Dispose() }
    }
}
