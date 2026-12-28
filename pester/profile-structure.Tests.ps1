#===========================================================================
# Tests - KaanProfile.ps1 layout, cold start, advanced functions, pipeline and completion
#===========================================================================
# The profile is grouped into eight #region blocks; nothing that touches the network or CIM may
# run while it loads; functions with parameters are advanced functions; a few commands take
# pipeline input and offer Tab completion. Only the functions under test are lifted out of the AST:
# dot-sourcing the whole profile would reconfigure this shell.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    $script:profilePath = Join-Path $script:repoRoot 'assets\KaanProfile.ps1'
    $script:profileText = [IO.File]::ReadAllText($script:profilePath)
    $script:profileAst = [System.Management.Automation.Language.Parser]::ParseFile($script:profilePath, [ref]$null, [ref]$null)
    $script:topFunctions = @($script:profileAst.EndBlock.Statements | Where-Object { $_ -is [System.Management.Automation.Language.FunctionDefinitionAst] })

    function Get-ProfileFunctionAst {
        param([string]$Name); $null = $Name;
        $script:profileAst.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq "global:$Name" }, $true)
    }

    $script:liftedNames = 'Write-KaanProfileTrace', 'which', 'touch', 'findport', 'Get-KaanProfileListeningPort',
        'jsonmin', 'jsonschema', 'fastjson', 'Get-KaanProfileJsonPathCompletion', 'Invoke-KaanProfileJsonPython',
        'yukselt', 'mmcss-ayar', 'mmcss-sifirla', 'Format-KaanProfileSize'
    foreach ($name in $script:liftedNames) {
        $definition = Get-ProfileFunctionAst -Name $name
        if (-not $definition) { throw "KaanProfile.ps1 does not define global:$name" }
        . ([scriptblock]::Create($definition.Extent.Text))
    }
}

AfterAll {
    foreach ($name in $script:liftedNames) { Remove-Item -LiteralPath "function:global:$name" -ErrorAction SilentlyContinue }
}

Describe "KaanProfile layout" {
    It "is grouped into the eight regions, in order, each closed" {
        $regions = @([regex]::Matches($script:profileText, '(?m)^#region \[(\d)\] (.+?)\r?$') | ForEach-Object { "[$($_.Groups[1].Value)] $($_.Groups[2].Value)" })
        $regions | Should -Be @(
            '[1] Core & Environment Init'
            '[2] PSReadLine & Smart Prediction'
            '[3] Terminal & Unix Aliases'
            '[4] System & Admin Tools'
            '[5] Network, Ping & Speed Tools'
            '[6] Fast JSON Engine'
            '[7] KaanUtil Lazy-Load Bridge'
            '[8] Help & Banner Menu'
        )
        ([regex]::Matches($script:profileText, '(?m)^#endregion\r?$')).Count | Should -Be 8
    }

    It "keeps each command in its region" -ForEach @(
        @{ Name = 'reload-profile'; Region = 1 }
        @{ Name = 'Initialize-KaanProfileReadLine'; Region = 2 }
        @{ Name = 'which'; Region = 3 }
        @{ Name = 'll'; Region = 3 }
        @{ Name = 'admin'; Region = 4 }
        @{ Name = 'uptime'; Region = 4 }
        @{ Name = 'guncelle'; Region = 4 }
        @{ Name = 'myip'; Region = 5 }
        @{ Name = 'speedtest'; Region = 5 }
        @{ Name = 'jsonmin'; Region = 6 }
        @{ Name = 'Import-KaanProfileFunction'; Region = 7 }
        @{ Name = 'snapshot'; Region = 7 }
        @{ Name = 'kaangui'; Region = 7 }
        @{ Name = 'yardim'; Region = 8 }
    ) {
        $offset = (Get-ProfileFunctionAst -Name $Name).Extent.StartOffset
        $start = $script:profileText.IndexOf("#region [$Region] ")
        $end = $script:profileText.IndexOf('#endregion', $start)
        $offset | Should -BeGreaterThan $start
        $offset | Should -BeLessThan $end
    }

    It "still defines every command the profile has always had" {
        $names = @($script:topFunctions | ForEach-Object { $_.Name -replace '^global:' })
        foreach ($command in 'admin', 'su', 'sudo', 'uptime', 'reload-profile', 'durum', 'guncelle', 'temizle', 'otokapat',
            'll', 'la', 'which', 'grep', 'touch', 'myip', 'benim-ip', 'flushdns', 'ports', 'acik-portlar', 'speedtest',
            'hiz-capraz', 'pingzero', 'dnsleak', 'fastjson', 'jsonmin', 'jsonschema', 'snapshot', 'rollback',
            'dpi-durum', 'vpn-guard-baslat', 'kaangui', 'yardim', 'yukselt', 'kaanutil') {
            $names | Should -Contain $command
        }
        $names.Count | Should -BeGreaterOrEqual 142
    }
}

Describe "KaanProfile cold start" {
    It "runs nothing at load that touches the network, CIM or other processes" {
        $loadTime = @($script:profileAst.EndBlock.Statements | Where-Object { $_ -isnot [System.Management.Automation.Language.FunctionDefinitionAst] })
        $loadTime.Count | Should -BeLessOrEqual 8
        $heavy = 'Get-CimInstance', 'Get-WmiObject', 'Invoke-WebRequest', 'Invoke-RestMethod', 'Test-Connection', 'Test-NetConnection',
            'Get-NetTCPConnection', 'Get-NetAdapter', 'Get-NetIPAddress', 'Resolve-DnsName', 'Start-Process', 'Get-Process', 'winget', 'Import-Module'
        foreach ($statement in $loadTime) {
            $commands = @($statement.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() })
            foreach ($command in $commands) { $heavy | Should -Not -Contain $command -Because "load-time code at line $($statement.Extent.StartLineNumber)" }
        }
    }

    It "builds Tab completions only when Tab is pressed, never at load" {
        $script:profileText | Should -Not -Match '(?m)^Register-ArgumentCompleter'
    }
}

Describe "KaanProfile advanced functions" {
    It "marks every function with a param block as an advanced function, unless it reads `$args" {
        # A function that reads $args (dpi-baslat) cannot be an advanced function at all
        $plain = @($script:topFunctions | Where-Object {
                $usesArgs = [bool]$_.Body.Find({ param($node) $node -is [System.Management.Automation.Language.VariableExpressionAst] -and $node.VariablePath.UserPath -eq 'args' }, $true)
                $_.Body.ParamBlock -and -not $usesArgs -and -not ($_.Body.ParamBlock.Attributes | Where-Object { $_.TypeName.Name -eq 'CmdletBinding' })
            } | ForEach-Object { $_.Name -replace '^global:' })
        $plain | Should -BeNullOrEmpty
    }

    It "leaves the commands that others forward arguments to as plain functions" {
        foreach ($name in 'dpi-tara', 'portlar', 'benim-ip', 'sudo') {
            (Get-ProfileFunctionAst -Name $name).Body.ParamBlock | Should -BeNullOrEmpty -Because $name
        }
        foreach ($name in 'pingzero', 'sansur-tara') {
            $astFn = Get-ProfileFunctionAst -Name $name
            $astFn.Body.ParamBlock.Attributes.TypeName.Name | Should -Contain 'CmdletBinding' -Because $name
            @($astFn.Body.ParamBlock.Parameters | Where-Object { $_.Name.VariablePath.UserPath -eq 'Json' }).Count | Should -Be 1 -Because "$name must expose -Json"
        }
    }

    It "lets uptime take -p, the Linux habit, instead of failing on a common parameter" {
        (Get-ProfileFunctionAst -Name 'uptime').Body.ParamBlock.Parameters.Attributes |
            Where-Object { $_.TypeName.Name -eq 'Alias' } | ForEach-Object { $_.PositionalArguments.Value } | Should -Contain 'p'
    }

    It "does not make a function that forwards `$args an advanced function" {
        foreach ($function in $script:topFunctions) {
            $usesArgs = [bool]$function.Body.Find({ param($node) $node -is [System.Management.Automation.Language.VariableExpressionAst] -and $node.VariablePath.UserPath -eq 'args' }, $true)
            $advanced = [bool]($function.Body.ParamBlock -and ($function.Body.ParamBlock.Attributes | Where-Object { $_.TypeName.Name -eq 'CmdletBinding' }))
            ($usesArgs -and $advanced) | Should -BeFalse -Because "$($function.Name) reads `$args"
        }
    }

    It "refuses an argument a no-argument command never used, instead of ignoring it" {
        $iptal = Get-ProfileFunctionAst -Name 'iptalkapat'
        $iptal.Body.ParamBlock.Attributes.TypeName.Name | Should -Contain 'CmdletBinding'
        $iptal.Body.ParamBlock.Parameters.Count | Should -Be 0

        $durum = Get-ProfileFunctionAst -Name 'durum'
        $durum.Body.ParamBlock.Attributes.TypeName.Name | Should -Contain 'CmdletBinding'
        @($durum.Body.ParamBlock.Parameters | Where-Object { $_.Name.VariablePath.UserPath -eq 'Json' }).Count | Should -Be 1
    }
}

Describe "KaanProfile pipeline input" {
    BeforeAll { Mock Write-Host { } }

    It "which takes command names from the pipeline" {
        $found = @('Get-ChildItem', 'Get-Item' | which)

        @($found | ForEach-Object { $_.Ad }) | Should -Be @('Get-ChildItem', 'Get-Item')
    }

    It "touch takes paths and file objects from the pipeline, by their full path" {
        $folder = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $folder
        (Join-Path $folder 'a.txt'), (Join-Path $folder 'b.txt') | touch
        @(Get-ChildItem -LiteralPath $folder -Name | Sort-Object) | Should -Be @('a.txt', 'b.txt')

        foreach ($file in Get-ChildItem -LiteralPath $folder) { $file.LastWriteTime = [datetime]'2020-01-01' }
        # From another folder: a file object must be touched where it is, not created here
        Push-Location -LiteralPath $TestDrive
        try { Get-ChildItem -LiteralPath $folder | touch } finally { Pop-Location }

        @(Get-ChildItem -LiteralPath $folder | Where-Object { $_.LastWriteTime -lt [datetime]'2025-01-01' }).Count | Should -Be 0
        Test-Path -LiteralPath (Join-Path $TestDrive 'a.txt') | Should -BeFalse
    }

    It "findport takes port numbers and connection objects from the pipeline" {
        Mock Get-NetTCPConnection { @() }

        80, 443 | findport
        [pscustomobject]@{ LocalPort = 8080 } | findport

        Should -Invoke Get-NetTCPConnection -Times 1 -Exactly -ParameterFilter { $LocalPort -eq 80 }
        Should -Invoke Get-NetTCPConnection -Times 1 -Exactly -ParameterFilter { $LocalPort -eq 443 }
        Should -Invoke Get-NetTCPConnection -Times 1 -Exactly -ParameterFilter { $LocalPort -eq 8080 }
    }

    It "the JSON tools take files from the pipeline, one call per file" {
        $folder = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $folder
        foreach ($name in 'one.json', 'two.json') { [IO.File]::WriteAllText((Join-Path $folder $name), '{"a": 1}') }
        Mock Get-Command { $null } -ParameterFilter { $Name -eq 'jq.exe' }
        Mock Invoke-KaanProfileJsonPython { $Path }

        $minified = @(Get-ChildItem -LiteralPath $folder -Filter *.json | jsonmin)
        $schemas = @(Get-ChildItem -LiteralPath $folder -Filter *.json | jsonschema)
        $shown = @(Get-ChildItem -LiteralPath $folder -Filter *.json | fastjson)

        foreach ($result in $minified, $schemas, $shown) {
            @($result | ForEach-Object { Split-Path -Leaf $_ }) | Should -Be @('one.json', 'two.json')
        }
    }

    It "Format-KaanProfileSize takes sizes from the pipeline" {
        @(512, 2048, 3MB | Format-KaanProfileSize) | Should -Be @('512B', ('{0:N1}K' -f 2), ('{0:N1}M' -f 3))
    }
}

Describe "KaanProfile Tab completion" {
    BeforeAll {
        function Get-CompletionText {
            param([string]$InputScript)
            @((TabExpansion2 -inputScript $InputScript -cursorColumn $InputScript.Length).CompletionMatches | ForEach-Object { $_.CompletionText })
        }
    }

    It "which completes command names" {
        Get-CompletionText -InputScript 'which Get-ChildIte' | Should -Contain 'Get-ChildItem'
    }

    It "the JSON tools complete .json files and folders, not other files" {
        $folder = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path (Join-Path $folder 'sub')
        foreach ($name in 'data.json', 'notes.txt') { [IO.File]::WriteAllText((Join-Path $folder $name), '{}') }

        foreach ($command in 'jsonmin', 'jsonschema', 'fastjson') {
            $completions = Get-CompletionText -InputScript "$command $folder\"
            $completions | Should -Contain (Join-Path $folder 'data.json') -Because $command
            $completions | Should -Contain ((Join-Path $folder 'sub') + '\') -Because $command
            $completions | Should -Not -Contain (Join-Path $folder 'notes.txt') -Because $command
        }
    }

    It "completes a JSON file whose name needs quoting" {
        $folder = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $folder
        [IO.File]::WriteAllText((Join-Path $folder 'veri dosyasi.json'), '{}')

        Get-CompletionText -InputScript "jsonmin $folder\veri" | Should -Contain ("'" + (Join-Path $folder 'veri dosyasi.json') + "'")
    }

    It "fastjson -Query offers common jq filters" {
        Get-CompletionText -InputScript 'fastjson x.json ke' | Should -Contain "'keys'"
    }

    It "yukselt completes the commands of the file it was loaded from, and no others" {
        # Loaded from a real file, as the profile is: ScriptBlock.File is that file's path
        $file = Join-Path $TestDrive 'profile-copy.ps1'
        $copy = foreach ($name in 'yukselt', 'mmcss-ayar', 'mmcss-sifirla') { (Get-ProfileFunctionAst -Name $name).Extent.Text }
        [IO.File]::WriteAllText($file, ($copy -join "`r`n`r`n"), [Text.UTF8Encoding]::new($true))
        . $file
        function global:mmcss-baska { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command or compatibility helper name.')] param() }
        try {
            $completions = Get-CompletionText -InputScript 'yukselt mmcss-'
            $completions | Should -Contain 'mmcss-ayar'
            $completions | Should -Contain 'mmcss-sifirla'
            $completions | Should -Not -Contain 'mmcss-baska'
        } finally {
            Remove-Item -LiteralPath 'function:global:mmcss-baska' -ErrorAction SilentlyContinue
        }
    }

    It "which completes a lower-case i on Turkish Windows and offers no wildcard names" {
        $saved = [System.Threading.Thread]::CurrentThread.CurrentCulture
        try {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo('tr-TR')
            Get-CompletionText -InputScript 'which invoke-ex' | Should -Contain 'Invoke-Expression'
            # The completer switches to the invariant culture only while it searches
            [System.Threading.Thread]::CurrentThread.CurrentCulture.Name | Should -Be 'tr-TR'
        } finally {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = $saved
        }
        Get-CompletionText -InputScript 'which ' | Where-Object { $_ -match '[\*\?\[\]]' } | Should -BeNullOrEmpty
    }

    It "completes JSON names with brackets, ampersands or parentheses safely" {
        $folder = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $folder
        foreach ($name in '[x].json', 'R&D.json', 'a(1).json') { [IO.File]::WriteAllText((Join-Path $folder $name), '{}') }

        $completions = Get-CompletionText -InputScript "jsonmin $folder\"

        $completions | Should -Contain ("'" + (Join-Path $folder 'R&D.json') + "'")
        $completions | Should -Contain ("'" + (Join-Path $folder 'a(1).json') + "'")
        { Get-CompletionText -InputScript "jsonmin $folder\[" } | Should -Not -Throw
        Get-CompletionText -InputScript "jsonmin $folder\[" | Should -Contain (Join-Path $folder '[x].json')
    }

    It "the listening-port helper returns the ports in order, filtered by what was typed" {
        Mock Get-NetTCPConnection { @([pscustomobject]@{ LocalPort = 8080 }, [pscustomobject]@{ LocalPort = 135 }, [pscustomobject]@{ LocalPort = 80 }, [pscustomobject]@{ LocalPort = 8080 }) }

        @(Get-KaanProfileListeningPort) | Should -Be @('80', '135', '8080')
        @(Get-KaanProfileListeningPort -WordToComplete '8') | Should -Be @('80', '8080')
    }

    It "offers killport only the ports of this session's processes, never session-0 services" {
        $mySession = (Get-Process -Id $PID).SessionId
        Mock Get-NetTCPConnection { @([pscustomobject]@{ LocalPort = 135; OwningProcess = 900 }, [pscustomobject]@{ LocalPort = 5173; OwningProcess = 4242 }) }
        Mock Get-Process { [pscustomobject]@{ Id = 900; SessionId = 0 } } -ParameterFilter { $Id -eq 900 }
        Mock Get-Process { [pscustomobject]@{ Id = 4242; SessionId = $mySession } } -ParameterFilter { $Id -eq 4242 }

        @(Get-KaanProfileListeningPort -CurrentSessionOnly) | Should -Be @('5173')
        @(Get-KaanProfileListeningPort) | Should -Be @('135', '5173')
        (Get-ProfileFunctionAst -Name 'killport').Extent.Text | Should -Match 'Get-KaanProfileListeningPort -WordToComplete \$wordToComplete -CurrentSessionOnly'
    }

    It "findport looks each port up once, however often it is piped in" {
        Mock Get-NetTCPConnection { @() }
        Mock Write-Host { }

        80, 80, 443, 80 | findport

        Should -Invoke Get-NetTCPConnection -Times 2 -Exactly
    }
}
