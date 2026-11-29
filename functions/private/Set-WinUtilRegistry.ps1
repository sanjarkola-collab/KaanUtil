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
        }

        if ($Value -ne "<RemoveEntry>") {
            If (!(Test-Path -Path $Path)) {
                Write-Host "$Path was not found. Creating..."
                Write-WinUtilLog -Component "Registry" -Message "Creating registry path: $Path"
                New-Item -Path $Path -Force -ErrorAction Stop | Out-Null
            }

            Write-Host "Set $Path\$Name to $Value"
            Write-WinUtilLog -Component "Registry" -Message "Setting $Path\$Name ($Type) to $Value"
            Set-ItemProperty -Path $Path -Name $Name -Type $Type -Value $Value -Force -ErrorAction Stop | Out-Null
            
            # T006: Registry verification
            $verify = Get-ItemProperty -Path $Path -Name $Name -ErrorAction SilentlyContinue
            if ($null -eq $verify -or [string]$verify.$Name -ne [string]$Value) {
                throw "Registry value $Path\$Name could not be verified after write."
            }
        }
        else{
            # An absent value is already the requested state. Removing it would throw, and
            # creating its key first would leave an empty key behind.
            $existing = $null
            if (Test-Path -Path $Path) {
                $existing = Get-ItemProperty -Path $Path -Name $Name -ErrorAction SilentlyContinue
            }
            if ($null -eq $existing) {
                Write-WinUtilLog -Component "Registry" -Message "$Path\$Name is already absent; nothing to remove"
                return
            }

            Write-Host "Remove $Path\$Name"
            Write-WinUtilLog -Component "Registry" -Message "Removing $Path\$Name"
            Remove-ItemProperty -Path $Path -Name $Name -Force -ErrorAction Stop | Out-Null
            
            # T006: Registry verification
            $verify = Get-ItemProperty -Path $Path -Name $Name -ErrorAction SilentlyContinue
            if ($null -ne $verify -and $null -ne $verify.$Name) {
                throw "Registry value $Path\$Name still exists after removal attempt."
            }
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
