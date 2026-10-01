#===========================================================================
# Tests - Invoke-KaanCensorshipScan tells a poisoned resolver from a TLS-SNI block
#===========================================================================
# No network: the system resolver, the DoH resolver and the TLS probe are stubbed. Addresses
# are from the documentation ranges (RFC 5737).

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanCensorshipScan.ps1")
    function Write-KaanUiLog { param($Message, $Level, $Component) }

    $script:warningPage = '203.0.113.10'
    $script:realAddress = '198.51.100.20'
}

Describe "Invoke-KaanCensorshipScan" {
    BeforeEach {
        Mock Write-KaanUiLog { }
        Mock Resolve-KaanSystemAddress { $script:warningPage }
        Mock Resolve-KaanDohAddress { @($script:realAddress) }
    }

    It "calls a public warning-page answer DNS poisoning when the DoH address gets through" {
        Mock Test-KaanTlsReach { [pscustomobject]@{ TcpOk = $true; TlsOk = ($Address -eq $script:realAddress) } }

        $result = @(Invoke-KaanCensorshipScan -Targets 'blocked.example')

        $result[0].DnsMismatch | Should -BeTrue
        $result[0].Layer | Should -Be 'DNS (Zehirlenme / Sinkhole)'
        $result[0].Recommendation | Should -Match ([regex]::Escape($script:warningPage))
        $result[0].Recommendation | Should -Match ([regex]::Escape($script:realAddress))
        Should -Invoke Test-KaanTlsReach -Times 1 -Exactly -ParameterFilter { $Address -eq $script:realAddress -and $ServerName -eq 'blocked.example' }
    }

    It "keeps a TLS-SNI verdict when the DoH address fails the handshake too" {
        Mock Test-KaanTlsReach { [pscustomobject]@{ TcpOk = $true; TlsOk = $false } }

        $result = @(Invoke-KaanCensorshipScan -Targets 'sni.example')

        $result[0].DnsMismatch | Should -BeFalse
        $result[0].Layer | Should -Be 'TLS-SNI (DPI Sansuru)'
    }

    It "does not probe the DoH address when a different CDN answer works" {
        Mock Test-KaanTlsReach { [pscustomobject]@{ TcpOk = $true; TlsOk = $true } }

        $result = @(Invoke-KaanCensorshipScan -Targets 'cdn.example')

        $result[0].Layer | Should -Be 'TEMIZ (Engel Yok)'
        Should -Invoke Test-KaanTlsReach -Times 1 -Exactly
    }

    It "warns once and stops asking when the DoH resolver is unreachable" {
        Mock Resolve-KaanDohAddress { throw 'timed out' }
        Mock Test-KaanTlsReach { [pscustomobject]@{ TcpOk = $true; TlsOk = $false } }

        $result = @(Invoke-KaanCensorshipScan -Targets 'a.example', 'b.example')

        $result.Count | Should -Be 2
        @($result | Where-Object { $_.Layer -eq 'TLS-SNI (DPI Sansuru)' }).Count | Should -Be 2
        Should -Invoke Resolve-KaanDohAddress -Times 1 -Exactly
        Should -Invoke Write-KaanUiLog -Times 1 -Exactly -ParameterFilter { $Level -eq 'WARN' }
    }

    It "reports an empty or private system answer as DNS blocking" -ForEach @(
        @{ Answer = $null }
        @{ Answer = '10.0.0.1' }
    ) {
        $script:answer = $Answer
        Mock Resolve-KaanSystemAddress { $script:answer }
        Mock Test-KaanTlsReach { [pscustomobject]@{ TcpOk = $false; TlsOk = $false } }

        (@(Invoke-KaanCensorshipScan -Targets 'dns.example'))[0].Layer | Should -Be 'DNS (Zehirlenme / Sinkhole)'
    }
}
