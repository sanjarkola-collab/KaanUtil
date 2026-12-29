#===========================================================================
# Tests - KaanProfile shortcuts that call KaanUtil functions load them on demand
#===========================================================================
# The profile is copied on its own as profile.ps1, so New-KaanSystemSnapshot and the other
# KaanUtil functions do not exist in that shell. Only the profile functions under test are
# lifted out of the AST: dot-sourcing the whole profile would reconfigure this shell.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    $script:profileNames = 'Write-KaanProfileTrace', 'Get-KaanProfileShellFolder', 'Get-KaanProfileRoot', 'Get-KaanUtilRoot', 'Import-KaanProfileFunction', 'Test-KaanProfileElevated', 'snapshot', 'dpi-durum', 'dpi-baslat', 'telemetri-kapat', 'browser-geri-al', 'canary-koru', 'canary-geri-al', 'vpn-guard-baslat', 'vpn-guard-kapat', 'recall-koru', 'recall-geri-al', 'msi-ayarla', 'msi-geri-al', 'gecikme-optimize', 'gecikme-geri-al', 'ransom-geri-al', 'lolbas-koru', 'lolbas-geri-al', 'yukselt', 'token-koru', 'token-geri-al', 'mmcss-ayar', 'mmcss-sifirla', 'driverguncelle'
    Set-Variable -Name 'KaanProfileTrace' -Scope Global -Value ([System.Collections.Generic.List[string]]::new())

    $ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $script:repoRoot 'assets\KaanProfile.ps1'), [ref]$null, [ref]$null)
    foreach ($name in $script:profileNames) {
        $definition = $ast.Find({
            param($node)
            $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq "global:$name"
        }, $true)
        if (-not $definition) { throw "KaanProfile.ps1 does not define global:$name" }
        . ([scriptblock]::Create($definition.Extent.Text))
    }
}

AfterAll {
    Get-Module -Name 'KaanUtil.*' | Remove-Module -Force
    foreach ($name in $script:profileNames) { Remove-Item -LiteralPath "function:global:$name" -ErrorAction SilentlyContinue }
    Remove-Variable -Name KaanProfileTrace -Scope Global -ErrorAction SilentlyContinue
    Remove-Variable -Name KaanProfileFunctionIndex -Scope Global -ErrorAction SilentlyContinue
}

Describe "Import-KaanProfileFunction" {
    BeforeEach {
        $script:savedEnv = @{ KAANUTIL_HOME = $env:KAANUTIL_HOME; USERPROFILE = $env:USERPROFILE; LOCALAPPDATA = $env:LOCALAPPDATA }
        Get-Module -Name 'KaanUtil.*' | Remove-Module -Force
        # The real shell Desktop/Documents (a developer's KaanUtil clone) must not leak into these cases
        Mock Get-KaanProfileShellFolder { $null }
    }

    AfterEach {
        foreach ($key in $script:savedEnv.Keys) {
            if ($null -eq $script:savedEnv[$key]) { Remove-Item -LiteralPath "env:$key" -ErrorAction SilentlyContinue }
            else { Set-Item -LiteralPath "env:$key" -Value $script:savedEnv[$key] }
        }
        Get-Module -Name 'KaanUtil.*' | Remove-Module -Force
    }

    It "loads the function with the KaanUtil functions it calls, exporting only the function" {
        $env:KAANUTIL_HOME = $script:repoRoot

        Import-KaanProfileFunction -Name 'New-KaanSystemSnapshot' | Should -BeTrue

        $module = Get-Module -Name 'KaanUtil.New-KaanSystemSnapshot'
        @($module.ExportedFunctions.Keys) | Should -Be @('New-KaanSystemSnapshot')
        & $module { [bool](Get-Command -Name Write-KaanUiLog -CommandType Function -ErrorAction SilentlyContinue) } | Should -BeTrue
        & $module { [bool](Get-Command -Name New-KaanSnapshotDocument -CommandType Function -ErrorAction SilentlyContinue) } | Should -BeTrue
        [bool](Get-Command -Name Write-KaanUiLog -ErrorAction SilentlyContinue) | Should -BeFalse
    }

    It "lets the snapshot shortcut run in a shell that never loaded KaanUtil" {
        $env:KAANUTIL_HOME = $script:repoRoot
        $outPath = Join-Path $TestDrive 'snapshot.json'

        $result = snapshot -DryRun -OutputPath $outPath 6>$null

        $result.Success | Should -BeTrue
        $result.Sha256 | Should -Be 'DryRun'
        Test-Path -LiteralPath $outPath | Should -BeFalse
    }

    It "refuses snapshot in a shell that is not elevated, before loading anything" {
        $env:KAANUTIL_HOME = $script:repoRoot
        Mock New-Object -ParameterFilter { $TypeName -eq 'Security.Principal.WindowsPrincipal' } {
            $principal = [pscustomobject]@{}
            $principal | Add-Member -MemberType ScriptMethod -Name IsInRole -Value { param($Role); $null = $Role;  $false }
            $principal
        }
        Mock Write-Host { }

        snapshot | Should -BeNullOrEmpty

        Should -Invoke Write-Host -Times 1 -Exactly -ParameterFilter { "$Object".Contains('yonetici kabugu') }
        Get-Module -Name 'KaanUtil.*' | Should -BeNullOrEmpty
    }

    It "names KAANUTIL_HOME when no KaanUtil folder is found" {
        $empty = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $empty
        Remove-Item -LiteralPath 'env:KAANUTIL_HOME' -ErrorAction SilentlyContinue
        $env:USERPROFILE = $empty
        $env:LOCALAPPDATA = $empty
        Mock Write-Host { }

        Import-KaanProfileFunction -Name 'New-KaanSystemSnapshot' | Should -BeFalse

        Should -Invoke Write-Host -ParameterFilter { "$Object".Contains('KAANUTIL_HOME') }
        Get-Module -Name 'KaanUtil.*' | Should -BeNullOrEmpty
    }

    It "runs dpi-durum safely without throwing" {
        Mock Write-Host { }
        { dpi-durum } | Should -Not -Throw
    }

    It "refuses dpi-baslat and telemetri-kapat in unelevated shell" {
        Mock New-Object -ParameterFilter { $TypeName -eq 'Security.Principal.WindowsPrincipal' } {
            $principal = [pscustomobject]@{}
            $principal | Add-Member -MemberType ScriptMethod -Name IsInRole -Value { param($Role); $null = $Role;  $false }
            $principal
        }
        Mock Write-Host { }

        dpi-baslat | Should -BeNullOrEmpty
        telemetri-kapat | Should -BeNullOrEmpty
        browser-geri-al | Should -BeNullOrEmpty
        canary-koru | Should -BeNullOrEmpty
        canary-geri-al | Should -BeNullOrEmpty
        vpn-guard-baslat | Should -BeNullOrEmpty
        vpn-guard-kapat | Should -BeNullOrEmpty
        recall-koru | Should -BeNullOrEmpty
        recall-geri-al | Should -BeNullOrEmpty
        msi-ayarla | Should -BeNullOrEmpty
        msi-geri-al | Should -BeNullOrEmpty
        gecikme-optimize | Should -BeNullOrEmpty
        gecikme-geri-al | Should -BeNullOrEmpty
        ransom-geri-al | Should -BeNullOrEmpty
        lolbas-koru | Should -BeNullOrEmpty
        lolbas-geri-al | Should -BeNullOrEmpty
        token-koru | Should -BeNullOrEmpty
        token-geri-al | Should -BeNullOrEmpty
        mmcss-ayar | Should -BeNullOrEmpty
        mmcss-sifirla | Should -BeNullOrEmpty
        Get-Module -Name 'KaanUtil.*' | Should -BeNullOrEmpty
    }

    It "resolves a helper defined in a file with another name" {
        # Set-KaanPolicyBundle lives in Invoke-KaanWindowsPolish.ps1; a file-name-only index
        # left it out and gecikme-optimize / mmcss-ayar failed with 'not recognized'
        $env:KAANUTIL_HOME = $script:repoRoot

        Import-KaanProfileFunction -Name 'Set-KaanMmcssTuning' | Should -BeTrue

        $module = Get-Module -Name 'KaanUtil.Set-KaanMmcssTuning'
        & $module { [bool](Get-Command -Name Set-KaanPolicyBundle -CommandType Function -ErrorAction SilentlyContinue) } | Should -BeTrue
        & $module { [bool](Get-Command -Name Get-KaanBackupRoot -CommandType Function -ErrorAction SilentlyContinue) } | Should -BeTrue
    }

    It "loads a function that has no file of its own, exporting only it" {
        $env:KAANUTIL_HOME = $script:repoRoot

        Import-KaanProfileFunction -Name 'Test-KaanCensorshipStatus' | Should -BeTrue

        @((Get-Module -Name 'KaanUtil.Test-KaanCensorshipStatus').ExportedFunctions.Keys) | Should -Be @('Test-KaanCensorshipStatus')
    }

    It "runs mmcss-ayar -DryRun in a shell that never loaded KaanUtil" {
        $env:KAANUTIL_HOME = $script:repoRoot

        mmcss-ayar -DryRun 6>$null | Should -BeTrue
    }

    It "skips an existing folder that is not a KaanUtil folder" {
        $notKaan = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $notKaan
        $env:KAANUTIL_HOME = $notKaan
        $env:USERPROFILE = $notKaan
        $env:LOCALAPPDATA = $notKaan

        Get-KaanProfileRoot | Should -BeNullOrEmpty
    }

    It "finds a KaanUtil folder on a Desktop that OneDrive redirected away from USERPROFILE" {
        $profileDir = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $redirected = Join-Path $TestDrive ([guid]::NewGuid().ToString('N') + '\OneDrive\Masaustu')
        $null = New-Item -ItemType Directory -Path $profileDir
        $null = New-Item -ItemType Directory -Path (Join-Path $redirected 'KaanUtil\functions') -Force
        Remove-Item -LiteralPath 'env:KAANUTIL_HOME' -ErrorAction SilentlyContinue
        $env:USERPROFILE = $profileDir
        $env:LOCALAPPDATA = $profileDir
        $script:redirectedDesktop = $redirected
        Mock Get-KaanProfileShellFolder { if ($Name -eq 'Desktop') { $script:redirectedDesktop } else { $null } }

        Get-KaanProfileRoot | Should -Be (Join-Path $redirected 'KaanUtil')
    }

    It "finds a KaanUtil folder under a redirected Documents folder" {
        $profileDir = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $documents = Join-Path $TestDrive ([guid]::NewGuid().ToString('N') + '\OneDrive\Belgeler')
        $null = New-Item -ItemType Directory -Path $profileDir
        $null = New-Item -ItemType Directory -Path (Join-Path $documents 'KaanUtil\functions') -Force
        Remove-Item -LiteralPath 'env:KAANUTIL_HOME' -ErrorAction SilentlyContinue
        $env:USERPROFILE = $profileDir
        $env:LOCALAPPDATA = $profileDir
        $script:redirectedDocuments = $documents
        Mock Get-KaanProfileShellFolder { if ($Name -eq 'MyDocuments') { $script:redirectedDocuments } else { $null } }

        Get-KaanProfileRoot | Should -Be (Join-Path $documents 'KaanUtil')
    }
}

Describe "driverguncelle (profile command)" {
    BeforeEach {
        $script:fakeRoot = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path (Join-Path $script:fakeRoot 'scripts') -Force
        # Stands in for scripts\driverguncelle.ps1: records which parameters reached it
        Set-Content -LiteralPath (Join-Path $script:fakeRoot 'scripts\driverguncelle.ps1') -Encoding ASCII -Value @'
[CmdletBinding()]
param([switch]$Install, [switch]$AutoReboot, [switch]$Offline, [switch]$ListAll, [switch]$Advanced, [string]$DriversPath, [switch]$DryRun)
$global:KaanDriverStubCall = @{ Keys = @($PSBoundParameters.Keys | Sort-Object); DriversPath = $DriversPath }
'@
        Remove-Variable -Name KaanDriverStubCall -Scope Global -ErrorAction SilentlyContinue
        Mock Get-KaanProfileRoot { $script:fakeRoot }
        Mock Write-Host { }
    }

    AfterEach {
        Remove-Variable -Name KaanDriverStubCall -Scope Global -ErrorAction SilentlyContinue
    }

    It "runs scripts\driverguncelle.ps1 instead of carrying its own driver installer" {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $script:repoRoot 'assets\KaanProfile.ps1'), [ref]$null, [ref]$null)
        $definition = $ast.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'global:driverguncelle' }, $true)
        $definition.Extent.Text | Should -Not -Match 'PSWindowsUpdate|Install-Module|Get-WindowsUpdate|-Command'
        $definition.Extent.Text | Should -Match 'scripts\\driverguncelle\.ps1'
    }

    It "forwards the switches and the path it was given" {
        driverguncelle -Install -Offline -DriversPath 'X:\Surucu'

        (Get-Variable -Name 'KaanDriverStubCall' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).Keys | Should -Be @('DriversPath', 'Install', 'Offline')
        (Get-Variable -Name 'KaanDriverStubCall' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).DriversPath | Should -Be 'X:\Surucu'
    }

    It "treats the retired -ListOnly as plan-only and never forwards it" {
        driverguncelle -ListOnly -Install -Advanced

        (Get-Variable -Name 'KaanDriverStubCall' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).Keys | Should -Be @('Advanced')
    }

    It "says what is missing instead of failing when the script cannot be found" {
        Mock Get-KaanProfileRoot { $null }

        { driverguncelle -Install } | Should -Not -Throw

        (Get-Variable -Name 'KaanDriverStubCall' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) | Should -BeNullOrEmpty
        Should -Invoke Write-Host -ParameterFilter { $Object -like '*scripts\driverguncelle.ps1 bulunamadi*' } -Times 1 -Exactly
    }
}

Describe "yukselt" {
    BeforeEach {
        $script:started = $null
        Mock Start-Process { $script:started = @{ FilePath = $FilePath; Verb = $Verb; ArgumentList = @($ArgumentList) } }
        Mock Write-Host { }
    }

    It "relaunches a profile command elevated with every argument kept literal" {
        yukselt mmcss-ayar -DryRun "x'; Write-Output pwned #"

        $script:started.Verb | Should -Be 'RunAs'
        $index = [array]::IndexOf($script:started.ArgumentList, '-EncodedCommand')
        $index | Should -BeGreaterThan -1
        $command = [Text.Encoding]::Unicode.GetString([Convert]::FromBase64String($script:started.ArgumentList[$index + 1]))
        $command | Should -BeLike "*& 'mmcss-ayar' -DryRun 'x''; Write-Output pwned #'"

        # The payload stays one string constant: the only command in the line is mmcss-ayar
        $ast = [System.Management.Automation.Language.Parser]::ParseInput($command, [ref]$null, [ref]$null)
        $names = @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() })
        $names | Should -Be @('mmcss-ayar')
    }

    It "refuses a name that is not a profile command" {
        yukselt 'Get-ChildItem; whoami'
        yukselt 'kaan-yok-boyle-komut'

        Should -Invoke Start-Process -Times 0 -Exactly
    }
}

Describe "KaanProfile Network and Driver Commands" {
    It "defines speedtest, speedtest-cli, hiz-capraz, hiz, bufferbloat, fast, waveform, tracerate, and pongspeedtest in KaanProfile.ps1" {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $script:repoRoot 'assets\KaanProfile.ps1'), [ref]$null, [ref]$null)
        $expected = @('speedtest', 'speedtest-cli', 'hiz-capraz', 'hiz', 'bufferbloat', 'fast', 'waveform', 'waveform-cli', 'waveform-test', 'tracerate', 'trace-rate', 'pongspeedtest', 'driverguncelle', 'driver-eksik', 'driver-liste', 'drivermanager', 'driver-manager', 'drivermgr')
        foreach ($name in $expected) {
            $def = $ast.Find({
                param($node)
                $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq "global:$name"
            }, $true)
            $def | Should -Not -BeNullOrEmpty -Because "global:$name must be defined in KaanProfile.ps1"
        }
    }

    It "removes redundant duplicate speedtest aliases" {
        $content = Get-Content -LiteralPath (Join-Path $script:repoRoot 'assets\KaanProfile.ps1') -Raw -Encoding UTF8
        foreach ($removed in @('speedtest-all', 'fast-test', 'cloudflare-hiz', 'ookla')) {
            $content | Should -Not -Match "function\s+global:$removed\b"
        }
    }
}

Describe "KaanProfile yardim Command" {
    It "defines global:yardim with Detayli parameter and aliases" {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $script:repoRoot 'assets\KaanProfile.ps1'), [ref]$null, [ref]$null)
        $yardimDef = $ast.Find({
            param($node)
            $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'global:yardim'
        }, $true)
        $yardimDef | Should -Not -BeNullOrEmpty
        $paramBlock = $yardimDef.Body.ParamBlock
        $paramBlock | Should -Not -BeNullOrEmpty
        $detayliParam = $paramBlock.Parameters | Where-Object { $_.Name.VariablePath.UserPath -eq 'Detayli' }
        $detayliParam | Should -Not -BeNullOrEmpty
    }

    It "runs yardim in compact mode and detailed mode without throwing" {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $script:repoRoot 'assets\KaanProfile.ps1'), [ref]$null, [ref]$null)
        $yardimDef = $ast.Find({
            param($node)
            $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'global:yardim'
        }, $true)
        . ([scriptblock]::Create($yardimDef.Extent.Text))

        Mock Write-Host { }
        { yardim } | Should -Not -Throw
        { yardim -Detayli } | Should -Not -Throw
        { yardim -Hepsi } | Should -Not -Throw
        { yardim -Kategori 'oyun' } | Should -Not -Throw
        { yardim -Kategori 'guvenlik' } | Should -Not -Throw
        { yardim -Kategori 'ag' } | Should -Not -Throw
    }
}

Describe "KaanProfile terminal commands" {
    BeforeAll {
        $script:terminalNames = 'Format-KaanProfileSize', 'Initialize-KaanProfileReadLine', 'which', 'touch', 'grep', 'll', 'la', 'uptime', 'flushdns', 'dns-temizle', 'myip', 'benim-ip', 'admin', 'sudo', 'su', 'reload-profile'
        $terminalAst = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $script:repoRoot 'assets\KaanProfile.ps1'), [ref]$null, [ref]$null)
        foreach ($name in $script:terminalNames) {
            $definition = $terminalAst.Find({
                param($node)
                $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq "global:$name"
            }, $true)
            if (-not $definition) { throw "KaanProfile.ps1 does not define global:$name" }
            . ([scriptblock]::Create($definition.Extent.Text))
        }

        # PSReadLine is not loaded in a test host; these stand in for its two commands
        function global:Set-PSReadLineOption {
            param(
                $EditMode,
                $BellStyle,
                $PredictionSource,
                $PredictionViewStyle,
                $HistoryNoDuplicates,
                $HistorySearchCursorMovesToEnd,
                $MaximumHistoryCount,
                $AddToHistoryHandler
            )
            $null = $EditMode, $BellStyle, $PredictionSource, $PredictionViewStyle, $HistoryNoDuplicates, $HistorySearchCursorMovesToEnd, $MaximumHistoryCount, $AddToHistoryHandler
        }
        function global:Set-PSReadLineKeyHandler { param($Key, $Chord, $Function) $null = $Key, $Chord, $Function }
    }

    AfterAll {
        foreach ($name in $script:terminalNames + @('Set-PSReadLineOption', 'Set-PSReadLineKeyHandler')) {
            Remove-Item -LiteralPath "function:global:$name" -ErrorAction SilentlyContinue
        }
    }

    It "defines the shortcut names that point at existing commands" {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $script:repoRoot 'assets\KaanProfile.ps1'), [ref]$null, [ref]$null)
        foreach ($name in 'ports', 'acik-portlar', 'portlar', 'dns-temizle', 'benim-ip', 'su', 'sudo', 'la') {
            $ast.Find({
                param($node)
                $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq "global:$name"
            }, $true) | Should -Not -BeNullOrEmpty -Because "global:$name must be defined"
        }
    }

    Context "Initialize-KaanProfileReadLine" {
        BeforeEach {
            Mock Set-PSReadLineOption { }
            Mock Set-PSReadLineKeyHandler { }
        }

        It "still applies the editing mode and key bindings on PSReadLine 2.0, which has no predictions" {
            Initialize-KaanProfileReadLine -Module ([pscustomobject]@{ Version = [version]'2.0.0' })

            Should -Invoke Set-PSReadLineOption -Times 1 -Exactly -ParameterFilter { $EditMode -eq 'Windows' -and $BellStyle -eq 'None' -and $HistoryNoDuplicates -eq $true -and $MaximumHistoryCount -eq 10000 }
            Should -Invoke Set-PSReadLineOption -Times 1 -Exactly -ParameterFilter { $null -ne $AddToHistoryHandler }
            Should -Invoke Set-PSReadLineOption -Times 0 -Exactly -ParameterFilter { $null -ne $PredictionSource }
            Should -Invoke Set-PSReadLineKeyHandler -Times 1 -Exactly -ParameterFilter { $Chord -eq 'Ctrl+Spacebar' -and $Function -eq 'MenuComplete' }
            Should -Invoke Set-PSReadLineKeyHandler -Times 1 -Exactly -ParameterFilter { $Key -eq 'UpArrow' -and $Function -eq 'HistorySearchBackward' }
            Should -Invoke Set-PSReadLineKeyHandler -Times 1 -Exactly -ParameterFilter { $Key -eq 'DownArrow' -and $Function -eq 'HistorySearchForward' }
            Should -Invoke Set-PSReadLineKeyHandler -Times 1 -Exactly -ParameterFilter { $Key -eq 'Tab' -and $Function -eq 'MenuComplete' }
            Should -Invoke Set-PSReadLineKeyHandler -Times 1 -Exactly -ParameterFilter { $Chord -eq 'Alt+LeftArrow' -and $Function -eq 'BackwardWord' }
            Should -Invoke Set-PSReadLineKeyHandler -Times 1 -Exactly -ParameterFilter { $Chord -eq 'Alt+RightArrow' -and $Function -eq 'NextWord' }
            Should -Invoke Set-PSReadLineKeyHandler -Times 1 -Exactly -ParameterFilter { $Chord -eq 'Ctrl+Backspace' -and $Function -eq 'BackwardKillWord' }
            Should -Invoke Set-PSReadLineKeyHandler -Times 0 -Exactly -ParameterFilter { $Key -eq 'F2' }
        }

        It "turns on inline predictions, with plugins only where PowerShell and PSReadLine support them" {
            Initialize-KaanProfileReadLine -Module ([pscustomobject]@{ Version = [version]'2.3.5' })

            $version = $PSVersionTable.PSVersion
            $expected = if ($version.Major -gt 7 -or ($version.Major -eq 7 -and $version.Minor -ge 2)) { 'HistoryAndPlugin' } else { 'History' }
            Should -Invoke Set-PSReadLineOption -Times 1 -Exactly -ParameterFilter { $PredictionSource -eq $expected -and $PredictionViewStyle -eq 'InlineView' }
        }

        It "keeps the key bindings when the prediction setting is refused and enables F2 on 2.2+" {
            Mock Set-PSReadLineOption { throw "not supported" } -ParameterFilter { $null -ne $PredictionSource }

            { Initialize-KaanProfileReadLine -Module ([pscustomobject]@{ Version = [version]'2.2.6' }) } | Should -Not -Throw

            Should -Invoke Set-PSReadLineKeyHandler -Times 9 -Exactly
            Should -Invoke Set-PSReadLineKeyHandler -Times 1 -Exactly -ParameterFilter { $Key -eq 'F2' -and $Function -eq 'SwitchPredictionView' }
        }

        It "blocks secrets and blank lines in -AddToHistoryHandler while allowing normal commands" {
            $script:capturedHandler = $null
            Mock Set-PSReadLineOption {
                param($AddToHistoryHandler)
                if ($null -ne $AddToHistoryHandler) { $script:capturedHandler = $AddToHistoryHandler }
            } -ParameterFilter { $null -ne $AddToHistoryHandler }

            Initialize-KaanProfileReadLine -Module ([pscustomobject]@{ Version = [version]'2.2.6' })

            $script:capturedHandler | Should -Not -BeNullOrEmpty
            (& $script:capturedHandler 'git status -sb') | Should -BeTrue
            (& $script:capturedHandler '   ') | Should -BeFalse
            (& $script:capturedHandler '$t = "ghp_1234567890123456789012345"') | Should -BeFalse
            (& $script:capturedHandler 'password=supersecret') | Should -BeFalse
            (& $script:capturedHandler 'ConvertTo-SecureString "abc" -AsPlainText') | Should -BeFalse
        }
    }

    Context "touch" {
        It "creates new files, a name with brackets included, from a comma list or separate words" {
            $folder = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
            $null = New-Item -ItemType Directory -Path $folder

            touch (Join-Path $folder 'a[1].txt'), (Join-Path $folder 'b.txt')
            touch (Join-Path $folder 'c.txt') (Join-Path $folder 'd.txt')

            @(Get-ChildItem -LiteralPath $folder -Name | Sort-Object) | Should -Be @('a[1].txt', 'b.txt', 'c.txt', 'd.txt')
        }

        It "updates the modification time of an existing file and keeps its content" {
            $file = Join-Path $TestDrive 'existing.txt'
            Set-Content -LiteralPath $file -Value 'keep'
            (Get-Item -LiteralPath $file).LastWriteTime = [datetime]'2020-01-01'

            touch $file

            (Get-Item -LiteralPath $file).LastWriteTime | Should -BeGreaterThan ([datetime]'2025-01-01')
            Get-Content -LiteralPath $file | Should -Be 'keep'
        }
        It "refuses to create anything outside the file system" {
            Mock Write-Warning { }

            Push-Location -LiteralPath 'Variable:\'
            try { touch 'kaan-touch-test.txt' } finally { Pop-Location }

            Should -Invoke Write-Warning -Times 1 -Exactly -ParameterFilter { "$Message".Contains('yalniz dosya sisteminde') }
        }
    }

    Context "grep" {
        It "filters piped text case-sensitively, like grep, and -i ignores case" {
            @('alpha', 'Beta', 'gamma' | grep 'B' | ForEach-Object { $_.Line }) | Should -Be @('Beta')
            @('alpha', 'Beta', 'gamma' | grep -i 'b' | ForEach-Object { $_.Line }) | Should -Be @('Beta')
            @('alpha', 'Beta', 'gamma' | grep -v 'a' | ForEach-Object { $_.Line }) | Should -BeNullOrEmpty
        }

        It "searches every file of a comma list" {
            $first = Join-Path $TestDrive 'one.txt'
            $second = Join-Path $TestDrive 'two.txt'
            Set-Content -LiteralPath $first -Value 'needle here'
            Set-Content -LiteralPath $second -Value 'needle there'

            @(grep needle $first, $second | ForEach-Object { $_.Filename } | Sort-Object) | Should -Be @('one.txt', 'two.txt')
        }

        It "finds a capital I with -i on Turkish Windows and leaves the culture as it was" {
            $saved = [System.Threading.Thread]::CurrentThread.CurrentCulture
            try {
                [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo('tr-TR')

                @('INFO ready', 'debug' | grep -i 'info' | ForEach-Object { $_.Line }) | Should -Be @('INFO ready')
                [System.Threading.Thread]::CurrentThread.CurrentCulture.Name | Should -Be 'tr-TR'
            } finally {
                [System.Threading.Thread]::CurrentThread.CurrentCulture = $saved
            }
        }

        It "explains its use instead of waiting when there is nothing to search" {
            Mock Write-Warning { }

            grep needle

            Should -Invoke Write-Warning -Times 1 -Exactly
        }
    }

    Context "which" {
        It "names a cmdlet's module and follows an alias" {
            $cmdlet = which Get-ChildItem
            $cmdlet.Tur | Should -Be 'Cmdlet'
            $cmdlet.Konum | Should -Be 'Microsoft.PowerShell.Management'

            (which gci).Konum | Should -Be '-> Get-ChildItem'
        }

        It "warns about a command that does not exist" {
            Mock Write-Warning { }

            which kaan-no-such-command-xyz | Should -BeNullOrEmpty

            Should -Invoke Write-Warning -Times 1 -Exactly
        }
    }

    Context "ll and la" {
        BeforeAll {
            $script:listFolder = Join-Path $TestDrive 'listing'
            $null = New-Item -ItemType Directory -Path (Join-Path $script:listFolder 'sub') -Force
            Set-Content -LiteralPath (Join-Path $script:listFolder 'visible.txt') -Value 'x'
            $hidden = New-Item -ItemType File -Path (Join-Path $script:listFolder 'hidden.txt')
            $hidden.Attributes = 'Hidden'
        }

        It "lists folders and files but leaves hidden items to la" {
            $script:printed = [System.Collections.Generic.List[string]]::new()
            Mock Write-Host { $script:printed.Add([string]$Object) }

            ll $script:listFolder
            $script:printed -join "`n" | Should -Match 'visible\.txt'
            $script:printed -join "`n" | Should -Not -Match 'hidden\.txt'
            $script:printed[-1] | Should -Match '^\s+1 dizin, 1 dosya'

            $script:printed.Clear()
            la $script:listFolder
            $script:printed -join "`n" | Should -Match 'hidden\.txt'
            $script:printed[-1] | Should -Match '^\s+1 dizin, 2 dosya'
        }
    }

    Context "uptime" {
        It "shows how long the system has been up from the last boot" {
            $script:printed = [System.Collections.Generic.List[string]]::new()
            Mock Write-Host { $script:printed.Add([string]$Object) }
            Mock Get-CimInstance { [pscustomobject]@{ LastBootUpTime = (Get-Date).AddDays(-2).AddHours(-3).AddMinutes(-1) } }

            & (Get-Command -Name 'uptime' -CommandType Function)

            ($script:printed -join "`n") | Should -Match 'Sistem acik\s+: 2 gun 03 sa'
            ($script:printed -join "`n") | Should -Match 'Bu terminal'
        }
    }

    Context "flushdns" {
        It "falls back to ipconfig /flushdns when Clear-DnsClientCache is refused" {
            Mock Clear-DnsClientCache { throw "Access denied" }
            Mock Write-Host { }
            $script:ipconfigArguments = $null
            function ipconfig.exe { $script:ipconfigArguments = $args -join ' '; $global:LASTEXITCODE = 0 }

            flushdns

            $script:ipconfigArguments | Should -Be '/flushdns'
            Should -Invoke Write-Host -Times 1 -Exactly -ParameterFilter { "$Object".Contains('ipconfig') }
        }
    }

    Context "myip" {
        It "lists the usable local IPv4 addresses, marks the default route and still reads the WAN address" {
            $script:printed = [System.Collections.Generic.List[string]]::new()
            Mock Write-Host { $script:printed.Add([string]$Object) }
            Mock Get-NetRoute { [pscustomobject]@{ InterfaceIndex = 7 } }
            Mock Get-NetIPAddress {
                [pscustomobject]@{ IPAddress = '127.0.0.1'; PrefixLength = 8; InterfaceAlias = 'Loopback'; InterfaceIndex = 1; AddressState = 'Preferred' }
                [pscustomobject]@{ IPAddress = '169.254.10.20'; PrefixLength = 16; InterfaceAlias = 'Bluetooth'; InterfaceIndex = 9; AddressState = 'Preferred' }
                [pscustomobject]@{ IPAddress = '172.20.0.1'; PrefixLength = 20; InterfaceAlias = 'vEthernet'; InterfaceIndex = 12; AddressState = 'Preferred' }
                [pscustomobject]@{ IPAddress = '192.168.1.10'; PrefixLength = 24; InterfaceAlias = 'Ethernet'; InterfaceIndex = 7; AddressState = 'Preferred' }
            }
            Mock Invoke-RestMethod { [pscustomobject]@{ ip = '203.0.113.5'; city = 'Istanbul'; org = 'AS0 Test' } }

            myip

            $text = $script:printed -join "`n"
            $script:printed[0] | Should -Match '192\.168\.1\.10/24\s+Ethernet\s+\(varsayilan\)'
            $text | Should -Match '(?m)172\.20\.0\.1/20\s+vEthernet$' -Because 'an adapter without the default route is listed unmarked'
            $text | Should -Not -Match '127\.0\.0\.1|169\.254\.'
            $text | Should -Match '203\.0\.113\.5'
        }
    }

    Context "admin" {
        BeforeEach {
            $script:started = $null
            Mock Start-Process { $script:started = [pscustomobject]@{ FilePath = $FilePath; Verb = $Verb; ArgumentList = @($ArgumentList) } }
        }

        It "reopens the running shell elevated in the same folder, passing the folder as an encoded command" {
            $folder = Join-Path $TestDrive "Kaan's `$proje"
            $null = New-Item -ItemType Directory -Path $folder -Force
            Mock Get-Process { [pscustomobject]@{ Path = 'C:\Program Files\PowerShell\7\pwsh.exe' } } -ParameterFilter { $Id -eq $PID }

            Push-Location -LiteralPath $folder
            try { admin } finally { Pop-Location }

            $script:started.FilePath | Should -Be 'C:\Program Files\PowerShell\7\pwsh.exe'
            $script:started.Verb | Should -Be 'RunAs'
            $script:started.ArgumentList[0..1] | Should -Be @('-NoExit', '-EncodedCommand')
            $decoded = [System.Text.Encoding]::Unicode.GetString([Convert]::FromBase64String($script:started.ArgumentList[2]))
            $decoded | Should -Be ("Set-Location -LiteralPath '{0}'" -f $folder.Replace("'", "''"))
        }

        It "uses this version's own shell when the host cannot take -NoExit, such as the ISE" {
            Mock Get-Process { [pscustomobject]@{ Path = 'C:\Windows\System32\WindowsPowerShell\v1.0\powershell_ise.exe' } } -ParameterFilter { $Id -eq $PID }

            admin

            $expected = if ($PSVersionTable.PSEdition -eq 'Core') { Join-Path $PSHOME 'pwsh.exe' } else { Join-Path $PSHOME 'powershell.exe' }
            $script:started.FilePath | Should -Be $expected
        }

        It "warns instead of throwing when the UAC prompt is declined" {
            Mock Get-Process { [pscustomobject]@{ Path = 'C:\Program Files\PowerShell\7\pwsh.exe' } } -ParameterFilter { $Id -eq $PID }
            Mock Start-Process { throw "The operation was canceled by the user." }
            Mock Write-Warning { }

            { admin } | Should -Not -Throw

            Should -Invoke Write-Warning -Times 1 -Exactly
        }
    }

    Context "reload-profile" {
        It "reloads every profile file the shell reads at start-up, in that order, and skips missing ones" {
            $allHosts = Join-Path $TestDrive 'profile.ps1'
            $currentHost = Join-Path $TestDrive 'Microsoft.PowerShell_profile.ps1'
            Set-Content -LiteralPath $allHosts -Value '$global:KaanReloadOrder += @("allhosts")'
            Set-Content -LiteralPath $currentHost -Value '$global:KaanReloadOrder += @("currenthost"); $global:KaanProfileLoaded = $true'
            Set-Variable -Name PROFILE -Value ([pscustomobject]@{
                AllUsersAllHosts       = Join-Path $TestDrive 'missing-allusers.ps1'
                AllUsersCurrentHost    = $null
                CurrentUserAllHosts    = $allHosts
                CurrentUserCurrentHost = $currentHost
            })
            $null = Get-Variable -Name PROFILE -ValueOnly
            Set-Variable -Name 'KaanReloadOrder' -Scope Global -Value (@())
            Mock Write-Host { }

            try {
                reload-profile

                (Get-Variable -Name 'KaanReloadOrder' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) | Should -Be @('allhosts', 'currenthost')
                (Get-Variable -Name 'KaanProfileLoaded' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) | Should -BeTrue
                Should -Invoke Write-Host -Times 1 -Exactly -ParameterFilter { "$Object".Contains('[OK]') -and "$Object".Contains('2 dosya') }
            } finally {
                Remove-Variable -Name KaanReloadOrder, KaanProfileLoaded -Scope Global -ErrorAction SilentlyContinue
            }
        }

        It "keeps loading the next profile file when one of them fails, as the shell does at start-up" {
            $broken = Join-Path $TestDrive 'broken-profile.ps1'
            $current = Join-Path $TestDrive 'kaan-profile.ps1'
            Set-Content -LiteralPath $broken -Value 'throw "broken profile"'
            Set-Content -LiteralPath $current -Value '$global:KaanProfileLoaded = $true'
            Set-Variable -Name PROFILE -Value ([pscustomobject]@{ AllUsersAllHosts = $null; AllUsersCurrentHost = $null; CurrentUserAllHosts = $broken; CurrentUserCurrentHost = $current })
            $null = Get-Variable -Name PROFILE -ValueOnly
            Mock Write-Warning { }
            Mock Write-Host { }

            try {
                reload-profile

                Should -Invoke Write-Warning -Times 1 -Exactly -ParameterFilter { "$Message".Contains('broken profile') }
                (Get-Variable -Name 'KaanProfileLoaded' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) | Should -BeTrue
            } finally {
                Remove-Variable -Name KaanProfileLoaded -Scope Global -ErrorAction SilentlyContinue
            }
        }

        It "says so when none of the profile files loads this profile" {
            $other = Join-Path $TestDrive 'other-profile.ps1'
            Set-Content -LiteralPath $other -Value '$null = 1'
            Set-Variable -Name PROFILE -Value ([pscustomobject]@{ AllUsersAllHosts = $null; AllUsersCurrentHost = $null; CurrentUserAllHosts = $null; CurrentUserCurrentHost = $other })
            $null = Get-Variable -Name PROFILE -ValueOnly
            Mock Write-Host { }

            try {
                reload-profile

                Should -Invoke Write-Host -Times 1 -Exactly -ParameterFilter { "$Object".Contains('hicbiri KaanProfile') }
                (Get-Variable -Name 'KaanProfileLoaded' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) | Should -BeTrue
            } finally {
                Remove-Variable -Name KaanProfileLoaded -Scope Global -ErrorAction SilentlyContinue
            }
        }
    }
}

Describe "KaanProfile JSON and Python tools" {
    BeforeAll {
        $script:jsonNames = 'Invoke-KaanProfileJsonPython', 'jsonmin', 'jsonschema', 'fastjson'
        $script:jsonAst = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $script:repoRoot 'assets\KaanProfile.ps1'), [ref]$null, [ref]$null)
        foreach ($name in $script:jsonNames) {
            $definition = $script:jsonAst.Find({
                param($node)
                $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq "global:$name"
            }, $true)
            if (-not $definition) { throw "KaanProfile.ps1 does not define global:$name" }
            . ([scriptblock]::Create($definition.Extent.Text))
        }

        $script:sample = Join-Path $TestDrive 'veri dosyasi.json'
        [System.IO.File]::WriteAllText($script:sample, '[{"b": 1, "a": "x"}, {"c": 2}]', [System.Text.UTF8Encoding]::new($false))
        $script:python = Get-Command -Name python.exe -CommandType Application -ErrorAction SilentlyContinue |
            Where-Object { $_.Source -notlike '*\WindowsApps\*' } | Select-Object -First 1
        $script:jq = Get-Command -Name jq.exe -CommandType Application -ErrorAction SilentlyContinue
    }

    AfterAll {
        foreach ($name in $script:jsonNames) { Remove-Item -LiteralPath "function:global:$name" -ErrorAction SilentlyContinue }
    }

    It "passes Python code without double quotes, which Windows PowerShell 5.1 would break on the command line" {
        $helper = $script:jsonAst.Find({
            param($node)
            $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'global:Invoke-KaanProfileJsonPython'
        }, $true)
        $pythonLines = @($helper.Extent.Text -split "`r?`n" | Where-Object { $_ -match "^\s+'" })
        $pythonLines.Count | Should -BeGreaterThan 5
        $pythonLines | Where-Object { $_.Contains('"') } | Should -BeNullOrEmpty
    }

    Context "without jq" {
        BeforeEach {
            Mock Get-Command { $null } -ParameterFilter { $Name -eq 'jq.exe' }
        }

        It "minifies and lists the sorted keys through Python, with a space in the path" {
            if (-not $script:python) { Set-ItResult -Skipped -Because 'Python is not installed'; return }

            jsonmin $script:sample | Should -Be '[{"b":1,"a":"x"},{"c":2}]'
            jsonschema $script:sample | Should -Be '["a","b"]'
        }

        It "says a query needs jq and shows the whole file as indented JSON" {
            if (-not $script:python) { Set-ItResult -Skipped -Because 'Python is not installed'; return }
            Mock Write-Warning { }

            $output = (fastjson $script:sample '.[0].a') -join "`n"

            Should -Invoke Write-Warning -Times 1 -Exactly
            $output | Should -Match '"c": 2'
        }

        It "reports a missing file instead of starting Python" {
            Mock Write-Error { }

            jsonmin (Join-Path $TestDrive 'yok.json')

            Should -Invoke Write-Error -Times 1 -Exactly
        }
    }

    It "lists the keys through jq with a filter that has no double quotes" {
        if (-not $script:jq) { Set-ItResult -Skipped -Because 'jq is not installed'; return }

        jsonschema $script:sample | Should -Be '["a","b"]'
    }
}
