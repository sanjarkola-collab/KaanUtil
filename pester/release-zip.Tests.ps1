#===========================================================================
# Tests - Reproducible KaanUtil Release ZIPs (Slim Release, OfflineAssets, SourceDev)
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
        $script:packResult = & $script:zipScript -PackageMode Release -SkipBuild -OutputPath $script:testZipPath | Select-Object -Last 1

        $script:offlineZipPath = Join-Path $TestDrive "KaanUtil_Offline_Assets_Test.zip"
        $script:offlineResult = & $script:zipScript -PackageMode OfflineAssets -SkipBuild -OutputPath $script:offlineZipPath | Select-Object -Last 1

        $script:sourceZipPath = Join-Path $TestDrive "KaanUtil_Source_Dev_Test.zip"
        $script:sourceResult = & $script:zipScript -PackageMode SourceDev -SkipBuild -OutputPath $script:sourceZipPath | Select-Object -Last 1
    }

    It "creates a slim verified Release ZIP (< 2 MB) with runtime-only files and matching KaanUtil.ps1 SHA-256" {
        $script:packResult | Should -Not -BeNullOrEmpty
        $script:packResult.Verified | Should -BeTrue
        $script:packResult.ZipSizeBytes | Should -BeLessOrEqual 2097152
        Test-Path -LiteralPath $script:testZipPath -PathType Leaf | Should -BeTrue

        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $zip = [IO.Compression.ZipFile]::OpenRead($script:testZipPath)
        try {
            $names = @($zip.Entries | ForEach-Object { $_.FullName })
            @($names | Where-Object { -not $_.StartsWith('KaanUtil/', [StringComparison]::Ordinal) -or $_.Contains('\') }) | Should -BeNullOrEmpty

            foreach ($required in @(
                'KaanUtil/Start-KaanUtil.ps1',
                'KaanUtil/KaanUtil-Baslat.cmd',
                'KaanUtil/run.ps1',
                'KaanUtil/README.md',
                'KaanUtil/LICENSE',
                'KaanUtil/assets/offline/manifest.json',
                'KaanUtil/Drivers/GPU/.gitkeep',
                'KaanUtil/output/KaanUtil.ps1',
                'KaanUtil/output/release-checksums.txt'
            )) {
                $names | Should -Contain $required
            }

            foreach ($excludedDev in @('KaanUtil/Compile.ps1', 'KaanUtil/Test-KaanIntegrity.ps1')) {
                $names | Should -Not -Contain $excludedDev
            }
            @($names | Where-Object { $_ -match '(?i)^KaanUtil/(config|functions|scripts|xaml|tools)/' }) | Should -BeNullOrEmpty
            @($names | Where-Object { $_ -match '(?i)^KaanUtil/assets/offline/(?!manifest\.json$).+' }) | Should -BeNullOrEmpty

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

    It "packages redistributable offline assets separately in OfflineAssets ZIP and excludes non-redistributable assets" {
        $script:offlineResult.Verified | Should -BeTrue
        $manifest = [IO.File]::ReadAllText($script:manifestPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
        $redistAssets = @($manifest.assets | Where-Object { [bool]$_.redistributable } | ForEach-Object { [string]$_.file })
        $forbiddenOffline = @($manifest.assets | Where-Object { -not [bool]$_.redistributable } | ForEach-Object { [string]$_.file })

        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $zip = [IO.Compression.ZipFile]::OpenRead($script:offlineZipPath)
        try {
            $names = @($zip.Entries | ForEach-Object { $_.FullName })
            $names | Should -Contain 'KaanUtil/assets/offline/manifest.json'
            foreach ($ra in $redistAssets) {
                $names | Should -Contain "KaanUtil/assets/offline/$ra"
            }
            foreach ($nr in $forbiddenOffline) {
                @($names | Where-Object { $_.EndsWith("/$nr", [StringComparison]::OrdinalIgnoreCase) }) | Should -BeNullOrEmpty
            }
        } finally {
            $zip.Dispose()
        }
    }

    It "packages developer/build sources separately in SourceDev ZIP" {
        $script:sourceResult.Verified | Should -BeTrue
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $zip = [IO.Compression.ZipFile]::OpenRead($script:sourceZipPath)
        try {
            $names = @($zip.Entries | ForEach-Object { $_.FullName })
            $names | Should -Contain 'KaanUtil/Compile.ps1'
            $names | Should -Contain 'KaanUtil/Test-KaanIntegrity.ps1'
            $names | Should -Contain 'KaanUtil/tools/Test-KaanProfileSync.ps1'
            @($names | Where-Object { $_ -match '(?i)^KaanUtil/(\.git|\.github|\.vscode|pester|lint)(/|$)' }) | Should -BeNullOrEmpty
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
