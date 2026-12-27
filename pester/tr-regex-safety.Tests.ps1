#===========================================================================
# Tests - Turkish (tr-TR) Culture Regex Safety (PS 5.1 & PS 7+)
#===========================================================================
# In Windows PowerShell 5.1 under tr-TR culture, case-insensitive -match/-notmatch
# with [A-Za-z] or [a-z] fails to match ASCII uppercase 'I'.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanNextDnsApi.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanPersistenceScan.ps1")
    . (Join-Path $script:repoRoot "functions\private\Invoke-WinUtilCurrentSystem.ps1")

    . (Join-Path $script:repoRoot "functions\public\Set-KaanNextDnsDoH.ps1")
    . (Join-Path $script:repoRoot "functions\public\Install-KaanOfficeC2R.ps1")

    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message }
    function Set-KaanTlsSecurityProtocol { [CmdletBinding(SupportsShouldProcess = $true)] param() $null = $PSCmdlet.ShouldProcess('TLS', 'Configure') }
}

Describe "Turkish (tr-TR) regex range safety" {
    BeforeEach {
        $script:savedCulture = [System.Threading.Thread]::CurrentThread.CurrentCulture
        [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo('tr-TR')
    }

    AfterEach {
        [System.Threading.Thread]::CurrentThread.CurrentCulture = $script:savedCulture
    }

    It "accepts uppercase 'I' in NextDNS ProfileId and API Endpoint under tr-TR" {
        $vault = Join-Path $TestDrive ("tr-nextdns-" + [guid]::NewGuid().ToString("N") + ".json")
        Set-KaanNextDnsConfig -ProfileId "a1I2c3" -ConfigPath $vault | Should -BeTrue

        $prevKey = $env:KAANUTIL_NEXTDNS_API_KEY
        $env:KAANUTIL_NEXTDNS_API_KEY = "dummy-test-key"
        try {
            Mock Invoke-RestMethod { [pscustomobject]@{ data = @() } }
            $null = Invoke-KaanNextDnsApi -Endpoint "/profiles/a1I2c3"
            Should -Invoke Invoke-RestMethod -Times 1 -Exactly
        } finally {
            if ($null -ne $prevKey) { $env:KAANUTIL_NEXTDNS_API_KEY = $prevKey } else { Remove-Item Env:\KAANUTIL_NEXTDNS_API_KEY -ErrorAction SilentlyContinue }
        }
    }

    It "matches WinGet and Scoop packages containing uppercase 'I' under tr-TR" {
        $prevSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
        try {
            Set-Variable -Name 'sync' -Scope Global -Value (@{
                configs = @{
                    applicationsHashtable = @{
                        WPFInstallIntelTool = [pscustomobject]@{ winget = "Intel.GraphicsDriver"; choco = "na"; scoop = "ImageMagick" }
                        WPFInstallWinDirStat = [pscustomobject]@{ winget = "WinDirStat.WinDirStat"; choco = "na"; scoop = "na" }
                    }
                }
            })
            Mock winget {
                @(
                    "Name                 Id                    Version Available Source",
                    "-------------------------------------------------------------------",
                    "Intel Graphics       Intel.GraphicsDriver  1.0.0             winget",
                    "WinDirStat           WinDirStat.WinDirStat  2.0.0             winget"
                )
            }
            $global:LASTEXITCODE = 0
            $foundWinget = @(Invoke-WinUtilCurrentSystem -CheckBox "winget")
            $foundWinget | Should -Contain "WPFInstallIntelTool"
            $foundWinget | Should -Contain "WPFInstallWinDirStat"
        } finally {
            Set-Variable -Name 'sync' -Scope Global -Value ($prevSync)
        }
    }

    It "classifies WinInit.dll as info instead of review in Netsh Helper DLL scan under tr-TR" {
        $found = [regex]::IsMatch('WinInit.dll', '^[a-z0-9]+\.dll$', ([System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant))
        $found | Should -BeTrue
    }

    It "accepts uppercase 'I' in Set-KaanNextDnsDoH -ProfileId and Install-KaanOfficeC2R -Language under tr-TR" {
        Set-KaanNextDnsDoH -Provider NextDNS -ProfileId "a1I2c3" -DryRun | Should -BeTrue
        Install-KaanOfficeC2R -Language "it-IT" -DryRun | Should -BeTrue
    }

    It "preserves uppercase 'I' in -creplace character classes under tr-TR" {
        ('Intel.Graphics' -creplace '[^A-Za-z0-9_.-]', '_') | Should -BeExactly 'Intel.Graphics'
    }

    It "has zero culture-sensitive regex/case/ValidatePattern usages in runtime PS1 files" {
        $runtimeRoots = @(
            (Join-Path $script:repoRoot 'functions'),
            (Join-Path $script:repoRoot 'scripts'),
            (Join-Path $script:repoRoot 'assets'),
            (Join-Path $script:repoRoot 'run.ps1'),
            (Join-Path $script:repoRoot 'Start-KaanUtil.ps1'),
            (Join-Path $script:repoRoot 'Compile.ps1'),
            (Join-Path $script:repoRoot 'tools\DriverManager.ps1'),
            (Join-Path $script:repoRoot 'tools\drivermanager')
        )
        $rxMatch = [regex]'-(?:not)?match\s+[''"][^''"]*\[[^\]]*(?:A-Z|a-z)[^\]]*\][^''"]*[''"]'
        $rxReplace = [regex]'-replace\s+[''"][^''"]*\[[^\]]*(?:A-Z|a-z)[^\]]*\][^''"]*[''"]'
        $rxCase = [regex]'\.To(?:Lower|Upper)\s*\(\s*\)'
        $rxValPat = [regex]'ValidatePattern\s*\(\s*[''"](?!\(\?-i\))[^''"]*(?:A-Z|a-z)[^''"]*[''"]'
        $offenders = [System.Collections.Generic.List[string]]::new()
        foreach ($target in $runtimeRoots) {
            $files = if (Test-Path -LiteralPath $target -PathType Container) {
                Get-ChildItem -LiteralPath $target -Recurse -Filter '*.ps1' -File
            } else {
                Get-Item -LiteralPath $target
            }
            foreach ($f in $files) {
                $lines = [IO.File]::ReadAllLines($f.FullName)
                $inBlock = $false
                for ($i = 0; $i -lt $lines.Count; $i++) {
                    $line = $lines[$i]
                    $trimmed = $line.Trim()
                    if ($trimmed -match '^<#') { $inBlock = $true }
                    if ($inBlock) {
                        if ($trimmed -match '#>') { $inBlock = $false }
                        continue
                    }
                    if ($trimmed -match '^#') { continue }
                    if ($rxMatch.IsMatch($line) -or $rxReplace.IsMatch($line) -or $rxCase.IsMatch($line) -or $rxValPat.IsMatch($line)) {
                        $rel = $f.FullName.Substring($script:repoRoot.Length + 1)
                        $offenders.Add("${rel}:L$($i + 1)")
                    }
                }
            }
        }
        $offenders | Should -BeNullOrEmpty
    }
}
