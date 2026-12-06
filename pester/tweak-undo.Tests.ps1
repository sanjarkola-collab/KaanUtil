#===========================================================================
# Tests - tweaks.json one-way effects: WindowsAI undo, Widget reinstall, NewOutlook original value
#===========================================================================
# The WindowsAI scripts run for real here, with every system cmdlet mocked and the state file
# redirected into TestDrive; nothing touches the machine.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    $script:tweaks = Get-Content -LiteralPath (Join-Path $script:repoRoot "config\tweaks.json") -Raw -Encoding UTF8 | ConvertFrom-Json
    $script:aiApply = [scriptblock]::Create((@($script:tweaks.WPFTweaksWindowsAI.InvokeScript) -join "`n"))
    $script:aiUndo = [scriptblock]::Create((@($script:tweaks.WPFTweaksWindowsAI.UndoScript) -join "`n"))
}

Describe "tweaks.json entries with one-way effects" {
    It "gives every tweak that removes AppX packages or changes services an UndoScript or an explicit irreversibility note" {
        $gaps = foreach ($entry in $script:tweaks.PSObject.Properties) {
            $invoke = @($entry.Value.InvokeScript) -join "`n"
            if ($invoke -notmatch 'Remove-AppxPackage|Remove-AppxProvisionedPackage|Set-Service|Stop-Service|Disable-WindowsOptionalFeature|Disable-ScheduledTask') { continue }
            $hasUndo = [bool]$entry.Value.UndoScript
            $statesIrreversible = [string]$entry.Value.Description -match '(?i)geri al[i\u0131]namaz'
            if (-not $hasUndo -and -not $statesIrreversible) { $entry.Name }
        }
        $gaps | Should -BeNullOrEmpty
    }

    It "uses a safe policy-only TaskbarDa toggle without removing WebExperience or running winget" {
        $reg = @($script:tweaks.WPFTweaksWidget.registry)
        $reg.Count | Should -BeGreaterThan 0
        @($reg | Where-Object { $_.Name -eq 'TaskbarDa' -and $_.Value -eq '0' -and $_.OriginalValue -eq '1' }).Count | Should -Be 1
        @($script:tweaks.WPFTweaksWidget.InvokeScript) | Should -BeNullOrEmpty
        @($script:tweaks.WPFTweaksWidget.UndoScript) | Should -BeNullOrEmpty
    }

    It "removes DoNewOutlookAutoMigration on undo, because the policy does not exist by default" {
        $entry = @($script:tweaks.WPFToggleNewOutlook.registry | Where-Object { $_.Name -eq 'DoNewOutlookAutoMigration' })
        $entry.Count | Should -Be 1
        $entry[0].OriginalValue | Should -Be '<RemoveEntry>'
        $entry[0].Value | Should -Be '0'
    }
}

Describe "WPFTweaksWindowsAI undo" {
    BeforeEach {
        $script:savedLocalAppData = $env:LocalAppData
        $env:LocalAppData = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $script:stateFile = Join-Path $env:LocalAppData 'winutil\backups\WPFTweaksWindowsAI.json'
        $script:service = [pscustomobject]@{ StartMode = 'Manual'; DelayedAutoStart = $false }
        $script:recallState = 'Enabled'
        $script:scCalls = [System.Collections.Generic.List[string]]::new()

        Mock Write-Host { }
        Mock Get-AppxPackage { $null }
        Mock Get-CimInstance { $script:service }
        Mock Get-Service { [pscustomobject]@{ Name = 'WSAIFabricSvc' } }
        Mock Get-WindowsOptionalFeature { [pscustomobject]@{ FeatureName = 'Recall'; State = $script:recallState } }
        Mock Set-Service { }
        Mock Disable-WindowsOptionalFeature { }
        Mock Enable-WindowsOptionalFeature { }
        # sc is a read-only alias of Set-Content in Windows PowerShell, so Mock cannot stand in for sc.exe;
        # a function of that exact name wins over the executable the script calls
        function sc.exe { $script:scCalls.Add(($args -join ' ')); $global:LASTEXITCODE = 0 }
    }

    AfterEach {
        $env:LocalAppData = $script:savedLocalAppData
    }

    It "records the original service start mode and Recall state before changing them" {
        & $script:aiApply

        Should -Invoke Set-Service -Times 1 -Exactly -ParameterFilter { $Name -eq 'WSAIFabricSvc' -and $StartupType -eq 'Manual' }
        Should -Invoke Disable-WindowsOptionalFeature -Times 1 -Exactly
        $state = Get-Content -LiteralPath $script:stateFile -Raw | ConvertFrom-Json
        $state.ServiceStartMode | Should -Be 'Manual'
        $state.RecallState | Should -Be 'Enabled'
    }

    It "puts the service start type and an enabled Recall back, then forgets the record" {
        & $script:aiApply
        & $script:aiUndo

        $script:scCalls | Should -Be @('config WSAIFabricSvc start= demand')
        Should -Invoke Enable-WindowsOptionalFeature -Times 1 -Exactly -ParameterFilter { $FeatureName -eq 'Recall' }
        Test-Path -LiteralPath $script:stateFile | Should -BeFalse
    }

    It "restores an automatic delayed start through sc.exe" {
        $script:service = [pscustomobject]@{ StartMode = 'Auto'; DelayedAutoStart = $true }

        & $script:aiApply
        & $script:aiUndo

        $script:scCalls | Should -Be @('config WSAIFabricSvc start= delayed-auto')
    }

    It "leaves Recall alone when it was not enabled before, and the service when it was already disabled" {
        $script:recallState = 'Disabled'
        $script:service = [pscustomobject]@{ StartMode = 'Disabled'; DelayedAutoStart = $false }

        & $script:aiApply
        & $script:aiUndo

        $script:scCalls.Count | Should -Be 0
        Should -Invoke Enable-WindowsOptionalFeature -Times 0 -Exactly
    }

    It "does not record the already-changed state as the original when applied twice" {
        & $script:aiApply
        $script:service = [pscustomobject]@{ StartMode = 'Disabled'; DelayedAutoStart = $false }
        $script:recallState = 'Disabled'
        & $script:aiApply
        & $script:aiUndo

        $script:scCalls | Should -Be @('config WSAIFabricSvc start= demand')
        Should -Invoke Enable-WindowsOptionalFeature -Times 1 -Exactly
    }

    It "changes nothing and does not fail when there is no recorded state" {
        { & $script:aiUndo } | Should -Not -Throw

        $script:scCalls.Count | Should -Be 0
        Should -Invoke Enable-WindowsOptionalFeature -Times 0 -Exactly
    }
}

# What an undo writes back has to be what Windows ships: the right startup type, the value really
# absent, and the registry type Windows reads.
Describe "Undo values that match stock Windows" {
    BeforeAll {
        $script:tweaksConfig = Get-Content -LiteralPath (Join-Path $script:repoRoot "config\tweaks.json") -Raw -Encoding UTF8 | ConvertFrom-Json
        $script:crysisTweaksConfig = Get-Content -LiteralPath (Join-Path $script:repoRoot "config\crysistweaks.json") -Raw -Encoding UTF8 | ConvertFrom-Json
    }

    It "excludes SharedAccess from WPFTweaksServices to preserve Internet Connection Sharing" {
        $service = @($script:tweaksConfig.PSObject.Properties | ForEach-Object { @($_.Value.service) } | Where-Object { $_.Name -eq 'SharedAccess' })
        $service | Should -BeNullOrEmpty
    }

    It "writes the Control Panel mouse, keyboard and StickyKeys values as REG_SZ, as Windows keeps them" {
        $items = @($script:tweaksConfig.PSObject.Properties | ForEach-Object { @($_.Value.registry) } |
            Where-Object { $_.Path -match '^HKCU:\\Control Panel\\(Mouse|Keyboard|Accessibility\\StickyKeys)$' -and $_.Name -in @('MouseSpeed', 'MouseThreshold1', 'MouseThreshold2', 'KeyboardDelay', 'Flags') })
        $items.Count | Should -Be 5
        @($items | Where-Object { $_.Type -ne 'String' } | ForEach-Object { $_.Name }) | Should -BeNullOrEmpty
    }

    It "removes HwSchMode on undo instead of switching hardware GPU scheduling off" {
        $entry = @($script:crysisTweaksConfig.PSObject.Properties | ForEach-Object { @($_.Value.registry) } | Where-Object { $_.Name -eq 'HwSchMode' })
        $entry.Count | Should -Be 1
        $entry[0].OriginalValue | Should -Be '<RemoveEntry>'
    }
}
