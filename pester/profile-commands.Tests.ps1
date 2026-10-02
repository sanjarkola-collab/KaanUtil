#===========================================================================
# Tests - KaanProfile shortcuts that call KaanUtil functions load them on demand
#===========================================================================
# The profile is copied on its own as profile.ps1, so New-KaanSystemSnapshot and the other
# KaanUtil functions do not exist in that shell. Only the profile functions under test are
# lifted out of the AST: dot-sourcing the whole profile would reconfigure this shell.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    $script:profileNames = 'Write-KaanProfileTrace', 'Get-KaanProfileRoot', 'Import-KaanProfileFunction', 'Test-KaanProfileElevated', 'snapshot', 'dpi-durum', 'dpi-baslat', 'telemetri-kapat', 'browser-geri-al', 'canary-koru', 'canary-geri-al', 'vpn-guard-baslat', 'vpn-guard-kapat', 'recall-koru', 'recall-geri-al', 'msi-ayarla', 'msi-geri-al', 'gecikme-optimize', 'gecikme-geri-al', 'ransom-geri-al', 'lolbas-koru', 'lolbas-geri-al'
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
}

Describe "Import-KaanProfileFunction" {
    BeforeEach {
        $script:savedEnv = @{ KAANUTIL_HOME = $env:KAANUTIL_HOME; USERPROFILE = $env:USERPROFILE; LOCALAPPDATA = $env:LOCALAPPDATA }
        Get-Module -Name 'KaanUtil.*' | Remove-Module -Force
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
    }
}

Describe "KaanProfile Network and Driver Commands" {
    It "defines speedtest, speedtest-cli, hiz-capraz, hiz, bufferbloat, fast, waveform, tracerate, and pongspeedtest in KaanProfile.ps1" {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $script:repoRoot 'assets\KaanProfile.ps1'), [ref]$null, [ref]$null)
        $expected = @('speedtest', 'speedtest-cli', 'hiz-capraz', 'hiz', 'bufferbloat', 'fast', 'waveform', 'waveform-cli', 'waveform-test', 'tracerate', 'trace-rate', 'pongspeedtest', 'driverguncelle', 'driver-eksik', 'driver-liste', 'drivermanager', 'driver-manager')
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
    }
}
