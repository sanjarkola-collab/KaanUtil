#===========================================================================
# Tests - Invoke-KaanPortThreatScanner names the risky ports in the log
#===========================================================================
# The listener and process reads are stubbed; nothing on the machine is scanned.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanPortThreatScanner.ps1")
    function Write-KaanUiLog { param($Message, $Level, $Component) $null = $Message, $Level, $Component  }
    foreach ($name in 'Get-NetTCPConnection', 'Get-NetUDPEndpoint') {
        if (-not (Get-Command -Name $name -ErrorAction SilentlyContinue)) { Set-Item -Path "function:script:$name" -Value { } }
    }
}

Describe "Invoke-KaanPortThreatScanner" {
    BeforeEach {
        Mock Write-KaanUiLog { }
        Mock Get-Process { [pscustomobject]@{ Id = 4242; ProcessName = 'listener'; Path = 'C:\Tools\listener.exe' } }
        Mock Get-NetTCPConnection {
            [pscustomobject]@{ LocalAddress = '0.0.0.0'; LocalPort = 4444; OwningProcess = 4242 }
            [pscustomobject]@{ LocalAddress = '127.0.0.1'; LocalPort = 5173; OwningProcess = 4242 }
        }
        Mock Get-NetUDPEndpoint { }
    }

    It "writes each critical or high port to the log, not only the count" {
        $result = Invoke-KaanPortThreatScanner -All

        $result.TehditSayisi | Should -Be 1
        Should -Invoke Write-KaanUiLog -Times 1 -Exactly -ParameterFilter { $Level -eq 'WARN' -and $Message -like '`[KRITIK`] 4444/TCP 0.0.0.0 - listener (4242):*' }
    }

    It "keeps normal and developer ports out of the log" {
        Invoke-KaanPortThreatScanner -All | Out-Null

        Should -Invoke Write-KaanUiLog -Times 0 -Exactly -ParameterFilter { $Message -like '*5173*' }
    }
}
