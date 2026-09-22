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
                $process.Kill()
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

        $stdout = $stdOutTask.Result
        $stderr = $stdErrTask.Result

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
    }
}
