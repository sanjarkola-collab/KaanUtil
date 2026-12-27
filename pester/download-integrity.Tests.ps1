#===========================================================================
# Tests - Test-KaanDownloadIntegrity accepts only the expected signer organization
#===========================================================================
# Works on copies in TestDrive: a failed check deletes the file it checked.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\private\Test-KaanDownloadIntegrity.ps1")
    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }

    # A Microsoft-signed file from this machine (O=Microsoft Corporation)
    $script:signedSource = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'

    # A valid-looking certificate whose organization only contains "Microsoft Corporation"
    $rsa = [System.Security.Cryptography.RSA]::Create(2048)
    $request = New-Object System.Security.Cryptography.X509Certificates.CertificateRequest(
        'CN=Microsoft Corporation Fan Club, O=Microsoft Corporation Fan Club', $rsa,
        [System.Security.Cryptography.HashAlgorithmName]::SHA256,
        [System.Security.Cryptography.RSASignaturePadding]::Pkcs1)
    $script:lookalikeCert = $request.CreateSelfSigned([DateTimeOffset]::Now.AddDays(-1), [DateTimeOffset]::Now.AddDays(30))

    function script:Copy-TestFile {
        $path = Join-Path $TestDrive ([guid]::NewGuid().ToString('N') + '.exe')
        Copy-Item -LiteralPath $script:signedSource -Destination $path
        $path
    }
}

Describe "Test-KaanDownloadIntegrity signer check" {
    It "accepts a Microsoft-signed file for 'Microsoft Corporation'" {
        $path = Copy-TestFile

        Test-KaanDownloadIntegrity -Path $path -RequireSignature -ExpectedSigner 'Microsoft Corporation' | Should -BeTrue
        Test-Path -LiteralPath $path | Should -BeTrue
    }

    It "rejects and deletes a validly signed file of an organization that only contains the name" {
        $path = Copy-TestFile
        Mock Get-AuthenticodeSignature { [pscustomobject]@{ Status = 'Valid'; SignerCertificate = $script:lookalikeCert } }

        Test-KaanDownloadIntegrity -Path $path -RequireSignature -ExpectedSigner 'Microsoft Corporation' | Should -BeFalse
        Test-Path -LiteralPath $path | Should -BeFalse
    }

    It "no longer takes a part of the organization name as a match" {
        $path = Copy-TestFile

        Test-KaanDownloadIntegrity -Path $path -RequireSignature -ExpectedSigner 'Microsoft' | Should -BeFalse
    }
}
