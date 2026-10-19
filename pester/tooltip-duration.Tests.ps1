#===========================================================================
# Tests - tooltips get a finite open time
#===========================================================================
# Current WPF defaults ToolTipService.ShowDuration to Int32.MaxValue. The tooltip's close timer
# then wraps the dispatcher's due-time arithmetic, the one Win32 timer behind every
# DispatcherTimer is scheduled about 24.8 days ahead, and while a tooltip is open the search
# delay, idle callbacks, background queues and tab warm-up all stop. tools\Measure-KaanWindowPerformance.ps1
# caught it: under PowerShell 7 its 40 ms timer stalled in about four of ten Install runs, with
# PopupControlService's ShowDuration timer the only other timer on the dispatcher.
# Metadata can be overridden once per process, so the checks run in a child process.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    $script:functionFile = Join-Path $script:repoRoot "functions\private\Set-WinUtilToolTipDuration.ps1"
    $script:hostPath = (Get-Process -Id $PID).Path

    $probe = @'
param($FunctionFile)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework
function Write-WinUtilLog { param($Message, $Level, $Component) $script:logged++ }
$script:logged = 0
. $FunctionFile
$property = [System.Windows.Controls.ToolTipService]::ShowDurationProperty
$defaultWas = [int]$property.DefaultMetadata.DefaultValue
Set-WinUtilToolTipDuration
$secondCallThrew = $false
try { Set-WinUtilToolTipDuration } catch { $secondCallThrew = $true }
[ordered]@{
    DefaultWas = $defaultWas
    Button = [System.Windows.Controls.ToolTipService]::GetShowDuration([System.Windows.Controls.Button]::new())
    Border = [System.Windows.Controls.ToolTipService]::GetShowDuration([System.Windows.Controls.Border]::new())
    Hyperlink = [System.Windows.Controls.ToolTipService]::GetShowDuration([System.Windows.Documents.Hyperlink]::new())
    SecondCallThrew = $secondCallThrew
} | ConvertTo-Json -Compress
'@
    $script:probeFile = Join-Path ([IO.Path]::GetTempPath()) ("kaan-tooltip-probe-{0}.ps1" -f [guid]::NewGuid().ToString('N'))
    [IO.File]::WriteAllText($script:probeFile, $probe)
    $output = & $script:hostPath -NoProfile -STA -ExecutionPolicy Bypass -File $script:probeFile -FunctionFile $script:functionFile
    $script:result = ($output | Select-Object -Last 1) | ConvertFrom-Json
}

AfterAll {
    if ($script:probeFile -and (Test-Path -LiteralPath $script:probeFile)) { Remove-Item -LiteralPath $script:probeFile -Force }
}

Describe "Set-WinUtilToolTipDuration" {
    It "gives controls a finite tooltip duration far inside the int range" {
        foreach ($value in @($script:result.Button, $script:result.Border)) {
            $value | Should -BeLessThan ([int]::MaxValue / 2)
            if ($script:result.DefaultWas -eq [int]::MaxValue) { $value | Should -Be 3600000 }
        }
    }

    It "covers content elements such as a Hyperlink as well" {
        $script:result.Hyperlink | Should -BeLessThan ([int]::MaxValue / 2)
    }

    It "can be called again in the same process without throwing" {
        $script:result.SecondCallThrew | Should -BeFalse
    }

    It "runs before the window's XAML is loaded" {
        $text = [IO.File]::ReadAllText((Join-Path $script:repoRoot "functions\private\Start-WinUtilUserInterface.ps1"))
        $call = $text.IndexOf('Set-WinUtilToolTipDuration')
        $load = $text.IndexOf('[Windows.Markup.XamlReader]::Load')
        $call | Should -BeGreaterThan -1
        $call | Should -BeLessThan $load
    }
}
