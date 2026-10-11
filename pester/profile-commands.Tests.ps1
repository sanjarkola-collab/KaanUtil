#===========================================================================
# Tests - KaanProfile shortcuts that call KaanUtil functions load them on demand
#===========================================================================
# The profile is copied on its own as profile.ps1, so New-KaanSystemSnapshot and the other
# KaanUtil functions do not exist in that shell. Only the profile functions under test are
# lifted out of the AST: dot-sourcing the whole profile would reconfigure this shell.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    $script:profileNames = 'Write-KaanProfileTrace', 'Get-KaanProfileShellFolder', 'Get-KaanProfileRoot', 'Import-KaanProfileFunction', 'Test-KaanProfileElevated', 'snapshot', 'dpi-durum', 'dpi-baslat', 'telemetri-kapat', 'browser-geri-al', 'canary-koru', 'canary-geri-al', 'vpn-guard-baslat', 'vpn-guard-kapat', 'recall-koru', 'recall-geri-al', 'msi-ayarla', 'msi-geri-al', 'gecikme-optimize', 'gecikme-geri-al', 'ransom-geri-al', 'lolbas-koru', 'lolbas-geri-al', 'yukselt', 'token-koru', 'token-geri-al', 'mmcss-ayar', 'mmcss-sifirla', 'driverguncelle'
    $global:KaanProfileTrace = [System.Collections.Generic.List[string]]::new()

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
            $principal | Add-Member -MemberType ScriptMethod -Name IsInRole -Value { param($Role) $false }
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
            $principal | Add-Member -MemberType ScriptMethod -Name IsInRole -Value { param($Role) $false }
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

        $global:KaanDriverStubCall.Keys | Should -Be @('DriversPath', 'Install', 'Offline')
        $global:KaanDriverStubCall.DriversPath | Should -Be 'X:\Surucu'
    }

    It "treats the retired -ListOnly as plan-only and never forwards it" {
        driverguncelle -ListOnly -Install -Advanced

        $global:KaanDriverStubCall.Keys | Should -Be @('Advanced')
    }

    It "says what is missing instead of failing when the script cannot be found" {
        Mock Get-KaanProfileRoot { $null }

        { driverguncelle -Install } | Should -Not -Throw

        $global:KaanDriverStubCall | Should -BeNullOrEmpty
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
