function Get-KaanFileSystemAuditSetting {
    <#
    .SYNOPSIS
        'File System' denetim alt kategorisinin ayarini okur: 0 yok, 1 basari, 2 hata, 3 ikisi.
    .DESCRIPTION
        auditpol /r ciktisinin son sutunu ('Setting Value'). Alt kategori GUID ile sorgulanir;
        adi Turkce Windows'ta 'Dosya Sistemi' oldugu icin ad kullanilmaz. Okunamazsa $null
        doner: cagiran, geri alinamayacak bir degisiklik yapmamak icin bunu durma sebebi sayar.
    .OUTPUTS
        [int] veya $null
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [string]$Component = "Audit"
    )

    $guid = '{0CCE921D-69AE-11D9-BED3-505054503030}'
    $auditpolExe = Join-Path $env:SystemRoot 'System32\auditpol.exe'
    $res = Invoke-KaanNativeTool -FilePath $auditpolExe -Arguments @('/get', "/subcategory:$guid", '/r') -Component $Component -What 'Dosya sistemi denetim ayarini okuma'
    if (-not $res.Success) { return $null }
    foreach ($line in @(([string]$res.Output) -split "`r?`n")) {
        if ($line.IndexOf($guid, [StringComparison]::OrdinalIgnoreCase) -lt 0) { continue }
        $value = ($line -split ',')[-1].Trim()
        if ($value -match '^[0-3]$') { return [int]$value }
    }
    return $null
}

function Set-KaanFileSystemAuditSetting {
    <#
    .SYNOPSIS
        'File System' denetim alt kategorisini ayarlar (Get-KaanFileSystemAuditSetting degeriyle).
    .PARAMETER Value
        0 yok, 1 basari, 2 hata, 3 ikisi.
    .OUTPUTS
        [bool]
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateRange(0, 3)]
        [int]$Value,

        [string]$Component = "Audit",

        [switch]$DryRun
    )

    $guid = '{0CCE921D-69AE-11D9-BED3-505054503030}'
    $auditpolExe = Join-Path $env:SystemRoot 'System32\auditpol.exe'
    $success = if ($Value -band 1) { 'enable' } else { 'disable' }
    $failure = if ($Value -band 2) { 'enable' } else { 'disable' }
    $res = Invoke-KaanNativeTool -FilePath $auditpolExe -Arguments @('/set', "/subcategory:$guid", "/success:$success", "/failure:$failure") `
        -Component $Component -What "Dosya sistemi denetimi (success=$success, failure=$failure)" -DryRun:$DryRun
    return [bool]$res.Success
}
