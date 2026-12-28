#===========================================================================
# Tests - hiz-capraz latency engine (Measure-KaanProfileLatency)
#===========================================================================
# The PingZero engine pinged each server once, one after another, and called the spread between
# different servers "jitter". It now sends a round of echoes to every target at once, several
# rounds, and reports min / avg / max / jitter / loss per target. Only the functions under test
# are lifted out of the profile's AST: dot-sourcing the whole profile would reconfigure this shell.
# 127.0.0.1 always answers; 192.0.2.0/24 (TEST-NET-1, RFC 5737) never does.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    $script:profilePath = Join-Path $script:repoRoot 'assets\KaanProfile.ps1'
    $script:profileAst = [System.Management.Automation.Language.Parser]::ParseFile($script:profilePath, [ref]$null, [ref]$null)
    $script:liftedNames = 'Measure-KaanProfileLatency', 'Get-KaanProfileDefaultGateway', 'Get-KaanProfilePercentile'
    foreach ($name in $script:liftedNames) {
        $definition = $script:profileAst.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq "global:$name" }, $true)
        if (-not $definition) { throw "KaanProfile.ps1 does not define global:$name" }
        . ([scriptblock]::Create($definition.Extent.Text))
    }
}

AfterAll {
    foreach ($name in $script:liftedNames) { Remove-Item -LiteralPath "function:global:$name" -ErrorAction SilentlyContinue }
}

Describe "Measure-KaanProfileLatency" {
    It "reports every echo of a target that answers, with jitter from its own replies" {
        $row = Measure-KaanProfileLatency -Target @([pscustomobject]@{ Name = 'loopback'; Address = '127.0.0.1' }) -Count 4 -IntervalMs 0
        $row.Name | Should -Be 'loopback'
        $row.Replies | Should -Be 4
        $row.LossPct | Should -Be 0
        $row.MinMs | Should -BeLessOrEqual $row.AvgMs
        $row.AvgMs | Should -BeLessOrEqual $row.MaxMs
        $row.JitterMs | Should -Not -BeNullOrEmpty
        $row.JitterMs | Should -BeGreaterOrEqual 0
    }

    It "leaves the figures empty and reports full loss for a target that never answers" {
        $row = Measure-KaanProfileLatency -Target @(@{ Name = 'test-net'; Address = '192.0.2.1' }) -Count 2 -TimeoutMs 300 -IntervalMs 0
        $row.Replies | Should -Be 0
        $row.LossPct | Should -Be 100
        $row.AvgMs | Should -BeNullOrEmpty
        $row.JitterMs | Should -BeNullOrEmpty
    }

    It "pings the targets in parallel: the time grows with the rounds, not with the targets" {
        $targets = @(1..4 | ForEach-Object { [pscustomobject]@{ Name = "silent$_"; Address = "192.0.2.$_" } })
        $clock = [System.Diagnostics.Stopwatch]::StartNew()
        $rows = @(Measure-KaanProfileLatency -Target $targets -Count 2 -TimeoutMs 400 -IntervalMs 0)
        $elapsed = $clock.Elapsed.TotalMilliseconds
        $rows.Count | Should -Be 4
        # Sequential would be 4 targets x 2 rounds x 400 ms = 3200 ms; parallel is about 2 x 400 ms
        $elapsed | Should -BeLessThan 2400
    }

    It "stops asking a target that has not answered the first three rounds" {
        $clock = [System.Diagnostics.Stopwatch]::StartNew()
        $rows = @(Measure-KaanProfileLatency -Target @(@{ Name = 'up'; Address = '127.0.0.1' }, @{ Name = 'silent'; Address = '192.0.2.7' }) -Count 10 -TimeoutMs 400 -IntervalMs 0)
        $elapsed = $clock.Elapsed.TotalMilliseconds
        # Asked every round, the silent target would hold all ten for 400 ms: about 4000 ms
        $elapsed | Should -BeLessThan 2600
        $rows[0].Replies | Should -Be 10
        $rows[1].Replies | Should -Be 0
        $rows[1].LossPct | Should -Be 100
    }

    It "keeps the order of the targets it was given" {
        $rows = @(Measure-KaanProfileLatency -Target @(@{ Name = 'a'; Address = '127.0.0.1' }, @{ Name = 'b'; Address = '192.0.2.9' }) -Count 1 -TimeoutMs 300 -IntervalMs 0)
        @($rows | ForEach-Object Name) | Should -Be @('a', 'b')
    }
}

Describe "Get-KaanProfileDefaultGateway" {
    It "returns only distinct IPv4 addresses and never 0.0.0.0" {
        $gateways = @(Get-KaanProfileDefaultGateway)
        @($gateways | Select-Object -Unique).Count | Should -Be $gateways.Count
        foreach ($gateway in $gateways) {
            $parsed = $null
            [System.Net.IPAddress]::TryParse($gateway, [ref]$parsed) | Should -BeTrue
            $parsed.AddressFamily | Should -Be ([System.Net.Sockets.AddressFamily]::InterNetwork)
            $gateway | Should -Not -Be '0.0.0.0'
        }
    }
}

Describe "hiz-capraz -Latency" {
    It "is another name for -PingOnly" {
        $definition = $script:profileAst.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'global:hiz-capraz' }, $true)
        $pingOnly = $definition.Body.ParamBlock.Parameters | Where-Object { $_.Name.VariablePath.UserPath -eq 'PingOnly' }
        $alias = $pingOnly.Attributes | Where-Object { $_.TypeName.Name -eq 'Alias' }
        @($alias.PositionalArguments | ForEach-Object Value) | Should -Contain 'Latency'
    }
}
