function Test-KaanActionFailed {
    <#
    .SYNOPSIS
        Says whether a handler's result reports a failure.
    .DESCRIPTION
        Handlers return $true/$false, a New-KaanResult object (Success = $false on failure), a
        report object, rows, or nothing. 'if ($result -eq $false)' treats @($true, $false) and
        a result object with Success = $false as success; this does not. A result with no
        boolean and no Success property (a scan's rows, a report) is not a failure.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Position = 0)]
        [AllowNull()]
        [object]$Result
    )

    foreach ($item in @($Result)) {
        if ($null -eq $item) { continue }
        if ($item -is [bool]) {
            if (-not $item) { return $true }
            continue
        }
        if ($item -is [System.Collections.IDictionary]) {
            if ($item.Contains('Success') -and $item['Success'] -eq $false) { return $true }
            continue
        }
        $successProperty = $item.PSObject.Properties['Success']
        if ($null -ne $successProperty -and $successProperty.Value -eq $false) { return $true }
    }
    return $false
}
