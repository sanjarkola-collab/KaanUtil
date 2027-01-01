function Set-KaanRegistry {
    <#
    .SYNOPSIS
        Registry değerini güvenli, DryRun korumalı ve idempotent şekilde ayarlar veya siler.
    #>
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter(Mandatory = $true)]
        [string]$Name,

        [string]$Type = "DWord",

        [object]$Value,

        # Yazan ayarin anahtari. Cakisma korumasi (GOREV 3) sahiplik gunlugunde kullanir.
        [string]$Owner = "SecureCore",

        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    # DryRun hicbir sey yazmadigi icin kilide girmez - bekleyen gercek bir yazmayi
    # gereksiz yere bloklamasin.
    if ($isDryRun) {
        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            if ($Value -is [string] -and $Value -eq "<RemoveEntry>") {
                Write-KaanUiLog -Level "INFO" -Component "Registry" -Message "[DryRun] Silinecek: $Path\$Name"
            } else {
                Write-KaanUiLog -Level "INFO" -Component "Registry" -Message "[DryRun] Yazılacak: $Path\$Name ($Type) = $Value"
            }
        }
        return $true
    }

    if (Get-Command Resolve-KaanRegistryTarget -ErrorAction SilentlyContinue) {
        $target = Resolve-KaanRegistryTarget -Path $Path
        if ($target -and $target.Ok -and -not [string]::IsNullOrWhiteSpace($target.ResolvedPath)) {
            $Path = $target.ResolvedPath
        }
    }

    $uiLogCmd = Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue
    $removeLiteralCmd = Get-Command -Name 'Remove-KaanRegistryValueLiteral' -ErrorAction SilentlyContinue

    # Ayni degere yazan diger motorla (Set-WinUtilRegistry) seri hale getirilir.
    return Invoke-KaanGuardedRegistryWrite -Path $Path -Name $Name -Owner $Owner -Write {
        try {
            if (-not (Test-Path -LiteralPath 'HKU:\')) {
                New-PSDrive -PSProvider Registry -Name HKU -Root HKEY_USERS -ErrorAction SilentlyContinue | Out-Null
            }
            if (-not (Test-Path -LiteralPath 'HKCR:\')) {
                New-PSDrive -PSProvider Registry -Name HKCR -Root HKEY_CLASSES_ROOT -ErrorAction SilentlyContinue | Out-Null
            }

            if ($Value -is [string] -and $Value -eq "<RemoveEntry>") {
                # A removal that failed (protected key, access denied) was logged as done and
                # returned $true. A value that is there is removed with Stop and must then be gone.
                if ([System.Management.Automation.WildcardPattern]::ContainsWildcardCharacters($Name)) {
                    # '*' as a -Name is a wildcard: it would remove every value of the key
                    if ($removeLiteralCmd) {
                        & $removeLiteralCmd -Path $Path -Name $Name
                        return $true
                    }
                    throw "Wildcard registry value '$Name' cannot be removed safely because Remove-KaanRegistryValueLiteral is unavailable."
                }
                $present = (Test-Path -LiteralPath $Path) -and
                    $null -ne (Get-ItemProperty -LiteralPath $Path -Name $Name -ErrorAction SilentlyContinue)
                if ($present) {
                    Remove-ItemProperty -LiteralPath $Path -Name $Name -Force -ErrorAction Stop
                    if ($null -ne (Get-ItemProperty -LiteralPath $Path -Name $Name -ErrorAction SilentlyContinue)) {
                        throw "deger silme denemesinden sonra hala duruyor"
                    }
                    if ($uiLogCmd) {
                        & $uiLogCmd -Level "SUCCESS" -Component "Registry" -Message "Registry değeri kaldırıldı: $Path\$Name"
                    }
                }
                return $true
            }

            if (-not (Test-Path -LiteralPath $Path)) {
                New-Item -Path $Path -Force -ErrorAction Stop | Out-Null
            }

            $writeValue = $Value
            if ($Type -eq 'DWord' -and $null -ne $Value) {
                $u32 = [uint32]0
                $dwParsed = [int64]0
                if ($Value -is [string] -and $Value.Trim().StartsWith('0x', [System.StringComparison]::OrdinalIgnoreCase)) {
                    if ([uint32]::TryParse($Value.Trim().Substring(2), [System.Globalization.NumberStyles]::HexNumber, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$u32)) {
                        $writeValue = [System.BitConverter]::ToInt32([System.BitConverter]::GetBytes($u32), 0)
                    }
                } elseif (($Value -is [int64] -or $Value -is [uint32] -or $Value -is [uint64] -or $Value -is [decimal]) -and [int64]$Value -gt [int32]::MaxValue -and [int64]$Value -le [uint32]::MaxValue) {
                    $writeValue = [System.BitConverter]::ToInt32([System.BitConverter]::GetBytes([uint32]$Value), 0)
                } elseif ($Value -is [string] -and [int64]::TryParse($Value.Trim(), [System.Globalization.NumberStyles]::Integer, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$dwParsed) -and $dwParsed -gt [int32]::MaxValue -and $dwParsed -le [uint32]::MaxValue) {
                    $writeValue = [System.BitConverter]::ToInt32([System.BitConverter]::GetBytes([uint32]$dwParsed), 0)
                }
            }
            Set-ItemProperty -LiteralPath $Path -Name $Name -Type $Type -Value $writeValue -Force -ErrorAction Stop | Out-Null
            if ($uiLogCmd) {
                & $uiLogCmd -Level "SUCCESS" -Component "Registry" -Message "Registry ayarlandı: $Path\$Name = $Value"
            }
            return $true
        } catch {
            if ($uiLogCmd) {
                & $uiLogCmd -Level "ERROR" -Component "Registry" -Message "Registry yazma hatası ($Path\$Name): $($_.Exception.Message)"
            }
            return $false
        }
    }.GetNewClosure()
}
