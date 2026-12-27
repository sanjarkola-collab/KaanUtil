#===========================================================================
# Tests - Set-KaanSecureDirectory leaves nothing a standard user can take over
#===========================================================================
# ProgramData points into TestDrive. Get-Acl and Set-Acl are replaced: the owners are made up
# and the security descriptors that would be written are recorded, so the run needs no
# elevation and changes no real permission. Directories and junctions are real. The token facts
# (elevation, EnableLUA, FilterAdministratorToken, the current user's SID) are made up too: no
# registry value is read.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\private\Set-KaanSecureDirectory.ps1")
    . (Join-Path $script:repoRoot "functions\private\Test-KaanAdminElevation.ps1")
    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }

    $script:adminsSid = 'S-1-5-32-544'
    $script:userSid = 'S-1-5-21-1000000000-2000000000-3000000000-1001'
    $script:otherSid = 'S-1-5-21-1000000000-2000000000-3000000000-1002'
    $script:builtinAdminSid = 'S-1-5-21-1000000000-2000000000-3000000000-500'
    $script:trustedInstallerSid = 'S-1-5-80-956008885-3418522649-1831038044-1853292631-2271478464'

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

        # Token facts: an elevated process of $script:userSid with UAC on (a split token exists)
        $script:elevated = $true
        $script:currentSid = $script:userSid
        $script:policy = [pscustomobject]@{ EnableLUA = 1 }
        Mock Test-KaanAdminElevation { $script:elevated }
        Mock Get-KaanCurrentUserSid { $script:currentSid }
        Mock Get-ItemProperty { $script:policy }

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

    Context "a standard user acting between the checks and the lock-down" {
        BeforeEach {
            $null = New-Item -ItemType Directory -Path $script:toolbox
            $script:elsewhere = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
            $null = New-Item -ItemType Directory -Path $script:elsewhere
        }

        It "refuses a junction put at its name just before the directory is made" {
            # Set-Acl would lock the junction itself, not the directory the user controls behind it
            Mock Test-Path -ParameterFilter { $PathType -eq 'Container' -and $LiteralPath -eq $script:target } {
                $null = New-Item -ItemType Junction -Path $script:target -Target $script:elsewhere
                $true
            }

            Set-KaanSecureDirectory -Path $script:target | Should -BeFalse

            Test-Path -LiteralPath $script:target | Should -BeFalse
            $aside = @(Get-ChildItem -LiteralPath $script:toolbox -Force | Where-Object { $_.Name -like 'VpnGuard.untrusted-*' })
            $aside.Count | Should -Be 1
            [bool]($aside[0].Attributes -band [System.IO.FileAttributes]::ReparsePoint) | Should -BeTrue
            Test-Path -LiteralPath $script:elsewhere -PathType Container | Should -BeTrue
        }

        It "refuses a new directory a user dropped a file into before it was locked" {
            # Until Set-Acl the new directory still carries ProgramData's right to create files
            Mock Get-Acl -ParameterFilter { [System.IO.Path]::GetFullPath([string]@($LiteralPath)[0]).TrimEnd('\') -eq $script:target } {
                Set-Content -LiteralPath (Join-Path $script:target 'Sysmon64.exe') -Value 'planted'
                New-TestSecurity -OwnerSid $script:adminsSid
            }

            Set-KaanSecureDirectory -Path $script:target | Should -BeFalse

            Test-Path -LiteralPath $script:target | Should -BeFalse
            $aside = @(Get-ChildItem -LiteralPath $script:toolbox -Directory | Where-Object { $_.Name -like 'VpnGuard.untrusted-*' })
            $aside.Count | Should -Be 1
            Test-Path -LiteralPath (Join-Path $aside[0].FullName 'Sysmon64.exe') | Should -BeTrue
        }

        It "refuses a directory a user made again, filled, right after the untrusted one was set aside" {
            $null = New-Item -ItemType Directory -Path $script:target
            $script:owners[$script:target] = $script:userSid
            Mock Write-KaanUiLog -ParameterFilter { $Message -like 'Sahibi guvenilmeyen*' } {
                $null = New-Item -ItemType Directory -Path $script:target
                Set-Content -LiteralPath (Join-Path $script:target 'KaanVpnGuard.ps1') -Value 'planted'
            }

            Set-KaanSecureDirectory -Path $script:target | Should -BeFalse

            Test-Path -LiteralPath $script:target | Should -BeFalse
            @(Get-ChildItem -LiteralPath $script:toolbox -Directory | Where-Object { $_.Name -like 'VpnGuard.untrusted-*' }).Count | Should -Be 2
        }

        It "keeps what a directory Administrators already own holds" {
            $null = New-Item -ItemType Directory -Path $script:target
            Set-Content -LiteralPath (Join-Path $script:target 'KaanVpnGuard.ps1') -Value 'ours'

            Set-KaanSecureDirectory -Path $script:target | Should -BeTrue

            Test-Path -LiteralPath (Join-Path $script:target 'KaanVpnGuard.ps1') | Should -BeTrue
            @(Get-ChildItem -LiteralPath $script:toolbox | Where-Object { $_.Name -like 'VpnGuard.untrusted-*' }).Count | Should -Be 0
        }
    }

    Context "a directory the current user owns, by token" {
        BeforeEach {
            # Without a split token the user's own elevated processes create these; with one, only a
            # standard (unelevated) process can
            $null = New-Item -ItemType Directory -Path $script:toolbox
            $null = New-Item -ItemType Directory -Path $script:target
            Set-Content -LiteralPath (Join-Path $script:target 'state.json') -Value 'ours'
            $script:owners[$script:target] = $script:userSid
            $script:asideQuery = { @(Get-ChildItem -LiteralPath $script:toolbox -Directory | Where-Object { $_.Name -like 'VpnGuard.untrusted-*' }) }
        }

        It "sets it aside while UAC is on" {
            $script:policy = [pscustomobject]@{ EnableLUA = 1 }

            Set-KaanSecureDirectory -Path $script:target | Should -BeTrue

            Test-Path -LiteralPath (Join-Path $script:target 'state.json') | Should -BeFalse
            @(& $script:asideQuery).Count | Should -Be 1
        }

        It "keeps it, with what it holds, when UAC is off and the process is elevated" {
            $script:policy = [pscustomobject]@{ EnableLUA = 0 }

            Set-KaanSecureDirectory -Path $script:target | Should -BeTrue

            Test-Path -LiteralPath (Join-Path $script:target 'state.json') | Should -BeTrue
            @(& $script:asideQuery).Count | Should -Be 0
            # Still locked down: the owner becomes Administrators
            $entry = @($script:written | Where-Object { $_.Path -eq $script:target })
            $entry.Count | Should -Be 1
            $entry[0].Owner | Should -Be $script:adminsSid
            $entry[0].Protected | Should -BeTrue
        }

        It "keeps it for the built-in Administrator that has no Admin Approval Mode" {
            $script:currentSid = $script:builtinAdminSid
            $script:owners[$script:target] = $script:builtinAdminSid
            $script:policy = [pscustomobject]@{ EnableLUA = 1 }

            Set-KaanSecureDirectory -Path $script:target | Should -BeTrue

            Test-Path -LiteralPath (Join-Path $script:target 'state.json') | Should -BeTrue
            @(& $script:asideQuery).Count | Should -Be 0
        }

        It "sets it aside for the built-in Administrator when Admin Approval Mode is on" {
            $script:currentSid = $script:builtinAdminSid
            $script:owners[$script:target] = $script:builtinAdminSid
            $script:policy = [pscustomobject]@{ EnableLUA = 1; FilterAdministratorToken = 1 }

            Set-KaanSecureDirectory -Path $script:target | Should -BeTrue

            Test-Path -LiteralPath (Join-Path $script:target 'state.json') | Should -BeFalse
            @(& $script:asideQuery).Count | Should -Be 1
        }

        It "sets aside one another user owns, even when UAC is off" {
            $script:policy = [pscustomobject]@{ EnableLUA = 0 }
            $script:owners[$script:target] = $script:otherSid

            Set-KaanSecureDirectory -Path $script:target | Should -BeTrue

            Test-Path -LiteralPath (Join-Path $script:target 'state.json') | Should -BeFalse
            @(& $script:asideQuery).Count | Should -Be 1
        }

        It "does not trust the user when UAC is off but the process is not elevated" {
            $script:policy = [pscustomobject]@{ EnableLUA = 0 }
            $script:elevated = $false

            Set-KaanSecureDirectory -Path $script:target | Should -BeTrue

            Test-Path -LiteralPath (Join-Path $script:target 'state.json') | Should -BeFalse
            @(& $script:asideQuery).Count | Should -Be 1
        }

        It "does not harden or set aside the shared parent the user owns when UAC is off" {
            # The parent holds the state of every module that shares it: it must survive as it is
            $script:policy = [pscustomobject]@{ EnableLUA = 0 }
            $script:owners[$script:toolbox] = $script:userSid

            Set-KaanSecureDirectory -Path $script:target | Should -BeTrue

            Test-Path -LiteralPath $script:toolbox -PathType Container | Should -BeTrue
            @(Get-ChildItem -LiteralPath $script:programData -Directory | Where-Object { $_.Name -like 'KaanToolbox.untrusted-*' }).Count | Should -Be 0
            @($script:written | Where-Object { $_.Path -eq $script:toolbox }).Count | Should -Be 0
        }

        It "still hardens the shared parent the user owns while UAC is on" {
            $script:policy = [pscustomobject]@{ EnableLUA = 1 }
            $script:owners[$script:toolbox] = $script:userSid

            Set-KaanSecureDirectory -Path $script:target | Should -BeTrue

            @($script:written | Where-Object { $_.Path -eq $script:toolbox }).Count | Should -Be 1
        }
    }
}

Describe "Test-KaanNoSplitAdminToken" {
    BeforeEach {
        $script:elevated = $true
        $script:currentSid = $script:userSid
        $script:policy = $null
        Mock Test-KaanAdminElevation { $script:elevated }
        Mock Get-KaanCurrentUserSid { $script:currentSid }
        Mock Get-ItemProperty { $script:policy }
    }

    It "is false for a process that is not elevated, without reading the registry" {
        $script:elevated = $false
        $script:policy = [pscustomobject]@{ EnableLUA = 0 }

        Test-KaanNoSplitAdminToken | Should -BeFalse

        Should -Invoke Get-ItemProperty -Times 0 -Exactly
    }

    It "is true when EnableLUA is 0" {
        $script:policy = [pscustomobject]@{ EnableLUA = 0 }

        Test-KaanNoSplitAdminToken | Should -BeTrue
    }

    It "is false for an ordinary administrator while UAC is on" {
        $script:policy = [pscustomobject]@{ EnableLUA = 1 }

        Test-KaanNoSplitAdminToken | Should -BeFalse
    }

    It "counts a missing EnableLUA as UAC on" {
        $script:policy = [pscustomobject]@{ }

        Test-KaanNoSplitAdminToken | Should -BeFalse
    }

    It "counts an unreadable policy key as UAC on for an ordinary administrator" {
        $script:policy = $null

        Test-KaanNoSplitAdminToken | Should -BeFalse
    }

    It "is true for the built-in Administrator (RID 500) when FilterAdministratorToken is missing" {
        $script:currentSid = $script:builtinAdminSid
        $script:policy = [pscustomobject]@{ EnableLUA = 1 }

        Test-KaanNoSplitAdminToken | Should -BeTrue
    }

    It "is true for the built-in Administrator when FilterAdministratorToken is 0" {
        $script:currentSid = $script:builtinAdminSid
        $script:policy = [pscustomobject]@{ EnableLUA = 1; FilterAdministratorToken = 0 }

        Test-KaanNoSplitAdminToken | Should -BeTrue
    }

    It "is false for the built-in Administrator when FilterAdministratorToken is 1" {
        $script:currentSid = $script:builtinAdminSid
        $script:policy = [pscustomobject]@{ EnableLUA = 1; FilterAdministratorToken = 1 }

        Test-KaanNoSplitAdminToken | Should -BeFalse
    }

    It "does not take another account for the built-in Administrator just because its RID ends in 500" {
        $script:currentSid = 'S-1-5-21-1000000000-2000000000-3000000000-1500'
        $script:policy = [pscustomobject]@{ EnableLUA = 1 }

        Test-KaanNoSplitAdminToken | Should -BeFalse
    }

    It "is false for an ordinary administrator even when FilterAdministratorToken is 0" {
        $script:policy = [pscustomobject]@{ EnableLUA = 1; FilterAdministratorToken = 0 }

        Test-KaanNoSplitAdminToken | Should -BeFalse
    }

    It "is false when the policy key cannot be read at all" {
        $script:currentSid = $script:builtinAdminSid
        Mock Get-ItemProperty { throw 'Access denied' }

        Test-KaanNoSplitAdminToken | Should -BeFalse
    }

    It "is false when the elevation check fails" {
        $script:policy = [pscustomobject]@{ EnableLUA = 0 }
        Mock Test-KaanAdminElevation { throw 'identity unavailable' }

        Test-KaanNoSplitAdminToken | Should -BeFalse
    }

    It "is false when the user SID cannot be read" {
        $script:policy = [pscustomobject]@{ EnableLUA = 1 }
        Mock Get-KaanCurrentUserSid { throw 'identity unavailable' }

        Test-KaanNoSplitAdminToken | Should -BeFalse
    }

    It "only reads the UAC policy key and writes nothing" {
        Mock Set-ItemProperty { }
        Mock New-ItemProperty { }
        Mock Remove-ItemProperty { }
        $script:policy = [pscustomobject]@{ EnableLUA = 0 }

        Test-KaanNoSplitAdminToken | Should -BeTrue

        Should -Invoke Get-ItemProperty -Times 1 -Exactly -ParameterFilter { $Path -eq 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System' }
        Should -Invoke Set-ItemProperty -Times 0 -Exactly
        Should -Invoke New-ItemProperty -Times 0 -Exactly
        Should -Invoke Remove-ItemProperty -Times 0 -Exactly
    }
}

Describe "Get-KaanTrustedOwnerSid" {
    BeforeEach {
        Mock Get-KaanCurrentUserSid { $script:userSid }
    }

    It "lists SYSTEM, Administrators and TrustedInstaller only when a split token exists" {
        Mock Test-KaanNoSplitAdminToken { $false }

        $owners = @(Get-KaanTrustedOwnerSid)

        $owners | Should -Be @('S-1-5-18', $script:adminsSid, $script:trustedInstallerSid)
        $owners | Should -Not -Contain $script:userSid
    }

    It "adds the current user when there is no split token" {
        Mock Test-KaanNoSplitAdminToken { $true }

        $owners = @(Get-KaanTrustedOwnerSid)

        $owners.Count | Should -Be 4
        $owners | Should -Contain 'S-1-5-18'
        $owners | Should -Contain $script:adminsSid
        $owners | Should -Contain $script:trustedInstallerSid
        $owners | Should -Contain $script:userSid
    }

    It "keeps to the fixed list when the user SID cannot be read" {
        Mock Test-KaanNoSplitAdminToken { $true }
        Mock Get-KaanCurrentUserSid { throw 'identity unavailable' }

        @(Get-KaanTrustedOwnerSid).Count | Should -Be 3
    }
}
