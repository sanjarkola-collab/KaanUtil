#===========================================================================
# Tests - what KaanProfile.ps1 costs a new shell before the first prompt
#===========================================================================
# Measured with tools\Measure-KaanProfilePerformance.ps1 in fresh processes: Remove-Item Alias:
# loaded Microsoft.PowerShell.Management on Windows PowerShell 5.1 (~190 ms) and the first
# Set-PSReadLineOption call cost ~65 ms on both editions, all before the prompt appeared. The
# aliases now go through the engine's provider API, and the PSReadLine settings wait for the first
# PowerShell.OnIdle. Each check runs in a child process of the edition running the tests, because
# loading the profile reconfigures the shell it runs in.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    $script:profilePath = Join-Path $script:repoRoot 'assets\KaanProfile.ps1'
    $script:hostPath = (Get-Process -Id $PID).Path

    function Invoke-ProfileProbe {
        param([string]$Body)
        $probe = Join-Path $TestDrive ("probe-{0}.ps1" -f [guid]::NewGuid().ToString('N'))
        $text = "param([string]`$ProfilePath)`r`n`$ErrorActionPreference = 'Stop'`r`n" + $Body
        [IO.File]::WriteAllText($probe, $text, [Text.UTF8Encoding]::new($true))
        $output = & $script:hostPath -NoProfile -NoLogo -NonInteractive -ExecutionPolicy Bypass -File $probe -ProfilePath $script:profilePath
        ($output | Select-Object -Last 1) | ConvertFrom-Json
    }
}

Describe "KaanProfile start-up" {
    It "removes the conflicting aliases without loading Microsoft.PowerShell.Management" {
        $result = Invoke-ProfileProbe -Body @'
. $ProfilePath 6> $null
[ordered]@{
    Management = [bool](Get-Module Microsoft.PowerShell.Management)
    gp = [string](Get-Command gp).CommandType
    gl = [string](Get-Command gl).CommandType
    curlAlias = [bool](Get-Alias -Name curl -ErrorAction SilentlyContinue)
    wgetAlias = [bool](Get-Alias -Name wget -ErrorAction SilentlyContinue)
    Leaked = @(Get-Variable -Scope Global -Name kaanAlias* -ErrorAction SilentlyContinue).Count
} | ConvertTo-Json -Compress
'@
        $result.Management | Should -BeFalse
        $result.gp | Should -Be 'Function'
        $result.gl | Should -Be 'Function'
        $result.curlAlias | Should -BeFalse
        $result.wgetAlias | Should -BeFalse
        $result.Leaked | Should -Be 0
    }

    It "greets only an interactive console, never a -Command or -File run" {
        $result = Invoke-ProfileProbe -Body @'
$batch = @(. $ProfilePath 6>&1 | ForEach-Object { [string]$_ }) -join '|'
Import-Module PSReadLine
$global:KaanProfileLoaded = $false
$interactive = @(. $ProfilePath 6>&1 | ForEach-Object { [string]$_ }) -join '|'
[ordered]@{ Batch = $batch; Interactive = $interactive } | ConvertTo-Json -Compress
'@
        $result.Batch | Should -Not -Match 'arsenik Aktif'
        $result.Interactive | Should -Match 'arsenik Aktif'
    }

    It "registers nothing for PSReadLine when the session has no PSReadLine" {
        $result = Invoke-ProfileProbe -Body @'
. $ProfilePath 6> $null
[ordered]@{
    Subscribers = @(Get-EventSubscriber -Force | Where-Object SourceIdentifier -eq 'PowerShell.OnIdle').Count
    ReadLineLoaded = [bool](Get-Module PSReadLine)
} | ConvertTo-Json -Compress
'@
        $result.ReadLineLoaded | Should -BeFalse
        $result.Subscribers | Should -Be 0
    }

    It "applies the PSReadLine settings at the first idle, once, not while the profile loads" {
        $result = Invoke-ProfileProbe -Body @'
Import-Module PSReadLine
$defaultBell = [string][Microsoft.PowerShell.PSConsoleReadLine]::GetOptions().BellStyle
. $ProfilePath 6> $null
# A forced reload before the first idle must not leave a second subscription behind
$global:KaanProfileLoaded = $false; . $ProfilePath 6> $null
$global:KaanProfileLoaded = $false; . $ProfilePath 6> $null
$r = [ordered]@{
    DefaultBell = $defaultBell
    BellAtLoad = [string][Microsoft.PowerShell.PSConsoleReadLine]::GetOptions().BellStyle
    SubscribersAtLoad = @(Get-EventSubscriber -Force | Where-Object SourceIdentifier -eq 'PowerShell.OnIdle').Count
    VisibleSubscribers = @(Get-EventSubscriber -ErrorAction SilentlyContinue).Count
    VisibleJobs = @(Get-Job).Count
}
# What PSReadLine does after 300 ms without input
$null = New-Event -SourceIdentifier PowerShell.OnIdle
Start-Sleep -Milliseconds 300
$r.BellAfterIdle = [string][Microsoft.PowerShell.PSConsoleReadLine]::GetOptions().BellStyle
$r.TabAfterIdle = [string](Get-PSReadLineKeyHandler -Bound | Where-Object Key -eq 'Tab' | Select-Object -First 1).Function
$r.AppliedAt = [bool]$global:KaanProfileStartup.ReadLineAppliedAt
$r.SubscribersAfterIdle = @(Get-EventSubscriber -Force | Where-Object SourceIdentifier -eq 'PowerShell.OnIdle').Count
# PowerShell 7's PSReadLine refuses predictions while output is redirected, as it is here; the
# profile records that in its trace by design. Anything else would be a real failure.
$r.Trace = @($global:KaanProfileTrace | Where-Object { $_ -notmatch 'Tahmin ayari uygulanamadi' }).Count
[pscustomobject]$r | ConvertTo-Json -Compress
'@
        $result.DefaultBell | Should -Not -Be 'None'
        $result.BellAtLoad | Should -Be $result.DefaultBell
        $result.SubscribersAtLoad | Should -Be 1
        $result.VisibleSubscribers | Should -Be 0
        $result.VisibleJobs | Should -Be 0
        $result.BellAfterIdle | Should -Be 'None'
        $result.TabAfterIdle | Should -Be 'MenuComplete'
        $result.AppliedAt | Should -BeTrue
        $result.SubscribersAfterIdle | Should -Be 0
        $result.Trace | Should -Be 0
    }
}
