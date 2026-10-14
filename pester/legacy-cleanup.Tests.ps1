#===========================================================================
# Tests - legacy cleanup counts an orphan service as removed only when sc.exe says so
#===========================================================================
# Services, adapters and sc.exe are stubbed. A function named sc.exe stands in front of the
# real one, so even code that resolves 'sc.exe' through PATH removes nothing here.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    # Undo records go through Test-KaanStateFileUsable and a hardened folder
    . (Join-Path $script:repoRoot "functions\private\Test-KaanStateFileUsable.ps1")
    function Test-KaanTrustedStateFile { param($Path) $true }
    function Set-KaanSecureDirectory { param($Path, $Component, [switch]$DryRun) $null = New-Item -ItemType Directory -Path $Path -Force; $true }
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanLegacyCleanup.ps1")
    function Write-KaanUiLog { param($Level, $Component, $Message) }
    function Set-KaanRegistry { param($Path, $Name, $Type, $Value, $Owner) $true }
    function Invoke-KaanNativeTool { param($FilePath, $Arguments, $Component, $What, [switch]$DryRun) }
    function sc.exe { $script:pathScCalls++ }
    $script:previousSync = $global:sync
}

AfterAll {
    $global:sync = $script:previousSync
    Remove-Item -LiteralPath 'function:sc.exe' -ErrorAction SilentlyContinue
}

Describe "Invoke-KaanLegacyCleanup orphan services" {
    BeforeEach {
        $global:sync = [hashtable]::Synchronized(@{ DryRun = $false })
        $script:pathScCalls = 0
        $script:statePath = Join-Path $TestDrive ([guid]::NewGuid().ToString('N') + '\legacy-cleanup.json')
        Mock Write-KaanUiLog { }
        Mock Get-ItemProperty { }
        Mock Get-NetAdapter { }
        Mock Get-CimInstance { [pscustomobject]@{ Name = 'GoodbyeDPI'; PathName = 'C:\KaanNoSuchDir\goodbyedpi.exe -5' } } -ParameterFilter { $Filter -eq "Name='GoodbyeDPI'" }
        Mock Get-CimInstance { } -ParameterFilter { $Filter -ne "Name='GoodbyeDPI'" }
    }

    It "does not count a refused deletion as removed" {
        Mock Invoke-KaanNativeTool { [pscustomobject]@{ Success = $false; ExitCode = 5 } }

        $result = Invoke-KaanLegacyCleanup -StatePath $script:statePath

        $result.Changed | Should -Be 0
        $result.Skipped | Should -Be 1
        Should -Invoke Write-KaanUiLog -Times 0 -Exactly -ParameterFilter { $Level -eq 'SUCCESS' -and $Message -like 'Yetim servis kaldirildi*' }
    }

    It "deletes through sc.exe in System32, not whatever PATH finds first" {
        Mock Invoke-KaanNativeTool { [pscustomobject]@{ Success = $true; ExitCode = 0 } }

        (Invoke-KaanLegacyCleanup -StatePath $script:statePath).Changed | Should -Be 1

        $script:pathScCalls | Should -Be 0
        Should -Invoke Invoke-KaanNativeTool -Times 1 -Exactly -ParameterFilter {
            $FilePath -eq (Join-Path $env:SystemRoot 'System32\sc.exe') -and ($Arguments -join ' ') -eq 'delete GoodbyeDPI'
        }
    }
}
