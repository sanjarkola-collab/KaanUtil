#Requires -Version 5.1
# Tests - Resolve-KaanBundledScript keeps its "$null on failure" contract when the copy it wrote cannot be read back

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\private\Resolve-KaanBundledScript.ps1")
    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    function Get-KaanSecureStagingDirectory { param($Name, $Component) $null = $Name, $Component  }
    $script:previousSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
}

AfterAll { Set-Variable -Name 'sync' -Scope Global -Value ($script:previousSync) }

Describe "Resolve-KaanBundledScript extraction" {
    BeforeEach {
        $script:binDir = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $script:binDir -Force
        $payload = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes("Write-Output 'driver manager'"))
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false; KaanEmbeddedScripts = @{ 'DriverManager.ps1' = $payload } }))
        Mock Get-KaanSecureStagingDirectory { $script:binDir }
        Mock Write-KaanUiLog { }
    }

    It "extracts the embedded copy and returns its path" {
        $path = Resolve-KaanBundledScript -Name 'DriverManager.ps1'
        $path | Should -Be (Join-Path $script:binDir 'DriverManager.ps1')
        $path | Should -Exist
    }

    It "returns `$null with a warning, not a throw, when the written copy is held against reading" {
        # Read access shared for Write only: the extraction can still write the file, but its read-back fails,
        # the way a scanner holding a fresh .ps1 makes it fail
        $target = Join-Path $script:binDir 'DriverManager.ps1'
        $holder = [IO.File]::Open($target, [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::Read, [IO.FileShare]::Write)
        try {
            { $script:result = Resolve-KaanBundledScript -Name 'DriverManager.ps1' } | Should -Not -Throw
        } finally {
            $holder.Dispose()
        }
        $script:result | Should -BeNullOrEmpty
        Should -Invoke Write-KaanUiLog -ParameterFilter { $Level -eq 'WARN' -and $Message -like '*dogrulama icin okunamadi*' }
    }
}
