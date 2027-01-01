#===========================================================================
# Tests - VPN Guard pauses GoodbyeDPI whenever a VPN is up, not only on change
#===========================================================================
# The watcher used to act only when the VPN state flipped. If the service came up
# after the watcher at boot, or was reinstalled while the VPN stayed up, it kept
# running next to the tunnel. Services, adapters and scheduled tasks are mocked;
# the flag file lives in TestDrive. Nothing on the machine is changed.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    $script:guardPath = Join-Path $script:repoRoot "functions\public\Register-KaanVpnGuard.ps1"
    . $script:guardPath
    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    function Set-KaanSecureDirectory { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param([string]$Path, [string]$Component, [switch]$DryRun) $null = $Path, $Component, $DryRun  }

    $guardAst = [System.Management.Automation.Language.Parser]::ParseFile($script:guardPath, [ref]$null, [ref]$null)
    $watcher = $guardAst.Find({ param($n)
        $n -is [System.Management.Automation.Language.StringConstantExpressionAst] -and
        $n.StringConstantType -eq 'SingleQuotedHereString' -and $n.Value -match 'function Invoke-GuardTick'
    }, $true)
    $watcherAst = [System.Management.Automation.Language.Parser]::ParseInput($watcher.Value, [ref]$null, [ref]$null)
    $tick = $watcherAst.Find({ param($n)
        $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Invoke-GuardTick'
    }, $true)
    Set-Item -Path "function:script:Invoke-GuardTick" -Value $tick.Body.GetScriptBlock()

    function script:Test-VpnActive { $script:vpnUp }
    function script:Write-GuardLog { param([string]$Message) $null = $Message  }
    function script:Set-ServiceState { param([string]$Status) $script:serviceObject = [pscustomobject]@{ Name = $script:svc; Status = $Status } }
}

Describe "VPN Guard watcher tick" {
    BeforeEach {
        $script:svc  = 'GoodbyeDPI_KaanSuite'
        $script:flag = Join-Path $TestDrive 'paused-by-guard.flag'
        Remove-Item -LiteralPath $script:flag -Force -ErrorAction SilentlyContinue
        Mock Get-Service { $script:serviceObject }
        Mock Stop-Service { }
        Mock Start-Service { Set-ServiceState 'Running' }
    }

    It "pauses a service that starts after the watcher already saw the VPN" {
        $script:vpnUp = $true
        Set-ServiceState 'Stopped'
        Invoke-GuardTick
        Should -Invoke Stop-Service -Times 0 -Exactly

        Set-ServiceState 'Running'
        Invoke-GuardTick
        Should -Invoke Stop-Service -Times 1 -Exactly
        Test-Path -LiteralPath $script:flag | Should -BeTrue
    }

    It "pauses the service again when it is restarted while the VPN stays up" {
        $script:vpnUp = $true
        Set-ServiceState 'Running'
        Invoke-GuardTick
        Set-ServiceState 'StartPending'
        Invoke-GuardTick
        Should -Invoke Stop-Service -Times 2 -Exactly
    }

    It "restarts the service it paused once the VPN is gone, and only once" {
        $script:vpnUp = $false
        New-Item -Path $script:flag -ItemType File -Force | Out-Null
        Set-ServiceState 'Stopped'
        Invoke-GuardTick
        Invoke-GuardTick
        Should -Invoke Start-Service -Times 1 -Exactly
        Test-Path -LiteralPath $script:flag | Should -BeFalse
    }

    It "leaves a service the user stopped alone" {
        $script:vpnUp = $false
        Set-ServiceState 'Stopped'
        Invoke-GuardTick
        Should -Invoke Start-Service -Times 0 -Exactly
    }

    It "clears a stale flag without restarting a running service" {
        $script:vpnUp = $false
        New-Item -Path $script:flag -ItemType File -Force | Out-Null
        Set-ServiceState 'Running'
        Invoke-GuardTick
        Should -Invoke Start-Service -Times 0 -Exactly
        Test-Path -LiteralPath $script:flag | Should -BeFalse
    }

    It "does nothing when GoodbyeDPI is not installed" {
        $script:vpnUp = $true
        $script:serviceObject = $null
        Invoke-GuardTick
        Should -Invoke Stop-Service -Times 0 -Exactly
        Test-Path -LiteralPath $script:flag | Should -BeFalse
    }
}

Describe "VPN Guard task lifecycle" {
    BeforeEach {
        $script:savedProgramData = $env:ProgramData
        $env:ProgramData = $TestDrive
        $script:sync = $null
        $script:calls = [System.Collections.Generic.List[string]]::new()
        # New-ScheduledTask* only build objects in memory; they register nothing
        Mock Stop-ScheduledTask { $script:calls.Add('Stop') }
        Mock Register-ScheduledTask { $script:calls.Add('Register') }
        Mock Start-ScheduledTask { $script:calls.Add('Start') }
        Mock Unregister-ScheduledTask { $script:calls.Add('Unregister') }
        Mock Start-Service { $script:calls.Add('StartService') }
        Mock Set-KaanSecureDirectory { $null = New-Item -ItemType Directory -Path $Path -Force; $true }
    }

    AfterEach {
        $env:ProgramData = $script:savedProgramData
    }

    It "stops the running watcher before registering the new one" {
        Mock Get-ScheduledTask { [pscustomobject]@{ TaskName = 'KaanUtil_VpnGuard' } }
        Register-KaanVpnGuard | Should -BeTrue
        ($script:calls -join ',') | Should -Be 'Stop,Register,Start'
        Test-Path -LiteralPath (Join-Path $TestDrive 'KaanToolbox\VpnGuard\KaanVpnGuard.ps1') | Should -BeTrue
    }

    It "writes the SYSTEM script only into a hardened directory, as a new file" {
        Mock Get-ScheduledTask { [pscustomobject]@{ TaskName = 'KaanUtil_VpnGuard' } }
        $script:planted = Join-Path $TestDrive 'KaanToolbox\VpnGuard\KaanVpnGuard.ps1'
        $null = New-Item -ItemType File -Path $script:planted -Force
        # Overwriting a file in place keeps its alternate data streams (and its owner); a new
        # file has none. Creation times cannot tell them apart: NTFS tunnels them.
        Set-Content -LiteralPath $script:planted -Stream 'planted' -Value 'x'

        Register-KaanVpnGuard | Should -BeTrue

        Should -Invoke Set-KaanSecureDirectory -Times 1 -Exactly -ParameterFilter { $Path -eq (Join-Path $TestDrive 'KaanToolbox\VpnGuard') }
        (Get-Content -LiteralPath $script:planted -Raw) | Should -Match 'function Invoke-GuardTick'
        @(Get-Item -LiteralPath $script:planted -Stream * | Where-Object { $_.Stream -eq 'planted' }).Count | Should -Be 0
    }

    It "registers no SYSTEM task when the directory cannot be hardened" {
        Mock Get-ScheduledTask { }
        Mock Set-KaanSecureDirectory { $false }
        # TestDrive is shared by the tests in this block
        Remove-Item -LiteralPath (Join-Path $TestDrive 'KaanToolbox\VpnGuard\KaanVpnGuard.ps1') -Force -ErrorAction SilentlyContinue

        Register-KaanVpnGuard | Should -BeFalse

        $script:calls | Should -Not -Contain 'Register'
        Test-Path -LiteralPath (Join-Path $TestDrive 'KaanToolbox\VpnGuard\KaanVpnGuard.ps1') | Should -BeFalse
    }

    It "stops the watcher before restarting the service it paused" {
        Mock Get-ScheduledTask { }
        $guardDir = Join-Path $TestDrive 'KaanToolbox\VpnGuard'
        New-Item -Path (Join-Path $guardDir 'paused-by-guard.flag') -ItemType File -Force | Out-Null

        Unregister-KaanVpnGuard | Should -BeTrue
        ($script:calls -join ',') | Should -Be 'Stop,Unregister,StartService'
        Test-Path -LiteralPath $guardDir | Should -BeFalse
    }

    It "touches no task in DryRun" {
        Register-KaanVpnGuard -DryRun | Should -BeTrue
        Unregister-KaanVpnGuard -DryRun | Should -BeTrue
        $script:calls.Count | Should -Be 0
    }
}
