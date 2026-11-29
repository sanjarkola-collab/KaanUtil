function ConvertTo-KaanRoundtripUtcText {
    <#
    .SYNOPSIS
        Gives a time stamp read back from JSON as the round-trip ('o') UTC text it was written as.

    .DESCRIPTION
        The canary manifest stores each decoy's LastWriteTimeUtc.ToString('o'). ConvertFrom-Json
        keeps that a string on Windows PowerShell 5.1, but PowerShell 7 reads it back as a DateTime,
        and [string] of a DateTime is "10/13/2026 01:02:03": it never equals the file's own
        ToString('o'), so on PowerShell 7 every untouched decoy looked modified. A DateTime from a
        "...Z" text has Kind Utc, so ToUniversalTime leaves it as it is.

    .PARAMETER Value
        The value from ConvertFrom-Json: a string, a DateTime, or $null.
    #>
    param([AllowNull()]$Value)

    if ($Value -is [DateTime]) { return $Value.ToUniversalTime().ToString('o') }
    return [string]$Value
}
