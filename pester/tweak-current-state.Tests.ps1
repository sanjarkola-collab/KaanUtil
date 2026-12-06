Describe "Get-KaanTweakCurrentState" {
    BeforeAll {
        $script:repoRoot = Split-Path -Parent $PSScriptRoot
        . (Join-Path $script:repoRoot "functions\public\Get-KaanSystemProfile.ps1")
        . (Join-Path $script:repoRoot "functions\private\Test-KaanTweakOsCompatibility.ps1")
        . (Join-Path $script:repoRoot "functions\public\Get-KaanTweakCurrentState.ps1")

        $script:testRootPath = "HKCU:\Software\KaanUtilTest\CurrentState_{0}" -f ([guid]::NewGuid().ToString("N"))
        New-Item -Path $script:testRootPath -Force | Out-Null

        $script:proProfile = [pscustomobject]@{
            BuildNumber     = 26100
            EditionId       = 'Professional'
            EditionCategory = 'Pro'
            ChassisType     = 'Desktop'
            CpuTraits       = @()
            RamGB           = 32
            SupportsS3      = $false
        }
        $script:ltscProfile = [pscustomobject]@{
            BuildNumber     = 26100
            EditionId       = 'EnterpriseS'
            EditionCategory = 'LTSC'
            ChassisType     = 'Desktop'
            CpuTraits       = @()
            RamGB           = 32
            SupportsS3      = $false
        }
    }

    AfterAll {
        if (-not [string]::IsNullOrWhiteSpace($script:testRootPath)) {
            Remove-Item -Path $script:testRootPath -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It "returns Blocked when Test-KaanTweakOsCompatibility marks the tweak incompatible" {
        $entry = [pscustomobject]@{
            Content  = "Win11 Future"
            MinBuild = 99999
            registry = @([pscustomobject]@{ Path = $script:testRootPath; Name = "V"; Value = "1"; Type = "DWord" })
        }

        Get-KaanTweakCurrentState -TweakEntry $entry -TweakKey "WPFTweaksFuture" -SystemProfile $script:proProfile | Should -Be "Blocked"
    }

    It "returns Unknown for script-only tweaks without declarative registry or service targets" {
        $entry = [pscustomobject]@{
            Content      = "Script Only"
            InvokeScript = @("Write-Host 'hi'")
        }

        Get-KaanTweakCurrentState -TweakEntry $entry -TweakKey "WPFTweaksScriptOnly" -SystemProfile $script:proProfile | Should -Be "Unknown"
    }

    It "probes declarative registry values including missing parent keys, numeric/hex normalization, and RemoveEntry" {
        $subKey = Join-Path $script:testRootPath "SubItem"
        $missingEntry = [pscustomobject]@{
            Content  = "Missing Parent"
            registry = @([pscustomobject]@{ Path = (Join-Path $script:testRootPath "DoesNotExist"); Name = "X"; Value = "1"; Type = "DWord" })
        }
        Get-KaanTweakCurrentState -TweakEntry $missingEntry -TweakKey "Missing" -SystemProfile $script:proProfile | Should -Be "NotApplied"

        $removeAbsenceEntry = [pscustomobject]@{
            Content  = "Remove Missing Key"
            registry = @([pscustomobject]@{ Path = (Join-Path $script:testRootPath "DoesNotExist"); Name = "X"; Value = "<RemoveEntry>"; Type = "DWord" })
        }
        Get-KaanTweakCurrentState -TweakEntry $removeAbsenceEntry -TweakKey "RemoveMissing" -SystemProfile $script:proProfile | Should -Be "Applied"

        New-Item -Path $subKey -Force | Out-Null
        Set-ItemProperty -LiteralPath $subKey -Name "HexVal" -Value 38 -Type DWord
        $hexEntry = [pscustomobject]@{
            Content  = "Hex Value"
            registry = @([pscustomobject]@{ Path = $subKey; Name = "HexVal"; Value = "0x26"; Type = "DWord" })
        }
        Get-KaanTweakCurrentState -TweakEntry $hexEntry -TweakKey "Hex" -SystemProfile $script:proProfile | Should -Be "Applied"

        Set-ItemProperty -LiteralPath $subKey -Name "HexVal" -Value 1 -Type DWord
        Get-KaanTweakCurrentState -TweakEntry $hexEntry -TweakKey "Hex" -SystemProfile $script:proProfile | Should -Be "NotApplied"
    }

    It "evaluates AllowTelemetry with edition gating (1 on Home/Pro, 0 on Enterprise/Education/LTSC)" {
        $telKey = Join-Path $script:testRootPath "TelemetryTest"
        New-Item -Path $telKey -Force | Out-Null
        $telEntry = [pscustomobject]@{
            Content  = "Telemetry"
            registry = @([pscustomobject]@{ Path = $telKey; Name = "AllowTelemetry"; Value = "0"; Type = "DWord" })
        }

        Set-ItemProperty -LiteralPath $telKey -Name "AllowTelemetry" -Value 1 -Type DWord
        Get-KaanTweakCurrentState -TweakEntry $telEntry -TweakKey "WPFTweaksTelemetry" -SystemProfile $script:proProfile | Should -Be "Applied"
        Get-KaanTweakCurrentState -TweakEntry $telEntry -TweakKey "WPFTweaksTelemetry" -SystemProfile $script:ltscProfile | Should -Be "NotApplied"

        Set-ItemProperty -LiteralPath $telKey -Name "AllowTelemetry" -Value 0 -Type DWord
        Get-KaanTweakCurrentState -TweakEntry $telEntry -TweakKey "WPFTweaksTelemetry" -SystemProfile $script:ltscProfile | Should -Be "Applied"
    }

    It "probes declarative service startup types" {
        Mock Get-Service {
            [pscustomobject]@{ Name = "KaanMockNonExistentSvc_12345"; StartType = "Manual" }
        } -ParameterFilter { $Name -eq "KaanMockNonExistentSvc_12345" }

        $svcEntry = [pscustomobject]@{
            Content = "Service Check"
            service = @([pscustomobject]@{ Name = "KaanMockNonExistentSvc_12345"; StartupType = "Manual"; OriginalType = "Automatic" })
        }
        Get-KaanTweakCurrentState -TweakEntry $svcEntry -TweakKey "SvcManual" -SystemProfile $script:proProfile | Should -Be "Applied"

        $svcMismatch = [pscustomobject]@{
            Content = "Service Mismatch"
            service = @([pscustomobject]@{ Name = "KaanMockNonExistentSvc_12345"; StartupType = "Disabled"; OriginalType = "Automatic" })
        }
        Get-KaanTweakCurrentState -TweakEntry $svcMismatch -TweakKey "SvcDisabled" -SystemProfile $script:proProfile | Should -Be "NotApplied"
    }

    It "probes high-bit and unsigned QWord and DWord values accurately under en-US and tr-TR cultures" {
        $numKey = Join-Path $script:testRootPath "NumericWidthTest"
        New-Item -Path $numKey -Force | Out-Null

        Set-ItemProperty -LiteralPath $numKey -Name "QwMax" -Value ([int64]-1) -Type QWord
        Set-ItemProperty -LiteralPath $numKey -Name "QwSignBit" -Value ([int64]::MinValue) -Type QWord
        Set-ItemProperty -LiteralPath $numKey -Name "QwZero" -Value ([int64]0) -Type QWord
        Set-ItemProperty -LiteralPath $numKey -Name "QwPos" -Value ([int64]38) -Type QWord
        Set-ItemProperty -LiteralPath $numKey -Name "DwMax" -Value ([int32]-1) -Type DWord
        Set-ItemProperty -LiteralPath $numKey -Name "DwSignBit" -Value ([int32]::MinValue) -Type DWord

        $savedCulture = [System.Threading.Thread]::CurrentThread.CurrentCulture
        try {
            foreach ($cultureName in @('en-US', 'tr-TR')) {
                [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo($cultureName)

                # QWord 0xFFFFFFFFFFFFFFFF with explicit Type='QWord' and omitted Type (GetValueKind=QWord)
                foreach ($expectedQwMax in @('0xFFFFFFFFFFFFFFFF', '18446744073709551615', '-1')) {
                    $eTyped = [pscustomobject]@{ Content = "QwMax"; registry = @([pscustomobject]@{ Path = $numKey; Name = "QwMax"; Value = $expectedQwMax; Type = "QWord" }) }
                    $eUntyped = [pscustomobject]@{ Content = "QwMax"; registry = @([pscustomobject]@{ Path = $numKey; Name = "QwMax"; Value = $expectedQwMax }) }
                    Get-KaanTweakCurrentState -TweakEntry $eTyped -SystemProfile $script:proProfile | Should -Be "Applied" -Because "$cultureName QwMax typed '$expectedQwMax'"
                    Get-KaanTweakCurrentState -TweakEntry $eUntyped -SystemProfile $script:proProfile | Should -Be "Applied" -Because "$cultureName QwMax untyped '$expectedQwMax'"
                }

                # QWord 0x8000000000000000
                foreach ($expectedQwSign in @('0x8000000000000000', '9223372036854775808')) {
                    $eSign = [pscustomobject]@{ Content = "QwSign"; registry = @([pscustomobject]@{ Path = $numKey; Name = "QwSignBit"; Value = $expectedQwSign; Type = "QWord" }) }
                    Get-KaanTweakCurrentState -TweakEntry $eSign -SystemProfile $script:proProfile | Should -Be "Applied" -Because "$cultureName QwSign '$expectedQwSign'"
                }
                $eSignMismatch = [pscustomobject]@{ Content = "QwSign"; registry = @([pscustomobject]@{ Path = $numKey; Name = "QwSignBit"; Value = '0x7FFFFFFFFFFFFFFF'; Type = "QWord" }) }
                Get-KaanTweakCurrentState -TweakEntry $eSignMismatch -SystemProfile $script:proProfile | Should -Be "NotApplied"

                # QWord 0 and standard positive values
                $eQwZero = [pscustomobject]@{ Content = "QwZero"; registry = @([pscustomobject]@{ Path = $numKey; Name = "QwZero"; Value = 0; Type = "QWord" }) }
                Get-KaanTweakCurrentState -TweakEntry $eQwZero -SystemProfile $script:proProfile | Should -Be "Applied"
                $eQwPos = [pscustomobject]@{ Content = "QwPos"; registry = @([pscustomobject]@{ Path = $numKey; Name = "QwPos"; Value = '0x26'; Type = "QWord" }) }
                Get-KaanTweakCurrentState -TweakEntry $eQwPos -SystemProfile $script:proProfile | Should -Be "Applied"

                # DWord high-bit (0xFFFFFFFF, 4294967295, -1, 0x80000000)
                foreach ($expectedDwMax in @('0xFFFFFFFF', '4294967295', '-1')) {
                    $eDwMax = [pscustomobject]@{ Content = "DwMax"; registry = @([pscustomobject]@{ Path = $numKey; Name = "DwMax"; Value = $expectedDwMax; Type = "DWord" }) }
                    Get-KaanTweakCurrentState -TweakEntry $eDwMax -SystemProfile $script:proProfile | Should -Be "Applied" -Because "$cultureName DwMax '$expectedDwMax'"
                }
                $eDwSign = [pscustomobject]@{ Content = "DwSign"; registry = @([pscustomobject]@{ Path = $numKey; Name = "DwSignBit"; Value = '0x80000000'; Type = "DWord" }) }
                Get-KaanTweakCurrentState -TweakEntry $eDwSign -SystemProfile $script:proProfile | Should -Be "Applied"

                # Width isolation: 32-bit DWord 0xFFFFFFFF must not match 64-bit QWord 0xFFFFFFFFFFFFFFFF or -1
                $eWidthMismatch = [pscustomobject]@{ Content = "WidthMismatch"; registry = @([pscustomobject]@{ Path = $numKey; Name = "DwMax"; Value = '0xFFFFFFFFFFFFFFFF'; Type = "QWord" }) }
                Get-KaanTweakCurrentState -TweakEntry $eWidthMismatch -SystemProfile $script:proProfile | Should -Be "NotApplied"
            }
        } finally {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = $savedCulture
        }
    }
}
