#===========================================================================
# Tests - scripts/driverguncelle.ps1 (portable driver repair command)
#===========================================================================
# Nothing here touches the machine: device queries, DriverManager and pnputil are stubbed, and
# every file the tests write lives under TestDrive.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    $script:sourceScript = Join-Path $script:repoRoot "scripts\driverguncelle.ps1"

    # A copy in a KaanUtil folder somewhere else stands in for the tree on a USB stick: every
    # path the command uses must follow the copy, not the repository it came from
    $script:portableRoot = Join-Path $TestDrive "Tasinabilir\KaanUtil"
    $null = New-Item -ItemType Directory -Path (Join-Path $script:portableRoot "scripts") -Force
    $script:portableScript = Join-Path $script:portableRoot "scripts\driverguncelle.ps1"
    Copy-Item -LiteralPath $script:sourceScript -Destination $script:portableScript

    # Dot-sourcing only defines the commands; it must not run the repair
    . $script:portableScript
}

Describe "driverguncelle script file" {
    It "defines the commands without running anything when dot-sourced" {
        Get-Command -Name driverguncelle -CommandType Function | Should -Not -BeNullOrEmpty
        Get-Command -Name Register-KaanDriverCommand -CommandType Function | Should -Not -BeNullOrEmpty
    }

    It "carries no machine-specific path" {
        $text = Get-Content -LiteralPath $script:sourceScript -Raw -Encoding UTF8
        $text | Should -Not -Match '(?i)[A-Z]:\\Users\\'
        $text | Should -Not -Match '(?i)\\Desktop\\KaanUtil'
    }

    It "is saved as UTF-8 with BOM for Windows PowerShell 5.1" {
        $bytes = [IO.File]::ReadAllBytes($script:sourceScript)
        $bytes[0..2] | Should -Be @(0xEF, 0xBB, 0xBF)
    }
}

Describe "Get-KaanDriverRoot" {
    It "finds the KaanUtil folder two levels above the script" {
        Get-KaanDriverRoot -ScriptFile (Join-Path $script:portableRoot "scripts\driverguncelle.ps1") | Should -Be $script:portableRoot
    }

    It "follows the tree to any drive letter" {
        Get-KaanDriverRoot -ScriptFile 'E:\KaanUtil\scripts\driverguncelle.ps1' | Should -Be 'E:\KaanUtil'
    }
}

Describe "Test-KaanDriverNetwork" {
    It "gives up within the timeout when nothing answers" {
        # 192.0.2.1 is TEST-NET-1 (RFC 5737): never routed, so the connect can only time out or fail
        $watch = [Diagnostics.Stopwatch]::StartNew()
        $result = Test-KaanDriverNetwork -HostName '192.0.2.1' -Port 53 -TimeoutMs 300
        $watch.Stop()
        $result | Should -BeFalse
        $watch.Elapsed.TotalSeconds | Should -BeLessThan 3
    }

    It "reports a refused connection as offline" {
        $listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0)
        $listener.Start()
        $port = $listener.LocalEndpoint.Port
        $listener.Stop()
        Test-KaanDriverNetwork -HostName '127.0.0.1' -Port $port -TimeoutMs 1500 | Should -BeFalse
    }

    It "reports a listening endpoint as online" {
        $listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0)
        $listener.Start()
        try {
            Test-KaanDriverNetwork -HostName '127.0.0.1' -Port $listener.LocalEndpoint.Port -TimeoutMs 1500 | Should -BeTrue
        } finally {
            $listener.Stop()
        }
    }
}

Describe "Get-KaanDriverInfPackage" {
    BeforeAll {
        $script:repo = Join-Path $TestDrive "Drivers"
        foreach ($relative in @("Network\Lan\net.inf", "GPU\Display.Driver\display.inf", "Other\a\b\c\deep.inf", "Chipset\readme.txt", "Audio\audio.sys")) {
            $file = Join-Path $script:repo $relative
            $null = New-Item -ItemType Directory -Path (Split-Path -Parent $file) -Force
            Set-Content -LiteralPath $file -Value "; test" -Encoding ASCII
        }
    }

    It "finds every .inf in every subfolder and nothing else" {
        $names = @(Get-KaanDriverInfPackage -Path $script:repo | ForEach-Object { $_.Name } | Sort-Object)
        $names | Should -Be @("deep.inf", "display.inf", "net.inf")
    }

    It "returns nothing for a missing folder" {
        @(Get-KaanDriverInfPackage -Path (Join-Path $TestDrive "yok")).Count | Should -Be 0
    }
}

Describe "Get-KaanDriverManagerMode" {
    It "only plans without -Install" {
        Get-KaanDriverManagerMode | Should -Be 'DryRun'
        Get-KaanDriverManagerMode -Advanced | Should -Be 'DryRun'
    }

    It "repairs with -Install and also updates working devices with -Advanced" {
        Get-KaanDriverManagerMode -Install | Should -Be 'Repair'
        Get-KaanDriverManagerMode -Install -Advanced | Should -Be 'Update'
    }
}

Describe "driverguncelle" {
    BeforeEach {
        $script:dmCalls = [System.Collections.Generic.List[object]]::new()
        Mock Write-Host { }
        Mock Show-KaanDriverDevice { }
        Mock Test-KaanDriverAdmin { $true }
        Mock Get-KaanDriverProblemDevice { @() }
        Mock Test-KaanDriverNetwork { $true }
        Mock Invoke-KaanDriverPnpUtil { 0 }
        Mock Invoke-KaanDriverManager { $script:dmCalls.Add(@($Arguments)); 0 }

        # DriverManager present in the portable tree for these cases
        $script:dmPath = Join-Path $script:portableRoot "tools\DriverManager.ps1"
        $null = New-Item -ItemType Directory -Path (Split-Path -Parent $script:dmPath) -Force
        Set-Content -LiteralPath $script:dmPath -Value "# stub" -Encoding ASCII
    }

    AfterEach {
        Remove-Item -LiteralPath (Join-Path $script:portableRoot "tools") -Recurse -Force -ErrorAction SilentlyContinue
    }

    It "never tests the network and forces DriverManager offline with -Offline" {
        driverguncelle -Offline

        Should -Invoke Test-KaanDriverNetwork -Times 0 -Exactly
        $script:dmCalls.Count | Should -Be 1
        $script:dmCalls[0] | Should -Contain '-Offline'
        $script:dmCalls[0][[array]::IndexOf($script:dmCalls[0], '-Mode') + 1] | Should -Be 'DryRun'
    }

    It "switches to offline when the network test fails" {
        Mock Test-KaanDriverNetwork { $false }

        driverguncelle -Install

        $script:dmCalls[0] | Should -Contain '-Offline'
        $script:dmCalls[0][[array]::IndexOf($script:dmCalls[0], '-Mode') + 1] | Should -Be 'Repair'
    }

    It "only plans with -DryRun, even when -Install is given" {
        driverguncelle -Install -DryRun -Offline

        $script:dmCalls[0][[array]::IndexOf($script:dmCalls[0], '-Mode') + 1] | Should -Be 'DryRun'
    }

    It "lets DriverManager use Windows Update when online" {
        driverguncelle -Install -Advanced

        $script:dmCalls[0] | Should -Not -Contain '-Offline'
        $script:dmCalls[0][[array]::IndexOf($script:dmCalls[0], '-Mode') + 1] | Should -Be 'Update'
    }

    It "points DriverManager at the Drivers folder next to the script" {
        driverguncelle -Offline

        $script:dmCalls[0][[array]::IndexOf($script:dmCalls[0], '-DriversPath') + 1] | Should -Be (Join-Path $script:portableRoot 'Drivers')
        Should -Invoke Invoke-KaanDriverManager -Times 1 -Exactly -ParameterFilter { $Path -eq $script:dmPath }
    }

    It "honours an explicit -DriversPath" {
        driverguncelle -Offline -DriversPath 'F:\Surucu\'

        $script:dmCalls[0][[array]::IndexOf($script:dmCalls[0], '-DriversPath') + 1] | Should -Be 'F:\Surucu'
    }

    It "falls back to pnputil when DriverManager is missing, applying only with -Install" {
        Remove-Item -LiteralPath $script:dmPath -Force

        driverguncelle -Offline
        Should -Invoke Invoke-KaanDriverPnpUtil -Times 1 -Exactly -ParameterFilter { -not $Apply }

        driverguncelle -Offline -Install
        Should -Invoke Invoke-KaanDriverPnpUtil -Times 1 -Exactly -ParameterFilter { $Apply }
        Should -Invoke Invoke-KaanDriverManager -Times 0 -Exactly
    }

    It "does not install without administrator rights" {
        Mock Test-KaanDriverAdmin { $false }
        Mock Start-Process { }

        driverguncelle -Install -Offline

        Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter { $Verb -eq 'RunAs' -and ($ArgumentList -contains '-Install') -and ($ArgumentList -contains '-Offline') }
        Should -Invoke Invoke-KaanDriverManager -Times 0 -Exactly
        Should -Invoke Get-KaanDriverProblemDevice -Times 0 -Exactly
    }

    It "reports a refused elevation as a failure, not a leftover exit code" {
        # the file is run as 'exit $LASTEXITCODE'; an unset code let a declined UAC prompt exit 0
        Mock Test-KaanDriverAdmin { $false }
        Mock Start-Process { throw 'The operation was canceled by the user.' }
        $global:LASTEXITCODE = 0

        driverguncelle -Install -Offline

        $global:LASTEXITCODE | Should -Be 1
    }

    It "clears an earlier exit code once the elevated window has started" {
        Mock Test-KaanDriverAdmin { $false }
        Mock Start-Process { }
        $global:LASTEXITCODE = 5

        driverguncelle -Install -Offline

        $global:LASTEXITCODE | Should -Be 0
    }

    It "reports which devices were fixed" {
        $script:scan = 0
        Mock Get-KaanDriverProblemDevice {
            $script:scan++
            if ($script:scan -eq 1) {
                @([pscustomobject]@{ InstanceId = 'PCI\A'; Name = 'Ag karti'; Class = 'Net'; Status = 'Error'; Problem = 28 },
                    [pscustomobject]@{ InstanceId = 'PCI\B'; Name = 'Ses'; Class = 'MEDIA'; Status = 'Error'; Problem = 28 })
            } else {
                @([pscustomobject]@{ InstanceId = 'PCI\B'; Name = 'Ses'; Class = 'MEDIA'; Status = 'Error'; Problem = 28 })
            }
        }

        driverguncelle -Offline -Install

        Should -Invoke Write-Host -ParameterFilter { $Object -like '*`[OK`] Ag karti*' } -Times 1 -Exactly
        Should -Invoke Show-KaanDriverDevice -ParameterFilter { $Title -like 'H*' -and @($Devices).Count -eq 1 } -Times 1 -Exactly
    }
}

Describe "Register-KaanDriverCommand" {
    BeforeEach {
        $script:profile = Join-Path $TestDrive ("profile-{0}.ps1" -f [guid]::NewGuid())
        $script:prevLocalAppData = $env:LOCALAPPDATA
        $env:LOCALAPPDATA = $TestDrive
        Mock Write-Host { }
    }

    AfterEach {
        $env:LOCALAPPDATA = $script:prevLocalAppData
    }

    It "adds one guarded dot-source line for the script's current location" {
        Register-KaanDriverCommand -ProfilePath $script:profile

        $lines = @(Get-Content -LiteralPath $script:profile -Encoding UTF8)
        $lines.Count | Should -Be 1
        $lines[0] | Should -BeLike "if (Test-Path -LiteralPath '$script:portableScript') { . '$script:portableScript' }*"
    }

    It "keeps the existing profile, its encoding, and does not add the line twice" {
        [IO.File]::WriteAllText($script:profile, "Set-Alias ll Get-ChildItem`r`n# Türkçe yorum`r`n", (New-Object Text.UTF8Encoding($true)))

        Register-KaanDriverCommand -ProfilePath $script:profile
        Register-KaanDriverCommand -ProfilePath $script:profile

        $bytes = [IO.File]::ReadAllBytes($script:profile)
        $bytes[0..2] | Should -Be @(0xEF, 0xBB, 0xBF)
        $lines = @(Get-Content -LiteralPath $script:profile -Encoding UTF8)
        $lines[0] | Should -Be 'Set-Alias ll Get-ChildItem'
        $lines[1] | Should -Be '# Türkçe yorum'
        @($lines | Where-Object { $_.EndsWith('# KaanUtil driverguncelle') }).Count | Should -Be 1
    }

    It "replaces the line when KaanUtil moved to another drive" {
        Set-Content -LiteralPath $script:profile -Value "if (Test-Path -LiteralPath 'E:\KaanUtil\scripts\driverguncelle.ps1') { . 'E:\KaanUtil\scripts\driverguncelle.ps1' }  # KaanUtil driverguncelle" -Encoding UTF8

        Register-KaanDriverCommand -ProfilePath $script:profile

        $text = Get-Content -LiteralPath $script:profile -Raw -Encoding UTF8
        $text | Should -Not -Match ([regex]::Escape('E:\KaanUtil'))
        $text | Should -Match ([regex]::Escape($script:portableScript))
    }

    It "backs the profile up inside LocalAppData KaanUtil DriverManager before changing it" {
        Set-Content -LiteralPath $script:profile -Value "# eski" -Encoding UTF8

        Register-KaanDriverCommand -ProfilePath $script:profile

        @(Get-ChildItem -LiteralPath (Join-Path $TestDrive "KaanUtil\DriverManager\ProfileBackups") -Filter "profile-*.ps1").Count | Should -BeGreaterThan 0
    }

    It "removes only its own line with -Remove" {
        Set-Content -LiteralPath $script:profile -Value "# benim" -Encoding UTF8
        Register-KaanDriverCommand -ProfilePath $script:profile

        Register-KaanDriverCommand -ProfilePath $script:profile -Remove

        @(Get-Content -LiteralPath $script:profile -Encoding UTF8) | Should -Be @('# benim')
    }

    It "changes nothing with -WhatIf" {
        Register-KaanDriverCommand -ProfilePath $script:profile -WhatIf

        Test-Path -LiteralPath $script:profile | Should -BeFalse
    }
}

Describe "Register-KaanDriverCommand with a non-ASCII KaanUtil path" {
    BeforeAll {
        # A Turkish folder name: the bridge line then holds characters Windows PowerShell 5.1 only
        # reads back correctly from a file that carries a BOM
        $script:uu = [string][char]0x00FC
        $script:cc = [string][char]0x00E7
        $script:umlautRoot = Join-Path $TestDrive ("Masa{0}st{0}\KaanUtil" -f $script:uu)
        $null = New-Item -ItemType Directory -Path (Join-Path $script:umlautRoot "scripts") -Force
        $script:umlautScript = Join-Path $script:umlautRoot "scripts\driverguncelle.ps1"
        Copy-Item -LiteralPath $script:sourceScript -Destination $script:umlautScript
        . $script:umlautScript
        $script:utf8Bom = [byte[]](0xEF, 0xBB, 0xBF)
        $script:utf8NoBom = New-Object Text.UTF8Encoding($false)
        $script:turkishComment = "# T{0}rk{1}e yorum" -f $script:uu, $script:cc
    }

    BeforeEach {
        $script:profile = Join-Path $TestDrive ("profile-{0}.ps1" -f [guid]::NewGuid())
        $script:prevLocalAppData = $env:LOCALAPPDATA
        $env:LOCALAPPDATA = $TestDrive
        Mock Write-Host { }
    }

    AfterEach {
        $env:LOCALAPPDATA = $script:prevLocalAppData
    }

    It "writes a UTF-8 BOM into a BOM-less UTF-8 profile and keeps its text and the path intact" {
        [IO.File]::WriteAllBytes($script:profile, $script:utf8NoBom.GetBytes("Set-Alias ll Get-ChildItem`r`n$($script:turkishComment)`r`n"))

        Register-KaanDriverCommand -ProfilePath $script:profile

        $bytes = [IO.File]::ReadAllBytes($script:profile)
        $bytes[0..2] | Should -Be $script:utf8Bom
        $text = (New-Object Text.UTF8Encoding($true)).GetString($bytes, 3, $bytes.Length - 3)
        $text | Should -Match ([regex]::Escape($script:turkishComment))
        $text | Should -Match ([regex]::Escape($script:umlautScript))
        @($text -split "`r?`n" | Where-Object { $_.EndsWith('# KaanUtil driverguncelle') }).Count | Should -Be 1
    }

    It "writes a BOM into an existing empty profile" {
        [IO.File]::WriteAllBytes($script:profile, (New-Object byte[] 0))

        Register-KaanDriverCommand -ProfilePath $script:profile

        [IO.File]::ReadAllBytes($script:profile)[0..2] | Should -Be $script:utf8Bom
    }

    It "converts a legacy ANSI profile without losing its characters" {
        $ansi = Get-KaanDriverAnsiEncoding
        $cedilla = $ansi.GetBytes($script:cc)
        if ($cedilla.Length -ne 1 -or $cedilla[0] -le 0x7F) {
            Set-ItResult -Skipped -Because "the system ANSI code page has no single-byte c-cedilla"
            return
        }
        [IO.File]::WriteAllBytes($script:profile, $ansi.GetBytes("# a$($script:cc)$($script:cc)klama`r`nSet-Alias ll Get-ChildItem`r`n"))

        Register-KaanDriverCommand -ProfilePath $script:profile

        $bytes = [IO.File]::ReadAllBytes($script:profile)
        $bytes[0..2] | Should -Be $script:utf8Bom
        $text = (New-Object Text.UTF8Encoding($true)).GetString($bytes, 3, $bytes.Length - 3)
        $text | Should -Match ([regex]::Escape("# a$($script:cc)$($script:cc)klama"))
        $text | Should -Match ([regex]::Escape($script:umlautScript))
    }

    It "leaves a BOM-less profile BOM-less when the bridge is plain ASCII" {
        . $script:portableScript
        [IO.File]::WriteAllBytes($script:profile, $script:utf8NoBom.GetBytes("$($script:turkishComment)`r`n"))

        Register-KaanDriverCommand -ProfilePath $script:profile

        $bytes = [IO.File]::ReadAllBytes($script:profile)
        ($bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) | Should -BeFalse
        $script:utf8NoBom.GetString($bytes) | Should -Match ([regex]::Escape($script:turkishComment))
        . $script:umlautScript
    }

    It "does not change the encoding when it only removes the bridge" {
        $quoted = $script:umlautScript.Replace("'", "''")
        $bridge = "if (Test-Path -LiteralPath '$quoted') { . '$quoted' }  # KaanUtil driverguncelle"
        [IO.File]::WriteAllBytes($script:profile, $script:utf8NoBom.GetBytes("$($script:turkishComment)`r`n$bridge`r`n"))

        Register-KaanDriverCommand -ProfilePath $script:profile -Remove

        $bytes = [IO.File]::ReadAllBytes($script:profile)
        ($bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) | Should -BeFalse
        $script:utf8NoBom.GetString($bytes) | Should -Be "$($script:turkishComment)`r`n"
    }

    It "reads the ANSI code page of Windows PowerShell 5.1 instead of Encoding.Default" -Skip:($PSVersionTable.PSEdition -eq 'Core') {
        (Get-KaanDriverAnsiEncoding).CodePage | Should -Be ([Text.Encoding]::Default).CodePage
    }
}
