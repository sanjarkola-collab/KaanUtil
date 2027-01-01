function Set-WinUtilRegistry {
    <#

    .SYNOPSIS
        Modifies the registry based on the given inputs

    .PARAMETER Name
        The name of the key to modify

    .PARAMETER Path
        The path to the key

    .PARAMETER Type
        The type of value to set the key to

    .PARAMETER Value
        The value to set the key to

    .EXAMPLE
        Set-WinUtilRegistry -Name "PublishUserActivities" -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\System" -Type "DWord" -Value "0"

    #>
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param (
        $Name,
        $Path,
        $Type,
        $Value
    )

    try {
        if(!(Test-Path -Path 'HKU:\')) {New-PSDrive -PSProvider Registry -Name HKU -Root HKEY_USERS -ErrorAction SilentlyContinue | Out-Null}
        if(!(Test-Path -Path 'HKCR:\')) {New-PSDrive -PSProvider Registry -Name HKCR -Root HKEY_CLASSES_ROOT -ErrorAction SilentlyContinue | Out-Null}

        if ($Path -match '^(HKCU:|HKEY_CURRENT_USER\\)' -and (Get-Command Resolve-KaanRegistryTarget -ErrorAction SilentlyContinue)) {
            $target = Resolve-KaanRegistryTarget -Path $Path
            if ($target -and $target.Ok -and -not [string]::IsNullOrWhiteSpace($target.ResolvedPath)) {
                $Path = $target.ResolvedPath
            }
        } elseif ($Path -match '^HKEY_LOCAL_MACHINE\\') {
            $Path = $Path -replace '^HKEY_LOCAL_MACHINE\\', 'HKLM:\'
        }

        $null = $Type
        $writeBody = {
        $hasPathWildcard = [System.Management.Automation.WildcardPattern]::ContainsWildcardCharacters([string]$Path)
        $pathArg = if ($hasPathWildcard) { @{ LiteralPath = $Path } } else { @{ Path = $Path } }

        if ($Value -isnot [string] -or $Value -ne "<RemoveEntry>") {
            if (!(Test-Path @pathArg)) {
                Write-Host "$Path was not found. Creating..."
                Write-WinUtilLog -Component "Registry" -Message "Creating registry path: $Path"
                New-Item -Path $Path -Force -ErrorAction Stop | Out-Null
            }

            Write-Host "Set $Path\$Name to $Value"
            Write-WinUtilLog -Component "Registry" -Message "Setting $Path\$Name ($Type) to $Value"
            $writeValue = $Value
            $parsedExpectedInt64 = $null
            if ($Type -in @('DWord', 'QWord')) {
                if ($Value -is [string] -and $Value.Trim().StartsWith('0x', [System.StringComparison]::OrdinalIgnoreCase)) {
                    $hexStr = $Value.Trim().Substring(2)
                    if ($Type -eq 'DWord') {
                        $u32 = [uint32]0
                        if ([uint32]::TryParse($hexStr, [System.Globalization.NumberStyles]::HexNumber, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$u32)) {
                            $parsedExpectedInt64 = [int64]$u32
                            $writeValue = [System.BitConverter]::ToInt32([System.BitConverter]::GetBytes($u32), 0)
                        }
                    } else {
                        $u64 = [uint64]0
                        if ([uint64]::TryParse($hexStr, [System.Globalization.NumberStyles]::HexNumber, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$u64)) {
                            $parsedExpectedInt64 = [System.BitConverter]::ToInt64([System.BitConverter]::GetBytes($u64), 0)
                            $writeValue = $parsedExpectedInt64
                        }
                    }
                } elseif ($Type -eq 'DWord' -and ($Value -is [int64] -or $Value -is [uint32] -or $Value -is [uint64] -or $Value -is [decimal])) {
                    $dwNumeric = [int64]$Value
                    $parsedExpectedInt64 = $dwNumeric
                    if ($dwNumeric -gt [int32]::MaxValue -and $dwNumeric -le [uint32]::MaxValue) {
                        $writeValue = [System.BitConverter]::ToInt32([System.BitConverter]::GetBytes([uint32]$dwNumeric), 0)
                    }
                } elseif ($Type -eq 'DWord' -and $Value -is [string]) {
                    $dwParsed = [int64]0
                    if ([int64]::TryParse($Value.Trim(), [System.Globalization.NumberStyles]::Integer, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$dwParsed)) {
                        $parsedExpectedInt64 = $dwParsed
                        if ($dwParsed -gt [int32]::MaxValue -and $dwParsed -le [uint32]::MaxValue) {
                            $writeValue = [System.BitConverter]::ToInt32([System.BitConverter]::GetBytes([uint32]$dwParsed), 0)
                        }
                    }
                }
            }
            Set-ItemProperty @pathArg -Name $Name -Type $Type -Value $writeValue -Force -ErrorAction Stop | Out-Null

            # T006: Registry verification
            $verify = Get-ItemProperty @pathArg -Name $Name -ErrorAction SilentlyContinue
            $verified = $false
            if ($null -ne $verify) {
                $verifyProp = $verify.PSObject.Properties[$Name]
                $actualValue = if ($null -ne $verifyProp) { $verifyProp.Value } else { $verify.$Name }
                if ($Type -eq 'MultiString' -and $null -ne $verifyProp) {
                    $expArr = @($Value | ForEach-Object { [string]$_ })
                    $actArr = @($actualValue | ForEach-Object { [string]$_ })
                    if ($expArr.Count -eq $actArr.Count -and (($expArr -join "`0") -ceq ($actArr -join "`0"))) {
                        $verified = $true
                    }
                } elseif ($null -ne $verifyProp -and [string]$actualValue -eq [string]$Value) {
                    $verified = $true
                } elseif ($Type -eq 'ExpandString') {
                    $regKey = $null
                    try {
                        $regKey = Get-Item -LiteralPath $Path -ErrorAction SilentlyContinue
                        if ($null -ne $regKey -and $regKey -is [Microsoft.Win32.RegistryKey]) {
                            $lookupName = if ([string]::Equals([string]$Name, '(Default)', [System.StringComparison]::OrdinalIgnoreCase) -or [string]::IsNullOrEmpty([string]$Name)) { '' } else { [string]$Name }
                            $rawKind = $regKey.GetValueKind($lookupName)
                            $rawExpand = $regKey.GetValue($lookupName, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
                            if ($rawKind -eq [Microsoft.Win32.RegistryValueKind]::ExpandString -and $null -ne $rawExpand -and [string]$rawExpand -eq [string]$Value) {
                                $verified = $true
                            }
                        }
                    } catch {
                        $verified = $false
                    } finally {
                        if ($null -ne $regKey -and $regKey -is [System.IDisposable]) {
                            $regKey.Dispose()
                        }
                    }
                } elseif ($Type -eq 'DWord' -and $null -ne $verifyProp -and $null -ne $actualValue -and $null -ne $Value) {
                    try {
                        $expectedBase = if ($null -ne $parsedExpectedInt64) { $parsedExpectedInt64 } else { [int64]$Value }
                        $expectedDword = ($expectedBase -band 0xFFFFFFFFL)
                        $actualDword = ([int64]$actualValue -band 0xFFFFFFFFL)
                        if ($actualDword -eq $expectedDword) {
                            $verified = $true
                        }
                    } catch {
                        $verified = $false
                    }
                } elseif ($Type -eq 'QWord' -and $null -ne $verifyProp -and $null -ne $actualValue -and $null -ne $Value) {
                    try {
                        $toUInt64 = {
                            param($InputVal)
                            if ($InputVal -is [uint64]) { return [uint64]$InputVal }
                            if ($InputVal -is [int64] -or $InputVal -is [int32]) {
                                return [System.BitConverter]::ToUInt64([System.BitConverter]::GetBytes([int64]$InputVal), 0)
                            }
                            $strVal = ([string]$InputVal).Trim()
                            if ($strVal.StartsWith('0x', [System.StringComparison]::OrdinalIgnoreCase)) {
                                $parsedHexU64 = [uint64]0
                                if ([uint64]::TryParse($strVal.Substring(2), [System.Globalization.NumberStyles]::HexNumber, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$parsedHexU64)) {
                                    return $parsedHexU64
                                }
                            }
                            $parsedSigned = [int64]0
                            if ([int64]::TryParse($strVal, [System.Globalization.NumberStyles]::Integer, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$parsedSigned)) {
                                return [System.BitConverter]::ToUInt64([System.BitConverter]::GetBytes($parsedSigned), 0)
                            }
                            return [uint64]$InputVal
                        }
                        if ((& $toUInt64 $actualValue) -eq (& $toUInt64 $Value)) {
                            $verified = $true
                        }
                    } catch {
                        $verified = $false
                    }
                }
            }
            if (-not $verified) {
                throw "Registry value $Path\$Name could not be verified after write."
            }
        }
        else{
            # An absent value is already the requested state. Removing it would throw, and
            # creating its key first would leave an empty key behind.
            if ([System.Management.Automation.WildcardPattern]::ContainsWildcardCharacters([string]$Name)) {
                if (Get-Command -Name 'Remove-KaanRegistryValueLiteral' -ErrorAction SilentlyContinue) {
                    Remove-KaanRegistryValueLiteral -Path $Path -Name $Name
                    return
                }
                throw "Wildcard registry value '$Name' cannot be removed safely without Remove-KaanRegistryValueLiteral."
            }
            $existing = $null
            if (Test-Path @pathArg) {
                $existing = Get-ItemProperty @pathArg -Name $Name -ErrorAction SilentlyContinue
            }
            if ($null -eq $existing) {
                Write-WinUtilLog -Component "Registry" -Message "$Path\$Name is already absent; nothing to remove"
                return
            }

            Write-Host "Remove $Path\$Name"
            Write-WinUtilLog -Component "Registry" -Message "Removing $Path\$Name"
            Remove-ItemProperty @pathArg -Name $Name -Force -ErrorAction Stop | Out-Null

            # T006: Registry verification
            $verify = Get-ItemProperty @pathArg -Name $Name -ErrorAction SilentlyContinue
            if ($null -ne $verify -and $null -ne $verify.PSObject.Properties[$Name]) {
                throw "Registry value $Path\$Name still exists after removal attempt."
            }
        }
        }
        if (Get-Command -Name 'Invoke-KaanGuardedRegistryWrite' -ErrorAction SilentlyContinue) {
            $guardRes = Invoke-KaanGuardedRegistryWrite -Path $Path -Name ([string]$Name) -Owner 'WinUtil' -Write $writeBody
            if ($guardRes -eq $false) {
                throw "Registry write lock could not be acquired for $Path\$Name."
            }
        } else {
            & $writeBody
        }
    } catch {
        $errMsg = "Unable to set $Path\$Name to $Value`: $($_.Exception.Message)"
        Write-Warning $errMsg
        Write-WinUtilLog -Level "ERROR" -Component "Registry" -Message $errMsg
        # Logged and counted above; a caller that lets this reach the job layer must not count it twice
        $_.Exception.Data["WinUtilErrorReported"] = $true
        throw
    }
}
