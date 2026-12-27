#===========================================================================
# Tests - CrysisDayi batch undo, the Ultimate Performance plan record and the UndoAll steps
#===========================================================================
# Nothing here touches the system: every handler is a stub, powercfg is a script function that
# answers from a fake table, and the power plan record lives in TestDrive.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\private\Test-KaanActionFailed.ps1")
    . (Join-Path $script:repoRoot "functions\private\Get-KaanOriginalBackupFile.ps1")
    . (Join-Path $script:repoRoot "functions\public\Undo-KaanCrysisDayiBatch.ps1")
    . (Join-Path $script:repoRoot "functions\public\Set-KaanUltimatePowerPlan.ps1")
    . (Join-Path $script:repoRoot "functions\public\Restore-KaanPowerPlan.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanUndoAll.ps1")
    # Test-KaanTimerBcdRecord is real; the Restore-KaanTimerResolutionBcd stub below replaces the restore itself
    . (Join-Path $script:repoRoot "functions\public\Restore-KaanTimerResolutionBcd.ps1")

    # Stubs for everything the undo chain calls; each test mocks what it inspects
    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    function Show-KaanBanner { param($SubTitle) $null = $SubTitle  }
    function Restore-KaanCpuParking { param($BackupPath, [switch]$DryRun); $null = $BackupPath, $DryRun;  $true }
    function Unregister-KaanVpnGuard { param([switch]$DryRun); $null = $DryRun;  $true }
    function Remove-KaanGoodbyeDpi { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param([switch]$KeepBinaries, [switch]$DryRun); $null = $KeepBinaries, $DryRun;  $true }
    function Undo-KaanTweak { param($TweakId, [switch]$DryRun); $null = $TweakId, $DryRun;  $true }
    function Undo-KaanAiDebloat { param([switch]$DryRun); $null = $DryRun;  $true }
    function Undo-KaanEndpointHardening { param([string[]]$AsrRuleKeys, [switch]$DisableLsaProtection, [switch]$DryRun); $null = $AsrRuleKeys, $DisableLsaProtection, $DryRun;  $true }
    function Set-KaanHostsShield { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Variant, [switch]$Undo, [switch]$DryRun); $null = $Variant, $Undo, $DryRun;  $true }
    function Restore-KaanDnsState { param($StatePath, [switch]$DryRun); $null = $StatePath, $DryRun;  $true }
    function Restore-KaanTimerResolutionBcd { param([switch]$DryRun); $null = $DryRun;  $true }
    function Set-KaanTcpGlobalTuning { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param([switch]$Undo, [switch]$DryRun, $StatePath); $null = $Undo, $DryRun, $StatePath;  $true }
    function Set-KaanNicLatencyTuning { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param([switch]$Undo, [switch]$DryRun, $StatePath); $null = $Undo, $DryRun, $StatePath;  $true }
    function Undo-KaanGamingLatency { param([switch]$DryRun); $null = $DryRun;  $true }
    function Optimize-KaanNetworkLatency { param([switch]$Undo, [switch]$DryRun); $null = $Undo, $DryRun;  $true }
    function Invoke-KaanCanarySentry { param([switch]$DeployDecoys, [switch]$Decommission, [switch]$Status, [switch]$DryRun); $null = $DeployDecoys, $Decommission, $Status, $DryRun;  $true }
    function Set-KaanSecureDirectory { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Path, $Component, [switch]$DryRun); $null = $Path, $Component, $DryRun;  $true }
    function Test-KaanTrustedStateFile { param($Path); $null = $Path;  $true }

    # Fake powercfg: answers from $script:Power and records every call
    $script:balancedGuid = '381b4222-f694-41f0-9685-ff5bb260df2e'
    $script:ultimateGuid = 'aaaaaaaa-bbbb-cccc-dddd-000000000001'
    $script:newGuid = 'aaaaaaaa-bbbb-cccc-dddd-000000000002'
    function script:Reset-FakePower {
        param([string[]]$Schemes = @(), [string]$Active = $script:balancedGuid)
        $script:Power = @{ Active = $Active; Schemes = [System.Collections.Generic.List[string]]::new(); Calls = [System.Collections.Generic.List[string]]::new() }
        $script:Power.Schemes.Add("Power Scheme GUID: $($script:balancedGuid)  (Balanced)")
        foreach ($scheme in $Schemes) { $script:Power.Schemes.Add($scheme) }
    }
    function script:powercfg {
        $script:Power.Calls.Add(($args -join ' '))
        switch ($args[0]) {
            '/getactivescheme' { "Power Scheme GUID: $($script:Power.Active)  (Active)" }
            '/list' { $script:Power.Schemes }
            '/duplicatescheme' { $script:Power.Schemes.Add("Power Scheme GUID: $($script:newGuid)  (Ultimate Performance)"); "Power Scheme GUID: $($script:newGuid)  (Ultimate Performance)" }
            '/setactive' { if (@($script:Power.Schemes | Where-Object { $_ -match [regex]::Escape([string]$args[1]) }).Count) { $script:Power.Active = [string]$args[1] } }
            '/delete' { $global:LASTEXITCODE = 0 }
        }
    }
}

Describe "Undo-KaanCrysisDayiBatch" {
    BeforeEach {
        $script:order = [System.Collections.Generic.List[string]]::new()
        Mock Write-Host { }
        Mock Restore-KaanPowerPlan { $script:order.Add("PowerPlan:$DryRun"); $true }
        Mock Restore-KaanCpuParking { $script:order.Add("CpuParking:$DryRun"); $true }
        Mock Unregister-KaanVpnGuard { $script:order.Add("VpnGuard:$DryRun"); $true }
        Mock Remove-KaanGoodbyeDpi { $script:order.Add("GoodbyeDpi:$DryRun"); $true }
        Mock Undo-KaanTweak { $script:order.Add("Tweak-$($TweakId):$DryRun"); $true }
        Mock Undo-KaanAiDebloat { $script:order.Add("AiDebloat:$DryRun"); $true }
        Mock Undo-KaanEndpointHardening { $script:order.Add("Asr:$DryRun"); $true }
        Mock Set-KaanHostsShield { $script:order.Add("Hosts:${Undo}:${DryRun}"); $true }
        Mock Restore-KaanDnsState { $script:order.Add("Dns:$DryRun"); $true }
        Mock Restore-KaanTimerResolutionBcd { $script:order.Add("TimerBcd:$DryRun"); $true }
        Mock Set-KaanTcpGlobalTuning { $script:order.Add("Tcp:${Undo}:${DryRun}"); $true }
        Mock Set-KaanNicLatencyTuning { $script:order.Add("Nic:${Undo}:${DryRun}"); $true }
        Mock Undo-KaanGamingLatency { $script:order.Add("Gaming:$DryRun"); $true }
        Mock Test-KaanTimerBcdRecord { $true }
    }

    It "undoes the remaining steps in reverse order and passes DryRun to every one" {
        Undo-KaanCrysisDayiBatch -DryRun | Should -BeTrue
        $script:order | Should -Be @(
            "PowerPlan:True", "CpuParking:True", "VpnGuard:True", "GoodbyeDpi:True",
            "Tweak-DisableWin11Ads:True", "Tweak-DisableTelemetry:True",
            "AiDebloat:True", "Asr:True", "Hosts:True:True", "Dns:True",
            "TimerBcd:True", "Tcp:True:True", "Nic:True:True", "Gaming:True"
        )
    }

    It "leaves BCD alone when KaanUtil holds no timer/BCD record" {
        Mock Test-KaanTimerBcdRecord { $false }
        Undo-KaanCrysisDayiBatch -DryRun | Should -BeTrue
        Should -Invoke Restore-KaanTimerResolutionBcd -Times 0 -Exactly
    }

    It "keeps going after a failed step and reports the run as failed" {
        Mock Restore-KaanDnsState { $script:order.Add("Dns"); $false }
        Undo-KaanCrysisDayiBatch -DryRun | Should -BeFalse
        $script:order | Should -Contain "Gaming:True"
    }

    It "keeps going after a step that throws" {
        Mock Remove-KaanGoodbyeDpi { throw "service busy" }
        Undo-KaanCrysisDayiBatch -DryRun | Should -BeFalse
        $script:order | Should -Contain "Dns:True"
        $script:order | Should -Contain "Gaming:True"
    }

    It "restores exactly the batch's ASR rules (Invoke-KaanEndpointHardening's default) and leaves LSA alone" {
        $hardeningPath = Join-Path $script:repoRoot "functions\public\Invoke-KaanEndpointHardening.ps1"
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($hardeningPath, [ref]$null, [ref]$null)
        $function = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Invoke-KaanEndpointHardening' }, $true) | Select-Object -First 1
        $parameter = $function.Body.ParamBlock.Parameters | Where-Object { $_.Name.VariablePath.UserPath -eq 'AsrRuleKeys' }
        $defaultKeys = @($parameter.DefaultValue.FindAll({ param($n) $n -is [System.Management.Automation.Language.StringConstantExpressionAst] }, $true) | ForEach-Object { $_.Value })
        $defaultKeys.Count | Should -BeGreaterThan 0

        Undo-KaanCrysisDayiBatch -DryRun | Out-Null
        Should -Invoke Undo-KaanEndpointHardening -Times 1 -Exactly -ParameterFilter {
            (@($AsrRuleKeys | Sort-Object) -join ',') -eq (@($defaultKeys | Sort-Object) -join ',') -and $DisableLsaProtection -eq $false
        }
    }
}

Describe "Set-KaanUltimatePowerPlan" {
    BeforeEach {
        $script:statePath = Join-Path $TestDrive ("power-plan-{0}.json" -f [guid]::NewGuid().ToString('N'))
        Mock Write-Host { }
        Mock Set-KaanSecureDirectory { $true }
        Mock Test-KaanTrustedStateFile { $true }
    }

    It "saves the active plan before switching and reuses an existing Ultimate plan" {
        Reset-FakePower -Schemes @("Power Scheme GUID: $($script:ultimateGuid)  (Ultimate Performance)")
        Set-KaanUltimatePowerPlan -StatePath $script:statePath | Should -BeTrue
        $script:Power.Active | Should -Be $script:ultimateGuid
        @($script:Power.Calls | Where-Object { $_ -like '/duplicatescheme*' }).Count | Should -Be 0
        $record = Get-Content -LiteralPath $script:statePath -Raw | ConvertFrom-Json
        $record.PreviousSchemeGuid | Should -Be $script:balancedGuid
        [string]$record.CreatedSchemeGuid | Should -BeNullOrEmpty
    }

    It "creates the plan only when none exists and records the copy it made" {
        Reset-FakePower
        Set-KaanUltimatePowerPlan -StatePath $script:statePath | Should -BeTrue
        $script:Power.Active | Should -Be $script:newGuid
        (Get-Content -LiteralPath $script:statePath -Raw | ConvertFrom-Json).CreatedSchemeGuid | Should -Be $script:newGuid
    }

    It "switches nothing when the record cannot be saved and deletes the copy it made" {
        Reset-FakePower
        Mock Set-KaanSecureDirectory { $false }
        Set-KaanUltimatePowerPlan -StatePath $script:statePath | Should -BeFalse
        $script:Power.Active | Should -Be $script:balancedGuid
        @($script:Power.Calls | Where-Object { $_ -like '/setactive*' }).Count | Should -Be 0
        @($script:Power.Calls | Where-Object { $_ -eq "/delete $($script:newGuid)" }).Count | Should -Be 1
        Test-Path -LiteralPath $script:statePath | Should -BeFalse
    }

    It "keeps the plan that was active before KaanUtil on a repeat run" {
        $earlierGuid = '11111111-2222-3333-4444-555555555555'
        @{ Version = 1; PreviousSchemeGuid = $earlierGuid; CreatedSchemeGuid = $null } | ConvertTo-Json | Set-Content -LiteralPath $script:statePath
        Reset-FakePower -Schemes @("Power Scheme GUID: $earlierGuid  (Power saver)", "Power Scheme GUID: $($script:ultimateGuid)  (Ultimate Performance)")
        Set-KaanUltimatePowerPlan -StatePath $script:statePath | Should -BeTrue
        (Get-Content -LiteralPath $script:statePath -Raw | ConvertFrom-Json).PreviousSchemeGuid | Should -Be $earlierGuid
    }

    It "starts the record over when the plan it names no longer exists" {
        @{ Version = 1; PreviousSchemeGuid = '99999999-8888-7777-6666-555555555555'; CreatedSchemeGuid = $null } | ConvertTo-Json | Set-Content -LiteralPath $script:statePath
        Reset-FakePower -Schemes @("Power Scheme GUID: $($script:ultimateGuid)  (Ultimate Performance)")
        Set-KaanUltimatePowerPlan -StatePath $script:statePath | Should -BeTrue
        (Get-Content -LiteralPath $script:statePath -Raw | ConvertFrom-Json).PreviousSchemeGuid | Should -Be $script:balancedGuid
    }

    It "reuses the copy it recorded earlier even when the plan name is not recognised" {
        $renamedGuid = 'aaaaaaaa-bbbb-cccc-dddd-000000000009'
        @{ Version = 1; PreviousSchemeGuid = $script:balancedGuid; CreatedSchemeGuid = $renamedGuid } | ConvertTo-Json | Set-Content -LiteralPath $script:statePath
        Reset-FakePower -Schemes @("Power Scheme GUID: $renamedGuid  (Hochstleistung Kopie)")
        Set-KaanUltimatePowerPlan -StatePath $script:statePath | Should -BeTrue
        $script:Power.Active | Should -Be $renamedGuid
        @($script:Power.Calls | Where-Object { $_ -like '/duplicatescheme*' }).Count | Should -Be 0
    }

    It "does nothing and needs no record when the Ultimate plan is already active" {
        Reset-FakePower -Schemes @("Power Scheme GUID: $($script:ultimateGuid)  (Ultimate Performance)") -Active $script:ultimateGuid
        Set-KaanUltimatePowerPlan -StatePath $script:statePath | Should -BeTrue
        Test-Path -LiteralPath $script:statePath | Should -BeFalse
    }

    It "changes nothing in DryRun" {
        Reset-FakePower
        Set-KaanUltimatePowerPlan -StatePath $script:statePath -DryRun | Should -BeTrue
        $script:Power.Calls.Count | Should -Be 0
    }

    It "hands -Undo to Restore-KaanPowerPlan" {
        Mock Restore-KaanPowerPlan { $true }
        Set-KaanUltimatePowerPlan -Undo -StatePath $script:statePath -DryRun | Should -BeTrue
        Should -Invoke Restore-KaanPowerPlan -Times 1 -Exactly -ParameterFilter { $StatePath -eq $script:statePath -and $DryRun }
    }
}

Describe "Restore-KaanPowerPlan" {
    BeforeEach {
        $script:statePath = Join-Path $TestDrive ("power-plan-{0}.json" -f [guid]::NewGuid().ToString('N'))
        Mock Test-KaanTrustedStateFile { $true }
    }

    It "reactivates the previous plan, deletes only the copy KaanUtil made and removes the record" {
        Reset-FakePower -Schemes @("Power Scheme GUID: $($script:newGuid)  (Ultimate Performance)") -Active $script:newGuid
        @{ Version = 1; PreviousSchemeGuid = $script:balancedGuid; CreatedSchemeGuid = $script:newGuid } | ConvertTo-Json | Set-Content -LiteralPath $script:statePath
        Restore-KaanPowerPlan -StatePath $script:statePath | Should -BeTrue
        $script:Power.Active | Should -Be $script:balancedGuid
        @($script:Power.Calls | Where-Object { $_ -eq "/delete $($script:newGuid)" }).Count | Should -Be 1
        Test-Path -LiteralPath $script:statePath | Should -BeFalse
    }

    It "deletes no plan when KaanUtil reused one that already existed" {
        Reset-FakePower -Schemes @("Power Scheme GUID: $($script:ultimateGuid)  (Ultimate Performance)") -Active $script:ultimateGuid
        @{ Version = 1; PreviousSchemeGuid = $script:balancedGuid; CreatedSchemeGuid = $null } | ConvertTo-Json | Set-Content -LiteralPath $script:statePath
        Restore-KaanPowerPlan -StatePath $script:statePath | Should -BeTrue
        @($script:Power.Calls | Where-Object { $_ -like '/delete*' }).Count | Should -Be 0
    }

    It "refuses a record it does not trust" {
        Mock Test-KaanTrustedStateFile { $false }
        Reset-FakePower -Active $script:newGuid
        @{ Version = 1; PreviousSchemeGuid = $script:balancedGuid; CreatedSchemeGuid = $script:newGuid } | ConvertTo-Json | Set-Content -LiteralPath $script:statePath
        Restore-KaanPowerPlan -StatePath $script:statePath | Should -BeFalse
        $script:Power.Calls.Count | Should -Be 0
        Test-Path -LiteralPath $script:statePath | Should -BeTrue
    }

    It "keeps the record when the previous plan no longer exists" {
        Reset-FakePower -Active $script:newGuid
        @{ Version = 1; PreviousSchemeGuid = '99999999-8888-7777-6666-555555555555'; CreatedSchemeGuid = $null } | ConvertTo-Json | Set-Content -LiteralPath $script:statePath
        Restore-KaanPowerPlan -StatePath $script:statePath | Should -BeFalse
        @($script:Power.Calls | Where-Object { $_ -like '/setactive*' }).Count | Should -Be 0
        Test-Path -LiteralPath $script:statePath | Should -BeTrue
    }

    It "treats a missing record as nothing to undo" {
        Reset-FakePower
        Restore-KaanPowerPlan -StatePath $script:statePath | Should -BeTrue
        $script:Power.Calls.Count | Should -Be 0
    }

    It "changes nothing in DryRun" {
        Reset-FakePower -Active $script:newGuid
        @{ Version = 1; PreviousSchemeGuid = $script:balancedGuid; CreatedSchemeGuid = $script:newGuid } | ConvertTo-Json | Set-Content -LiteralPath $script:statePath
        Restore-KaanPowerPlan -StatePath $script:statePath -DryRun | Should -BeTrue
        $script:Power.Calls.Count | Should -Be 0
        Test-Path -LiteralPath $script:statePath | Should -BeTrue
    }
}

Describe "Invoke-KaanUndoAll timer/BCD and hosts steps" {
    BeforeEach {
        # Always -DryRun; the canary step is a stub, and the guard mock below fails the test loudly if
        # anything still deletes the old profile vault directly
        $script:previousSync = Get-Variable -Name sync -Scope Global -ValueOnly -ErrorAction SilentlyContinue
        # A form keeps the confirmation prompt away
        $script:sync = [hashtable]::Synchronized(@{ Form = 'test'; DryRun = $false; winutildir = (Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))) })
        $null = New-Item -ItemType Directory -Path (Join-Path $script:sync.winutildir 'backups') -Force
        Set-Variable -Name sync -Value $script:sync -Scope Global
        Mock Write-Host { }
        Mock Remove-Item { throw "a real delete ran: $LiteralPath" } -ParameterFilter { "$LiteralPath" -like '*kaan_canary_vault*' }
        Mock Restore-KaanTimerResolutionBcd { $true }
        Mock Set-KaanHostsShield { $true }
    }

    AfterEach {
        Set-Variable -Name sync -Value $script:previousSync -Scope Global
    }

    It "skips the timer/BCD restore when KaanUtil has no record, and still removes the hosts shield" {
        Invoke-KaanUndoAll -DryRun | Should -BeTrue
        Should -Invoke Restore-KaanTimerResolutionBcd -Times 0 -Exactly
        Should -Invoke Set-KaanHostsShield -Times 1 -Exactly -ParameterFilter { $Undo -and $DryRun }
    }

    It "restores the timer/BCD values when a KaanUtil record exists" {
        Set-Content -LiteralPath (Join-Path $script:sync.winutildir 'backups\TimerBcdState_20261010_000000.json') -Value '[]'
        Invoke-KaanUndoAll -DryRun | Should -BeTrue
        Should -Invoke Restore-KaanTimerResolutionBcd -Times 1 -Exactly -ParameterFilter { $DryRun }
    }

    It "reports a failed hosts removal" {
        Mock Set-KaanHostsShield { $false }
        Invoke-KaanUndoAll -DryRun | Should -BeFalse
    }

    It "removes the canary decoys through the decommission, in DryRun too, and reports its failure" {
        Mock Invoke-KaanCanarySentry { $true }
        Invoke-KaanUndoAll -DryRun | Should -BeTrue
        Should -Invoke Invoke-KaanCanarySentry -Times 1 -Exactly -ParameterFilter { $Decommission -and $DryRun }

        Mock Invoke-KaanCanarySentry { $false }
        Invoke-KaanUndoAll -DryRun | Should -BeFalse
    }
}
