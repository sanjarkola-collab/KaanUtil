Describe "Install-KaanLicenses" {
    BeforeAll {
        $script:repoRoot = Split-Path -Parent $PSScriptRoot
        . (Join-Path $script:repoRoot "functions\public\Install-KaanLicenses.ps1")
        function Write-KaanUiLog { param($Level, $Component, $Message) }

        $script:envNames = @("USERPROFILE", "ProgramFiles", "ProgramFiles(x86)", "APPDATA", "ProgramData", "LOCALAPPDATA")
    }

    BeforeEach {
        $script:root = Join-Path ([System.IO.Path]::GetTempPath()) ("kaan-licenses-" + [guid]::NewGuid().ToString("N"))
        $script:savedEnv = @{}
        foreach ($name in $script:envNames) {
            $script:savedEnv[$name] = [Environment]::GetEnvironmentVariable($name)
            $dir = Join-Path $script:root ($name -replace '[()]', '')
            New-Item -ItemType Directory -Path $dir -Force | Out-Null
            [Environment]::SetEnvironmentVariable($name, $dir)
        }
        $script:sourceDir = Join-Path $env:USERPROFILE "Documents\Licenses"
        New-Item -ItemType Directory -Path $script:sourceDir -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $script:sourceDir "rarreg.key") -Value "RAR registration data" -Encoding ASCII

        $script:sync = [hashtable]::Synchronized(@{ DryRun = $false })
        $script:hostLines = [System.Collections.Generic.List[string]]::new()
        Mock Write-Host { $script:hostLines.Add([string]$Object) }
    }

    AfterEach {
        foreach ($name in $script:envNames) {
            [Environment]::SetEnvironmentVariable($name, $script:savedEnv[$name])
        }
        Remove-Item -LiteralPath $script:root -Recurse -Force -ErrorAction SilentlyContinue
        Remove-Variable -Name sync -Scope Script -ErrorAction SilentlyContinue
    }

    It "reports a missing Revo license as skipped and does not also plan to apply it in DryRun" {
        $result = Install-KaanLicenses -DryRun

        $result | Should -BeTrue
        @($script:hostLines | Where-Object { $_ -like "*WinRAR lisansi yazilacakti*" }).Count | Should -BeGreaterThan 0
        @($script:hostLines | Where-Object { $_ -like "*Revo lisans dosyasi bulunamadi*" }).Count | Should -Be 1
        @($script:hostLines | Where-Object { $_ -like "*Revo lisansi*yazilacakti*" -or $_ -like "*Revo lisansi*uygulanacakti*" }).Count | Should -Be 0
        Test-Path -LiteralPath (Join-Path $env:APPDATA "WinRAR\rarreg.key") | Should -BeFalse
    }

    It "copies both user-provided licenses to every target folder" {
        Set-Content -LiteralPath (Join-Path $script:sourceDir "revouninstallerpro5.lic") -Value "Revo license data" -Encoding ASCII

        $result = Install-KaanLicenses

        $result | Should -BeTrue
        Test-Path -LiteralPath (Join-Path $env:APPDATA "WinRAR\rarreg.key") | Should -BeTrue
        Test-Path -LiteralPath (Join-Path $env:ProgramData "VS Revo Group\Revo Uninstaller Pro\revouninstallerpro5.lic") | Should -BeTrue
    }

    It "skips a Revo license whose pinned hash does not match" {
        Set-Content -LiteralPath (Join-Path $script:sourceDir "revouninstallerpro5.lic") -Value "Revo license data" -Encoding ASCII

        $result = Install-KaanLicenses -RevoLicSha256 ("0" * 64)

        $result | Should -BeTrue
        Test-Path -LiteralPath (Join-Path $env:APPDATA "WinRAR\rarreg.key") | Should -BeTrue
        Test-Path -LiteralPath (Join-Path $env:ProgramData "VS Revo Group\Revo Uninstaller Pro\revouninstallerpro5.lic") | Should -BeFalse
    }
}
