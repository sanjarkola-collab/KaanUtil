#===========================================================================
# Tests - Set-KaanContextMenuTools: "Yonetici PowerShell ile Buradan Ac"
#===========================================================================
# Registry writes are recorded, not made. The command line Explorer would run is decoded and its
# script is run against a real folder whose name tries to break out of a quoted literal.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Set-KaanContextMenuTools.ps1")
    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message }

    function script:Get-KaanEncodedScript {
        param([string]$CommandLine)
        $match = [regex]::Match($CommandLine, '-EncodedCommand\s+(\S+)')
        $match.Success | Should -BeTrue -Because "the command is carried as -EncodedCommand"
        [Text.Encoding]::Unicode.GetString([Convert]::FromBase64String($match.Groups[1].Value))
    }
}

Describe "Set-KaanContextMenuTools admin PowerShell entry" {
    BeforeEach {
        $script:written = @{}
        Mock Test-Path { $true }
        Mock New-Item { }
        Mock Set-ItemProperty { $script:written["$LiteralPath|$Name"] = $Value }
    }

    It "puts no folder path on the command line" {
        Set-KaanContextMenuTools | Should -BeTrue

        $commandLine = $script:written['HKCU:\Software\Classes\Directory\Background\shell\KaanOpenPsAdmin\command|(Default)']
        $commandLine | Should -Not -BeNullOrEmpty
        $commandLine | Should -Not -Match '%[VvLl1]'
        $commandLine | Should -Match '^(?-i)powershell\.exe -NoProfile -WindowStyle Hidden -EncodedCommand [A-Za-z0-9+/=]+$'
        $script:written.ContainsKey('HKCU:\Software\Classes\Directory\Background\shell\KaanOpenPsAdmin|HasLUAShield') | Should -BeTrue
    }

    It "opens the clicked folder elevated even when its name tries to break out of the quotes" {
        Set-KaanContextMenuTools | Out-Null
        $outer = Get-KaanEncodedScript $script:written['HKCU:\Software\Classes\Directory\Background\shell\KaanOpenPsAdmin\command|(Default)']

        $hostile = Join-Path $TestDrive "a'; Write-Output pwned; '"
        # New-Item is mocked in BeforeEach; the folder must really exist for Push-Location
        $null = [System.IO.Directory]::CreateDirectory($hostile)
        $script:started = $null
        Mock Start-Process { $script:started = @{ FilePath = $FilePath; Verb = $Verb; ArgumentList = @($ArgumentList) } }

        Push-Location -LiteralPath $hostile
        try { & ([scriptblock]::Create($outer)) } finally { Pop-Location }

        $script:started.Verb | Should -Be 'RunAs'
        $inner = Get-KaanEncodedScript ($script:started.ArgumentList -join ' ')
        $ast = [System.Management.Automation.Language.Parser]::ParseInput($inner, [ref]$null, [ref]$null)
        $commands = @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true))
        @($commands | ForEach-Object { $_.GetCommandName() }) | Should -Be @('Set-Location')
        $commands[0].CommandElements[2].Value | Should -Be $hostile
    }

    It "writes nothing in DryRun" {
        Set-KaanContextMenuTools -DryRun | Should -BeTrue

        Should -Invoke Set-ItemProperty -Times 0 -Exactly
    }

    It "creates the 25H2/26H2 classic context menu workaround key with ownership marker and removes only owned keys on undo" {
        $wkRoot = 'HKCU:\Software\Classes\CLSID\{51668040-5e31-4023-bbe3-149163bd80f1}'
        $wkServer = "$wkRoot\InprocServer32"
        Mock Test-Path {
            if ($LiteralPath -eq $wkRoot -or $LiteralPath -eq $wkServer) { return $false }
            return $true
        }

        Set-KaanContextMenuTools | Should -BeTrue
        $script:written["$wkRoot|KaanClassicContextMenu"] | Should -Be 1
        $script:written["$wkServer|(Default)"] | Should -Be ""

        $script:removed = [System.Collections.Generic.List[string]]::new()
        Mock Test-Path {
            if ($LiteralPath -eq $wkRoot) { return ($script:removed -notcontains $wkRoot) }
            return $false
        }
        Mock Get-ItemProperty {
            if ($LiteralPath -eq $wkRoot -and $Name -eq 'KaanClassicContextMenu') {
                return [pscustomobject]@{ KaanClassicContextMenu = 1 }
            }
            return $null
        }
        Mock Get-Item {
            [pscustomobject]@{
                ValueCount     = 1
                GetSubKeyNames = { @('InprocServer32') }
            } | Add-Member -MemberType ScriptMethod -Name GetSubKeyNames -Value { @('InprocServer32') } -Force -PassThru
        }
        Mock Remove-Item { $script:removed.Add($LiteralPath) }

        Undo-KaanContextMenuTools | Should -BeTrue
        $script:removed | Should -Contain $wkRoot
    }
}
