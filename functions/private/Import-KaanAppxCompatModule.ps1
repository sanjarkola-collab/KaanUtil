function Import-KaanAppxCompatModule {
    <#
    .SYNOPSIS
        Imports the Appx module via Windows PowerShell compatibility mode on PowerShell 7+ Core.
    .DESCRIPTION
        Avoids shadowing Pester BeforeAll function shims by checking whether Get-AppxPackage is
        already defined as a Function before importing Appx -UseWindowsPowerShell.
    #>
    [CmdletBinding()]
    param()

    if ($PSVersionTable.PSEdition -ne 'Core') {
        return
    }

    if ($null -ne (Get-Command -Name 'Get-AppxPackage' -CommandType Function -ErrorAction SilentlyContinue)) {
        return
    }

    if (-not (Get-Module -Name 'Appx' -ErrorAction SilentlyContinue)) {
        try {
            $null = Import-Module -Name 'Appx' -UseWindowsPowerShell -DisableNameChecking -WarningAction SilentlyContinue -ErrorAction SilentlyContinue
        } catch {
            Write-Verbose "Appx uyumluluk modulu yuklenemedi: $($_.Exception.Message)"
        }
    }
}
