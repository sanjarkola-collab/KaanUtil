function Get-KaanDeveloperPortListenerAudit {
    <#
    .SYNOPSIS
        Gelistirici ve yuksek numarali yerel TCP/UDP dinleyicilerini salt okunur listeler.
    .NOTES
        Bir portun listelenmesi tek basina guvenlik acigi veya tehdit kaniti degildir.
    #>
    [CmdletBinding()]
    param(
        [int[]]$Ports = @(3000, 5000, 8080),
        [ValidateRange(1024, 65535)]
        [int]$HighPortStart = 50000,
        [switch]$DryRun
    )

    if ($DryRun) {
        Write-KaanUiLog -Level "INFO" -Component "DevPortAudit" -Message "[DryRun] TCP/UDP dinleyicileri; 3000, 5000, 8080 ve $HighPortStart+ portlari icin salt okunur denetlenecek."
        return [pscustomobject]@{
            Audit = "DeveloperPortListeners"
            Mode = "DryRun"
            Success = $true
            FindingCount = 0
            NetworkBoundCount = 0
            Findings = @()
            Errors = @()
        }
    }

    $errors = New-Object System.Collections.Generic.List[string]
    $findings = New-Object System.Collections.Generic.List[object]
    $processCache = @{}

    try {
        Get-Process -ErrorAction SilentlyContinue | ForEach-Object {
            $processPath = $null
            try { $processPath = $_.Path } catch { Write-KaanUiLog -Level "WARN" -Component "DevPortAudit" -Message "Surec yolu okunamadi (PID $($_.Id)): $($_.Exception.Message)" }
            $processCache[[int]$_.Id] = [pscustomobject]@{
                Name = $_.ProcessName
                Path = $processPath
            }
        }
    } catch {
        $errors.Add("Surec bilgileri okunamadi: $($_.Exception.Message)")
    }

    $addFinding = {
        param($Protocol, $LocalAddress, $LocalPort, $OwningProcess)

        $portNumber = [int]$LocalPort
        if ($portNumber -notin $Ports -and $portNumber -lt $HighPortStart) { return }

        $address = [string]$LocalAddress
        $exposure = if ($address -in @("127.0.0.1", "::1")) {
            "Yalniz yerel"
        } elseif ([string]::IsNullOrWhiteSpace($address) -or $address -in @("0.0.0.0", "::", "*")) {
            "Tum arayuzler"
        } else {
            "Belirli ag adresi"
        }

        $processId = [int]$OwningProcess
        $processInfo = $processCache[$processId]
        $findings.Add([pscustomobject]@{
            Protocol = $Protocol
            LocalAddress = $address
            LocalPort = $portNumber
            ProcessId = $processId
            ProcessName = if ($processInfo) { $processInfo.Name } else { $null }
            ProcessPath = if ($processInfo) { $processInfo.Path } else { $null }
            Exposure = $exposure
        })
    }

    if (Get-Command Get-NetTCPConnection -ErrorAction SilentlyContinue) {
        try {
            foreach ($listener in @(Get-NetTCPConnection -State Listen -ErrorAction Stop)) {
                & $addFinding "TCP" $listener.LocalAddress $listener.LocalPort $listener.OwningProcess
            }
        } catch {
            $errors.Add("TCP dinleyicileri okunamadi: $($_.Exception.Message)")
        }
    } else {
        $errors.Add("Get-NetTCPConnection komutu kullanilabilir degil.")
    }

    if (Get-Command Get-NetUDPEndpoint -ErrorAction SilentlyContinue) {
        try {
            foreach ($endpoint in @(Get-NetUDPEndpoint -ErrorAction Stop)) {
                & $addFinding "UDP" $endpoint.LocalAddress $endpoint.LocalPort $endpoint.OwningProcess
            }
        } catch {
            $errors.Add("UDP uc noktalari okunamadi: $($_.Exception.Message)")
        }
    } else {
        $errors.Add("Get-NetUDPEndpoint komutu kullanilabilir degil.")
    }

    $orderedFindings = @($findings | Sort-Object LocalPort, Protocol, LocalAddress)
    $networkBoundCount = @($orderedFindings | Where-Object { $_.Exposure -ne "Yalniz yerel" }).Count
    $level = if ($errors.Count -gt 0 -or $networkBoundCount -gt 0) { "WARN" } else { "INFO" }
    Write-KaanUiLog -Level $level -Component "DevPortAudit" -Message "$($orderedFindings.Count) eslesen dinleyici bulundu; ag arayuzune bagli olan: $networkBoundCount. Bu sonuc tek basina tehdit kaniti degildir."

    foreach ($finding in @($orderedFindings | Select-Object -First 25)) {
        Write-KaanUiLog -Level "INFO" -Component "DevPortAudit" -Message ("{0}/{1} {2} PID={3} Surec={4} Kapsam={5}" -f $finding.LocalPort, $finding.Protocol, $finding.LocalAddress, $finding.ProcessId, $finding.ProcessName, $finding.Exposure)
    }
    if ($orderedFindings.Count -gt 25) {
        Write-KaanUiLog -Level "INFO" -Component "DevPortAudit" -Message "Ilk 25 bulgu gosterildi; toplam bulgu: $($orderedFindings.Count)."
    }
    foreach ($auditError in $errors) {
        Write-KaanUiLog -Level "WARN" -Component "DevPortAudit" -Message $auditError
    }

    return [pscustomobject]@{
        Audit = "DeveloperPortListeners"
        Mode = "ReadOnly"
        Success = ($errors.Count -eq 0)
        CheckedAt = Get-Date
        ExactPorts = @($Ports)
        HighPortStart = $HighPortStart
        FindingCount = $orderedFindings.Count
        NetworkBoundCount = $networkBoundCount
        Findings = $orderedFindings
        Errors = $errors.ToArray()
    }
}
