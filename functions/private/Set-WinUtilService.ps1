Function Set-WinUtilService {
    <#

    .SYNOPSIS
        Changes the startup type of the given service

    .PARAMETER Name
        The name of the service to modify

    .PARAMETER StartupType
        The startup type to set the service to

    .EXAMPLE
        Set-WinUtilService -Name "HomeGroupListener" -StartupType "Manual"

    #>
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param (
        $Name,
        $StartupType
    )
    try {
        Write-Host "Setting Service $Name to $StartupType"
        Write-WinUtilLog -Component "Service" -Message "Setting service $Name startup type to $StartupType"

        # Check if the service exists
        $service = Get-Service -Name $Name -ErrorAction Stop
        $svcRegPath = "HKLM:\SYSTEM\CurrentControlSet\Services\$Name"
        $isDelayed = $false
        if (($PSVersionTable.PSVersion.Major -lt 7) -and (Test-Path -LiteralPath $svcRegPath)) {
            $delayedProp = Get-ItemProperty -LiteralPath $svcRegPath -Name "DelayedAutoStart" -ErrorAction SilentlyContinue
            if ($null -ne $delayedProp -and [int]$delayedProp.DelayedAutoStart -eq 1) {
                $isDelayed = $true
            }
        }

        $effectiveStartType = if (($PSVersionTable.PSVersion.Major -lt 7) -and ($service.PSObject.Properties.Name -contains "StartType") -and ([string]$service.StartType -eq "Automatic") -and $isDelayed) {
            "AutomaticDelayedStart"
        } elseif ($service.PSObject.Properties.Name -contains "StartType") {
            [string]$service.StartType
        } else {
            ""
        }

        if ($effectiveStartType -eq [string]$StartupType) {
            Write-Host "Service $Name is already set to $StartupType"
            Write-WinUtilLog -Component "Service" -Message "Service $Name startup type is already $StartupType; no change needed."
            return
        }

        # Service exists, proceed with changing properties -- while handling auto delayed start for PWSH 5
        if (($PSVersionTable.PSVersion.Major -lt 7) -and ($StartupType -eq "AutomaticDelayedStart")) {
            $service | Set-Service -StartupType Automatic -ErrorAction Stop
            if (Test-Path -LiteralPath $svcRegPath) {
                Set-ItemProperty -LiteralPath $svcRegPath -Name "DelayedAutoStart" -Type DWord -Value 1 -Force -ErrorAction Stop
            } else {
                sc.exe config $Name start= delayed-auto | Out-Null
                if ($LASTEXITCODE -ne 0) {
                    throw "sc.exe config failed with exit code $LASTEXITCODE"
                }
            }
        } else {
            $service | Set-Service -StartupType $StartupType -ErrorAction Stop
            if (($PSVersionTable.PSVersion.Major -lt 7) -and ($StartupType -eq "Automatic") -and $isDelayed -and (Test-Path -LiteralPath $svcRegPath)) {
                Set-ItemProperty -LiteralPath $svcRegPath -Name "DelayedAutoStart" -Type DWord -Value 0 -Force -ErrorAction Stop
            }
        }
        Write-WinUtilLog -Component "Service" -Message "Service $Name startup type set to $StartupType"
    } catch {
        if ($_.FullyQualifiedErrorId -like "NoServiceFoundForGivenName,*") {
            Write-Warning "Service $Name was not found."
            Write-WinUtilLog -Level "WARN" -Component "Service" -Message "Service $Name was not found."
        } else {
            Write-Warning "Unable to set $Name due to unhandled exception."
            Write-Warning $_.Exception.Message
            Write-WinUtilLog -Level "ERROR" -Component "Service" -Message "Unable to set service $Name to $StartupType`: $($_.Exception.Message)"
            $_.Exception.Data["WinUtilErrorReported"] = $true
            throw
        }
    }

}
