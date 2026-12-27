function New-KaanSnapshotDocument {
    <#
    .SYNOPSIS
        Builds a snapshot file whose SHA-256 covers the state as JSON text kept in the file.

    .DESCRIPTION
        The hash used to cover the State object written out again on restore. That gives other
        bytes on the other PowerShell edition: Windows PowerShell 5.1 indents differently and
        writes ' & < > as ' & < > (a Turkish powercfg line carries "GUID'si"),
        and PowerShell 7 reads ISO-8601 strings back as DateTime and writes them with trailing
        zero ticks dropped. -Compress alone fixes none of the escaping. So the state goes into the
        file as one JSON string (StateJson): a JSON string comes back unchanged on both editions,
        and a snapshot taken in one restores in the other.

    .PARAMETER State
        The state to record.

    .PARAMETER Format
        The Header.Format value.

    .PARAMETER Depth
        ConvertTo-Json depth for the state.

    .PARAMETER HeaderInfo
        Further header fields, such as CreatedAtUtc.

    .OUTPUTS
        [pscustomobject] Sha256, Payload (the document) and Text (what to write to the file).
    #>
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$State,
        [Parameter(Mandatory)][string]$Format,
        [Parameter(Mandatory)][int]$Depth,
        [System.Collections.IDictionary]$HeaderInfo = @{}
    )

    $stateJson = $State | ConvertTo-Json -Depth $Depth -Compress
    $sha256 = Get-KaanSnapshotTextHash -Text $stateJson
    $header = [ordered]@{ Format = $Format; Sha256 = $sha256; HashedField = 'StateJson' }
    foreach ($key in $HeaderInfo.Keys) { $header[$key] = $HeaderInfo[$key] }
    $header['IntegrityGate'] = 'SHA256-Strict'
    $payload = [ordered]@{ Header = $header; StateJson = $stateJson }

    return [pscustomobject]@{
        Sha256  = $sha256
        Payload = $payload
        Text    = ($payload | ConvertTo-Json -Depth 3)
    }
}

function Read-KaanSnapshotDocument {
    <#
    .SYNOPSIS
        Reads a snapshot file and checks its SHA-256 before handing out the state.

    .DESCRIPTION
        A document from New-KaanSnapshotDocument is checked on the StateJson text itself, and
        the state comes from that same text, so what is restored is exactly what was verified.
        An older document keeps State as an object and its hash covers State written out by the
        edition that took it; it is checked that way, which only that edition can reproduce, and
        Legacy says so. Nothing is relaxed: a mismatch is refused either way.

    .PARAMETER Text
        The file contents.

    .PARAMETER LegacyDepth
        The ConvertTo-Json depth the older format hashed State with.

    .OUTPUTS
        [pscustomobject] Valid, Reason ('format' or 'hash'), Legacy, State, Expected, Computed.
    #>
    param(
        [Parameter(Mandatory)][AllowEmptyString()][string]$Text,
        [Parameter(Mandatory)][int]$LegacyDepth
    )

    $result = [pscustomobject]@{ Valid = $false; Reason = 'format'; Legacy = $false; State = $null; Expected = $null; Computed = $null }
    $parsed = $Text | ConvertFrom-Json
    if ($null -eq $parsed -or -not $parsed.Header) { return $result }
    $result.Expected = [string]$parsed.Header.Sha256

    if ($null -ne $parsed.PSObject.Properties['StateJson']) {
        if ($parsed.StateJson -isnot [string] -or [string]::IsNullOrWhiteSpace($parsed.StateJson)) { return $result }
        $stateText = $parsed.StateJson
    } elseif ($parsed.State) {
        $result.Legacy = $true
        # PowerShell 7 reads the ISO TimestampUtc back as a DateTime and writes it with trailing zero
        # ticks dropped, so about one snapshot in ten failed even in the edition that took it. 7.5+
        # can keep such strings as written, which reproduces the hashed bytes exactly.
        $hashedState = $parsed.State
        if ((Get-Command -Name ConvertFrom-Json).Parameters.ContainsKey('DateKind')) {
            $hashedState = ($Text | ConvertFrom-Json -DateKind String).State
        }
        $stateText = $hashedState | ConvertTo-Json -Depth $LegacyDepth
    } else {
        return $result
    }

    $result.Computed = Get-KaanSnapshotTextHash -Text $stateText
    if (-not [string]::Equals($result.Computed, $result.Expected, [StringComparison]::OrdinalIgnoreCase)) {
        $result.Reason = 'hash'
        return $result
    }

    $result.State = if ($result.Legacy) { $parsed.State } else { $stateText | ConvertFrom-Json }
    $result.Reason = $null
    $result.Valid = $true
    return $result
}

function Get-KaanSnapshotTextHash {
    <#
    .SYNOPSIS
        SHA-256 of a text's UTF-8 bytes, as upper-case hex.
    #>
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text)

    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        return [BitConverter]::ToString($sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($Text))).Replace('-', '')
    } finally {
        $sha.Dispose()
    }
}
