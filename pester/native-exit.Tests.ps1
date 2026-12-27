#===========================================================================
# Tests - a config script whose native command fails is reported as failed
#===========================================================================
# The scripts run cmd.exe /c exit N, which changes nothing.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\private\Invoke-KaanTweakScript.ps1")
    . (Join-Path $script:repoRoot "functions\private\Invoke-WinUtilScript.ps1")
    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    function Write-WinUtilLog { param($Message, $Level, $Component) $null = $Message, $Level, $Component  }
    $script:previousSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
}

AfterAll { Set-Variable -Name 'sync' -Scope Global -Value ($script:previousSync) }

Describe "Invoke-KaanTweakScript exit codes" {
    BeforeEach {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false }))
        Mock Write-KaanUiLog { }
    }

    It "fails a script whose native command exits with <Code>" -TestCases @(@{ Code = 5 }, @{ Code = 1 }) {
        Invoke-KaanTweakScript -ScriptText "cmd.exe /c exit $Code" -Name 'Test' | Should -BeFalse
        Should -Invoke Write-KaanUiLog -ParameterFilter { $Level -eq 'ERROR' -and $Message -like "*$Code*" }
    }

    It "passes a script whose native command exits with <Code>" -TestCases @(
        @{ Code = 0 }
        @{ Code = -1978335135 }   # winget: already installed
        @{ Code = -1978335189 }   # winget: no applicable upgrade
    ) {
        Invoke-KaanTweakScript -ScriptText "cmd.exe /c exit $Code" -Name 'Test' | Should -BeTrue
    }

    It "does not carry an earlier command's exit code into a script without native commands" {
        cmd.exe /c exit 7
        Invoke-KaanTweakScript -ScriptText '$null = 1' -Name 'Test' | Should -BeTrue
    }
}

Describe "Invoke-WinUtilScript exit codes" {
    BeforeEach {
        Mock Write-Host { }
        Mock Write-WinUtilLog { }
    }

    It "logs an error, not completion, when the native command fails" {
        Invoke-WinUtilScript -Name 'Test' -scriptblock ([scriptblock]::Create('cmd.exe /c exit 3'))

        Should -Invoke Write-WinUtilLog -Times 1 -Exactly -ParameterFilter { $Level -eq 'ERROR' -and $Message -like '*exit code 3*' }
        Should -Invoke Write-WinUtilLog -Times 0 -Exactly -ParameterFilter { $Message -like 'Completed script*' }
    }

    It "logs completion when it exits with 0" {
        Invoke-WinUtilScript -Name 'Test' -scriptblock ([scriptblock]::Create('cmd.exe /c exit 0'))

        Should -Invoke Write-WinUtilLog -Times 1 -Exactly -ParameterFilter { $Message -like 'Completed script*' }
    }
}
