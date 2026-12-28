#===========================================================================
# Tests - hiz-capraz / waveform speed engine (Invoke-KaanProfileCloudflareSpeed) and its helpers
#===========================================================================
# The engine is exercised against a local HttpListener, never speed.cloudflare.com: the HTTP 429
# rate limit used to start a request storm and turn a load that never flowed into a false good grade.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    $script:profileAst = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $script:repoRoot 'assets\KaanProfile.ps1'), [ref]$null, [ref]$null)
    foreach ($name in 'Write-KaanProfileTrace', 'Initialize-ArsenikTheme', 'Get-ArsenikColor', 'Write-ArsenikBanner', 'Write-ArsenikSection', 'Write-ArsenikSectionEnd', 'Write-ArsenikKV', 'Format-ArsenikBadge', 'Format-ArsenikSparkline', 'Get-KaanProfilePercentile', 'Get-KaanProfileDefaultGateway', 'Get-KaanProfileBufferbloatGrade', 'Get-ArsenikWaveformOfficialGrade', 'Ensure-ArsenikFastBench', 'Initialize-ArsenikFastBench', 'New-ArsenikHttpClient', 'Invoke-KaanProfileCloudflareSpeed',
        'ConvertTo-KaanProfileWaveformResult', 'Write-KaanProfileBufferbloatReport', 'Get-ArsenikSpeedHistoryPath', 'Format-ArsenikHistoryTimestamp', 'Show-ArsenikSpeedHistory', 'ConvertTo-ArsenikDnsWireQuery', 'ConvertFrom-ArsenikDnsWireResponse', 'Get-KaanProfileShellFolder', 'Get-KaanProfileRoot') {
        $definition = $script:profileAst.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq "global:$name" }, $true)
        if (-not $definition) { throw "KaanProfile.ps1 does not define global:$name" }
        . ([scriptblock]::Create($definition.Extent.Text))
    }
    Set-Variable -Name 'KaanProfileTrace' -Scope Global -Value ([System.Collections.Generic.List[string]]::new())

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

Describe "Get-KaanProfileBufferbloatGrade & Get-ArsenikWaveformOfficialGrade" {
    It "grades official Waveform thresholds for a <Delta> ms rise as <Grade>" -TestCases @(
        @{ Delta = 0; Grade = 'A+' }, @{ Delta = 4.9; Grade = 'A+' }, @{ Delta = 5; Grade = 'A' }, @{ Delta = 29.9; Grade = 'A' },
        @{ Delta = 30; Grade = 'B' }, @{ Delta = 59.9; Grade = 'B' }, @{ Delta = 60; Grade = 'C' }, @{ Delta = 150; Grade = 'C' },
        @{ Delta = 200; Grade = 'D' }, @{ Delta = 399; Grade = 'D' }, @{ Delta = 400; Grade = 'F' }
    ) {
        Get-ArsenikWaveformOfficialGrade -DeltaDownMs $Delta -DeltaUpMs 0 | Should -Be $Grade
    }

    It "returns `$null from Get-ArsenikWaveformOfficialGrade when unmeasured" {
        Get-ArsenikWaveformOfficialGrade -DeltaDownMs $null -DeltaUpMs $null | Should -BeNullOrEmpty
    }

    It "grades strict thresholds in Get-KaanProfileBufferbloatGrade for a <Delta> ms rise as <Grade>" -TestCases @(
        @{ Delta = 0; Grade = 'A+' }, @{ Delta = 5; Grade = 'A+' }, @{ Delta = 5.1; Grade = 'A' }, @{ Delta = 15; Grade = 'A' },
        @{ Delta = 15.1; Grade = 'B' }, @{ Delta = 30; Grade = 'B' }, @{ Delta = 30.1; Grade = 'C' }, @{ Delta = 60; Grade = 'C' },
        @{ Delta = 60.1; Grade = 'D' }, @{ Delta = 100; Grade = 'D' }, @{ Delta = 100.1; Grade = 'F' }, @{ Delta = 400; Grade = 'F' }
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
        Mock Write-ArsenikKV { $script:lines.Add([pscustomobject]@{ Key = [string]$Key; Text = [string]$Value; Color = [string]$ValueColor }) }
        Write-KaanProfileBufferbloatReport -Result (ConvertTo-KaanProfileWaveformResult -Speed $script:speed)
        ($script:lines | Where-Object { $_.Key -like '*Indirmede*' }).Color | Should -Be 'Green'
        ($script:lines | Where-Object { $_.Key -like '*Yuklemede*' }).Color | Should -Be 'Muted'
    }
}

Describe "Invoke-KaanProfileCloudflareSpeed against a rate-limiting server" {
    BeforeEach {
        Mock Write-Host { }
        (Get-Variable -Name 'KaanProfileTrace' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).Clear()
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

Describe "Initialize-ArsenikFastBench, Speed History, and RFC 1035 Wire DoH" {
    It "compiles ArsenikFastBenchV2 cleanly on the current PowerShell edition and guards invalid parameters" {
        Initialize-ArsenikFastBench | Should -BeTrue
        [ArsenikFastBenchV2]::MeasureMbps($null, @('https://example.invalid'), 4, 0, 100, $false) | Should -Be 0.0
        $client = New-ArsenikHttpClient -TimeoutSec 2
        try {
            [ArsenikFastBenchV2]::MeasureMbps($client, @('https://example.invalid'), 0, 0, 100, $false) | Should -Be 0.0
            [ArsenikFastBenchV2]::MeasureMbps($client, @('https://example.invalid'), 2, 0, 0, $false) | Should -Be 0.0
        } finally {
            if ($client) { $client.Dispose() }
        }
    }

    It "stores speed history under LOCALAPPDATA\KaanUtil\data (never the git repo), supports override, and formats ISO-8601 under tr-TR" {
        $savedCulture = [System.Threading.Thread]::CurrentThread.CurrentCulture
        $savedOverride = [Environment]::GetEnvironmentVariable('ARSENIK_SPEED_HISTORY_PATH', 'Process')
        $tmpHist = Join-Path $TestDrive ("speed_hist_{0}.jsonl" -f [guid]::NewGuid().ToString('N'))
        try {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo('tr-TR')
            [Environment]::SetEnvironmentVariable('ARSENIK_SPEED_HISTORY_PATH', $null, 'Process')
            $defaultPath = Get-ArsenikSpeedHistoryPath
            $defaultPath | Should -Not -Match ([regex]::Escape($script:repoRoot))
            $defaultPath | Should -Match 'KaanUtil\\data\\speed_history\.jsonl$'

            [Environment]::SetEnvironmentVariable('ARSENIK_SPEED_HISTORY_PATH', $tmpHist, 'Process')
            Get-ArsenikSpeedHistoryPath | Should -Be $tmpHist
            $jsonLine = '{"Timestamp":"2026-12-27T14:05:00.1234567+03:00","Mode":"Quick","DownloadMbps":912.4,"UploadMbps":48.2,"PingMs":8.3,"Grade":"A"}'
            [IO.File]::WriteAllText($tmpHist, $jsonLine + [Environment]::NewLine, [Text.UTF8Encoding]::new($false))
            $parsed = $jsonLine | ConvertFrom-Json
            Format-ArsenikHistoryTimestamp -Timestamp $parsed.Timestamp | Should -Match '^2026-12-27 \d{2}:\d{2}$'
            Format-ArsenikHistoryTimestamp -Timestamp ([DateTime]::new(2026, 4, 5, 9, 7, 0, [DateTimeKind]::Local)) | Should -Be '2026-04-05 09:07'
            Format-ArsenikHistoryTimestamp -Timestamp $null | Should -Be '--'

            $script:histHostLines = [System.Collections.Generic.List[string]]::new()
            Mock Write-Host { $script:histHostLines.Add([string]$Object) }
            Show-ArsenikSpeedHistory -Last 5
            ($script:histHostLines -join "`n") | Should -Match '2026-12-27'
        } finally {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = $savedCulture
            [Environment]::SetEnvironmentVariable('ARSENIK_SPEED_HISTORY_PATH', $savedOverride, 'Process')
        }
    }

    It "builds RFC 1035 wire queries and parses CNAME+A answers while rejecting NXDOMAIN and truncated packets" {
        $q = ConvertTo-ArsenikDnsWireQuery -Domain 'google.com' -QueryType 1
        $q.Length | Should -Be 28
        $q[2] | Should -Be 0x01
        $q[12] | Should -Be 6

        $ms = [IO.MemoryStream]::new()
        try {
            $ms.Write([byte[]]@(0x00,0x00, 0x81,0x80, 0x00,0x01, 0x00,0x02, 0x00,0x00, 0x00,0x00), 0, 12)
            $ms.Write($q, 12, $q.Length - 12)
            $ms.Write([byte[]]@(0xC0,0x0C, 0x00,0x05, 0x00,0x01, 0x00,0x00,0x00,0x3C, 0x00,0x02, 0xC0,0x0C), 0, 14)
            $ms.Write([byte[]]@(0xC0,0x0C, 0x00,0x01, 0x00,0x01, 0x00,0x00,0x00,0x3C, 0x00,0x04, 93,184,216,34), 0, 16)
            ConvertFrom-ArsenikDnsWireResponse -Bytes $ms.ToArray() | Should -Be '93.184.216.34'
        } finally {
            $ms.Dispose()
        }

        ConvertFrom-ArsenikDnsWireResponse -Bytes ([byte[]]@(0x00,0x00, 0x81,0x83, 0x00,0x01, 0x00,0x01, 0x00,0x00, 0x00,0x00)) | Should -BeNullOrEmpty
        ConvertFrom-ArsenikDnsWireResponse -Bytes ([byte[]]@(0x00,0x01,0x02)) | Should -BeNullOrEmpty
        # Reject DNS query packets (QR=0) and non-IN classes
        $msQr0 = [IO.MemoryStream]::new()
        try {
            $msQr0.Write([byte[]]@(0x00,0x00, 0x01,0x00, 0x00,0x01, 0x00,0x01, 0x00,0x00, 0x00,0x00), 0, 12)
            $msQr0.Write($q, 12, $q.Length - 12)
            $msQr0.Write([byte[]]@(0xC0,0x0C, 0x00,0x01, 0x00,0x01, 0x00,0x00,0x00,0x3C, 0x00,0x04, 93,184,216,34), 0, 16)
            ConvertFrom-ArsenikDnsWireResponse -Bytes $msQr0.ToArray() | Should -BeNullOrEmpty
        } finally {
            $msQr0.Dispose()
        }
        $msCh = [IO.MemoryStream]::new()
        try {
            $msCh.Write([byte[]]@(0x00,0x00, 0x81,0x80, 0x00,0x01, 0x00,0x01, 0x00,0x00, 0x00,0x00), 0, 12)
            $msCh.Write($q, 12, $q.Length - 12)
            $msCh.Write([byte[]]@(0xC0,0x0C, 0x00,0x01, 0x00,0x03, 0x00,0x00,0x00,0x3C, 0x00,0x04, 93,184,216,34), 0, 16)
            ConvertFrom-ArsenikDnsWireResponse -Bytes $msCh.ToArray() | Should -BeNullOrEmpty
        } finally {
            $msCh.Dispose()
        }
        # Decode AAAA (Type 28) response cleanly
        $q6 = ConvertTo-ArsenikDnsWireQuery -Domain 'ipv6.google.com' -QueryType 28
        $ms6 = [IO.MemoryStream]::new()
        try {
            $ms6.Write([byte[]]@(0x00,0x00, 0x81,0x80, 0x00,0x01, 0x00,0x01, 0x00,0x00, 0x00,0x00), 0, 12)
            $ms6.Write($q6, 12, $q6.Length - 12)
            $ms6.Write([byte[]]@(0xC0,0x0C, 0x00,0x1C, 0x00,0x01, 0x00,0x00,0x00,0x3C, 0x00,0x10, 0x20,0x01,0x48,0x60,0x48,0x60,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x88,0x88), 0, 28)
            ConvertFrom-ArsenikDnsWireResponse -Bytes $ms6.ToArray() | Should -Be '2001:4860:4860::8888'
        } finally {
            $ms6.Dispose()
        }
        { ConvertTo-ArsenikDnsWireQuery -Domain 'invalid domain.com' } | Should -Throw
    }

    It "handles sparse JSONL records and trailing blank lines under StrictMode in Show-ArsenikSpeedHistory and hiz-capraz -Quick" {
        $profilePath = Join-Path $script:repoRoot 'assets\KaanProfile.ps1'
        $tmpHist = Join-Path $TestDrive ("kaan_sparse_hist_{0}.jsonl" -f [guid]::NewGuid().ToString('N'))
        [IO.File]::WriteAllText($tmpHist, '{"Timestamp":"2026-12-27T10:00:00Z","DownloadMbps":400.0}' + "`r`n`r`n`r`n", [Text.UTF8Encoding]::new($false))
        $probeScript = @"
`$ErrorActionPreference = 'Stop'
. '$($profilePath.Replace("'", "''"))'
Set-StrictMode -Version Latest
[Environment]::SetEnvironmentVariable('ARSENIK_SPEED_HISTORY_PATH', '$($tmpHist.Replace("'", "''"))', 'Process')
`$showOut = (Show-ArsenikSpeedHistory -HistoryPath '$($tmpHist.Replace("'", "''"))' -Last 5 6>&1 | Out-String)
`$badLastThrew = `$false
try { Show-ArsenikSpeedHistory -HistoryPath '$($tmpHist.Replace("'", "''"))' -Last 0 } catch { `$badLastThrew = `$true }
function global:Get-ArsenikNetworkContext { `$null = `$args; `$null }
function global:Invoke-KaanProfileCloudflareSpeed { `$null = `$args; [pscustomobject]@{ Status='Success'; Engine='MockCF'; Colo='IST'; PingMs=9.5; JitterMs=0.8; PingSamples=10; DownloadMbps=600.0; UploadMbps=55.0; LoadedDownloadPingMs=12.0; LoadedUploadPingMs=14.0; DownloadDeltaMs=2.5; UploadDeltaMs=4.5; Grade='A+'; RateLimited=`$false } }
function global:Invoke-ArsenikPingZeroEngine { `$null = `$args; [pscustomobject]@{ Status='Success'; BestAvgMs=12.0; BestP95Ms=14.0; BestHub='Riot TR'; JitterMs=1.2; GamingGrade='Kusursuz'; Targets=@() } }
`$null = hiz-capraz -Quick -CooldownSec 0
`$nonEmpty = @([IO.File]::ReadAllLines('$($tmpHist.Replace("'", "''"))') | Where-Object { -not [string]::IsNullOrWhiteSpace(`$_) })
Write-Output ("SPARSE_OK:{0}|Show={1}|BadLast={2}|Lines={3}" -f ((`$showOut -match '2026-12-27') -and `$badLastThrew -and `$nonEmpty.Count -eq 2), (`$showOut -match '2026-12-27'), `$badLastThrew, `$nonEmpty.Count)
"@
        $enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($probeScript))
        $exe = (Get-Process -Id $PID).Path
        $out = & $exe -NoLogo -NoProfile -NonInteractive -EncodedCommand $enc 2>&1 | Out-String
        $LASTEXITCODE | Should -Be 0 -Because $out
        $out | Should -Match 'SPARSE_OK:True\|Show=True\|BadLast=True\|Lines=2'
    }

    It "balances Write-ArsenikSection and Write-ArsenikSectionEnd under hiz-capraz -Quick without orphan KV lines" {
        $profilePath = Join-Path $script:repoRoot 'assets\KaanProfile.ps1'
        $tmpHist = Join-Path $TestDrive ("kaan_q_hist_{0}.jsonl" -f [guid]::NewGuid().ToString('N'))
        [IO.File]::WriteAllText($tmpHist, '{"Timestamp":"2026-12-27T12:00:00+03:00","Mode":"Quick","DownloadMbps":500.0,"UploadMbps":50.0,"PingMs":10.0,"Grade":"A"}' + [Environment]::NewLine, [Text.UTF8Encoding]::new($false))
        $probeScript = @"
`$ErrorActionPreference = 'Stop'
. '$($profilePath.Replace("'", "''"))'
[Environment]::SetEnvironmentVariable('ARSENIK_SPEED_HISTORY_PATH', '$($tmpHist.Replace("'", "''"))', 'Process')
`$script:secDepth = 0
`$script:kvOutside = 0
`$script:negDepth = 0
function global:Write-ArsenikSection { `$null = `$args; `$script:secDepth++ }
function global:Write-ArsenikSectionEnd { `$script:secDepth--; if (`$script:secDepth -lt 0) { `$script:negDepth++ } }
function global:Write-ArsenikKV { `$null = `$args; if (`$script:secDepth -le 0) { `$script:kvOutside++ } }
function global:Get-ArsenikNetworkContext { `$null = `$args; [pscustomobject]@{ ExternalIp='1.2.3.4'; City='Istanbul'; Region='TR'; Country='TR'; ASN='AS1'; ISP='MockISP'; AdapterName='Eth0'; Medium='Ethernet'; LinkSpeed='1 Gbps'; LinkMbps=1000; LocalIp='192.168.1.2'; LocalIpCidr='192.168.1.2/24'; Gateway='192.168.1.1'; SystemDns='1.1.1.1'; EgressDns='1.1.1.1'; EgressDnsPtr=''; DnsProvider='Cloudflare'; DnsProtocol='DOH'; ColoIata='IST'; ColoCity='Istanbul'; ColoCountry='TR'; MtuBytes=1500 } }
function global:Invoke-KaanProfileCloudflareSpeed { `$null = `$args; [pscustomobject]@{ Status='Success'; Engine='MockCF'; Colo='IST'; PingMs=9.5; JitterMs=0.8; PingSamples=10; DownloadMbps=600.0; UploadMbps=55.0; LoadedDownloadPingMs=12.0; LoadedUploadPingMs=14.0; DownloadDeltaMs=2.5; UploadDeltaMs=4.5; Grade='A+'; RateLimited=`$false } }
function global:Invoke-ArsenikPingZeroEngine { `$null = `$args; [pscustomobject]@{ Status='Success'; BestAvgMs=12.0; BestP95Ms=14.0; BestHub='Riot TR'; JitterMs=1.2; GamingGrade='Kusursuz'; Targets=@() } }
`$null = hiz-capraz -Quick -CooldownSec 0
Write-Output ("QSEC_OK:{0}|D={1}|K={2}|N={3}" -f (`$script:secDepth -eq 0 -and `$script:kvOutside -eq 0 -and `$script:negDepth -eq 0), `$script:secDepth, `$script:kvOutside, `$script:negDepth)
"@
        $enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($probeScript))
        $exe = (Get-Process -Id $PID).Path
        $out = & $exe -NoLogo -NoProfile -NonInteractive -EncodedCommand $enc 2>&1 | Out-String
        $LASTEXITCODE | Should -Be 0 -Because $out
        $out | Should -Match 'QSEC_OK:True\|D=0\|K=0\|N=0'
    }
}
