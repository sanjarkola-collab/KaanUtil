function Get-KaanWmiPersistence {
    <#
    .SYNOPSIS
        WMI event subscription persistence (MITRE ATT&CK T1546.003) in root\subscription, as structured findings.
    .DESCRIPTION
        A persistent WMI backdoor is a filter, a consumer and the binding that ties them. Each binding is
        resolved to its filter query and consumer; a consumer that runs code (CommandLineEventConsumer,
        ActiveScriptEventConsumer) is Critical, any other bound consumer is Suspicious. An executable consumer
        bound to nothing is Suspicious too: it is a staged payload one binding away from running.
        Windows' own subscription (SCM Event Log Filter -> SCM Event Log Consumer, an NTEventLogEventConsumer)
        is Info. Its binding has no Name, and Invoke-KaanPersistenceScan used to call it 'Binding' and report it
        as a high-risk backdoor on every machine where it ran as administrator.
        Read-only. root\subscription is readable only by administrators; access errors return no findings and
        are logged, they do not throw.
    .PARAMETER IncludeInfo
        Also returns the Info (built-in) findings.
    #>
    [CmdletBinding()]
    param([switch]$IncludeInfo)

    $namespace = 'root\subscription'
    $readClass = {
        param([string]$ClassName)
        try {
            @(Get-CimInstance -Namespace $namespace -ClassName $ClassName -ErrorAction Stop)
        } catch {
            Write-KaanUiLog -Level "DEBUG" -Component "WmiPersistence" -Message "$namespace\$ClassName okunamadi: $($_.Exception.Message)"
            @()
        }
    }
    # A binding reference is a CIM instance holding only its key (Name); its text is 'Class (Name = "x")'
    $describeReference = {
        param($Reference)
        if ($null -eq $Reference) { return [pscustomobject]@{ Class = $null; Name = $null } }
        $class = $null
        if ($Reference.PSObject.Properties['CimClass'] -and $Reference.CimClass) { $class = [string]$Reference.CimClass.CimClassName }
        $name = if ($Reference.PSObject.Properties['Name']) { [string]$Reference.Name } else { $null }
        if ((-not $class -or -not $name) -and ([string]$Reference) -match '^(\w+)\s*\(Name\s*=\s*"(.*)"\)$') {
            if (-not $class) { $class = $Matches[1] }
            if (-not $name) { $name = $Matches[2] }
        }
        [pscustomobject]@{ Class = $class; Name = $name }
    }
    $actionOf = {
        param($Consumer)
        if ($null -eq $Consumer) { return $null }
        foreach ($property in 'CommandLineTemplate', 'ExecutablePath', 'ScriptText', 'ScriptFileName', 'Filename', 'SourceName') {
            if ($Consumer.PSObject.Properties[$property] -and -not [string]::IsNullOrWhiteSpace([string]$Consumer.$property)) {
                $text = [string]$Consumer.$property
                if ($text.Length -gt 300) { $text = $text.Substring(0, 300) + '...' }
                return $text
            }
        }
        return $null
    }
    $isBuiltIn = {
        param([string]$FilterName, [string]$ConsumerName)
        [string]::Equals($FilterName, 'SCM Event Log Filter', [StringComparison]::OrdinalIgnoreCase) -and
            [string]::Equals($ConsumerName, 'SCM Event Log Consumer', [StringComparison]::OrdinalIgnoreCase)
    }
    $executableClasses = @('CommandLineEventConsumer', 'ActiveScriptEventConsumer')

    $filters = @{}
    foreach ($filter in (& $readClass '__EventFilter')) { $filters[[string]$filter.Name] = $filter }
    $consumers = @{}
    foreach ($class in @('CommandLineEventConsumer', 'ActiveScriptEventConsumer', 'NTEventLogEventConsumer', 'LogFileEventConsumer', 'SMTPEventConsumer')) {
        foreach ($consumer in (& $readClass $class)) { $consumers["$class|$([string]$consumer.Name)"] = $consumer }
    }

    $bound = @{}
    foreach ($binding in (& $readClass '__FilterToConsumerBinding')) {
        $filterRef = & $describeReference $binding.Filter
        $consumerRef = & $describeReference $binding.Consumer
        $consumerKey = "$($consumerRef.Class)|$($consumerRef.Name)"
        $bound[$consumerKey] = $true
        $consumer = $consumers[$consumerKey]
        $filter = if ($filterRef.Name) { $filters[$filterRef.Name] } else { $null }
        $risk = if (& $isBuiltIn $filterRef.Name $consumerRef.Name) { 'Info' }
                elseif ($executableClasses -contains $consumerRef.Class) { 'Critical' }
                else { 'Suspicious' }
        if ($risk -eq 'Info' -and -not $IncludeInfo) { continue }
        [pscustomobject]@{
            Technique     = 'T1546.003'
            Kind          = 'Binding'
            Filter        = $filterRef.Name
            Query         = if ($filter) { [string]$filter.Query } else { $null }
            ConsumerClass = $consumerRef.Class
            Consumer      = $consumerRef.Name
            Action        = & $actionOf $consumer
            RiskLevel     = $risk
        }
    }

    # Executable consumers no binding points at
    foreach ($key in @($consumers.Keys)) {
        $class = $key.Split('|')[0]
        if ($bound.ContainsKey($key) -or $executableClasses -notcontains $class) { continue }
        [pscustomobject]@{
            Technique     = 'T1546.003'
            Kind          = 'UnboundConsumer'
            Filter        = $null
            Query         = $null
            ConsumerClass = $class
            Consumer      = [string]$consumers[$key].Name
            Action        = & $actionOf $consumers[$key]
            RiskLevel     = 'Suspicious'
        }
    }
}
