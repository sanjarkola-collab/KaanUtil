function Initialize-KaanRunspacePool {
    <#
    .SYNOPSIS
        Kaan Toolbox için çok iş parçacıklı, donmayan RunspacePool motorunu başlatır.
    #>
    [CmdletBinding()]
    param()

    if ($sync.runspace -and $sync.runspace.RunspacePoolStateInfo.State -eq [System.Management.Automation.Runspaces.RunspacePoolState]::Opened) {
        return $sync.runspace
    }

    if ($sync.runspace) {
        Close-KaanRunspacePool
    }

    $maxThreads = [Math]::Max([int]$env:NUMBER_OF_PROCESSORS, 2)

    $hashVars = New-Object System.Management.Automation.Runspaces.SessionStateVariableEntry -ArgumentList 'sync', $sync, $null
    $dryRunVar = New-Object System.Management.Automation.Runspaces.SessionStateVariableEntry -ArgumentList 'DryRun', ($sync.DryRun -eq $true), $null
    
    $initialSessionState = [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault()
    $initialSessionState.Variables.Add($hashVars)
    $initialSessionState.Variables.Add($dryRunVar)

    # InvariantCulture & TLS 1.2+
    $cultureScript = [scriptblock]::Create(@"
        [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::InvariantCulture
        [System.Threading.Thread]::CurrentThread.CurrentUICulture = [System.Globalization.CultureInfo]::InvariantCulture
        [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12 -bor [System.Net.SecurityProtocolType]::Tls13
"@)
    $initialSessionState.StartupScripts.Add($cultureScript)

    # Fonksiyon kumesi PAYLASILAN kaynaktan gelir (Get-KaanRunspaceFunctionEntry).
    #
    # Buradaki eski filtre fiil bazli bir whitelist'ti:
    #   '^(Install|Invoke|Undo|Set|Get|Test|Remove|Show|Write|Update|Close|
    #     Initialize|Optimize|Export)-Kaan'  -or  'SecureCore|WPF'
    # Bu, Initialize-WinUtilRunspacePool'un genis deseninden 114 fonksiyon AZ
    # yukluyordu (237'ye karsi 351) ve GUI yolunda havuzu ONCE bu fonksiyon
    # kurdugu icin DAR kume kazaniyordu. Arka plan isleri
    # Set-WinUtilTweaksProgressIndicator / Invoke-WinUtilTweaks gibi cagrilarda
    # "terim taninmiyor" ile cokuyor, hata yalnizca $sync.RunspaceErrors'a dusup
    # kullaniciya HIC gorunmuyordu (olculdu; ayrintili gerekce paylasilan
    # fonksiyonun basliginda).
    $skippedFunctions = [System.Collections.Generic.List[string]]::new()
    foreach ($funcEntry in @(Get-KaanRunspaceFunctionEntry -SkippedFunctions $skippedFunctions)) {
        $initialSessionState.Commands.Add($funcEntry)
    }
    if ($skippedFunctions.Count -gt 0) {
        Write-KaanUiLog -Level "WARN" -Component "RunspacePool" -Message "$($skippedFunctions.Count) fonksiyon arka plan oturumuna aktarilamadi: $($skippedFunctions -join '; ')"
    }

    $sync.runspace = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspacePool(
        1,
        $maxThreads,
        $initialSessionState,
        $Host
    )

    $sync.runspace.Open()
    return $sync.runspace
}
