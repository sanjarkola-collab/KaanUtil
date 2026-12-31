#===========================================================================
# Tests - PS 5.1 & PS 7+ Cross-Engine Compatibility, Hardware/OS Fixes & ISO
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path

    . (Join-Path $script:repoRoot "functions\private\Set-KaanTlsSecurityProtocol.ps1")
    . (Join-Path $script:repoRoot "functions\private\Import-KaanAppxCompatModule.ps1")
    . (Join-Path $script:repoRoot "functions\private\Remove-WinUtilAPPX.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanAppxCleanup.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanRestorePoint.ps1")
    . (Join-Path $script:repoRoot "functions\private\Test-WinUtilPackageManager.ps1")
    . (Join-Path $script:repoRoot "functions\private\Install-WinUtilWinget.ps1")
    . (Join-Path $script:repoRoot "functions\private\Get-KaanIspProfile.ps1")
    . (Join-Path $script:repoRoot "functions\public\Install-KaanGoodbyeDpi.ps1")
    . (Join-Path $script:repoRoot "functions\private\Test-KaanDryRunBlocked.ps1")
    . (Join-Path $script:repoRoot "functions\private\Set-WinUtilDNS.ps1")
    . (Join-Path $script:repoRoot "functions\private\Write-WinUtilLog.ps1")
    . (Join-Path $script:repoRoot "functions\private\Write-KaanUiLog.ps1")
    . (Join-Path $script:repoRoot "functions\private\Invoke-KaanNativeTool.ps1")
    . (Join-Path $script:repoRoot "functions\private\Get-KaanCachedCimInstance.ps1")
    . (Join-Path $script:repoRoot "functions\private\Get-KaanOriginalBackupFile.ps1")
    . (Join-Path $script:repoRoot "functions\private\Set-KaanRegistry.ps1")
    . (Join-Path $script:repoRoot "functions\public\Disable-KaanCpuParking.ps1")
    . (Join-Path $script:repoRoot "functions\private\Invoke-WinUtilISO.ps1")
    . (Join-Path $script:repoRoot "functions\private\Invoke-WinUtilISOScript.ps1")

    function New-KaanResult {
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
        param([bool]$Success, [bool]$Changed, [string]$Message)
        [pscustomobject]@{ Success = $Success; Changed = $Changed; Message = $Message }
    }
    function Get-KaanTrustedWingetPath { $null }
    function Get-KaanAssetPath { param($RelativePath, [switch]$Verify); $null = $RelativePath, $Verify;  $null }
    function Set-KaanSecureDirectory { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Path, $Component); $null = $Path, $Component;  $true }
    function Get-KaanSecureStagingDirectory {
        param($Name, [switch]$Unique, $Component); $null = $Name, $Unique, $Component;
        $dir = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $null = New-Item -Path $dir -ItemType Directory -Force
        $dir
    }
    function Test-KaanAppxProtected { param($PackageIdOrKey); $null = $PackageIdOrKey;  $false }
    function Remove-WinUtilProvisionedAPPX { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($PackageList) $null = $PackageList  }
    function Invoke-WinUtilWindowsPowerShell {
        param([scriptblock]$ScriptBlock, [object[]]$ArgumentList); $null = $ScriptBlock, $ArgumentList;
        [pscustomobject]@{ Success = $true; Output = @() }
    }

    function Get-AppxPackage {
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')]
        param($Name, [switch]$AllUsers, $ErrorAction) $null = $Name, $AllUsers, $ErrorAction
    }
    function Remove-AppxPackage {
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')]
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
        param([Parameter(ValueFromPipeline = $true)]$InputObject, $Package, [switch]$AllUsers, $ErrorAction)
        process { $null = $InputObject, $Package, $AllUsers, $ErrorAction;  }
    }
    function Get-AppxProvisionedPackage {
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')]
        param([switch]$Online, $ErrorAction) $null = $Online, $ErrorAction
    }
    function Remove-AppxProvisionedPackage {
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')]
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
        param([Parameter(ValueFromPipeline = $true)]$InputObject, [switch]$Online, $PackageName, $ErrorAction)
        process { $null = $InputObject, $Online, $PackageName, $ErrorAction;  }
    }
    function Add-AppxPackage {
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')]
        param($Path, $Register, [switch]$DisableDevelopmentMode, $ErrorAction) $null = $Path, $Register, $DisableDevelopmentMode, $ErrorAction
    }
    function Install-PackageProvider {
        [CmdletBinding(SupportsShouldProcess = $true)]
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')]
        param($Name, $MinimumVersion, [switch]$Force) $null = $Name, $MinimumVersion, $Force
    }
    function Install-Module {
        [CmdletBinding(SupportsShouldProcess = $true)]
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')]
        param($Name, $Scope, [switch]$Force, [switch]$AllowClobber) $null = $Name, $Scope, $Force, $AllowClobber
    }
    function Repair-WinGetPackageManager {
        param([switch]$AllUsers, $ErrorAction) $null = $AllUsers, $ErrorAction
    }
    function Get-NetAdapter { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] param() }
    function Get-NetAdapterBinding {
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')]
        param($Name, $ComponentID, $ErrorAction) $null = $Name, $ComponentID, $ErrorAction
    }
    function Set-DnsClientServerAddress {
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')]
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
        param($InterfaceIndex, $ServerAddresses, [switch]$ResetServerAddresses, $ErrorAction) $null = $InterfaceIndex, $ServerAddresses, $ResetServerAddresses, $ErrorAction
    }
    function Add-DnsClientDohServerAddress {
        param($ServerAddress, $DohTemplate, $AllowFallbackToUdp, $AutoUpgrade, $ErrorAction) $null = $ServerAddress, $DohTemplate, $AllowFallbackToUdp, $AutoUpgrade, $ErrorAction
    }
    function Set-DnsClientDohServerAddress {
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
        param($ServerAddress, $DohTemplate, $AllowFallbackToUdp, $AutoUpgrade, $ErrorAction) $null = $ServerAddress, $DohTemplate, $AllowFallbackToUdp, $AutoUpgrade, $ErrorAction
    }
    function Get-DnsClientDohServerAddress {
        param($ServerAddress, $ErrorAction) $null = $ServerAddress, $ErrorAction
    }
    function Remove-DnsClientDohServerAddress {
        [CmdletBinding(SupportsShouldProcess = $true)]
        param($ServerAddress)
        if ($PSCmdlet.ShouldProcess([string]$ServerAddress, 'Remove')) { $null = $ServerAddress }
    }
    function Clear-DnsClientCache { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] param() }
    function netsh {
        param([Parameter(ValueFromRemainingArguments = $true)][string[]]$Arguments) $null = $Arguments
    }
}

Describe "Set-KaanTlsSecurityProtocol" {
    BeforeEach {
        $script:savedSecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol
    }
    AfterEach {
        [System.Net.ServicePointManager]::SecurityProtocol = $script:savedSecurityProtocol
    }

    It "enables Tls12 and Tls13 (when available) without throwing" {
        [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12
        { Set-KaanTlsSecurityProtocol } | Should -Not -Throw

        (([int][System.Net.ServicePointManager]::SecurityProtocol) -band ([int][System.Net.SecurityProtocolType]::Tls12)) | Should -Be ([int][System.Net.SecurityProtocolType]::Tls12)
        if ([System.Enum]::GetNames([System.Net.SecurityProtocolType]) -contains 'Tls13') {
            (([int][System.Net.ServicePointManager]::SecurityProtocol) -band ([int][System.Net.SecurityProtocolType]::Tls13)) | Should -Be ([int][System.Net.SecurityProtocolType]::Tls13)
        }
    }
}

Describe "Import-KaanAppxCompatModule" {
    It "never shadows Pester BeforeAll Get-AppxPackage function shims" {
        Mock Import-Module { }
        (Get-Command -Name 'Get-AppxPackage' -CommandType Function -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty

        Import-KaanAppxCompatModule

        Should -Invoke Import-Module -Times 0 -Exactly
    }

    It "keeps Remove-WinUtilAPPX working with mocked Appx shims" {
        Mock Write-WinUtilLog { }
        Mock Get-AppxPackage { @([pscustomobject]@{ PackageFullName = 'Test.App_1.0_x64' }) }
        Mock Remove-AppxPackage { }

        { Remove-WinUtilAPPX -Name 'Test.App' } | Should -Not -Throw

        Should -Invoke Remove-AppxPackage -Times 1 -Exactly -ParameterFilter { $Package -eq 'Test.App_1.0_x64' -and $AllUsers }
    }

    It "routes Remove-WinUtilAPPX through Invoke-WinUtilWindowsPowerShell on Core when Appx shims are absent, and stays in-process on Desktop" {
        Mock Write-WinUtilLog { }
        Mock Invoke-WinUtilWindowsPowerShell {
            [pscustomobject]@{ Success = $true; Output = @() }
        }

        if ($PSVersionTable.PSEdition -eq 'Core') {
            Mock Get-Command { $null } -ParameterFilter { $Name -eq 'Get-AppxPackage' -and $CommandType -eq 'Function' }

            { Remove-WinUtilAPPX -Name 'Test.CoreApp' } | Should -Not -Throw

            Should -Invoke Invoke-WinUtilWindowsPowerShell -Times 1 -Exactly -ParameterFilter {
                $ArgumentList.Count -eq 1 -and $ArgumentList[0] -eq 'Test.CoreApp'
            }
        } else {
            Mock Get-AppxPackage { @([pscustomobject]@{ PackageFullName = 'Test.DesktopApp_1.0_x64' }) }
            Mock Remove-AppxPackage { }

            { Remove-WinUtilAPPX -Name 'Test.DesktopApp' } | Should -Not -Throw

            Should -Invoke Invoke-WinUtilWindowsPowerShell -Times 0 -Exactly
            Should -Invoke Remove-AppxPackage -Times 1 -Exactly -ParameterFilter { $Package -eq 'Test.DesktopApp_1.0_x64' -and $AllUsers }
        }
    }
}

Describe "Invoke-KaanRestorePoint CIM SystemRestore fallback" {
    BeforeEach {
        $script:savedSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false }))
        Mock Write-KaanUiLog { }
    }
    AfterEach {
        Set-Variable -Name 'sync' -Scope Global -Value ($script:savedSync)
    }

    It "uses Invoke-CimMethod root\default:SystemRestore when Enable-ComputerRestore and Checkpoint-Computer are absent" {
        Mock Get-Command { $null } -ParameterFilter { $Name -in @('Enable-ComputerRestore', 'Checkpoint-Computer') }
        Mock Invoke-CimMethod { [pscustomobject]@{ ReturnValue = [uint32]0 } }
        Mock Test-Path { $false } -ParameterFilter { $Path -like '*SystemRestore*' }

        $res = Invoke-KaanRestorePoint -Description 'KaanCompatTest'

        $res.Success | Should -BeTrue
        $res.Changed | Should -BeTrue
        Should -Invoke Invoke-CimMethod -Times 1 -Exactly -ParameterFilter {
            $Namespace -eq 'root\default' -and $ClassName -eq 'SystemRestore' -and $MethodName -eq 'Enable'
        }
        Should -Invoke Invoke-CimMethod -Times 1 -Exactly -ParameterFilter {
            $Namespace -eq 'root\default' -and $ClassName -eq 'SystemRestore' -and $MethodName -eq 'CreateRestorePoint' -and
            $Arguments['Description'] -eq 'KaanCompatTest' -and $Arguments['RestorePointType'] -eq [uint32]12 -and $Arguments['EventType'] -eq [uint32]100
        }
    }

    It "reports failure when SystemRestore.CreateRestorePoint returns non-zero ReturnValue" {
        Mock Get-Command { $null } -ParameterFilter { $Name -in @('Enable-ComputerRestore', 'Checkpoint-Computer') }
        Mock Invoke-CimMethod {
            if ($MethodName -eq 'CreateRestorePoint') { return [pscustomobject]@{ ReturnValue = [uint32]5 } }
            return [pscustomobject]@{ ReturnValue = [uint32]0 }
        }
        Mock Test-Path { $false } -ParameterFilter { $Path -like '*SystemRestore*' }

        $res = Invoke-KaanRestorePoint -Description 'KaanCompatFailTest'

        $res.Success | Should -BeFalse
    }
}

Describe "Install-WinUtilWinget & Test-WinUtilPackageManager" {
    BeforeEach {
        $script:savedSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
        $script:savedSecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol
        Mock Write-WinUtilLog { }
    }
    AfterEach {
        Set-Variable -Name 'sync' -Scope Global -Value ($script:savedSync)
        [System.Net.ServicePointManager]::SecurityProtocol = $script:savedSecurityProtocol
    }

    It "throws in offline mode when winget is missing without calling network/PSGallery" {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ Offline = $true }))
        Mock Test-WinUtilPackageManager { 'not-installed' }
        Mock Install-PackageProvider { }
        Mock Invoke-WebRequest { }

        { Install-WinUtilWinget } | Should -Throw '*Cevrimdisi*'
        Should -Invoke Install-PackageProvider -Times 0 -Exactly
        Should -Invoke Invoke-WebRequest -Times 0 -Exactly
    }

    It "falls back to aka.ms/getwinget + Add-AppxPackage when PSGallery fails" {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ Offline = $false }))
        Mock Test-WinUtilPackageManager { 'not-installed' }
        Mock Install-PackageProvider { throw 'PSGallery unreachable' }
        Mock Invoke-WebRequest {
            param($Uri, $OutFile); $null = $Uri;
            [System.IO.File]::WriteAllText($OutFile, 'mock-bundle')
        }
        Mock Add-AppxPackage { }

        { Install-WinUtilWinget } | Should -Not -Throw

        Should -Invoke Invoke-WebRequest -Times 1 -Exactly -ParameterFilter { $Uri -eq 'https://aka.ms/getwinget' }
        Should -Invoke Add-AppxPackage -Times 1 -Exactly
    }

    It "detects winget via Get-KaanTrustedWingetPath when winget is not on PATH" {
        Mock Get-Command { $null } -ParameterFilter { $Name -eq 'winget' -and $ErrorAction -eq 'SilentlyContinue' }
        Mock Get-KaanTrustedWingetPath { 'C:\Program Files\WindowsApps\Microsoft.DesktopAppInstaller\winget.exe' }

        Test-WinUtilPackageManager -winget | Should -Be 'installed'
    }
}

Describe "Install-KaanGoodbyeDpi ARM64 guard and DpiProfile alias" {
    BeforeEach {
        $script:savedSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false }))
        Mock Write-KaanUiLog { }
    }
    AfterEach {
        Set-Variable -Name 'sync' -Scope Global -Value ($script:savedSync)
    }

    It "blocks ARM64 systems cleanly in Get-KaanGoodbyeDpiBinary and Install-KaanGoodbyeDpi" {
        $savedArch = $env:PROCESSOR_ARCHITECTURE
        $env:PROCESSOR_ARCHITECTURE = 'ARM64'
        try {
            Mock New-Service { }
            Mock Invoke-WebRequest { }

            Get-KaanGoodbyeDpiBinary -InstallDir (Join-Path $TestDrive 'gdpi') | Should -BeNullOrEmpty
            Install-KaanGoodbyeDpi -DpiProfile 'TurkiyeGenel' | Should -BeFalse

            Should -Invoke New-Service -Times 0 -Exactly
            Should -Invoke Invoke-WebRequest -Times 0 -Exactly
            Should -Invoke Write-KaanUiLog -ParameterFilter { $Level -eq 'ERROR' -and $Message -match 'ARM64' }
        } finally {
            $env:PROCESSOR_ARCHITECTURE = $savedArch
        }
    }

    It "supports both -Profile and -DpiProfile without colliding with automatic `$PROFILE" {
        $savedProfileVar = $PROFILE
        $a = Resolve-KaanDpiArguments -Profile 'TurkiyeGenel' -DnsBackend 'None'
        $b = Resolve-KaanDpiArguments -DpiProfile 'TurkiyeGenel' -DnsBackend 'None'
        $a | Should -Be '-5 --set-ttl 5'
        $b | Should -Be $a
        $PROFILE | Should -Be $savedProfileVar
    }
}

Describe "Set-WinUtilDNS IPv6-disabled adapter guard" {
    BeforeEach {
        $script:savedSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{
            configs = @{
                dns = @{
                    Cloudflare = [pscustomobject]@{
                        Primary     = '1.1.1.1'
                        Secondary   = '1.0.0.1'
                        Primary6    = '2606:4700:4700::1111'
                        Secondary6  = '2606:4700:4700::1001'
                        DohTemplate = 'https://cloudflare-dns.com/dns-query'
                    }
                }
            }
        }))

        Mock Get-NetAdapter {
            [pscustomobject]@{ Name = 'Ethernet'; Status = 'Up'; ifIndex = 7; InterfaceGuid = '{1234}' }
        }
        Mock Set-DnsClientServerAddress { }
        Mock netsh { }
        Mock Write-WinUtilLog { }
        Mock Write-Warning { }
        Mock Write-Host { }
        Mock Get-Command { $true } -ParameterFilter { $Name -eq 'Add-DnsClientDohServerAddress' }
        Mock Get-Command { $true } -ParameterFilter { $Name -eq 'Get-NetAdapterBinding' }
        Mock Add-DnsClientDohServerAddress { }
        Mock Get-DnsClientDohServerAddress { $null }
        Mock Test-Path { $false }
        Mock New-Item { }
        Mock New-ItemProperty { }
        Mock Clear-DnsClientCache { }
    }
    AfterEach {
        Set-Variable -Name 'sync' -Scope Global -Value ($script:savedSync)
    }

    It "skips IPv6 DNS & DoH when ms_tcpip6 binding is disabled while applying IPv4 cleanly" {
        Mock Get-NetAdapterBinding { [pscustomobject]@{ Name = 'Ethernet'; ComponentID = 'ms_tcpip6'; Enabled = $false } }

        $res = Set-WinUtilDNS -DNSProvider 'Cloudflare'

        $res | Should -BeTrue
        Should -Invoke Set-DnsClientServerAddress -Times 1 -Exactly -ParameterFilter {
            $InterfaceIndex -eq 7 -and $ServerAddresses[0] -eq '1.1.1.1'
        }
        Should -Invoke Set-DnsClientServerAddress -Times 0 -Exactly -ParameterFilter {
            $ServerAddresses[0] -eq '2606:4700:4700::1111'
        }
        Should -Invoke Add-DnsClientDohServerAddress -Times 2 -Exactly
    }

    It "skips netsh ipv6 reset in DHCP mode when ms_tcpip6 is disabled" {
        Mock Get-NetAdapterBinding { [pscustomobject]@{ Name = 'Ethernet'; ComponentID = 'ms_tcpip6'; Enabled = $false } }

        $res = Set-WinUtilDNS -DNSProvider 'DHCP'

        $res | Should -BeTrue
        Should -Invoke netsh -Times 1 -Exactly -ParameterFilter { $Arguments[1] -eq 'ip' }
        Should -Invoke netsh -Times 0 -Exactly -ParameterFilter { $Arguments[1] -eq 'ipv6' }
    }

    It "continues and returns true if IPv6 Set-DnsClientServerAddress throws even when binding is enabled" {
        Mock Get-NetAdapterBinding { [pscustomobject]@{ Name = 'Ethernet'; ComponentID = 'ms_tcpip6'; Enabled = $true } }
        Mock Set-DnsClientServerAddress {
            if ($ServerAddresses -and $ServerAddresses[0] -like '*:*') { throw 'IPv6 stack disabled' }
        }

        $res = Set-WinUtilDNS -DNSProvider 'Cloudflare'

        $res | Should -BeTrue
        Should -Invoke Write-WinUtilLog -ParameterFilter { $Level -eq 'WARN' -and $Message -match 'IPv6 DNS ayari' }
    }
}

Describe "Disable-KaanCpuParking N100-N305 & AMD X3D guards" {
    BeforeEach {
        $script:savedSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ winutildir = (Join-Path $TestDrive 'winutil') }))
        $script:invocations = [System.Collections.Generic.List[hashtable]]::new()
        Mock Invoke-KaanNativeTool {
            param($FilePath, $Arguments, $Component, $What, $DryRun); $null = $FilePath, $Component, $DryRun;
            $script:invocations.Add(@{ Arguments = $Arguments; What = $What })
            if ($Arguments -contains '/getactivescheme') {
                return [pscustomobject]@{ Success = $true; ExitCode = 0; Output = 'Power Scheme GUID: 8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c  (High performance)' }
            }
            return [pscustomobject]@{ Success = $true; ExitCode = 0; Output = 'OK' }
        }
        Mock Test-KaanIsMobileChassis { $false }
        Mock Set-KaanRegistry { $true }
        Mock Write-KaanUiLog { }
    }
    AfterEach {
        Set-Variable -Name 'sync' -Scope Global -Value ($script:savedSync)
    }

    It "skips HeteroPolicy, SchedPolicy, and ShortSchedPolicy for Intel N100/N305 non-HT E-core CPUs" {
        Mock Get-KaanCachedCimInstance {
            [pscustomobject]@{ Name = 'Intel(R) Processor N100'; NumberOfCores = 4; NumberOfLogicalProcessors = 4 }
        } -ParameterFilter { $ClassName -eq 'Win32_Processor' }

        $res = Disable-KaanCpuParking -DryRun:$false
        $res | Should -BeTrue

        $acCalls = $script:invocations | Where-Object { $_.Arguments -contains '/setacvalueindex' }
        ($acCalls | Where-Object { $_.Arguments -contains '7f2f5cfa-f10c-4823-b5e1-e93ae85f46b5' }) | Should -BeNullOrEmpty
        ($acCalls | Where-Object { $_.Arguments -contains '93b8b6dc-0698-4d1c-9ee4-0644e900c85d' }) | Should -BeNullOrEmpty
        ($acCalls | Where-Object { $_.Arguments -contains 'bae08b81-2d5e-4688-ad6a-13243356654b' }) | Should -BeNullOrEmpty
    }

    It "switches AMD Dual-CCD X3D to Balanced scheme and warns if amd3dvcache or GameBar is missing" {
        Mock Get-KaanCachedCimInstance {
            [pscustomobject]@{ Name = 'AMD Ryzen 9 7950X3D 16-Core Processor'; NumberOfCores = 16; NumberOfLogicalProcessors = 32 }
        } -ParameterFilter { $ClassName -eq 'Win32_Processor' }
        Mock Get-Service { $null } -ParameterFilter { $Name -eq 'amd3dvcache' }
        Mock Get-AppxPackage { $null } -ParameterFilter { $Name -eq 'Microsoft.XboxGamingOverlay' }

        $res = Disable-KaanCpuParking -DryRun:$false
        $res | Should -BeTrue

        $balancedSwitch = $script:invocations | Where-Object { $_.Arguments -contains '-setactive' -and $_.Arguments -contains '381b4222-f694-41f0-9685-ff5bb260df2e' }
        $balancedSwitch | Should -Not -BeNullOrEmpty
        Should -Invoke Write-KaanUiLog -ParameterFilter { $Level -eq 'WARN' -and $Message -match 'amd3dvcache' }
        Should -Invoke Write-KaanUiLog -ParameterFilter { $Level -eq 'WARN' -and $Message -match 'XboxGamingOverlay' }
    }
}

Describe "Win10/11 ISO, ARM64 autounattend.xml & Invoke-WinUtilISOScript" {
    BeforeAll {
        $script:unattendPath = Join-Path $script:repoRoot 'tools\autounattend.xml'
    }

    It "maps both Windows 10 and Windows 11 edition names in Get-WinUtilEditionIdFromName" {
        Get-WinUtilEditionIdFromName -EditionName 'Windows 10 Pro' | Should -Be 'Professional'
        Get-WinUtilEditionIdFromName -EditionName 'Windows 10 Home' | Should -Be 'Core'
        Get-WinUtilEditionIdFromName -EditionName 'Windows 10 Enterprise LTSC' | Should -Be 'EnterpriseS'
        Get-WinUtilEditionIdFromName -EditionName 'Windows 11 Pro' | Should -Be 'Professional'
    }

    It "supports Windows 10+11 and UEFI-only bootdata when etfsboot.com is absent in Invoke-WinUtilISO.ps1" {
        $isoSource = Get-Content -LiteralPath (Join-Path $script:repoRoot 'functions\private\Invoke-WinUtilISO.ps1') -Raw
        $isoSource | Should -Match 'Windows\\s\*\(\?:10\|11\)'
        $isoSource | Should -Match '1#pEF,e,b'
    }

    It "includes both amd64 and arm64 components in tools/autounattend.xml without Education/ViVeTool/unguarded Home hazards" {
        $rawXml = Get-Content -LiteralPath $script:unattendPath -Raw
        [xml]$xml = $rawXml
        $nsMgr = New-Object System.Xml.XmlNamespaceManager($xml.NameTable)
        $nsMgr.AddNamespace('u', 'urn:schemas-microsoft-com:unattend')

        $xml.SelectNodes('/u:unattend/u:settings[@pass="windowsPE"]/u:component[@name="Microsoft-Windows-Setup" and @processorArchitecture="amd64"]', $nsMgr).Count | Should -Be 1
        $xml.SelectNodes('/u:unattend/u:settings[@pass="windowsPE"]/u:component[@name="Microsoft-Windows-Setup" and @processorArchitecture="arm64"]', $nsMgr).Count | Should -Be 1
        $xml.SelectNodes('/u:unattend/u:settings[@pass="specialize"]/u:component[@name="Microsoft-Windows-Deployment" and @processorArchitecture="arm64"]', $nsMgr).Count | Should -Be 1
        $xml.SelectNodes('/u:unattend/u:settings[@pass="oobeSystem"]/u:component[@name="Microsoft-Windows-Shell-Setup" and @processorArchitecture="arm64"]', $nsMgr).Count | Should -Be 1

        $rawXml | Should -Not -Match 'IsEducationEnvironment'
        $rawXml | Should -Not -Match 'ViVeTool'
        $rawXml | Should -Not -Match 'Invoke-WebRequest'
        $rawXml | Should -Match 'SysWOW64\\OneDriveSetup\.exe'
        $rawXml | Should -Match 'Get-Command\s+-Name\s+''Get-BitLockerVolume'''
    }

    It "updates both amd64 and arm64 Setup nodes in Invoke-WinUtilISOScript" {
        $contentRoot = Join-Path $TestDrive ("IsoMultiArch_" + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $contentRoot -Force | Out-Null

        Invoke-WinUtilISOScript -ISOContentsDir $contentRoot -AutoUnattendXml (Get-Content -LiteralPath $script:unattendPath -Raw) -InstallEditionId 'Professional' -InstallImageIndex 3

        [xml]$patched = Get-Content -LiteralPath (Join-Path $contentRoot 'autounattend.xml') -Raw
        $nsMgr = New-Object System.Xml.XmlNamespaceManager($patched.NameTable)
        $nsMgr.AddNamespace('u', 'urn:schemas-microsoft-com:unattend')

        $ucsNodes = @($patched.SelectNodes('/u:unattend/u:settings[@pass="windowsPE"]/u:component[@name="Microsoft-Windows-Setup"]/u:UseConfigurationSet', $nsMgr))
        $ucsNodes.Count | Should -Be 2
        foreach ($node in $ucsNodes) {
            $node.InnerText | Should -Be 'true'
        }

        $idxValues = @($patched.SelectNodes('/u:unattend/u:settings[@pass="windowsPE"]/u:component[@name="Microsoft-Windows-Setup"]/u:ImageInstall/u:OSImage/u:InstallFrom/u:MetaData/u:Value', $nsMgr))
        $idxValues.Count | Should -Be 2
        foreach ($v in $idxValues) {
            $v.InnerText | Should -Be '3'
        }
    }

    It "guards OneDriveSetup.exe across System32 and SysWOW64 in Invoke-WinUtilISOScript post-install script" {
        $contentRoot = Join-Path $TestDrive ("IsoOneDrive_" + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $contentRoot -Force | Out-Null

        Invoke-WinUtilISOScript -ISOContentsDir $contentRoot -AutoUnattendXml (Get-Content -LiteralPath $script:unattendPath -Raw) -InstallEditionId 'Professional' -InstallImageIndex 3

        $postInstallPath = Join-Path $contentRoot 'sources\$OEM$\$$\Setup\Scripts\WinUtil-PostInstall.ps1'
        Test-Path -LiteralPath $postInstallPath -PathType Leaf | Should -BeTrue
        $postInstallRaw = Get-Content -LiteralPath $postInstallPath -Raw
        $postInstallRaw | Should -Match 'System32\\OneDriveSetup\.exe'
        $postInstallRaw | Should -Match 'SysWOW64\\OneDriveSetup\.exe'
        $postInstallRaw | Should -Match 'Test-Path\s+-LiteralPath\s+\$oneDrivePath\s+-PathType\s+Leaf'
        $postInstallRaw | Should -Not -Match "Start-Process\s+-FilePath\s+'C:\\Windows\\System32\\OneDriveSetup\.exe'"
    }
}
