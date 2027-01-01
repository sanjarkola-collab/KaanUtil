function Resolve-KaanRegistryTarget {
    <#
    .SYNOPSIS
        Resolves registry paths and redirects HKCU to the interactive user's SID hive when elevated.
    .DESCRIPTION
        Normalizes registry prefixes (HKLM, HKCU, HKEY_*) and redirects HKCU writes
        to the active interactive logged-in user SID when running under elevated SYSTEM or Administrator.
    .PARAMETER Path
        The registry path to resolve.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    $normalized = $Path -replace '^(?:Microsoft\.PowerShell\.Core\\)?Registry::', '' `
                        -replace '^HKEY_LOCAL_MACHINE\\', 'HKLM:\' `
                        -replace '^HKEY_CURRENT_USER\\', 'HKCU:\' `
                        -replace '^HKEY_USERS\\', 'HKU:\' `
                        -replace '^HKEY_CLASSES_ROOT\\', 'HKCR:\'

    $isHkcu = $normalized -match '^HKCU:\\?(.*)$'
    $interactiveSid = $null
    $currentProcessSid = $null

    if ($isHkcu) {
        try {
            $currentProcessSid = [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
        } catch {
            if (Get-Command Write-KaanUiLog -ErrorAction SilentlyContinue) {
                Write-KaanUiLog -Level "DEBUG" -Component "RegistryTarget" -Message "Mevcut islem SID degeri alinamadi: $($_.Exception.Message)"
            }
        }

        $hasSyncDict = ($null -ne $sync -and ($sync -is [System.Collections.IDictionary]))
        $syncDict = if ($hasSyncDict) { [System.Collections.IDictionary]$sync } else { $null }
        if ($null -ne $syncDict -and $syncDict.Contains('KaanInteractiveUserSid') -and -not [string]::IsNullOrWhiteSpace([string]$syncDict['KaanInteractiveUserSid'])) {
            $interactiveSid = [string]$syncDict['KaanInteractiveUserSid']
        } elseif ((Get-Variable -Name 'KaanInteractiveUserSid' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)) {
            $interactiveSid = [string](Get-Variable -Name 'KaanInteractiveUserSid' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
            if ($null -ne $syncDict) { $syncDict['KaanInteractiveUserSid'] = $interactiveSid }
        } else {
            try {
                $explorerProc = Get-CimInstance Win32_Process -Filter "Name = 'explorer.exe'" -ErrorAction SilentlyContinue | Select-Object -First 1
                if ($explorerProc) {
                    $owner = Invoke-CimMethod -InputObject $explorerProc -MethodName GetOwnerSid -ErrorAction SilentlyContinue
                    if ($owner -and $owner.Sid) {
                        $interactiveSid = [string]$owner.Sid
                        Set-Variable -Name 'KaanInteractiveUserSid' -Scope Global -Value ($interactiveSid)
                        if ($null -ne $syncDict) { $syncDict['KaanInteractiveUserSid'] = $interactiveSid }
                    }
                }
            } catch { if (Get-Command Write-KaanUiLog -ErrorAction SilentlyContinue) { Write-KaanUiLog -Level "DEBUG" -Component "RegistryTarget" -Message "Etkilesimli kullanici SID degeri cozulemedi; HKCU yonlendirmesi atlandi: $($_.Exception.Message)" } }
        }
    }

    if ($normalized -match '^HKCU:\\?(.*)$' -and
        -not [string]::IsNullOrWhiteSpace($interactiveSid) -and
        ($interactiveSid -ne $currentProcessSid) -and
        (Test-Path -Path "Registry::HKEY_USERS\$interactiveSid")) {
        $sub = $Matches[1]
        $redirectedPath = if ([string]::IsNullOrEmpty($sub)) {
            "Registry::HKEY_USERS\$interactiveSid"
        } else {
            "Registry::HKEY_USERS\$interactiveSid\$sub"
        }
        return [pscustomobject]@{
            Ok = $true
            OriginalPath = $Path
            ResolvedPath = $redirectedPath
            IsRedirected = $true
            UserSid = $interactiveSid
        }
    }

    return [pscustomobject]@{
        Ok = $true
        OriginalPath = $Path
        ResolvedPath = $normalized
        IsRedirected = $false
        UserSid = $null
    }
}
