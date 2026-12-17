#===========================================================================
# Tests - hiz-capraz / waveform speed engine (Invoke-KaanProfileCloudflareSpeed) and its helpers
#===========================================================================
# The engine is exercised against a local HttpListener, never speed.cloudflare.com: the HTTP 429
# rate limit used to start a request storm and turn a load that never flowed into a false good grade.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    $script:profileAst = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $script:repoRoot 'assets\KaanProfile.ps1'), [ref]$null, [ref]$null)
    foreach ($name in 'Write-KaanProfileTrace', 'Get-KaanProfilePercentile', 'Get-KaanProfileBufferbloatGrade', 'Invoke-KaanProfileCloudflareSpeed',
        'ConvertTo-KaanProfileWaveformResult', 'Write-KaanProfileBufferbloatReport') {
        $definition = $script:profileAst.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq "global:$name" }, $true)
        if (-not $definition) { throw "KaanProfile.ps1 does not define global:$name" }
        . ([scriptblock]::Create($definition.Extent.Text))
    }
    $global:KaanProfileTrace = [System.Collections.Generic.List[string]]::new()

    # A local stand-in for speed.cloudflare.com on its own runspace. Mode 'all429' refuses everything;
    # 'latency-only' answers empty latency requests and refuses every transfer with 429.
    function script:Start-FakeSpeedServer {
        param([ValidateSet('all429', 'latency-only')][string]$Mode)
        $prefix = "http://+:80/Temporary_Listen_Addresses/kaan-speed-$([guid]::NewGuid().ToString('N'))/"
        $state = [hashtable]::Synchronized(@{ Hits = [System.Collections.ArrayList]::Synchronized([System.Collections.ArrayList]::new()); Listener = $null; Stopping = $false })
        $runspace = [runspacefactory]::CreateRunspace()
        $runspace.Open()
        $shell = [powershell]::Create()
        $shell.Runspace = $runspace
        [void]$shell.AddScript({
            param($Prefix, $Mode, $State)
            $listener = [System.Net.HttpListener]::new()
            $listener.Prefixes.Add($Prefix)
            $listener.Start()
            $State.Listener = $listener
            try {
                while (-not $State.Stopping -and $listener.IsListening) {
                    $ctxTask = $null
                    try {
                        $ctxTask = $listener.GetContextAsync()
                        while (-not $State.Stopping -and -not $ctxTask.Wait(200)) { }
                        if ($State.Stopping -or -not $ctxTask.IsCompleted) { break }
                        $context = $ctxTask.GetAwaiter().GetResult()
                    } catch {
                        break
                    }
                    $request = $context.Request
                    $bytes = $request.QueryString['bytes']
                    [void]$State.Hits.Add("$($request.HttpMethod) $($request.Url.AbsolutePath) $bytes")
                    if ($request.HasEntityBody) { $request.InputStream.CopyTo([System.IO.Stream]::Null) }
                    if ($Mode -eq 'latency-only' -and $request.HttpMethod -eq 'GET' -and $bytes -eq '0') {
                        $context.Response.StatusCode = 200
                        $context.Response.AddHeader('Server-Timing', 'cfSpeedEdge;dur=1, cfSpeedWorker;dur=2')
                        $context.Response.AddHeader('CF-RAY', 'a50d6b9efa0fdc33-IST')
                    } else {
                        $context.Response.StatusCode = 429
                    }
                    $context.Response.KeepAlive = $false
                    $context.Response.ContentLength64 = 0
                    $context.Response.Close()
                }
            } finally {
                try { $listener.Close() } catch { $null = $_ }
            }
        }).AddArgument($prefix).AddArgument($Mode).AddArgument($state)
        $handle = $shell.BeginInvoke()
        $deadline = [DateTime]::UtcNow.AddSeconds(10)
        while ($null -eq $state.Listener -and [DateTime]::UtcNow -lt $deadline) { Start-Sleep -Milliseconds 20 }
        if ($null -eq $state.Listener) { throw "Fake speed server did not start" }
        [pscustomobject]@{ Base = ($prefix -replace '\+', 'localhost').TrimEnd('/'); State = $state; Shell = $shell; Handle = $handle; Runspace = $runspace }
    }

    function script:Stop-FakeSpeedServer {
        param($Server)
        $Server.State.Stopping = $true
        try { $Server.State.Listener.Abort() } catch { $null = $_ }
        try { $Server.State.Listener.Close() } catch { $null = $_ }
        $finished = $Server.Handle.AsyncWaitHandle.WaitOne(5000)
        if ($finished) {
            try { $null = $Server.Shell.EndInvoke($Server.Handle) } catch { $null = $_ }
            $Server.Shell.Dispose()
            $Server.Runspace.Dispose()
        } else {
            try { $null = $Server.Shell.BeginStop($null, $null) } catch { $null = $_ }
            try { $Server.Runspace.CloseAsync() } catch { $null = $_ }
        }
    }
}

Describe "Get-KaanProfileBufferbloatGrade" {
    It "grades a <Delta> ms rise as <Grade>" -TestCases @(
        @{ Delta = 0; Grade = 'A+' }, @{ Delta = 4.9; Grade = 'A+' }, @{ Delta = 5; Grade = 'A' }, @{ Delta = 29.9; Grade = 'A' },
        @{ Delta = 30; Grade = 'B' }, @{ Delta = 59.9; Grade = 'B' }, @{ Delta = 60; Grade = 'C' }, @{ Delta = 150; Grade = 'C' },
        @{ Delta = 200; Grade = 'D' }, @{ Delta = 399; Grade = 'D' }, @{ Delta = 400; Grade = 'F' }
    ) {
        Get-KaanProfileBufferbloatGrade -DeltaMs $Delta | Should -Be $Grade
    }

    It "does not grade a rise that was not measured" {
        Get-KaanProfileBufferbloatGrade -DeltaMs $null | Should -Be 'Olculemedi'
    }
}

Describe "Get-KaanProfilePercentile" {
    It "interpolates between ranks" {
        Get-KaanProfilePercentile -Values @(5, 1, 4, 2, 3) -Percentile 0.5 | Should -Be 3
        Get-KaanProfilePercentile -Values @(1, 2, 3, 4, 5) -Percentile 0.9 | Should -BeExactly 4.6
    }

    It "returns `$null without samples and the value itself for one" {
        Get-KaanProfilePercentile -Values @() -Percentile 0.9 | Should -BeNullOrEmpty
        Get-KaanProfilePercentile -Values @(42) -Percentile 0.9 | Should -Be 42
    }
}

Describe "Waveform result and report" {
    BeforeAll {
        $script:savedCulture = [System.Threading.Thread]::CurrentThread.CurrentCulture
        [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo('tr-TR')
        $script:speed = [pscustomobject]@{
            PingMs = 20.0; JitterMs = 1.0; DownloadMbps = 500.0; UploadMbps = 40.0; Grade = 'A'
            LoadedDownloadPingMs = 33.5; LoadedUploadPingMs = $null; DownloadDeltaMs = 13.5; UploadDeltaMs = $null
        }
    }

    AfterAll { [System.Threading.Thread]::CurrentThread.CurrentCulture = $script:savedCulture }

    It "writes the rise in the user's culture and marks an unmeasured side" {
        $result = ConvertTo-KaanProfileWaveformResult -Speed $script:speed
        $result.DownloadDeltaMs | Should -Be '+13,5 ms'
        $result.UploadDeltaMs | Should -Be 'olculemedi'
    }

    It "colours a 13,5 ms rise green in tr-TR (the text used to be parsed back as 135)" {
        $script:lines = [System.Collections.Generic.List[object]]::new()
        Mock Write-Host { $script:lines.Add([pscustomobject]@{ Text = [string]$Object; Color = [string]$ForegroundColor }) }
        Write-KaanProfileBufferbloatReport -Result (ConvertTo-KaanProfileWaveformResult -Speed $script:speed)
        ($script:lines | Where-Object { $_.Text -like '*Indirmede*' }).Color | Should -Be 'Green'
        ($script:lines | Where-Object { $_.Text -like '*Yuklemede*' }).Color | Should -Be 'DarkGray'
    }
}

Describe "Invoke-KaanProfileCloudflareSpeed against a rate-limiting server" {
    BeforeEach {
        Mock Write-Host { }
        $global:KaanProfileTrace.Clear()
    }

    It "stops at the first refusal and says it was rate limited" {
        $server = Start-FakeSpeedServer -Mode 'all429'
        try {
            { Invoke-KaanProfileCloudflareSpeed -BaseUri $server.Base -LoadedLatency -LoadSeconds 3 -Quiet } | Should -Throw '*429*'
            $server.State.Hits.Count | Should -Be 1
        } finally {
            Stop-FakeSpeedServer $server
        }
    }

    It "reports an unmeasured load instead of a 0 ms rise and an A+ when every transfer is refused" {
        $server = Start-FakeSpeedServer -Mode 'latency-only'
        try {
            $result = Invoke-KaanProfileCloudflareSpeed -BaseUri $server.Base -LoadedLatency -LoadSeconds 3 -Quiet
            $result.RateLimited | Should -BeTrue
            $result.PingMs | Should -Not -BeNullOrEmpty
            $result.DownloadMbps | Should -BeNullOrEmpty
            $result.UploadMbps | Should -BeNullOrEmpty
            $result.DownloadDeltaMs | Should -BeNullOrEmpty
            $result.UploadDeltaMs | Should -BeNullOrEmpty
            (ConvertTo-KaanProfileWaveformResult -Speed $result).Grade | Should -Be 'Olculemedi'
            # 21 latency requests and the one refused transfer; no retries, no upload, no load phase
            @($server.State.Hits | Where-Object { $_ -notlike 'GET */__down 0' }).Count | Should -Be 1
        } finally {
            Stop-FakeSpeedServer $server
        }
    }

    It "does not start the upload load once the download load was refused" {
        $server = Start-FakeSpeedServer -Mode 'latency-only'
        try {
            $result = Invoke-KaanProfileCloudflareSpeed -BaseUri $server.Base -LoadedLatency -SkipBandwidth -LoadSeconds 3 -Quiet
            $result.RateLimited | Should -BeTrue
            $result.UploadDeltaMs | Should -BeNullOrEmpty
            @($server.State.Hits | Where-Object { $_ -like 'POST *' }) | Should -BeNullOrEmpty
        } finally {
            Stop-FakeSpeedServer $server
        }
    }

    It "reads the data-centre code from CF-RAY under tr-TR (-match lost the I of IST in Windows PowerShell 5.1)" {
        $server = Start-FakeSpeedServer -Mode 'latency-only'
        $savedCulture = [System.Threading.Thread]::CurrentThread.CurrentCulture
        try {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo('tr-TR')
            $result = Invoke-KaanProfileCloudflareSpeed -BaseUri $server.Base -SkipBandwidth -Quiet
            $result.Colo | Should -BeExactly 'IST'
        } finally {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = $savedCulture
            Stop-FakeSpeedServer $server
        }
    }
}
