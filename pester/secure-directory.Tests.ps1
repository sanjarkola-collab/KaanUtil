#===========================================================================
# Tests - Set-KaanSecureDirectory leaves nothing a standard user can take over
#===========================================================================
# ProgramData points into TestDrive. Get-Acl and Set-Acl are replaced: the owners are made up
# and the security descriptors that would be written are recorded, so the run needs no
# elevation and changes no real permission. Directories and junctions are real.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\private\Set-KaanSecureDirectory.ps1")
    function Write-KaanUiLog { param($Level, $Component, $Message) }

    $script:adminsSid = 'S-1-5-32-544'
    $script:userSid = 'S-1-5-21-1000000000-2000000000-3000000000-1001'

    function script:New-TestSecurity {
        param([string]$OwnerSid)
        $security = New-Object System.Security.AccessControl.DirectorySecurity
        $security.SetOwner((New-Object System.Security.Principal.SecurityIdentifier($OwnerSid)))
        $security
    }
}

Describe "Set-KaanSecureDirectory" {
    BeforeEach {
        $script:savedProgramData = $env:ProgramData
        $script:programData = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $script:programData
        $env:ProgramData = $script:programData
        $script:toolbox = Join-Path $script:programData 'KaanToolbox'
        $script:target = Join-Path $script:toolbox 'VpnGuard'

        # Who owns what; anything not listed is owned by Administrators
        $script:owners = @{}
        $script:written = [System.Collections.Generic.List[object]]::new()
        Mock Write-KaanUiLog { }
        Mock Get-Acl {
            $path = [System.IO.Path]::GetFullPath([string]@($LiteralPath)[0]).TrimEnd('\')
            $owner = if ($script:owners.ContainsKey($path)) { $script:owners[$path] } else { $script:adminsSid }
            New-TestSecurity -OwnerSid $owner
        }
        Mock Set-Acl {
            $script:written.Add([pscustomobject]@{
                Path      = [System.IO.Path]::GetFullPath([string]@($LiteralPath)[0]).TrimEnd('\')
                Owner     = $AclObject.GetOwner([System.Security.Principal.SecurityIdentifier]).Value
                Protected = $AclObject.AreAccessRulesProtected
                Rules     = @($AclObject.GetAccessRules($true, $false, [System.Security.Principal.SecurityIdentifier]) |
                    ForEach-Object { '{0}={1}' -f $_.IdentityReference.Value, $_.FileSystemRights })
            })
        }
    }

    AfterEach { $env:ProgramData = $script:savedProgramData }

    It "makes Administrators the owner of the directory it creates" {
        # With the 'object creator' default-owner policy the new directory is owned by the user
        $script:owners[$script:target] = $script:userSid

        Set-KaanSecureDirectory -Path $script:target | Should -BeTrue

        $entry = @($script:written | Where-Object { $_.Path -eq $script:target })
        $entry.Count | Should -Be 1
        $entry[0].Owner | Should -Be $script:adminsSid
        $entry[0].Protected | Should -BeTrue
        $entry[0].Rules | Should -Contain 'S-1-5-32-545=ReadAndExecute, Synchronize'
    }

    It "hardens a parent directory a standard user created" {
        $null = New-Item -ItemType Directory -Path $script:toolbox
        $script:owners[$script:toolbox] = $script:userSid

        Set-KaanSecureDirectory -Path $script:target | Should -BeTrue

        $parent = @($script:written | Where-Object { $_.Path -eq $script:toolbox })
        $parent.Count | Should -Be 1
        $parent[0].Owner | Should -Be $script:adminsSid
        $parent[0].Protected | Should -BeTrue
    }

    It "leaves a parent Administrators own as it is" {
        $null = New-Item -ItemType Directory -Path $script:toolbox

        Set-KaanSecureDirectory -Path $script:target | Should -BeTrue

        @($script:written | Where-Object { $_.Path -eq $script:toolbox }).Count | Should -Be 0
    }

    It "sets aside a directory a standard user created first, with what it holds" {
        $null = New-Item -ItemType Directory -Path $script:target -Force
        $null = New-Item -ItemType File -Path (Join-Path $script:target 'KaanVpnGuard.ps1')
        $script:owners[$script:target] = $script:userSid

        Set-KaanSecureDirectory -Path $script:target | Should -BeTrue

        Test-Path -LiteralPath (Join-Path $script:target 'KaanVpnGuard.ps1') | Should -BeFalse
        $aside = @(Get-ChildItem -LiteralPath $script:toolbox -Directory | Where-Object { $_.Name -like 'VpnGuard.untrusted-*' })
        $aside.Count | Should -Be 1
        Test-Path -LiteralPath (Join-Path $aside[0].FullName 'KaanVpnGuard.ps1') | Should -BeTrue
    }

    It "refuses a parent that is a junction" {
        $elsewhere = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $elsewhere
        $null = New-Item -ItemType Junction -Path $script:toolbox -Target $elsewhere

        Set-KaanSecureDirectory -Path $script:target | Should -BeFalse

        $script:written.Count | Should -Be 0
        Test-Path -LiteralPath (Join-Path $elsewhere 'VpnGuard') | Should -BeFalse
    }
}
