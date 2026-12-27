#===========================================================================
# Tests - Reset-KaanPagefile restores what Set-KaanPagefile saved
#===========================================================================
# CIM is stubbed; the backup file lives under TestDrive.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Reset-KaanPagefile.ps1")
    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
}

Describe "Reset-KaanPagefile" {
    BeforeEach {
        $script:sync = [hashtable]::Synchronized(@{ winutildir = (Join-Path $TestDrive ([guid]::NewGuid())) })
        $script:backupDir = Join-Path $script:sync.winutildir "backups"
        $null = New-Item -ItemType Directory -Path $script:backupDir -Force
        $script:stateFile = Join-Path $script:backupDir "Pagefile_original.json"

        $script:computer = [pscustomobject]@{ AutomaticManagedPagefile = $false }
        $script:created = [System.Collections.Generic.List[hashtable]]::new()
        Mock Get-CimInstance { $script:computer } -ParameterFilter { $ClassName -eq 'Win32_ComputerSystem' }
        Mock Get-CimInstance { [pscustomobject]@{ Name = 'C:\pagefile.sys'; InitialSize = 16384; MaximumSize = 16384 } } -ParameterFilter { $ClassName -eq 'Win32_PageFileSetting' }
        Mock Remove-CimInstance { } -RemoveParameterType InputObject
        Mock Set-CimInstance { } -RemoveParameterType InputObject
        Mock New-CimInstance { $script:created.Add($Property) }
    }

    It "puts back a hand-set page file with its old name and sizes" {
        @{ AutomaticManagedPagefile = $false; OriginalPageFiles = @(@{ Name = 'D:\pagefile.sys'; InitialSize = 4096; MaximumSize = 8192 }) } |
            ConvertTo-Json -Depth 3 | Set-Content -LiteralPath $script:stateFile -Encoding UTF8

        Reset-KaanPagefile | Should -BeTrue

        Should -Invoke Remove-CimInstance -Times 1 -Exactly
        $script:created.Count | Should -Be 1
        $script:created[0].Name | Should -Be 'D:\pagefile.sys'
        $script:created[0].InitialSize | Should -Be 4096
        $script:created[0].MaximumSize | Should -Be 8192
        $script:computer.AutomaticManagedPagefile | Should -BeFalse
        Test-Path -LiteralPath $script:stateFile | Should -BeFalse
    }

    It "turns automatic management back on when that was the original state" {
        @{ AutomaticManagedPagefile = $true; OriginalPageFiles = @() } | ConvertTo-Json -Depth 3 | Set-Content -LiteralPath $script:stateFile -Encoding UTF8

        Reset-KaanPagefile | Should -BeTrue

        $script:computer.AutomaticManagedPagefile | Should -BeTrue
        Should -Invoke New-CimInstance -Times 0 -Exactly
        Test-Path -LiteralPath $script:stateFile | Should -BeFalse
    }

    # Automatic management off and no page file: falling back to automatic management would
    # create a page file the machine never had
    It "keeps automatic management off and creates no page file when there was none" {
        $script:computer.AutomaticManagedPagefile = $true
        @{ AutomaticManagedPagefile = $false; OriginalPageFiles = @() } | ConvertTo-Json -Depth 3 | Set-Content -LiteralPath $script:stateFile -Encoding UTF8

        Reset-KaanPagefile | Should -BeTrue

        $script:computer.AutomaticManagedPagefile | Should -BeFalse
        Should -Invoke Remove-CimInstance -Times 1 -Exactly
        Should -Invoke New-CimInstance -Times 0 -Exactly
        Test-Path -LiteralPath $script:stateFile | Should -BeFalse
    }

    It "falls back to automatic management without a backup" {
        Reset-KaanPagefile | Should -BeTrue

        $script:computer.AutomaticManagedPagefile | Should -BeTrue
        Should -Invoke New-CimInstance -Times 0 -Exactly
    }

    It "changes nothing in DryRun" {
        Reset-KaanPagefile -DryRun | Should -BeTrue

        Should -Invoke Get-CimInstance -Times 0 -Exactly
        Should -Invoke Set-CimInstance -Times 0 -Exactly
        Should -Invoke Remove-CimInstance -Times 0 -Exactly
    }
}
