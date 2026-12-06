function Install-WinUtilChoco {
    <#
    .SYNOPSIS
        Installs Chocolatey if it is not already present
    #>

    if (Get-Command -Name choco -ErrorAction SilentlyContinue) {
        return
    }

    Write-WinUtilLog -Component "Package" -Message "Chocolatey is not installed, installing it now."
    Step-WinUtilJob -Status "Installing Chocolatey" -State "Indeterminate"

    # Windows PowerShell 5.1 can negotiate a protocol the site refuses, which the official
    # bootstrap sets explicitly for the same reason
    if (Get-Command -Name 'Set-KaanTlsSecurityProtocol' -ErrorAction SilentlyContinue) {
        Set-KaanTlsSecurityProtocol
    } else {
        $tlsProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor [System.Net.SecurityProtocolType]::Tls12
        if ([System.Enum]::GetNames([System.Net.SecurityProtocolType]) -contains 'Tls13') {
            $tlsProtocol = $tlsProtocol -bor [System.Net.SecurityProtocolType]::Tls13
        }
        [System.Net.ServicePointManager]::SecurityProtocol = $tlsProtocol
    }
    $installScript = Invoke-WebRequest -Uri https://community.chocolatey.org/install.ps1 -UseBasicParsing -TimeoutSec 60
    if ([string]::IsNullOrWhiteSpace($installScript.Content)) { throw "Chocolatey bootstrap could not be downloaded." }
    $tempScript = Join-Path ([System.IO.Path]::GetTempPath()) ("choco_install_{0}.ps1" -f [Guid]::NewGuid().ToString('N'))
    try {
        [System.IO.File]::WriteAllText($tempScript, $installScript.Content, [System.Text.Encoding]::UTF8)
        $sig = Get-AuthenticodeSignature -LiteralPath $tempScript -ErrorAction SilentlyContinue
        if ($null -eq $sig -or $sig.Status -ne 'Valid') {
            throw "Chocolatey kurulum betigi Authenticode imza dogrulamasindan gecemedi (Durum: $($sig.Status))."
        }
        $psCmd = Join-Path ([System.Environment]::SystemDirectory) 'WindowsPowerShell\v1.0\powershell.exe'
        & $psCmd -NoProfile -ExecutionPolicy Bypass -File $tempScript
    } finally {
        Remove-Item -LiteralPath $tempScript -Force -ErrorAction SilentlyContinue
    }

    # The installer extends PATH for new processes, which this one is not. Appended rather than
    # replaced: overwriting drops whatever this process added earlier in the session, and a
    # later step looking for that tool would no longer find it.
    $existing = $env:PATH -split ';' | Where-Object { $_ }
    $persisted = @(
        [System.Environment]::GetEnvironmentVariable("Path", "Machine")
        [System.Environment]::GetEnvironmentVariable("Path", "User")
    ) -join ';' -split ';' | Where-Object { $_ }

    $missing = $persisted | Where-Object { $existing -notcontains $_ }
    if ($missing) {
        $env:PATH = (@($existing) + @($missing)) -join ';'
    }

    if (-not (Get-Command -Name choco -ErrorAction SilentlyContinue)) {
        throw "Chocolatey was installed but choco is still not on PATH."
    }

    Write-WinUtilLog -Component "Package" -Message "Chocolatey installed."
}
