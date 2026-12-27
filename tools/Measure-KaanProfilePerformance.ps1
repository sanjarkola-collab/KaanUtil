<#
.SYNOPSIS
    Measures how long the KaanUtil PowerShell profile takes to load and to give back a prompt.
.DESCRIPTION
    Every sample is a fresh process, so module loading, JIT and AMSI scanning are paid the way a
    new terminal pays them. The profile under test is dot-sourced from -ProfilePath; the installed
    $PROFILE files are never read, changed or run (every process starts with -NoProfile).

    Scenarios, per PowerShell edition:
      Bare            -NoProfile -NonInteractive -Command exit: the host's own start-up.
      Batch           the same with the profile dot-sourced: what a script, -Command or -File run
                      pays when the profile is installed as the host profile.
      InteractiveBare a real console session (-NoExit) without the profile.
      Interactive     a real console session with the profile.

    Interactive samples open a minimised console window each. A probe records, relative to the
    process start: profile loaded, first prompt drawn, first PowerShell.OnIdle (PSReadLine raises
    it once input has been idle for 300 ms) and, when the profile reports it, when its deferred
    PSReadLine settings were applied. The window closes itself from the OnIdle handler.

    Nothing outside -OutputDirectory is written.
.PARAMETER ProfilePath
    Profile to measure. Default: assets\KaanProfile.ps1 of this checkout.
.PARAMETER CompareProfilePath
    A second profile (say, the committed one) measured in the same run. Its samples alternate with
    those of -ProfilePath, so a machine that gets busier or quieter during the run shifts both
    sides alike; the summary then also lists the median difference per metric.
.PARAMETER Edition
    Desktop (Windows PowerShell 5.1), Core (PowerShell 7) or Both (default).
.PARAMETER Scenario
    One or more of Bare, Batch, InteractiveBare, Interactive (a comma-separated string works too,
    for -File calls). Default: all.
.PARAMETER Iterations
    Measured samples per scenario and edition (default 10).
.PARAMETER Warmup
    Unmeasured samples first, so the file cache and the native images are warm (default 1).
.PARAMETER TimeoutSeconds
    An interactive sample that has not reported by then is stopped and counted as failed.
.PARAMETER OutputDirectory
    Probe script, raw samples (samples.json) and summary (summary.json).
.EXAMPLE
    pwsh -NoProfile -File .\tools\Measure-KaanProfilePerformance.ps1 -Iterations 10
#>
[CmdletBinding()]
param(
    [string]$ProfilePath,
    [string]$CompareProfilePath,
    [ValidateSet('Desktop', 'Core', 'Both')]
    [string]$Edition = 'Both',
    [string[]]$Scenario = @('Bare', 'Batch', 'InteractiveBare', 'Interactive'),
    [ValidateRange(1, 200)]
    [int]$Iterations = 10,
    [ValidateRange(0, 20)]
    [int]$Warmup = 1,
    [ValidateRange(5, 300)]
    [int]$TimeoutSeconds = 30,
    [string]$OutputDirectory = (Join-Path ([IO.Path]::GetTempPath()) 'KaanProfilePerf')
)

$ErrorActionPreference = 'Stop'
$null = $TimeoutSeconds
$Scenario = @($Scenario | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
foreach ($name in $Scenario) {
    if ($name -notin @('Bare', 'Batch', 'InteractiveBare', 'Interactive')) { throw "Bilinmeyen senaryo: $name (Bare, Batch, InteractiveBare, Interactive)" }
}
if (-not $ProfilePath) { $ProfilePath = Join-Path (Split-Path -Parent $PSScriptRoot) 'assets\KaanProfile.ps1' }
$ProfilePath = (Resolve-Path -LiteralPath $ProfilePath).Path
$profiles = [ordered]@{ Profile = $ProfilePath }
if ($CompareProfilePath) { $profiles = [ordered]@{ Compare = (Resolve-Path -LiteralPath $CompareProfilePath).Path; Profile = $ProfilePath } }
$null = New-Item -ItemType Directory -Path $OutputDirectory -Force

# Runs inside the measured process. Times are milliseconds since the process started.
$probe = @'
param([string]$ProfilePath, [string]$Out, [switch]$Interactive, [switch]$SkipProfile)
$kaanProbeStart = [System.Diagnostics.Process]::GetCurrentProcess().StartTime
$kaanProbe = [ordered]@{
    Edition = $PSVersionTable.PSEdition
    CommandStartMs = ([datetime]::Now - $kaanProbeStart).TotalMilliseconds
    ReadLineLoadedBeforeProfile = $null -ne ('Microsoft.PowerShell.PSConsoleReadLine' -as [type])
    ProfileLoadMs = $null
    ProfileLoadedMs = $null
}
if (-not $SkipProfile) {
    $kaanProbeClock = [System.Diagnostics.Stopwatch]::StartNew()
    . $ProfilePath *> $null
    $kaanProbe.ProfileLoadMs = $kaanProbeClock.Elapsed.TotalMilliseconds
    $kaanProbe.ProfileLoadedMs = ([datetime]::Now - $kaanProbeStart).TotalMilliseconds
}
if (-not $Interactive) {
    $kaanProbe | ConvertTo-Json -Compress -Depth 4 | Set-Content -LiteralPath $Out -Encoding UTF8
    return
}

$global:KaanProbe = $kaanProbe
$global:KaanProbeStart = $kaanProbeStart
$global:KaanProbeOut = $Out
$global:KaanProbePrompt = ${function:prompt}
function global:prompt {
    if ($null -eq $global:KaanProbe.FirstPromptMs) { $global:KaanProbe.FirstPromptMs = ([datetime]::Now - $global:KaanProbeStart).TotalMilliseconds }
    & $global:KaanProbePrompt
}
# Registered after the profile, so on the first idle the profile's own handler has run already
$null = Register-EngineEvent -SourceIdentifier PowerShell.OnIdle -MaxTriggerCount 1 -Action {
    $p = $global:KaanProbe
    $p.FirstIdleMs = ([datetime]::Now - $global:KaanProbeStart).TotalMilliseconds
    $p.ReadLineLoaded = $null -ne ('Microsoft.PowerShell.PSConsoleReadLine' -as [type])
    if ($global:KaanProfileStartup -and $global:KaanProfileStartup.ReadLineAppliedAt) {
        $p.ReadLineAppliedMs = ($global:KaanProfileStartup.ReadLineAppliedAt - $global:KaanProbeStart).TotalMilliseconds
    }
    if ($p.ReadLineLoaded) {
        $o = [Microsoft.PowerShell.PSConsoleReadLine]::GetOptions()
        $p.BellStyle = [string]$o.BellStyle
        $p.TabHandler = [string]((Get-PSReadLineKeyHandler -Bound | Where-Object Key -eq 'Tab' | Select-Object -First 1).Function)
    }
    $p.Modules = @(Get-Module | ForEach-Object Name) -join ','
    $p | ConvertTo-Json -Compress -Depth 4 | Set-Content -LiteralPath $global:KaanProbeOut -Encoding UTF8
    [Environment]::Exit(0)
}
'@
$probePath = Join-Path $OutputDirectory 'KaanProfileProbe.ps1'
[IO.File]::WriteAllText($probePath, $probe, [Text.UTF8Encoding]::new($true))

function Get-KaanProfilePerfHost {
    param([string]$Name)
    if ($Name -eq 'Desktop') { return Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell\v1.0\powershell.exe' }
    $pwsh = Get-Command -Name 'pwsh.exe' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($pwsh) { return $pwsh.Source }
    return $null
}

function Invoke-KaanProfilePerfSample {
    param([string]$Exe, [string]$ScenarioName, [string]$Out, [string]$Path)
    $quotedProbe = "'" + $probePath.Replace("'", "''") + "'"
    $quotedProfile = "'" + $Path.Replace("'", "''") + "'"
    $quotedOut = "'" + $Out.Replace("'", "''") + "'"
    $common = @('-NoLogo', '-NoProfile', '-ExecutionPolicy', 'Bypass')
    $clock = [System.Diagnostics.Stopwatch]::StartNew()
    switch ($ScenarioName) {
        'Bare' {
            & $Exe @common -NonInteractive -Command 'exit' | Out-Null
        }
        'Batch' {
            & $Exe @common -NonInteractive -Command ". $quotedProbe -ProfilePath $quotedProfile -Out $quotedOut" | Out-Null
        }
        default {
            $skip = if ($ScenarioName -eq 'InteractiveBare') { ' -SkipProfile' } else { '' }
            $command = ". $quotedProbe -ProfilePath $quotedProfile -Out $quotedOut -Interactive$skip"
            $arguments = @($common + @('-NoExit', '-Command', ('"{0}"' -f $command)))
            $process = Start-Process -FilePath $Exe -ArgumentList $arguments -WindowStyle Minimized -PassThru
            if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
                Stop-Process -Id $process.Id -Force -ErrorAction SilentlyContinue
                return [pscustomobject]@{ Failed = "no report within $TimeoutSeconds s" }
            }
        }
    }
    $elapsed = $clock.Elapsed.TotalMilliseconds
    $sample = if (Test-Path -LiteralPath $Out) { Get-Content -LiteralPath $Out -Raw | ConvertFrom-Json } else { [pscustomobject]@{} }
    $sample | Add-Member -NotePropertyName ProcessMs -NotePropertyValue $elapsed -Force
    if ($ScenarioName -ne 'Bare' -and -not (Test-Path -LiteralPath $Out)) {
        $sample | Add-Member -NotePropertyName Failed -NotePropertyValue 'probe wrote no report' -Force
    }
    return $sample
}

function Get-KaanProfilePerfStats {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Internal benchmark stats helper.')]
    param([double[]]$Values)
    $sorted = @($Values | Where-Object { $null -ne $_ } | Sort-Object)
    if ($sorted.Count -eq 0) { return $null }
    $p95Index = [math]::Min($sorted.Count - 1, [int][math]::Ceiling(0.95 * $sorted.Count) - 1)
    $median = if ($sorted.Count % 2) { $sorted[($sorted.Count - 1) / 2] } else { ($sorted[$sorted.Count / 2 - 1] + $sorted[$sorted.Count / 2]) / 2 }
    [pscustomobject]@{
        N = $sorted.Count
        Mean = [math]::Round(($sorted | Measure-Object -Average).Average, 1)
        Median = [math]::Round($median, 1)
        P95 = [math]::Round($sorted[$p95Index], 1)
        Max = [math]::Round($sorted[-1], 1)
    }
}

$editions = if ($Edition -eq 'Both') { @('Desktop', 'Core') } else { @($Edition) }
$samples = [System.Collections.Generic.List[object]]::new()
foreach ($editionName in $editions) {
    $exe = Get-KaanProfilePerfHost -Name $editionName
    if (-not $exe -or -not (Test-Path -LiteralPath $exe -PathType Leaf)) { Write-Warning "$editionName PowerShell bulunamadi; atlaniyor."; continue }
    foreach ($scenarioName in $Scenario) {
        Write-Host ("[ProfilePerf] {0} / {1}: {2} + {3} isinma" -f $editionName, $scenarioName, $Iterations, $Warmup) -ForegroundColor Cyan
        for ($i = 0; $i -lt ($Warmup + $Iterations); $i++) {
            # Bare and InteractiveBare do not load a profile: one sample per iteration is enough
            $labels = if ($scenarioName -in @('Bare', 'InteractiveBare')) { @('Profile') } else { @($profiles.Keys) }
            # Every other iteration the other profile goes first: the second of a pair finds a warmer file cache
            if ($i % 2 -and $labels.Count -gt 1) { [array]::Reverse($labels) }
            foreach ($label in $labels) {
                $out = Join-Path $OutputDirectory ("{0}-{1}-{2}-{3}.json" -f $editionName, $scenarioName, $label, $i)
                if (Test-Path -LiteralPath $out) { Remove-Item -LiteralPath $out -Force }
                $sample = Invoke-KaanProfilePerfSample -Exe $exe -ScenarioName $scenarioName -Out $out -Path $profiles[$label]
                if ($i -lt $Warmup) { continue }
                $sample | Add-Member -NotePropertyName Edition -NotePropertyValue $editionName -Force
                $sample | Add-Member -NotePropertyName Scenario -NotePropertyValue $scenarioName -Force
                $sample | Add-Member -NotePropertyName Profile -NotePropertyValue $(if ($scenarioName -in @('Bare', 'InteractiveBare')) { '-' } else { $label }) -Force
                $sample | Add-Member -NotePropertyName Iteration -NotePropertyValue ($i - $Warmup) -Force
                $samples.Add($sample)
            }
        }
    }
}

$metrics = @('ProcessMs', 'ProfileLoadMs', 'ProfileLoadedMs', 'FirstPromptMs', 'FirstIdleMs', 'ReadLineAppliedMs')
$summary = foreach ($group in ($samples | Group-Object Edition, Scenario, Profile)) {
    $first = $group.Group[0]
    foreach ($metric in $metrics) {
        $values = @($group.Group | Where-Object { -not $_.Failed -and $null -ne $_.$metric } | ForEach-Object { [double]$_.$metric })
        $stats = Get-KaanProfilePerfStats -Values $values
        if (-not $stats) { continue }
        [pscustomobject]@{
            Edition = $first.Edition; Scenario = $first.Scenario; Profile = $first.Profile; Metric = $metric
            N = $stats.N; Mean = $stats.Mean; Median = $stats.Median; P95 = $stats.P95; Max = $stats.Max
            Failed = @($group.Group | Where-Object { $_.Failed }).Count
        }
    }
}
if ($CompareProfilePath) {
    # Paired by iteration: sample i of Profile ran right after sample i of Compare
    $summary = @($summary) + @(foreach ($group in ($samples | Where-Object Profile -eq 'Profile' | Group-Object Edition, Scenario)) {
        $first = $group.Group[0]
        foreach ($metric in $metrics) {
            $deltas = @(foreach ($sample in $group.Group) {
                $other = $samples | Where-Object { $_.Edition -eq $sample.Edition -and $_.Scenario -eq $sample.Scenario -and $_.Profile -eq 'Compare' -and $_.Iteration -eq $sample.Iteration } | Select-Object -First 1
                if ($other -and -not $sample.Failed -and -not $other.Failed -and $null -ne $sample.$metric -and $null -ne $other.$metric) { [double]$sample.$metric - [double]$other.$metric }
            })
            $stats = Get-KaanProfilePerfStats -Values $deltas
            if (-not $stats) { continue }
            [pscustomobject]@{
                Edition = $first.Edition; Scenario = $first.Scenario; Profile = 'Profile-Compare'; Metric = $metric
                N = $stats.N; Mean = $stats.Mean; Median = $stats.Median; P95 = $stats.P95; Max = $stats.Max; Failed = 0
            }
        }
    })
}
$samples | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $OutputDirectory 'samples.json') -Encoding UTF8
$summary | ConvertTo-Json -Depth 3 | Set-Content -LiteralPath (Join-Path $OutputDirectory 'summary.json') -Encoding UTF8
$summary | Format-Table -AutoSize | Out-String -Width 200 | Write-Host
$summary
