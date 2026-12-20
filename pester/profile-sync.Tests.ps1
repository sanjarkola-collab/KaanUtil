#===========================================================================
# Tests - Embedded KaanProfile Hygiene & Optional arsenik-cli Parity Audit
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
    $script:syncTool = Join-Path $script:repoRoot 'tools\Test-KaanProfileSync.ps1'
}

Describe 'Test-KaanProfileSync' {
    It 'validates assets\KaanProfile.ps1 hygiene with zero errors' {
        $res = & $script:syncTool -Quiet
        $res.Passed | Should -BeTrue -Because ($res.Errors -join '; ')
        $res.HasBom | Should -BeTrue
        $res.HasBareLf | Should -BeFalse
        $res.AstErrorCount | Should -Be 0
        $res.TrRegexOffenders | Should -Be 0
        $res.SecretHits | Should -Be 0
    }

    It 'detects shared and missing commands against a mock external arsenik-cli directory' {
        $mockRoot = Join-Path $TestDrive 'mock-arsenik'
        $mockSub = Join-Path $mockRoot 'subsystems'
        $null = New-Item -ItemType Directory -Path $mockSub -Force
        $mockEmb = Join-Path $TestDrive 'mock-embedded.ps1'

        $utf8Bom = [System.Text.UTF8Encoding]::new($true)
        $embBody = "function global:yardim { 'help' }`r`nfunction global:guncelle { 'upd' }`r`n"
        $extBody = "function global:yardim { 'help' }`r`nfunction global:sistem-saglik { 'health' }`r`n"
        [System.IO.File]::WriteAllText($mockEmb, $embBody, $utf8Bom)
        [System.IO.File]::WriteAllText((Join-Path $mockSub 'system.ps1'), $extBody, $utf8Bom)

        $res = & $script:syncTool -EmbeddedProfilePath $mockEmb -ArsenikPath $mockRoot -Quiet
        $res.Passed | Should -BeTrue
        $res.ExternalChecked | Should -BeTrue
        $res.SyncedCommands | Should -Contain 'yardim'
        $res.MissingInEmbedded | Should -Contain 'sistem-saglik'
        $res.MissingInExternal | Should -Contain 'guncelle'
    }

    It 'emits valid JSON with -Json' {
        $raw = & $script:syncTool -Json
        $obj = $raw | ConvertFrom-Json
        $obj.Passed | Should -BeTrue
        $obj.AstErrorCount | Should -Be 0
    }
}
