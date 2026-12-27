#===========================================================================
# Tests - Uninstall-KaanSysmon's sc.exe fallback removes the right service and the driver
#===========================================================================
# No Sysmon64.exe is available, so the fallback runs. Services, the driver and sc.exe are
# stubbed; a function named sc.exe also catches any call resolved through PATH.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Uninstall-KaanSysmon.ps1")
    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    function Get-KaanSysmonStatus { [pscustomobject]@{ Installed = $true } }
    function Invoke-KaanNativeTool { param($FilePath, $Arguments, $Component, $What, [switch]$DryRun) $null = $FilePath, $Arguments, $Component, $What, $DryRun  }
    function sc.exe { $script:pathScCalls++ }
    $script:previousSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
}

AfterAll {
    Set-Variable -Name 'sync' -Scope Global -Value ($script:previousSync)
    Remove-Item -LiteralPath 'function:sc.exe' -ErrorAction SilentlyContinue
}

Describe "Uninstall-KaanSysmon fallback" {
    BeforeEach {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false; winutildir = (Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))) }))
        $script:pathScCalls = 0
        Mock Write-KaanUiLog { }
        Mock Get-Command { } -ParameterFilter { @($Name) -contains 'Sysmon64.exe' }
        Mock Get-Service { [pscustomobject]@{ Name = 'Sysmon64'; Status = 'Running' } } -ParameterFilter { $Name -eq 'Sysmon64' }
        Mock Get-Service { } -ParameterFilter { $Name -eq 'Sysmon' }
        Mock Stop-Service { }
        Mock Get-CimInstance { [pscustomobject]@{ Name = 'SysmonDrv'; State = 'Running' } } -ParameterFilter { $Filter -eq "Name='SysmonDrv'" }
    }

    It "deletes the Sysmon64 service and the SysmonDrv driver through System32\sc.exe" {
        Mock Invoke-KaanNativeTool { [pscustomobject]@{ Success = $true; ExitCode = 0 } }

        Uninstall-KaanSysmon | Should -BeTrue

        $sc = Join-Path $env:SystemRoot 'System32\sc.exe'
        Should -Invoke Invoke-KaanNativeTool -Times 1 -Exactly -ParameterFilter { $FilePath -eq $sc -and ($Arguments -join ' ') -eq 'delete Sysmon64' }
        Should -Invoke Invoke-KaanNativeTool -Times 1 -Exactly -ParameterFilter { $FilePath -eq $sc -and ($Arguments -join ' ') -eq 'delete SysmonDrv' }
        Should -Invoke Invoke-KaanNativeTool -Times 0 -Exactly -ParameterFilter { ($Arguments -join ' ') -eq 'delete Sysmon' }
        $script:pathScCalls | Should -Be 0
    }

    It "reports a deletion sc.exe refused" {
        Mock Invoke-KaanNativeTool { [pscustomobject]@{ Success = (($Arguments -join ' ') -ne 'delete SysmonDrv'); ExitCode = $(if (($Arguments -join ' ') -eq 'delete SysmonDrv') { 5 } else { 0 }) } }

        Uninstall-KaanSysmon | Should -BeFalse

        Should -Invoke Write-KaanUiLog -Times 1 -Exactly -ParameterFilter { $Level -eq 'ERROR' -and $Message -like '*SysmonDrv (kod 5)*' }
    }
}
