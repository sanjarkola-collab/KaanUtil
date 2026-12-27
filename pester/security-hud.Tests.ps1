#===========================================================================
# Tests - CrysisConfig live security HUD (Update-KaanSecurityHudPanel.ps1)
#===========================================================================
# Read-only by design: the status readers and the interface post are stubbed.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Update-KaanSecurityHudPanel.ps1")

    function Invoke-WPFUIThread { param([scriptblock]$ScriptBlock, [hashtable]$Parameters = @{}, [switch]$Async, [switch]$PassThru) $null = $ScriptBlock, $Parameters, $Async, $PassThru  }
    function Invoke-WPFRunspace { param($ScriptBlock, $ArgumentList, $ParameterList) $null = $ScriptBlock, $ArgumentList, $ParameterList  }
    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    function Get-KaanSysmonStatus { }
    function Get-KaanAsrStatus { param($MaxEvents) $null = $MaxEvents  }
    function Invoke-KaanCanarySentry { param([switch]$Status) $null = $Status  }
    function Invoke-KaanDiscordTokenProtector { param([switch]$Status) $null = $Status  }

    function script:New-KaanTestSnapshot {
        param($Sysmon, $Asr, $Canary, $Token)
        [pscustomobject]@{ Sysmon = $Sysmon; Asr = $Asr; Canary = $Canary; Token = $Token; Time = Get-Date }
    }
    function script:Get-KaanTestBadge {
        param($State, [string]$Key)
        @($State.Badges | Where-Object { $_.Key -eq $Key })[0]
    }

    $script:healthy = @{
        Sysmon = [pscustomobject]@{ Installed = $true; Running = $true; ServiceName = 'Sysmon64'; DriverLoaded = $true }
        Asr    = [pscustomobject]@{ TotalRulesConfigured = 19; BlockModeCount = 12; AuditModeCount = 7; DisabledCount = 0 }
        Canary = [pscustomobject]@{ ActiveDecoys = 4; AuditedDecoys = 4; TotalDecoys = 4 }
        Token  = [pscustomobject]@{ TargetCount = 2; HardenedCount = 2; AuditedCount = 2; AuditPolicyOn = $true; UnexpectedReadCount = 0; UnexpectedReads = @() }
    }
}

Describe "ConvertTo-KaanSecurityHudState" {
    It "shows every shield green when all are active" {
        $healthy = $script:healthy
        $state = ConvertTo-KaanSecurityHudState -Snapshot (New-KaanTestSnapshot @healthy)

        @($state.Badges).Count | Should -Be 4
        @($state.Badges | Where-Object { $_.State -ne 'Ok' }) | Should -BeNullOrEmpty
        $state.SummaryText | Should -BeLike 'Tüm kalkanlar etkin.*'
    }

    It "turns red for a stopped Sysmon, audit-only ASR and missing decoys" {
        $snapshot = New-KaanTestSnapshot -Sysmon ([pscustomobject]@{ Installed = $true; Running = $false; DriverLoaded = $false }) `
            -Asr ([pscustomobject]@{ TotalRulesConfigured = 3; BlockModeCount = 0; AuditModeCount = 3 }) `
            -Canary ([pscustomobject]@{ ActiveDecoys = 0; AuditedDecoys = 0 }) -Token $script:healthy.Token

        $state = ConvertTo-KaanSecurityHudState -Snapshot $snapshot

        (Get-KaanTestBadge $state 'Sysmon').State | Should -Be 'Bad'
        (Get-KaanTestBadge $state 'Asr').State | Should -Be 'Bad'
        (Get-KaanTestBadge $state 'Asr').Text | Should -BeLike 'yalnız denetim*'
        (Get-KaanTestBadge $state 'Canary').State | Should -Be 'Bad'
        $state.SummaryText | Should -BeLike '3 kalkan dikkat istiyor.*'
    }

    It "flags decoys whose reads are not audited" {
        $snapshot = New-KaanTestSnapshot -Sysmon $script:healthy.Sysmon -Asr $script:healthy.Asr `
            -Canary ([pscustomobject]@{ ActiveDecoys = 4; AuditedDecoys = 1 }) -Token $script:healthy.Token

        (Get-KaanTestBadge (ConvertTo-KaanSecurityHudState -Snapshot $snapshot) 'Canary').State | Should -Be 'Bad'
    }

    It "turns the token badge red on an unexpected read even when folders are hardened" {
        $token = [pscustomobject]@{ TargetCount = 1; HardenedCount = 1; AuditedCount = 1; AuditPolicyOn = $true; UnexpectedReadCount = 2
            UnexpectedReads = @([pscustomobject]@{ Process = 'C:\Temp\x.exe' }) }
        $snapshot = New-KaanTestSnapshot -Sysmon $script:healthy.Sysmon -Asr $script:healthy.Asr -Canary $script:healthy.Canary -Token $token

        $badge = Get-KaanTestBadge (ConvertTo-KaanSecurityHudState -Snapshot $snapshot) 'Token'

        $badge.State | Should -Be 'Bad'
        $badge.Text | Should -Be '2 beklenmeyen okuma'
        $badge.Tip | Should -BeLike '*x.exe*'
    }

    It "shows grey, not red, for what could not be read or is not installed" {
        $snapshot = New-KaanTestSnapshot -Sysmon $null -Asr $null -Canary $null `
            -Token ([pscustomobject]@{ TargetCount = 0; HardenedCount = 0; AuditedCount = 0; AuditPolicyOn = $true; UnexpectedReadCount = 0 })

        $state = ConvertTo-KaanSecurityHudState -Snapshot $snapshot

        @($state.Badges | Where-Object { $_.State -ne 'Unknown' }) | Should -BeNullOrEmpty
        $state.SummaryText | Should -BeLike 'Tüm kalkanlar etkin.*'
    }
}

Describe "Get-KaanSecurityHudSnapshot" {
    It "keeps the other readings when one source fails" {
        Mock Get-KaanSysmonStatus { throw "servis sorgusu reddedildi" }
        Mock Get-KaanAsrStatus { $script:healthy.Asr }
        Mock Invoke-KaanCanarySentry { $script:healthy.Canary }
        Mock Invoke-KaanDiscordTokenProtector { $script:healthy.Token }

        $snapshot = Get-KaanSecurityHudSnapshot

        $snapshot.Sysmon | Should -BeNullOrEmpty
        $snapshot.Asr.BlockModeCount | Should -Be 12
        Should -Invoke Invoke-KaanCanarySentry -Times 1 -Exactly -ParameterFilter { $Status }
        Should -Invoke Invoke-KaanDiscordTokenProtector -Times 1 -Exactly -ParameterFilter { $Status }
    }
}

Describe "Update-KaanSecurityHudUi" {
    It "sends only plain values to the interface thread, asynchronously" {
        $script:posted = $null
        $script:async = $false
        Mock Invoke-WPFUIThread { $script:posted = $Parameters; $script:async = [bool]$Async }

        $healthy = $script:healthy
        $state = ConvertTo-KaanSecurityHudState -Snapshot (New-KaanTestSnapshot @healthy)
        Update-KaanSecurityHudUi -State $state

        $script:async | Should -BeTrue
        @($script:posted.Badges).Count | Should -Be 4
        foreach ($badge in $script:posted.Badges) {
            $badge | Should -BeOfType [hashtable]
            foreach ($value in $badge.Values) { $value | Should -BeOfType [string] }
        }
    }

    It "addresses only controls that exist in the XAML" {
        $xaml = Get-Content -LiteralPath (Join-Path $script:repoRoot "xaml\inputXML.xaml") -Raw -Encoding UTF8
        foreach ($key in @('Sysmon', 'Asr', 'Canary', 'Token')) {
            foreach ($part in @('Badge', 'Dot', 'Text')) {
                $xaml | Should -Match ('Name="WPFSecurityHud{0}{1}"' -f $key, $part)
            }
        }
        $xaml | Should -Match 'Name="WPFSecurityHudSummary"'
        $xaml | Should -Match 'Name="WPFSecurityHudRefresh"'
    }
}

Describe "Update-KaanSecurityHudPanel" {
    BeforeEach {
        $script:sync = [hashtable]::Synchronized(@{})
        Mock Invoke-WPFRunspace { }
    }

    It "reads in the background, never on the calling thread" {
        Mock Get-KaanSecurityHudSnapshot { throw "must not run here" }

        Update-KaanSecurityHudPanel

        Should -Invoke Invoke-WPFRunspace -Times 1 -Exactly
        Should -Invoke Get-KaanSecurityHudSnapshot -Times 0 -Exactly
        $script:sync.KaanSecurityHudBusy | Should -BeTrue
    }

    It "reuses a result less than a minute old unless forced" {
        $script:sync.KaanSecurityHudAt = Get-Date

        Update-KaanSecurityHudPanel
        Should -Invoke Invoke-WPFRunspace -Times 0 -Exactly

        Update-KaanSecurityHudPanel -Force
        Should -Invoke Invoke-WPFRunspace -Times 1 -Exactly
    }

    It "does not start a second refresh while one runs" {
        $script:sync.KaanSecurityHudBusy = $true

        Update-KaanSecurityHudPanel -Force

        Should -Invoke Invoke-WPFRunspace -Times 0 -Exactly
    }

    It "releases the busy flag when the worker cannot start" {
        Mock Invoke-WPFRunspace { throw "havuz kapali" }

        Update-KaanSecurityHudPanel -Force

        $script:sync.KaanSecurityHudBusy | Should -BeFalse
    }

    It "is wired to the CrysisConfig tab and its Yenile button" {
        $tab = Get-Content -LiteralPath (Join-Path $script:repoRoot "functions\public\Invoke-WPFTab.ps1") -Raw -Encoding UTF8
        $button = Get-Content -LiteralPath (Join-Path $script:repoRoot "functions\public\Invoke-WPFButton.ps1") -Raw -Encoding UTF8
        $tab | Should -Match 'Update-KaanSecurityHudPanel'
        $button | Should -Match '"WPFSecurityHudRefresh"\s*\{\s*Update-KaanSecurityHudPanel -Force\s*\}'
    }
}
