#===========================================================================
# Tests - Invoke-KaanStealerHunter process and staging rules
#===========================================================================
# Read-only by design; processes, signatures and the registry are stubbed.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanStealerHunter.ps1")
    . (Join-Path $script:repoRoot "functions\private\Get-KaanCanaryDecoyPlan.ps1")
    . (Join-Path $script:repoRoot "functions\private\ConvertTo-KaanRoundtripUtcText.ps1")
    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }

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

    It "does not flag validly signed programs under AppData, LocalAppData or ProgramData in -DeepScan" {
        $programData = [Environment]::GetFolderPath('CommonApplicationData')
        $defender = Join-Path $programData 'Microsoft\Windows Defender\Platform\4.18\MsMpEng.exe'
        $oneDrive = Join-Path $script:localAppData 'Microsoft\OneDrive\OneDrive.exe'
        $teams = Join-Path $script:appData 'Microsoft\Teams\Teams.exe'
        $script:processes = @((New-TestProcess 'MsMpEng.exe' $defender), (New-TestProcess 'OneDrive.exe' $oneDrive), (New-TestProcess 'Teams.exe' $teams))
        foreach ($signed in @($defender, $oneDrive, $teams)) { $script:signatures[$signed] = 'Valid' }

        @(Invoke-KaanStealerHunter -DeepScan | Where-Object Category -eq 'Supheli Bellek Sureci') | Should -BeNullOrEmpty
    }

    It "still flags unsigned and broken-signature programs in -DeepScan and describes them truthfully" {
        $unsigned = Join-Path $script:appData 'x9f3\updater.exe'
        $tampered = Join-Path ([Environment]::GetFolderPath('CommonApplicationData')) 'svc\host.exe'
        $script:processes = @((New-TestProcess 'updater.exe' $unsigned), (New-TestProcess 'host.exe' $tampered))
        $script:signatures[$unsigned] = 'NotSigned'
        $script:signatures[$tampered] = 'HashMismatch'

        $found = @(Invoke-KaanStealerHunter -DeepScan | Where-Object Category -eq 'Supheli Bellek Sureci')

        $found.Count | Should -Be 2
        ($found | Where-Object Path -eq $unsigned).Description | Should -BeLike '*imzasiz olarak*DeepScan*'
        $brokenDescription = ($found | Where-Object Path -eq $tampered).Description
        $brokenDescription | Should -BeLike '*HashMismatch*'
        $brokenDescription | Should -Not -BeLike '*imzasiz*'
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

Describe "Invoke-KaanStealerHunter canary decoys" {
    BeforeEach {
        $script:decoy = 'C:\Users\u\AppData\Roaming\Telegram Desktop\tdata\key_datas'
        $script:written = [DateTime]::new(2026, 9, 1, 10, 0, 0, [DateTimeKind]::Utc)
        $manifest = ConvertTo-Json -InputObject @([pscustomobject]@{
                Name = 'Telegram tdata'; Path = $script:decoy; Length = 64; LastWriteUtc = $script:written.ToString('o')
                Audited = $true; DeployedUtc = $script:written.ToString('o'); CreatedDirs = @()
            })
        Mock Get-CimInstance { @() } -ParameterFilter { $ClassName -eq 'Win32_Process' }
        Mock Test-Path { $true } -ParameterFilter { $LiteralPath -like '*canary_manifest*.json' -or $LiteralPath -eq $script:decoy }
        Mock Test-Path { $false } -ParameterFilter { $LiteralPath -like 'HK*' }
        Mock Get-Content { $manifest } -ParameterFilter { $LiteralPath -like '*canary_manifest*.json' }
        Mock Get-Item { [pscustomobject]@{ Length = 64; LastWriteTimeUtc = $script:written } } -ParameterFilter { $LiteralPath -eq $script:decoy }
        Mock Get-FileHash { throw 'a decoy must not be opened' }

        function script:New-AccessEvent {
            param([string]$Process)
            $xml = "<Event><EventData><Data Name='ObjectName'>$($script:decoy)</Data><Data Name='ProcessName'>$Process</Data><Data Name='ProcessId'>0x1234</Data></EventData></Event>"
            $evt = [pscustomobject]@{ TimeCreated = $script:written.AddHours(1).ToLocalTime() }
            $evt | Add-Member -MemberType ScriptMethod -Name ToXml -Value ([scriptblock]::Create("'$($xml.Replace("'", "''"))'"))
            $evt
        }
    }

    It "reports a process that read a decoy and not Defender's scan of it" {
        $defender = Join-Path $env:ProgramData 'Microsoft\Windows Defender\Platform\4.18\MsMpEng.exe'
        Mock Get-WinEvent { @((New-AccessEvent 'C:\Users\u\AppData\Local\Temp\x.exe'), (New-AccessEvent $defender)) }

        $read = @(Invoke-KaanStealerHunter | Where-Object { $_.Target -like '*(Okundu)' })

        $read.Count | Should -Be 1
        $read[0].Target | Should -Be 'x.exe (Okundu)'
        $read[0].Path | Should -Be $script:decoy
    }

    It "reports a decoy whose size or write time changed without opening it" {
        Mock Get-WinEvent { throw [System.Exception]::new('none') }
        Mock Get-Item { [pscustomobject]@{ Length = 90; LastWriteTimeUtc = $script:written } } -ParameterFilter { $LiteralPath -eq $script:decoy }

        @(Invoke-KaanStealerHunter | ForEach-Object Target) | Should -Contain 'Telegram tdata (Degistirilmis)'
        Should -Invoke Get-FileHash -Times 0 -Exactly
    }

    It "does not report an untouched decoy as changed" {
        # PowerShell 7 reads the manifest's ISO time back as a DateTime; [string] of it never matched
        Mock Get-WinEvent { throw [System.Exception]::new('none') }

        @(Invoke-KaanStealerHunter | ForEach-Object Target) | Should -Not -Contain 'Telegram tdata (Degistirilmis)'
    }
}

Describe "Invoke-KaanStealerHunter under tr-TR" {
    # Under tr-TR an upper-case 'I' does not fold to 'i', so culture-sensitive -match / -like
    # let a stealer that writes its paths in capitals ('ROAMING', 'LOGIN DATA') go unseen
    BeforeEach {
        $script:savedCulture = [System.Threading.Thread]::CurrentThread.CurrentCulture
        [System.Threading.Thread]::CurrentThread.CurrentCulture = 'tr-TR'
        $script:processes = @()
        $script:existingPaths = @()
        $script:runKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
        $script:runValue = $null
        $script:signature = 'Valid'
        Mock Get-CimInstance { $script:processes } -ParameterFilter { $ClassName -eq 'Win32_Process' }
        Mock Get-AuthenticodeSignature { [pscustomobject]@{ Status = $script:signature } }
        Mock Get-ItemProperty { [pscustomobject]@{ Updater = $script:runValue } } -ParameterFilter { $LiteralPath -eq $script:runKey }
        Mock Test-Path { $script:existingPaths -contains $LiteralPath } -ParameterFilter {
            $LiteralPath -like '*canary*' -or $LiteralPath -like 'HK*' -or $LiteralPath -like '*\discord*' -or
            "$LiteralPath".IndexOf('\AppData\Roaming\', [System.StringComparison]::OrdinalIgnoreCase) -ge 0
        }
    }

    AfterEach {
        [System.Threading.Thread]::CurrentThread.CurrentCulture = $script:savedCulture
    }

    It "flags an unsigned Run entry that is quoted, has arguments and is in capitals" {
        $script:runValue = '"C:\USERS\X\APPDATA\ROAMING\EVIL.EXE" -silent'
        $script:existingPaths = @($script:runKey, 'C:\USERS\X\APPDATA\ROAMING\EVIL.EXE')
        $script:signature = 'NotSigned'

        @(Invoke-KaanStealerHunter | Where-Object Category -eq 'Zararli Baslangic Kaliciligi' | ForEach-Object Path) |
            Should -Contain $script:runValue
    }

    It "leaves a signed app that starts from Roaming alone" {
        $script:runValue = '"C:\Users\X\AppData\Roaming\Spotify\Spotify.exe" --autostart --minimized'
        $script:existingPaths = @($script:runKey, 'C:\Users\X\AppData\Roaming\Spotify\Spotify.exe')

        @(Invoke-KaanStealerHunter | Where-Object Category -eq 'Zararli Baslangic Kaliciligi').Count | Should -Be 0
    }

    It "ignores a leftover Run entry whose file is gone" {
        $script:runValue = 'C:\Users\X\AppData\Roaming\Old\old.exe'
        $script:existingPaths = @($script:runKey)
        $script:signature = 'NotSigned'

        @(Invoke-KaanStealerHunter | Where-Object Category -eq 'Zararli Baslangic Kaliciligi').Count | Should -Be 0
    }

    It "flags a process whose command line reads LOGIN DATA" {
        $script:processes = @([pscustomobject]@{
            Name = 'x.exe'; ExecutablePath = (Join-Path $script:programFiles 'x\x.exe'); ProcessId = 7
            CommandLine = 'x.exe "C:\USERS\U\APPDATA\LOCAL\GOOGLE\CHROME\USER DATA\DEFAULT\LOGIN DATA"'
        })

        @(Invoke-KaanStealerHunter | Where-Object Category -eq 'Bellek-Ici Grabber / Sezgisel Tehdit').Count | Should -Be 1
    }

    It "flags a Discord core file that sends to an EXFIL endpoint" {
        $discordRoot = Join-Path $script:appData 'discord'
        $script:existingPaths = @($discordRoot)
        $script:coreFile = Join-Path $TestDrive 'index.js'
        Set-Content -LiteralPath $script:coreFile -Value "const EXFIL = 'https://collector.example/upload'"
        Mock Get-ChildItem { [pscustomobject]@{ FullName = $script:coreFile; Name = 'index.js' } } -ParameterFilter { $Path -like '*discord_desktop_core*' }

        @(Invoke-KaanStealerHunter | Where-Object Category -eq 'Discord Token Grabber').Count | Should -BeGreaterThan 0
    }
}

Describe "Invoke-KaanStealerHunter command line rules (App-Bound key, tdata, remote debugging)" {
    BeforeEach {
        $script:processes = @()
        Mock Get-CimInstance { $script:processes } -ParameterFilter { $ClassName -eq 'Win32_Process' }
        Mock Get-AuthenticodeSignature { [pscustomobject]@{ Status = 'Valid' } }
        Mock Test-Path { $false } -ParameterFilter { $LiteralPath -like '*canary*' -or $LiteralPath -like 'HK*' }
        $script:chromeExe = Join-Path $script:programFiles 'Google\Chrome\Application\chrome.exe'
        $script:toolExe = Join-Path $script:programFiles 'x\x.exe'
        $script:chromeProfile = Join-Path $script:localAppData 'Google\Chrome\User Data'
        function script:New-CmdProcess {
            param([string]$Name, [string]$Path, [string]$CommandLine, [int]$ProcessId = 40)
            [pscustomobject]@{ Name = $Name; ExecutablePath = $Path; ProcessId = $ProcessId; CommandLine = $CommandLine }
        }
    }

    It "flags a non-browser process that reads Chromium's Local State (App-Bound key), in any case" {
        $script:processes = @(New-CmdProcess 'x.exe' $script:toolExe ('x.exe "' + $script:chromeProfile.ToUpperInvariant() + '\LOCAL STATE"'))
        @(Invoke-KaanStealerHunter | Where-Object Category -eq 'App-Bound Anahtar Hirsizligi').Count | Should -Be 1
    }

    It "leaves the browser's own Local State access alone" {
        $script:processes = @(New-CmdProcess 'chrome.exe' $script:chromeExe ('chrome.exe "' + $script:chromeProfile + '\Local State"'))
        @(Invoke-KaanStealerHunter | Where-Object Category -eq 'App-Bound Anahtar Hirsizligi').Count | Should -Be 0
    }

    It "flags a foreign process in Telegram's tdata and not Telegram itself or a look-alike folder" {
        $tdata = Join-Path $script:appData 'Telegram Desktop\tdata\'
        $script:processes = @(
            (New-CmdProcess 'x.exe' $script:toolExe ('x.exe "' + $tdata + '"') 41),
            (New-CmdProcess 'Telegram.exe' (Join-Path $script:appData 'Telegram Desktop\Telegram.exe') ('Telegram.exe -workdir "' + $tdata + '"') 42),
            (New-CmdProcess 'y.exe' $script:toolExe 'y.exe C:\backup\tdata_backup.zip' 43)
        )
        $hits = @(Invoke-KaanStealerHunter | Where-Object Category -eq 'Telegram Oturum Erisimi')
        $hits.Count | Should -Be 1
        $hits[0].Target | Should -BeLike 'x.exe*'
    }

    It "flags remote debugging on the real profile, with or without --user-data-dir" {
        $script:processes = @(
            (New-CmdProcess 'chrome.exe' $script:chromeExe 'chrome.exe --headless --remote-debugging-port=9222' 51),
            (New-CmdProcess 'chrome.exe' $script:chromeExe ('chrome.exe --remote-debugging-pipe --user-data-dir="' + $script:chromeProfile + '"') 52)
        )
        $hits = @(Invoke-KaanStealerHunter | Where-Object Category -eq 'Tarayici Uzaktan Hata Ayiklama (ABE Atlatma)')
        $hits.Count | Should -Be 2
        @($hits | Where-Object Severity -ne 'Yuksek').Count | Should -Be 0
    }

    It "leaves developer tooling on a temporary profile and WebView2 alone" {
        $script:processes = @(
            (New-CmdProcess 'chrome.exe' $script:chromeExe 'chrome.exe --remote-debugging-port=9222 --user-data-dir=C:\Temp\puppeteer_dev_profile' 61),
            (New-CmdProcess 'msedgewebview2.exe' (Join-Path $script:programFiles 'EdgeWebView\msedgewebview2.exe') 'msedgewebview2.exe --remote-debugging-port=9223' 62)
        )
        @(Invoke-KaanStealerHunter | Where-Object Category -eq 'Tarayici Uzaktan Hata Ayiklama (ABE Atlatma)').Count | Should -Be 0
    }

    It "reads all three --user-data-dir spellings, folds '..' and '/', and knows another user's profile" {
        $otherUser = 'C:\Users\someone\AppData\Local\Google\Chrome\User Data'
        $script:processes = @(
            (New-CmdProcess 'chrome.exe' $script:chromeExe ('chrome.exe "--user-data-dir=' + $script:chromeProfile + '" --remote-debugging-port=9222') 71),
            (New-CmdProcess 'chrome.exe' $script:chromeExe ('chrome.exe --remote-debugging-port=9222 --user-data-dir="' + $script:chromeProfile + '\Default\..\"') 72),
            (New-CmdProcess 'chrome.exe' $script:chromeExe ('chrome.exe --remote-debugging-port=9222 --user-data-dir="' + $otherUser.Replace('\', '/') + '"') 73),
            (New-CmdProcess 'browser.exe' (Join-Path $script:localAppData 'Yandex\YandexBrowser\Application\browser.exe') 'browser.exe --remote-debugging-port=9333' 74)
        )
        @(Invoke-KaanStealerHunter | Where-Object Category -eq 'Tarayici Uzaktan Hata Ayiklama (ABE Atlatma)').Count | Should -Be 4
    }

    It "flags Opera's Local State and a look-alike Telegram tool, but not Telegram itself" {
        $opera = Join-Path $script:appData 'Opera Software\Opera Stable\Local State'
        $tdata = Join-Path $script:appData 'Telegram Desktop\tdata\'
        $script:processes = @(
            (New-CmdProcess 'x.exe' $script:toolExe ('x.exe "' + $opera + '"') 81),
            (New-CmdProcess 'telegram_backup.exe' $script:toolExe ('telegram_backup.exe "' + $tdata + '"') 82),
            (New-CmdProcess 'Telegram.exe' (Join-Path $script:appData 'Telegram Desktop\Telegram.exe') ('Telegram.exe -workdir "' + $tdata + '"') 83)
        )
        $findings = @(Invoke-KaanStealerHunter)
        @($findings | Where-Object Category -eq 'App-Bound Anahtar Hirsizligi').Count | Should -Be 1
        @($findings | Where-Object Category -eq 'Telegram Oturum Erisimi' | ForEach-Object Target) | Should -Be @('telegram_backup.exe (PID: 82)')
    }
}
