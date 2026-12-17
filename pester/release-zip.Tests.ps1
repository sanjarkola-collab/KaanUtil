#===========================================================================
# Tests - Reproducible KaanUtil_Release.zip Packager & Checksum Policy
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    $script:zipScript = Join-Path $script:repoRoot "tools\New-KaanReleaseZip.ps1"
    $script:manifestPath = Join-Path $script:repoRoot "assets\offline\manifest.json"
    $script:compileScript = Join-Path $script:repoRoot "Compile.ps1"
}

Describe "KaanUtil_Release.zip packaging contract" {
    BeforeAll {
        $compiledPath = Join-Path $script:repoRoot "output\KaanUtil.ps1"
        $checksumPath = Join-Path $script:repoRoot "output\release-checksums.txt"
        $needsBuild = -not (Test-Path -LiteralPath $compiledPath -PathType Leaf) -or -not (Test-Path -LiteralPath $checksumPath -PathType Leaf)
        if (-not $needsBuild) {
            $actual = (Get-FileHash -LiteralPath $compiledPath -Algorithm SHA256).Hash.ToUpperInvariant()
            $csText = [IO.File]::ReadAllText($checksumPath, [Text.Encoding]::UTF8)
            $m = [regex]::Match($csText, '(?m)^\s*([0-9A-Fa-f]{64})\s+\*?KaanUtil\.ps1\s*$')
            if (-not $m.Success -or $m.Groups[1].Value.ToUpperInvariant() -ne $actual) {
                $needsBuild = $true
            }
        }
        if ($needsBuild) {
            & $script:compileScript -Release | Out-Null
            if ($LASTEXITCODE -ne 0) { throw "Compile.ps1 -Release failed during release-zip.Tests.ps1 setup." }
        }

        $script:testZipPath = Join-Path $TestDrive "KaanUtil_Release_Test.zip"
        $script:packResult = & $script:zipScript -SkipBuild -OutputPath $script:testZipPath | Select-Object -Last 1
    }

    It "creates a verified archive under the KaanUtil/ root with matching KaanUtil.ps1 SHA-256" {
        $script:packResult | Should -Not -BeNullOrEmpty
        $script:packResult.Verified | Should -BeTrue
        Test-Path -LiteralPath $script:testZipPath -PathType Leaf | Should -BeTrue

        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $zip = [IO.Compression.ZipFile]::OpenRead($script:testZipPath)
        try {
            $names = @($zip.Entries | ForEach-Object { $_.FullName })
            $names.Count | Should -BeGreaterThan 400
            @($names | Where-Object { -not $_.StartsWith('KaanUtil/', [StringComparison]::Ordinal) -or $_.Contains('\') }) | Should -BeNullOrEmpty

            foreach ($required in @(
                'KaanUtil/Start-KaanUtil.ps1',
                'KaanUtil/Compile.ps1',
                'KaanUtil/KaanUtil-Baslat.cmd',
                'KaanUtil/run.ps1',
                'KaanUtil/Test-KaanIntegrity.ps1',
                'KaanUtil/config/appx_allowlist.json',
                'KaanUtil/assets/offline/manifest.json',
                'KaanUtil/Drivers/GPU/.gitkeep',
                'KaanUtil/output/KaanUtil.ps1',
                'KaanUtil/output/release-checksums.txt'
            )) {
                $names | Should -Contain $required
            }

            $csEntry = $zip.GetEntry('KaanUtil/output/release-checksums.txt')
            $sr = New-Object System.IO.StreamReader($csEntry.Open(), [Text.Encoding]::UTF8)
            try { $csText = $sr.ReadToEnd() } finally { $sr.Dispose() }
            $csMatch = [regex]::Match($csText, '(?m)^\s*([0-9A-Fa-f]{64})\s+\*?KaanUtil\.ps1\s*$')
            $csMatch.Success | Should -BeTrue

            $psEntry = $zip.GetEntry('KaanUtil/output/KaanUtil.ps1')
            $sha = [System.Security.Cryptography.SHA256]::Create()
            try {
                $s = $psEntry.Open()
                try {
                    $actualZipSha = ([BitConverter]::ToString($sha.ComputeHash($s)).Replace('-', '')).ToUpperInvariant()
                } finally {
                    $s.Dispose()
                }
            } finally {
                $sha.Dispose()
            }
            $actualZipSha | Should -BeExactly $csMatch.Groups[1].Value.ToUpperInvariant()
        } finally {
            $zip.Dispose()
        }
    }

    It "excludes dev/test folders, retired files, and redistributable=false offline assets" {
        $manifest = [IO.File]::ReadAllText($script:manifestPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
        $forbiddenOffline = @($manifest.assets | Where-Object { -not $_.redistributable } | ForEach-Object { [string]$_.file })

        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $zip = [IO.Compression.ZipFile]::OpenRead($script:testZipPath)
        try {
            $names = @($zip.Entries | ForEach-Object { $_.FullName })
            @($names | Where-Object { $_ -match '(?i)^KaanUtil/(\.git|\.github|\.vscode|pester|lint)(/|$)' }) | Should -BeNullOrEmpty
            @($names | Where-Object { $_ -match '(?i)\.(log|tmp|bak|orig|rej)$' }) | Should -BeNullOrEmpty
            @($names | Where-Object { $_ -match '(?i)(CrysisDaye\.ps1|Invoke-KaanCrysisEngineTweak\.ps1)$' }) | Should -BeNullOrEmpty
            foreach ($nr in $forbiddenOffline) {
                @($names | Where-Object { $_.EndsWith("/$nr", [StringComparison]::OrdinalIgnoreCase) }) | Should -BeNullOrEmpty
            }
        } finally {
            $zip.Dispose()
        }
    }

    It "keeps output/release-checksums.txt gitignored and untracked" {
        $gitignoreText = [IO.File]::ReadAllText((Join-Path $script:repoRoot '.gitignore'), [Text.Encoding]::UTF8)
        $gitignoreText | Should -Match '(?m)^output/KaanUtil\.ps1\s*$'
        $gitignoreText | Should -Match '(?m)^output/release-checksums\.txt\s*$'

        $gitCmd = Get-Command -Name 'git' -CommandType Application -ErrorAction Stop | Select-Object -First 1
        $tracked = @(& $gitCmd.Source -C $script:repoRoot ls-files output/release-checksums.txt)
        $tracked | Should -BeNullOrEmpty
    }
}
