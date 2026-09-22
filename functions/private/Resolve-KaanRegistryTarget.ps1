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

    $normalized = $Path -replace '^Microsoft\.PowerShell\.Core\\Registry::', '' `
                        -replace '^HKEY_LOCAL_MACHINE\\', 'HKLM:\' `
                        -replace '^HKEY_CURRENT_USER\\', 'HKCU:\' `
                        -replace '^HKEY_USERS\\', 'HKU:\' `
                        -replace '^HKEY_CLASSES_ROOT\\', 'HKCR:\'

    $interactiveSid = $null
    if ($global:KaanInteractiveUserSid) {
        $interactiveSid = $global:KaanInteractiveUserSid
    } else {
        try {
            $explorerProc = Get-CimInstance Win32_Process -Filter "Name = 'explorer.exe'" -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($explorerProc) {
                $owner = Invoke-CimMethod -InputObject $explorerProc -MethodName GetOwnerSid -ErrorAction SilentlyContinue
                if ($owner -and $owner.Sid) {
                    $interactiveSid = $owner.Sid
                    $global:KaanInteractiveUserSid = $interactiveSid
                }
            }
        } catch { if (Get-Command Write-KaanUiLog -ErrorAction SilentlyContinue) { Write-KaanUiLog -Level "DEBUG" -Component "RegistryTarget" -Message "Etkilesimli kullanici SID degeri cozulemedi; HKCU yonlendirmesi atlandi: $($_.Exception.Message)" } }
    }

    if ($normalized -like "HKCU:\*" -and $interactiveSid) {
        $sub = $normalized -replace '^HKCU:\\?', ''
        $redirectedPath = "Registry::HKEY_USERS\$interactiveSid\$sub"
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
