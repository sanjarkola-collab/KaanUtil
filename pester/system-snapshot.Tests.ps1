#===========================================================================
# Tests - New-KaanSystemSnapshot records the build version from $sync
#===========================================================================
# DryRun only: nothing is written, and the adapter, QoS and CIM reads are stubbed.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    function Write-KaanUiLog { param($Level, $Component, $Message) }

    # Rebuilt from its text like the interface and job runspaces do, so $PSScriptRoot is empty
    $source = Get-Content -LiteralPath (Join-Path $script:repoRoot "functions\public\New-KaanSystemSnapshot.ps1") -Raw
    . ([scriptblock]::Create($source))
    $script:previousSync = $global:sync
}

AfterAll { $global:sync = $script:previousSync }

Describe "New-KaanSystemSnapshot version" {
    BeforeEach {
        Mock Get-NetAdapter { }
        Mock Get-NetQosPolicy { }
        Mock Get-CimInstance { }
        Mock Write-Host { }
        $script:outPath = Join-Path $TestDrive ([guid]::NewGuid().ToString('N') + '.json')
    }

    It "takes the compiled version from `$sync.version" {
        $global:sync = [hashtable]::Synchronized(@{ DryRun = $true; version = '26.10.01' })

        $result = New-KaanSystemSnapshot -OutputPath $script:outPath

        $result.Snapshot.KaanUtilVersion | Should -Be '26.10.01'
        Test-Path -LiteralPath $script:outPath | Should -BeFalse
    }

    It "reports unknown for the uncompiled placeholder" {
        $global:sync = [hashtable]::Synchronized(@{ DryRun = $true; version = '#{replaceme}' })

        (New-KaanSystemSnapshot -OutputPath $script:outPath).Snapshot.KaanUtilVersion | Should -Be 'unknown'
    }
}
