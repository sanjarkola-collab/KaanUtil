#===========================================================================
# Tests - NextDNS Config, DPAPI Vault & Endpoint Helpers
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
    . (Join-Path $script:repoRoot 'functions\private\Get-KaanNextDnsConfig.ps1')
}

Describe 'Get-KaanNextDnsConfigPath' {
    It 'prefers sync.winutildir when present' {
        $customDir = Join-Path $TestDrive 'custom-winutil'
        $origSync = Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction Ignore
        try {
            Set-Variable -Name 'sync' -Scope Global -Value @{ winutildir = $customDir }
            Get-KaanNextDnsConfigPath | Should -Be (Join-Path $customDir 'nextdns-config.json')
        } finally {
            if ($null -ne $origSync) { Set-Variable -Name 'sync' -Scope Global -Value $origSync }
            else { Remove-Variable -Name 'sync' -Scope Global -ErrorAction Ignore }
        }
    }
}

Describe 'Set-KaanNextDnsConfig & Get-KaanNextDnsConfig' {
    BeforeEach {
        $script:savedEnv = @{
            Profile = $env:KAANUTIL_NEXTDNS_PROFILE_ID
            Device  = $env:KAANUTIL_NEXTDNS_DEVICE_NAME
            ApiKey  = $env:KAANUTIL_NEXTDNS_API_KEY
        }
        Remove-Item Env:\KAANUTIL_NEXTDNS_PROFILE_ID -ErrorAction SilentlyContinue
        Remove-Item Env:\KAANUTIL_NEXTDNS_DEVICE_NAME -ErrorAction SilentlyContinue
        Remove-Item Env:\KAANUTIL_NEXTDNS_API_KEY -ErrorAction SilentlyContinue
        $script:cfgFile = Join-Path $TestDrive ('nd_' + [guid]::NewGuid().ToString('N') + '.json')
    }

    AfterEach {
        if ($null -ne $script:savedEnv.Profile) { $env:KAANUTIL_NEXTDNS_PROFILE_ID = $script:savedEnv.Profile } else { Remove-Item Env:\KAANUTIL_NEXTDNS_PROFILE_ID -ErrorAction SilentlyContinue }
        if ($null -ne $script:savedEnv.Device) { $env:KAANUTIL_NEXTDNS_DEVICE_NAME = $script:savedEnv.Device } else { Remove-Item Env:\KAANUTIL_NEXTDNS_DEVICE_NAME -ErrorAction SilentlyContinue }
        if ($null -ne $script:savedEnv.ApiKey) { $env:KAANUTIL_NEXTDNS_API_KEY = $script:savedEnv.ApiKey } else { Remove-Item Env:\KAANUTIL_NEXTDNS_API_KEY -ErrorAction SilentlyContinue }
    }

    It 'round-trips ProfileId, DeviceName, and DPAPI-protected ApiKey without plaintext on disk' {
        $fakeKey = 'nd-test-key-' + [guid]::NewGuid().ToString('N')
        $ok = Set-KaanNextDnsConfig -ProfileId 'abc123' -DeviceName 'Work PC' -ApiKey $fakeKey -ConfigPath $script:cfgFile
        $ok | Should -BeTrue

        $raw = [IO.File]::ReadAllText($script:cfgFile, [Text.Encoding]::UTF8)
        $raw | Should -Not -Match ([regex]::Escape($fakeKey))

        $masked = Get-KaanNextDnsConfig -ConfigPath $script:cfgFile
        $masked.ProfileId | Should -Be 'abc123'
        $masked.DeviceName | Should -Be 'Work PC'
        $masked.HasApiKey | Should -BeTrue
        $masked.Source | Should -Be 'File'
        $masked.ApiKey | Should -BeNullOrEmpty

        $plain = Get-KaanNextDnsConfig -ConfigPath $script:cfgFile -IncludeSecret
        $plain.ApiKey | Should -Be $fakeKey
    }

    It 'clears stored API key with -ClearApiKey while keeping ProfileId' {
        $null = Set-KaanNextDnsConfig -ProfileId 'def456' -DeviceName 'Laptop' -ApiKey 'secret-val' -ConfigPath $script:cfgFile
        $cleared = Set-KaanNextDnsConfig -ClearApiKey -ConfigPath $script:cfgFile
        $cleared | Should -BeTrue

        $cfg = Get-KaanNextDnsConfig -ConfigPath $script:cfgFile -IncludeSecret
        $cfg.ProfileId | Should -Be 'def456'
        $cfg.HasApiKey | Should -BeFalse
        $cfg.ApiKey | Should -BeNullOrEmpty
    }

    It 'lets environment variables override stored file values' {
        $null = Set-KaanNextDnsConfig -ProfileId 'file12' -DeviceName 'FilePC' -ApiKey 'file-secret' -ConfigPath $script:cfgFile
        $env:KAANUTIL_NEXTDNS_PROFILE_ID = 'env999'
        $env:KAANUTIL_NEXTDNS_DEVICE_NAME = 'EnvPC'
        $env:KAANUTIL_NEXTDNS_API_KEY = 'env-secret'

        $cfg = Get-KaanNextDnsConfig -ConfigPath $script:cfgFile -IncludeSecret
        $cfg.ProfileId | Should -Be 'env999'
        $cfg.DeviceName | Should -Be 'EnvPC'
        $cfg.Source | Should -Be 'Env'
        $cfg.ApiKey | Should -Be 'env-secret'
    }

    It 'rejects invalid ProfileId values and honors -DryRun without creating files' {
        Set-KaanNextDnsConfig -ProfileId 'bad id!@#' -ConfigPath $script:cfgFile | Should -BeFalse
        Test-Path -LiteralPath $script:cfgFile | Should -BeFalse

        Set-KaanNextDnsConfig -ProfileId 'abc123' -ConfigPath $script:cfgFile -DryRun | Should -BeTrue
        Test-Path -LiteralPath $script:cfgFile | Should -BeFalse
    }
}

Describe 'Get-KaanNextDnsEndpoints' {
    BeforeEach {
        $script:savedEpEnv = @{
            Profile = $env:KAANUTIL_NEXTDNS_PROFILE_ID
            Device  = $env:KAANUTIL_NEXTDNS_DEVICE_NAME
            ApiKey  = $env:KAANUTIL_NEXTDNS_API_KEY
        }
        Remove-Item Env:\KAANUTIL_NEXTDNS_PROFILE_ID -ErrorAction SilentlyContinue
        Remove-Item Env:\KAANUTIL_NEXTDNS_DEVICE_NAME -ErrorAction SilentlyContinue
        Remove-Item Env:\KAANUTIL_NEXTDNS_API_KEY -ErrorAction SilentlyContinue
    }

    AfterEach {
        if ($null -ne $script:savedEpEnv.Profile) { $env:KAANUTIL_NEXTDNS_PROFILE_ID = $script:savedEpEnv.Profile } else { Remove-Item Env:\KAANUTIL_NEXTDNS_PROFILE_ID -ErrorAction SilentlyContinue }
        if ($null -ne $script:savedEpEnv.Device) { $env:KAANUTIL_NEXTDNS_DEVICE_NAME = $script:savedEpEnv.Device } else { Remove-Item Env:\KAANUTIL_NEXTDNS_DEVICE_NAME -ErrorAction SilentlyContinue }
        if ($null -ne $script:savedEpEnv.ApiKey) { $env:KAANUTIL_NEXTDNS_API_KEY = $script:savedEpEnv.ApiKey } else { Remove-Item Env:\KAANUTIL_NEXTDNS_API_KEY -ErrorAction SilentlyContinue }
    }

    It 'computes DoH, DoT, IPv4, and IPv6 endpoints for a valid hex profile' {
        $ep = Get-KaanNextDnsEndpoints -ProfileId 'abc123' -DeviceName 'My Desktop'
        $ep | Should -Not -BeNullOrEmpty
        $ep.DoHUrl | Should -Be 'https://dns.nextdns.io/abc123/My%20Desktop'
        $ep.DoTHostname | Should -Be 'My--Desktop-abc123.dns.nextdns.io'
        $ep.Ipv4DoH | Should -Be @('45.90.28.0', '45.90.30.0')
        $ep.Ipv6Servers | Should -Be @('2a07:a8c0::ab:c123', '2a07:a8c1::ab:c123')
    }

    It 'returns null for an invalid or empty profile ID' {
        Get-KaanNextDnsEndpoints -ProfileId 'invalid profile!' | Should -BeNullOrEmpty
        Get-KaanNextDnsEndpoints -ProfileId '' -ConfigPath (Join-Path $TestDrive 'nonexistent.json') | Should -BeNullOrEmpty
    }
}
