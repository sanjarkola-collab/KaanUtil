#===========================================================================
# Tests - Invoke-KaanStealerHunter process and staging rules
#===========================================================================
# Read-only by design; processes, signatures and the registry are stubbed.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanStealerHunter.ps1")
    function Write-KaanUiLog { param($Level, $Component, $Message) }

    $script:appData = [Environment]::GetFolderPath('ApplicationData')
    $script:localAppData = [Environment]::GetFolderPath('LocalApplicationData')
    $script:programFiles = $env:ProgramFiles
    $script:windowsTemp = Join-Path $env:SystemRoot 'Temp'

    function script:New-TestProcess {
        param([string]$Name, [string]$Path, [int]$ProcessId = 100)
        [pscustomobject]@{ Name = $Name; ExecutablePath = $Path; ProcessId = $ProcessId; CommandLine = $null }
    }
}

Describe "Invoke-KaanStealerHunter process scan" {
    BeforeEach {
        $script:processes = @()
        $script:signatures = @{}
        Mock Get-CimInstance { $script:processes } -ParameterFilter { $ClassName -eq 'Win32_Process' }
        Mock Get-AuthenticodeSignature { [pscustomobject]@{ Status = $script:signatures[$LiteralPath] } }
        Mock Test-Path { $false } -ParameterFilter { $LiteralPath -like '*canary*' -or $LiteralPath -like 'HK*' }
    }

    It "reports an unsigned program under AppData and ignores a signed one" {
        $bad = Join-Path $script:appData 'x9f3\updater.exe'
        $good = Join-Path $script:localAppData 'Discord\app-1.0\Discord.exe'
        $script:processes = @((New-TestProcess 'updater.exe' $bad), (New-TestProcess 'Discord.exe' $good))
        $script:signatures[$bad] = 'NotSigned'
        $script:signatures[$good] = 'Valid'

        $paths = @(Invoke-KaanStealerHunter | Where-Object Category -eq 'Supheli Bellek Sureci' | ForEach-Object Path)

        $paths | Should -Contain $bad
        $paths | Should -Not -Contain $good
    }

    It "treats a broken signature under ProgramData as suspicious" {
        $tampered = Join-Path ([Environment]::GetFolderPath('CommonApplicationData')) 'svc\host.exe'
        $script:processes = @(New-TestProcess 'host.exe' $tampered)
        $script:signatures[$tampered] = 'HashMismatch'

        @(Invoke-KaanStealerHunter | ForEach-Object Path) | Should -Contain $tampered
    }

    It "reports anything running from Windows\Temp, which is not a legitimate root" {
        $dropper = Join-Path $script:windowsTemp 'a.exe'
        $script:processes = @(New-TestProcess 'a.exe' $dropper)
        $script:signatures[$dropper] = 'Valid'

        @(Invoke-KaanStealerHunter | ForEach-Object Path) | Should -Contain $dropper
    }

    It "leaves Program Files alone and lists a multi-process program once" {
        $installed = Join-Path $script:programFiles 'App\app.exe'
        $bad = Join-Path $script:appData 'q\s.exe'
        $script:processes = @((New-TestProcess 'app.exe' $installed), (New-TestProcess 's.exe' $bad 1), (New-TestProcess 's.exe' $bad 2))
        $script:signatures[$bad] = 'NotSigned'

        $found = @(Invoke-KaanStealerHunter | Where-Object Category -eq 'Supheli Bellek Sureci')

        $found.Count | Should -Be 1
        $found[0].Path | Should -Be $bad
    }
}

Describe "Invoke-KaanStealerHunter staging files" {
    BeforeEach {
        $script:temp = Join-Path $TestDrive ([guid]::NewGuid())
        $null = New-Item -ItemType Directory -Path $script:temp
        $script:previousTemp = $env:TEMP
        $env:TEMP = $script:temp
        Mock Get-CimInstance { @() } -ParameterFilter { $ClassName -eq 'Win32_Process' }
    }

    AfterEach { $env:TEMP = $script:previousTemp }

    It "ignores an empty staging folder an installer left behind" {
        $null = New-Item -ItemType Directory -Path (Join-Path $script:temp 'Steam')

        @(Invoke-KaanStealerHunter | Where-Object Category -eq 'Stealer Staging Dosyasi').Count | Should -Be 0
    }

    It "reports a staging folder that holds data" {
        $folder = Join-Path $script:temp 'wallets'
        $null = New-Item -ItemType Directory -Path $folder
        Set-Content -LiteralPath (Join-Path $folder 'w.dat') -Value 'x'

        @(Invoke-KaanStealerHunter | Where-Object Category -eq 'Stealer Staging Dosyasi' | ForEach-Object Target) | Should -Contain 'wallets'
    }
}
