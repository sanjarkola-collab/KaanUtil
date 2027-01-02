[CmdletBinding()]
param()

# KaanUtil repository integrity scanner.
# Returns one result object (Passed, ExitCode, Counts, Issues) and then exits with
# ExitCode (0 clean, 1 issues found), so 'powershell -File Test-KaanIntegrity.ps1'
# fails a build as well. '& .\Test-KaanIntegrity.ps1' still receives the object; the
# exit only ends this script. A dot-sourced run does not exit, so it cannot close the
# caller's shell. ([Environment]::ExitCode was used before and never reached a -File
# caller: the process always ended with 0.)
#
# Checks: every .ps1 parses; non-ASCII .ps1 sources carry a UTF-8 BOM (Windows
# PowerShell 5.1 reads BOM-less files as ANSI); config JSON and the offline manifest
# parse, also under Windows PowerShell 5.1 when this runs on PowerShell 7; no JSON
# object repeats a key, including keys that differ only in case; every preset key names a
# selectable entry of a selection catalog (tweaks, feature, appx, crysisconfig, crysistweaks,
# applications); batch launchers (*.cmd, *.bat) are pure ASCII with CRLF and no BOM;
# config function references resolve; XAML names are unique per namescope;
# runtime sources carry no upstream WinUtil (christitus.com / ChrisTitusTech) URLs.

$repositoryRoot = $PSScriptRoot

$integrityResult = @(& {
    param(
        [Parameter(Mandatory = $true)]
        [string]$RepositoryRoot
    )

    Set-StrictMode -Version 2.0
    $ErrorActionPreference = 'Stop'

    $startedAt = [DateTime]::UtcNow
    $timer = [Diagnostics.Stopwatch]::StartNew()
    $issues = New-Object System.Collections.ArrayList
    $parsedJson = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $sourceFunctionNames = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $compiledFunctionOwners = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::OrdinalIgnoreCase)

    $counts = [ordered]@{
        PowerShellFiles           = 0
        BatchFiles                = 0
        SourcePowerShellFiles     = 0
        OutputPowerShellFiles     = 0
        JsonFiles                 = 0
        XamlFiles                 = 0
        FunctionDefinitions       = 0
        ConfigFunctionReferences  = 0
        DynamicFunctionReferences = 0
        PresetReferences          = 0
        XamlNames                 = 0
        UpstreamReferences        = 0
        Errors                    = 0
    }

    function Get-KaanRelativePath {
        param(
            [string]$Root,
            [string]$Path
        )

        if ([string]::IsNullOrWhiteSpace($Path)) {
            return $Path
        }

        $fullRoot = [IO.Path]::GetFullPath($Root).TrimEnd('\', '/')
        $fullPath = [IO.Path]::GetFullPath($Path)
        if ($fullPath.StartsWith($fullRoot, [StringComparison]::OrdinalIgnoreCase)) {
            return $fullPath.Substring($fullRoot.Length).TrimStart('\', '/')
        }

        return $fullPath
    }

    function Add-KaanIntegrityIssue {
        param(
            [Parameter(Mandatory = $true)]
            [string]$Type,

            [Parameter(Mandatory = $true)]
            [string]$Message,

            [string]$Path,
            [AllowNull()]
            [Nullable[int]]$Line,
            [AllowNull()]
            [Nullable[int]]$Column,
            [string]$Key
        )

        $relativePath = $null
        if (-not [string]::IsNullOrWhiteSpace($Path)) {
            $relativePath = Get-KaanRelativePath -Root $RepositoryRoot -Path $Path
        }

        [void]$issues.Add([pscustomobject][ordered]@{
            Severity = 'Error'
            Type     = $Type
            File     = $relativePath
            Path     = $Path
            Line     = $Line
            Column   = $Column
            Key      = $Key
            Message  = $Message
        })
    }

    function Get-KaanTextPosition {
        param(
            [Parameter(Mandatory = $true)]
            [string]$Text,

            [Parameter(Mandatory = $true)]
            [int]$Offset
        )

        $line = 1
        $column = 1
        $limit = [Math]::Min([Math]::Max($Offset, 0), $Text.Length)
        for ($index = 0; $index -lt $limit; $index++) {
            if ($Text[$index] -eq "`n") {
                $line++
                $column = 1
            }
            else {
                $column++
            }
        }

        return [pscustomobject]@{
            Line   = $line
            Column = $column
        }
    }

    function Test-KaanJsonObjectKey {
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
        param(
            [Parameter(Mandatory = $true)]
            [string]$Path,

            [Parameter(Mandatory = $true)]
            [string]$Text
        )

        # ConvertFrom-Json can accept duplicate object keys by keeping one of
        # them. This lexer records property names per object scope so exact and
        # case-only duplicates cannot pass silently on PowerShell 5.1.
        $stack = New-Object System.Collections.Stack
        $index = 0

        while ($index -lt $Text.Length) {
            $character = $Text[$index]

            if ($character -eq '"') {
                $tokenStart = $index
                $index++
                $escaped = $false

                while ($index -lt $Text.Length) {
                    $stringCharacter = $Text[$index]
                    if ($escaped) {
                        $escaped = $false
                    }
                    elseif ($stringCharacter -eq '\') {
                        $escaped = $true
                    }
                    elseif ($stringCharacter -eq '"') {
                        break
                    }
                    $index++
                }

                if ($index -ge $Text.Length) {
                    return
                }

                $tokenEnd = $index
                $lookAhead = $tokenEnd + 1
                while ($lookAhead -lt $Text.Length -and [char]::IsWhiteSpace($Text[$lookAhead])) {
                    $lookAhead++
                }

                if ($lookAhead -lt $Text.Length -and $Text[$lookAhead] -eq ':' -and $stack.Count -gt 0) {
                    $scope = $stack.Peek()
                    if ($scope.Kind -eq 'Object') {
                        $rawToken = $Text.Substring($tokenStart, ($tokenEnd - $tokenStart) + 1)
                        try {
                            $propertyName = [string](ConvertFrom-Json -InputObject $rawToken -ErrorAction Stop)
                        }
                        catch {
                            $propertyName = $rawToken.Substring(1, [Math]::Max(0, $rawToken.Length - 2))
                        }

                        if ([string]::IsNullOrWhiteSpace($propertyName)) {
                            $position = Get-KaanTextPosition -Text $Text -Offset $tokenStart
                            Add-KaanIntegrityIssue `
                                -Type 'JsonEmptyKey' `
                                -Message 'JSON object contains an empty or whitespace-only key.' `
                                -Path $Path `
                                -Line $position.Line `
                                -Column $position.Column `
                                -Key $propertyName
                        }

                        # Keys are compared ordinally ignoring case: Windows PowerShell 5.1
                        # rejects (and PowerShell 7 rejects without -AsHashtable) keys that
                        # differ only in case, and a culture-aware comparison would treat
                        # 'I'/'i' differently under tr-TR.
                        if ($scope.Keys.ContainsKey($propertyName)) {
                            $firstDeclaration = $scope.Keys[$propertyName]
                            $position = Get-KaanTextPosition -Text $Text -Offset $tokenStart
                            $firstPosition = Get-KaanTextPosition -Text $Text -Offset ([int]$firstDeclaration.Offset)
                            if ([string]::Equals([string]$firstDeclaration.Name, $propertyName, [StringComparison]::Ordinal)) {
                                Add-KaanIntegrityIssue `
                                    -Type 'JsonDuplicateKey' `
                                    -Message "Duplicate JSON key '$propertyName' in the same object (first declared at line $($firstPosition.Line), column $($firstPosition.Column))." `
                                    -Path $Path `
                                    -Line $position.Line `
                                    -Column $position.Column `
                                    -Key $propertyName
                            }
                            else {
                                Add-KaanIntegrityIssue `
                                    -Type 'JsonCaseDuplicateKey' `
                                    -Message "JSON key '$propertyName' differs only in case from '$($firstDeclaration.Name)' (line $($firstPosition.Line), column $($firstPosition.Column)); ConvertFrom-Json on Windows PowerShell 5.1 rejects the file." `
                                    -Path $Path `
                                    -Line $position.Line `
                                    -Column $position.Column `
                                    -Key $propertyName
                            }
                        }
                        else {
                            $scope.Keys[$propertyName] = [pscustomobject]@{
                                Name   = $propertyName
                                Offset = $tokenStart
                            }
                        }
                    }
                }

                $index = $tokenEnd + 1
                continue
            }

            if ($character -eq '{') {
                $stack.Push([pscustomobject]@{
                    Kind = 'Object'
                    Keys = New-Object 'System.Collections.Generic.Dictionary[string,object]' ([StringComparer]::OrdinalIgnoreCase)
                })
            }
            elseif ($character -eq '[') {
                $stack.Push([pscustomobject]@{
                    Kind = 'Array'
                    Keys = $null
                })
            }
            elseif ($character -eq '}' -or $character -eq ']') {
                if ($stack.Count -gt 0) {
                    [void]$stack.Pop()
                }
            }

            $index++
        }
    }

    function Find-KaanConfigFunctionReference {
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
        param(
            $Node,
            [string]$JsonPath,
            [string]$ObjectPath
        )

        if ($null -eq $Node -or $Node -is [string] -or $Node -is [ValueType]) {
            return
        }

        if ($Node -is [Collections.IDictionary]) {
            foreach ($dictionaryKey in $Node.Keys) {
                $childPath = if ([string]::IsNullOrWhiteSpace($ObjectPath)) {
                    [string]$dictionaryKey
                }
                else {
                    "$ObjectPath.$dictionaryKey"
                }

                Find-KaanConfigFunctionReference -Node $Node[$dictionaryKey] -JsonPath $JsonPath -ObjectPath $childPath
            }
            return
        }

        if ($Node -is [System.Management.Automation.PSCustomObject]) {
            foreach ($property in $Node.PSObject.Properties) {
                $propertyPath = if ([string]::IsNullOrWhiteSpace($ObjectPath)) {
                    $property.Name
                }
                else {
                    "$ObjectPath.$($property.Name)"
                }

                if ($property.Name -ieq 'function' -or $property.Name -ieq 'UndoFunction') {
                    $counts.ConfigFunctionReferences++

                    if ($null -eq $property.Value -or -not ($property.Value -is [string]) -or [string]::IsNullOrWhiteSpace([string]$property.Value)) {
                        Add-KaanIntegrityIssue `
                            -Type 'ConfigFunctionReferenceInvalid' `
                            -Message "Config field '$propertyPath' must contain a non-empty function name." `
                            -Path $JsonPath `
                            -Key $propertyPath
                    }
                    else {
                        $functionName = ([string]$property.Value).Trim()

                        # Dynamic function expressions belong to runtime wiring,
                        # not to the static name-reference contract. Count and
                        # skip only unmistakably dynamic expressions. Plain names
                        # must resolve to a repository FunctionDefinitionAst.
                        if ($functionName -match '[\$\{\}\(\);&|]') {
                            $counts.DynamicFunctionReferences++
                        }
                        # Use case-sensitive matching: Windows PowerShell 5.1's
                        # case-insensitive regex is culture-sensitive and can
                        # reject names beginning with "I" in a Turkish locale.
                        elseif ($functionName -cnotmatch '^[A-Za-z_][A-Za-z0-9_-]*$') {
                            Add-KaanIntegrityIssue `
                                -Type 'ConfigFunctionReferenceInvalid' `
                                -Message "Config field '$propertyPath' contains invalid function name '$functionName'." `
                                -Path $JsonPath `
                                -Key $functionName
                        }
                        elseif (-not $sourceFunctionNames.ContainsKey($functionName)) {
                            Add-KaanIntegrityIssue `
                                -Type 'ConfigFunctionMissing' `
                                -Message "Config field '$propertyPath' references missing repository function '$functionName'." `
                                -Path $JsonPath `
                                -Key $functionName
                        }
                    }
                }

                Find-KaanConfigFunctionReference -Node $property.Value -JsonPath $JsonPath -ObjectPath $propertyPath
            }
            return
        }

        if ($Node -is [Collections.IEnumerable]) {
            $itemIndex = 0
            foreach ($item in $Node) {
                Find-KaanConfigFunctionReference -Node $item -JsonPath $JsonPath -ObjectPath "$ObjectPath[$itemIndex]"
                $itemIndex++
            }
        }
    }

    function Get-KaanXmlNodePath {
        param([System.Xml.XmlNode]$Node)

        $parts = New-Object System.Collections.ArrayList
        $current = $Node
        while ($null -ne $current -and $current.NodeType -eq [System.Xml.XmlNodeType]::Element) {
            $ordinal = 1
            $sibling = $current.PreviousSibling
            while ($null -ne $sibling) {
                if ($sibling.NodeType -eq [System.Xml.XmlNodeType]::Element -and
                    $sibling.LocalName -eq $current.LocalName -and
                    $sibling.NamespaceURI -eq $current.NamespaceURI) {
                    $ordinal++
                }
                $sibling = $sibling.PreviousSibling
            }

            $prefix = if ([string]::IsNullOrWhiteSpace($current.Prefix)) { '' } else { "$($current.Prefix):" }
            [void]$parts.Insert(0, "$prefix$($current.LocalName)[$ordinal]")
            $current = $current.ParentNode
        }

        return '/' + ($parts -join '/')
    }

    function Get-KaanXamlNameScopeId {
        param(
            [Parameter(Mandatory = $true)]
            [System.Xml.XmlNode]$Node
        )

        # WPF templates and styles establish independent runtime namescopes.
        # Starting from the parent ensures the name of a scope root itself is
        # registered in its containing namescope.
        $current = $Node.ParentNode
        while ($null -ne $current -and $current.NodeType -ne [System.Xml.XmlNodeType]::Document) {
            if ($current.LocalName -match '(?i)(?:Template|Style)$' -or
                $current.LocalName -in @('Window', 'Page', 'UserControl')) {
                return Get-KaanXmlNodePath -Node $current
            }
            $current = $current.ParentNode
        }

        return Get-KaanXmlNodePath -Node $Node.OwnerDocument.DocumentElement
    }

    function Test-KaanXamlName {
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
        param(
            [Parameter(Mandatory = $true)]
            [string]$Path,

            [Parameter(Mandatory = $true)]
            [System.Xml.XmlDocument]$Xml
        )

        $xamlNamespace = 'http://schemas.microsoft.com/winfx/2006/xaml'
        $scopeMaps = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::OrdinalIgnoreCase)

        foreach ($node in $Xml.SelectNodes('//*')) {
            foreach ($attribute in $node.Attributes) {
                if ($attribute.LocalName -ne 'Name') {
                    continue
                }
                if ($attribute.NamespaceURI -ne '' -and $attribute.NamespaceURI -ne $xamlNamespace) {
                    continue
                }

                $counts.XamlNames++
                $name = [string]$attribute.Value
                $nodePath = Get-KaanXmlNodePath -Node $node
                $scopeId = Get-KaanXamlNameScopeId -Node $node

                if ([string]::IsNullOrWhiteSpace($name)) {
                    Add-KaanIntegrityIssue `
                        -Type 'XamlEmptyName' `
                        -Message "XAML element '$nodePath' contains an empty Name/x:Name." `
                        -Path $Path `
                        -Key $name
                    continue
                }

                if (-not $scopeMaps.ContainsKey($scopeId)) {
                    $scopeMaps[$scopeId] = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::OrdinalIgnoreCase)
                }

                $namesInScope = $scopeMaps[$scopeId]
                if ($namesInScope.ContainsKey($name)) {
                    Add-KaanIntegrityIssue `
                        -Type 'XamlDuplicateName' `
                        -Message "Duplicate XAML Name/x:Name '$name' in namescope '$scopeId' (first element: '$($namesInScope[$name])', duplicate: '$nodePath')." `
                        -Path $Path `
                        -Key $name
                }
                else {
                    $namesInScope[$name] = $nodePath
                }
            }
        }
    }

    Write-Host '====================================================================' -ForegroundColor Cyan
    Write-Host '  KAANUTIL REPOSITORY INTEGRITY SCANNER' -ForegroundColor Yellow
    Write-Host '====================================================================' -ForegroundColor Cyan

    try {
        $resolvedRoot = (Resolve-Path -LiteralPath $RepositoryRoot -ErrorAction Stop).Path
        $RepositoryRoot = $resolvedRoot
        $outputRoot = Join-Path $RepositoryRoot 'output'
        $configRoot = Join-Path $RepositoryRoot 'config'
        $outputPrefix = [IO.Path]::GetFullPath($outputRoot).TrimEnd('\', '/') + [IO.Path]::DirectorySeparatorChar

        Write-Host '[1/7] Parsing source and output PowerShell files...' -ForegroundColor Cyan
        # A root winutil.ps1 is a stale artifact of the old compiler (the only output now is
        # output\KaanUtil.ps1). Scanning it as a source would count every function it still
        # carries as defined and hide config references to deleted functions.
        $legacyCompiledPath = [IO.Path]::GetFullPath((Join-Path $RepositoryRoot 'winutil.ps1'))
        # Judged on the path below the repository root: a root such as C:\_is\KaanUtil must not
        # hide every file. '_' folders are drafts; '.claude', '.git' and other dot folders, and
        # graft\, hold tool caches and agent worktrees (whole copies of this repository).
        $rootFull = [IO.Path]::GetFullPath($RepositoryRoot).TrimEnd('\', '/')
        $isScannedPath = {
            param([string]$FullName)
            $relative = [IO.Path]::GetFullPath($FullName).Substring($rootFull.Length)
            return ($relative -notmatch '[\\/][_.][^\\/]*[\\/]' -and $relative -notmatch '^[\\/]graft[\\/]')
        }
        $powerShellFiles = @(
            Get-ChildItem -LiteralPath $RepositoryRoot -Filter '*.ps1' -Recurse -File -ErrorAction Stop |
                Where-Object {
                    (& $isScannedPath $_.FullName) -and
                    [string]::Equals($_.Extension, '.ps1', [StringComparison]::OrdinalIgnoreCase) -and
                    -not [string]::Equals([IO.Path]::GetFullPath($_.FullName), $legacyCompiledPath, [StringComparison]::OrdinalIgnoreCase)
                } |
                Sort-Object FullName
        )
        $counts.PowerShellFiles = $powerShellFiles.Count

        if ($powerShellFiles.Count -eq 0) {
            Add-KaanIntegrityIssue -Type 'PowerShellFilesMissing' -Message 'No PowerShell source files were found.' -Path $RepositoryRoot
        }

        foreach ($file in $powerShellFiles) {
            $fullPath = [IO.Path]::GetFullPath($file.FullName)
            $isOutputFile = $fullPath.StartsWith($outputPrefix, [StringComparison]::OrdinalIgnoreCase)
            if ($isOutputFile) {
                $counts.OutputPowerShellFiles++
            }
            else {
                $counts.SourcePowerShellFiles++
            }

            $tokens = $null
            $parseErrors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile(
                $file.FullName,
                [ref]$tokens,
                [ref]$parseErrors
            )

            foreach ($parseError in @($parseErrors)) {
                Add-KaanIntegrityIssue `
                    -Type 'PowerShellAstError' `
                    -Message $parseError.Message `
                    -Path $file.FullName `
                    -Line $parseError.Extent.StartLineNumber `
                    -Column $parseError.Extent.StartColumnNumber
            }

            if (-not $isOutputFile) {
                # Windows PowerShell 5.1 reads a BOM-less file as ANSI, so Turkish text in it
                # turns into mojibake when the file is dot-sourced or run directly
                $fileBytes = [IO.File]::ReadAllBytes($file.FullName)
                $hasUtf8Bom = $fileBytes.Length -ge 3 -and $fileBytes[0] -eq 0xEF -and $fileBytes[1] -eq 0xBB -and $fileBytes[2] -eq 0xBF
                $hasUtf16Bom = $fileBytes.Length -ge 2 -and (($fileBytes[0] -eq 0xFF -and $fileBytes[1] -eq 0xFE) -or ($fileBytes[0] -eq 0xFE -and $fileBytes[1] -eq 0xFF))
                $byteText = [Text.Encoding]::GetEncoding(28591).GetString($fileBytes)
                if (-not $hasUtf8Bom -and -not $hasUtf16Bom) {
                    # ISO-8859-1 maps every byte to the char of the same value, so a regex
                    # finds the first byte above 0x7F without a per-byte PowerShell loop
                    $nonAsciiMatch = [regex]::Match($byteText, '[^\x00-\x7F]')
                    if ($nonAsciiMatch.Success) {
                        $bomLine = [regex]::Matches($byteText.Substring(0, $nonAsciiMatch.Index), "`n").Count + 1
                        Add-KaanIntegrityIssue `
                            -Type 'PowerShellNonAsciiWithoutBom' `
                            -Message 'File contains non-ASCII characters but has no UTF-8 BOM; Windows PowerShell 5.1 reads it as ANSI. Save it as UTF-8 with BOM.' `
                            -Path $file.FullName `
                            -Line $bomLine
                    }
                    else {
                        Add-KaanIntegrityIssue `
                            -Type 'PowerShellMissingUtf8Bom' `
                            -Message 'PowerShell source file has no UTF-8 BOM. Save it as UTF-8 with BOM.' `
                            -Path $file.FullName `
                            -Line 1
                    }
                }
                $psBadEol = [regex]::Match($byteText, '(?<!\r)\n|\r(?!\n)')
                if ($psBadEol.Success) {
                    Add-KaanIntegrityIssue `
                        -Type 'PowerShellLineEndings' `
                        -Message 'PowerShell source file has a line ending that is not CRLF. Save it with CRLF line endings.' `
                        -Path $file.FullName `
                        -Line ([regex]::Matches($byteText.Substring(0, $psBadEol.Index), "`n").Count + 1)
                }
            }

            if (-not $isOutputFile -and $null -ne $ast) {
                # Compile.ps1 joins functions\**, scripts\start.ps1 and scripts\main.ps1 into one script,
                # where a second top-level definition of a name silently replaces the first. Test
                # fixtures and standalone tools (pester\, Compile.ps1, tools\) are separate scopes.
                $relativeSource = Get-KaanRelativePath -Root $RepositoryRoot -Path $file.FullName
                $isCompiledSource = $relativeSource.StartsWith('functions\', [StringComparison]::OrdinalIgnoreCase) -or
                    $relativeSource.StartsWith('tools\drivermanager\', [StringComparison]::OrdinalIgnoreCase) -or
                    [string]::Equals($relativeSource, 'scripts\start.ps1', [StringComparison]::OrdinalIgnoreCase) -or
                    [string]::Equals($relativeSource, 'scripts\main.ps1', [StringComparison]::OrdinalIgnoreCase)

                foreach ($functionAst in @($ast.FindAll({
                    param($node)
                    $node -is [System.Management.Automation.Language.FunctionDefinitionAst]
                }, $true))) {
                    if (-not $sourceFunctionNames.ContainsKey($functionAst.Name)) {
                        $sourceFunctionNames[$functionAst.Name] = $file.FullName
                    }

                    if ($isCompiledSource) {
                        # Helpers nested in another function are local to it and may repeat across files.
                        $isNestedFunction = $false
                        for ($parentNode = $functionAst.Parent; $null -ne $parentNode; $parentNode = $parentNode.Parent) {
                            if ($parentNode -is [System.Management.Automation.Language.FunctionDefinitionAst]) {
                                $isNestedFunction = $true
                                break
                            }
                        }

                        if (-not $isNestedFunction) {
                            if (-not $compiledFunctionOwners.ContainsKey($functionAst.Name)) {
                                $compiledFunctionOwners[$functionAst.Name] = $file.FullName
                            }
                            elseif (-not [string]::Equals($compiledFunctionOwners[$functionAst.Name], $file.FullName, [StringComparison]::OrdinalIgnoreCase)) {
                                Add-KaanIntegrityIssue `
                                    -Type 'PowerShellDuplicateFunction' `
                                    -Message "Function '$($functionAst.Name)' is defined in both '$(Get-KaanRelativePath -Root $RepositoryRoot -Path $compiledFunctionOwners[$functionAst.Name])' and '$relativeSource'; the later definition silently replaces the earlier one." `
                                    -Path $file.FullName `
                                    -Line $functionAst.Extent.StartLineNumber `
                                    -Column $functionAst.Extent.StartColumnNumber `
                                    -Key $functionAst.Name
                            }
                        }
                    }
                }
            }
        }
        $counts.FunctionDefinitions = $sourceFunctionNames.Count

        # output\KaanUtil.ps1 is build output and git-ignored: a fresh checkout has none, and CI
        # runs this scan before Compile.ps1. A compiled script that is present is parsed above.
        if ($counts.OutputPowerShellFiles -eq 0) {
            Write-Host '      (no compiled output yet; Compile.ps1 writes output\KaanUtil.ps1)' -ForegroundColor DarkGray
        }

        # Batch launchers are read by cmd.exe, not PowerShell: a BOM becomes part of the first
        # command, UTF-8 bytes turn into OEM-codepage garbage, and an LF-only file breaks goto
        # labels and multi-line blocks (a ZIP or LF checkout produced exactly that). They must be
        # pure ASCII with CRLF line ends; .gitattributes pins eol=crlf for them.
        $batchFiles = @(
            foreach ($batchFilter in '*.cmd', '*.bat') {
                Get-ChildItem -LiteralPath $RepositoryRoot -Filter $batchFilter -Recurse -File -ErrorAction Stop |
                    Where-Object {
                        (& $isScannedPath $_.FullName) -and
                        ([string]::Equals($_.Extension, '.cmd', [StringComparison]::OrdinalIgnoreCase) -or [string]::Equals($_.Extension, '.bat', [StringComparison]::OrdinalIgnoreCase))
                    }
            }
        ) | Sort-Object FullName -Unique
        $counts.BatchFiles = @($batchFiles).Count
        foreach ($batchFile in @($batchFiles)) {
            $batchBytes = [IO.File]::ReadAllBytes($batchFile.FullName)
            if ($batchBytes.Length -ge 3 -and $batchBytes[0] -eq 0xEF -and $batchBytes[1] -eq 0xBB -and $batchBytes[2] -eq 0xBF) {
                Add-KaanIntegrityIssue -Type 'BatchFileBom' -Message 'Batch file starts with a UTF-8 BOM; cmd.exe reads it as part of the first command. Save it without BOM.' -Path $batchFile.FullName -Line 1
            }
            $batchText = [Text.Encoding]::GetEncoding(28591).GetString($batchBytes)
            $batchNonAscii = [regex]::Match($batchText, '[^\x00-\x7F]')
            if ($batchNonAscii.Success) {
                Add-KaanIntegrityIssue `
                    -Type 'BatchFileNonAscii' `
                    -Message 'Batch file contains non-ASCII bytes; cmd.exe decodes them with the OEM code page. Keep batch files pure ASCII.' `
                    -Path $batchFile.FullName `
                    -Line ([regex]::Matches($batchText.Substring(0, $batchNonAscii.Index), "`n").Count + 1)
            }
            $batchBadEol = [regex]::Match($batchText, '(?<!\r)\n|\r(?!\n)')
            if ($batchBadEol.Success) {
                Add-KaanIntegrityIssue `
                    -Type 'BatchFileLineEndings' `
                    -Message 'Batch file has a line ending that is not CRLF; cmd.exe mis-handles goto labels and multi-line blocks in LF-only files.' `
                    -Path $batchFile.FullName `
                    -Line ([regex]::Matches($batchText.Substring(0, $batchBadEol.Index), "`n").Count + 1)
            }
        }

        Write-Host '[2/7] Parsing config JSON files and checking object keys...' -ForegroundColor Cyan
        if (-not (Test-Path -LiteralPath $configRoot -PathType Container)) {
            Add-KaanIntegrityIssue -Type 'ConfigDirectoryMissing' -Message 'The config directory is missing.' -Path $configRoot
            $jsonFiles = @()
        }
        else {
            $jsonFiles = @(
                Get-ChildItem -LiteralPath $configRoot -Filter '*.json' -Recurse -File -ErrorAction Stop |
                    Where-Object { & $isScannedPath $_.FullName } |
                    Sort-Object FullName
            )
        }
        $counts.JsonFiles = $jsonFiles.Count

        if ($jsonFiles.Count -eq 0) {
            Add-KaanIntegrityIssue -Type 'JsonFilesMissing' -Message 'No JSON config files were found.' -Path $configRoot
        }

        foreach ($file in $jsonFiles) {
            try {
                $jsonBytes = [IO.File]::ReadAllBytes($file.FullName)
                $jsonHasUtf8Bom = $jsonBytes.Length -ge 3 -and $jsonBytes[0] -eq 0xEF -and $jsonBytes[1] -eq 0xBB -and $jsonBytes[2] -eq 0xBF
                if (-not $jsonHasUtf8Bom) {
                    Add-KaanIntegrityIssue `
                        -Type 'JsonConfigMissingUtf8Bom' `
                        -Message 'Config JSON file has no UTF-8 BOM. Save it as UTF-8 with BOM.' `
                        -Path $file.FullName `
                        -Line 1
                }
                $rawJson = Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8 -ErrorAction Stop
                if ([string]::IsNullOrWhiteSpace($rawJson)) {
                    Add-KaanIntegrityIssue -Type 'JsonEmptyConfig' -Message 'JSON config file is empty.' -Path $file.FullName
                    continue
                }

                # Keys first: a case-only duplicate makes ConvertFrom-Json throw, and the
                # lexer names the exact key and line
                Test-KaanJsonObjectKey -Path $file.FullName -Text $rawJson
                $jsonObject = ConvertFrom-Json -InputObject $rawJson -ErrorAction Stop
                $trimmedJson = $rawJson.TrimStart()
                if ($trimmedJson.StartsWith('{')) {
                    $topLevelCount = @($jsonObject.PSObject.Properties).Count
                }
                elseif ($trimmedJson.StartsWith('[')) {
                    $topLevelCount = @($jsonObject).Count
                }
                else {
                    $topLevelCount = 0
                    Add-KaanIntegrityIssue `
                        -Type 'JsonConfigRootInvalid' `
                        -Message 'JSON config root must be an object or array.' `
                        -Path $file.FullName
                }

                if ($topLevelCount -eq 0) {
                    Add-KaanIntegrityIssue -Type 'JsonEmptyConfig' -Message 'JSON config contains no top-level entries.' -Path $file.FullName
                }

                $parsedJson[$file.FullName] = [pscustomobject]@{
                    File   = $file
                    Raw    = $rawJson
                    Object = $jsonObject
                }
            }
            catch {
                $line = $null
                $column = $null
                if ($_.Exception -is [System.Management.Automation.PSInvalidOperationException]) {
                    $line = $_.InvocationInfo.ScriptLineNumber
                    $column = $_.InvocationInfo.OffsetInLine
                }
                Add-KaanIntegrityIssue `
                    -Type 'JsonParseError' `
                    -Message $_.Exception.Message `
                    -Path $file.FullName `
                    -Line $line `
                    -Column $column
            }
        }

        # The offline asset manifest is embedded in the compiled script and read at run time
        $jsonCheckPaths = New-Object System.Collections.Generic.List[string]
        foreach ($file in $jsonFiles) { $jsonCheckPaths.Add($file.FullName) }
        $manifestPath = Join-Path $RepositoryRoot 'assets\offline\manifest.json'
        if (Test-Path -LiteralPath $manifestPath -PathType Leaf) {
            $jsonCheckPaths.Add($manifestPath)
            try {
                $manifestJson = [IO.File]::ReadAllText($manifestPath, [Text.Encoding]::UTF8)
                Test-KaanJsonObjectKey -Path $manifestPath -Text $manifestJson
                $manifestObject = ConvertFrom-Json -InputObject $manifestJson -ErrorAction Stop
                if ($null -eq $manifestObject -or $null -eq $manifestObject.PSObject.Properties['assets']) {
                    Add-KaanIntegrityIssue -Type 'ManifestInvalid' -Message "The offline manifest has no 'assets' list." -Path $manifestPath
                }
            }
            catch {
                Add-KaanIntegrityIssue -Type 'JsonParseError' -Message $_.Exception.Message -Path $manifestPath
            }
        }

        # KaanUtil runs on Windows PowerShell 5.1, whose JSON parser is stricter than the one in
        # PowerShell 7. When this scan runs on 7, the same files are parsed again by 5.1.
        if ($PSVersionTable.PSEdition -eq 'Core' -and $jsonCheckPaths.Count -gt 0) {
            $windowsPowerShell = Get-Command -Name powershell.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($null -ne $windowsPowerShell) {
                $previousJsonPaths = $env:KAANUTIL_INTEGRITY_JSON_PATHS
                try {
                    $env:KAANUTIL_INTEGRITY_JSON_PATHS = $jsonCheckPaths -join [Environment]::NewLine
                    $legacyParser = @(
                        '$paths = $env:KAANUTIL_INTEGRITY_JSON_PATHS -split "`r?`n" | Where-Object { $_ }'
                        'foreach ($path in $paths) {'
                        '    try {'
                        '        $null = ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($path, [Text.Encoding]::UTF8)) -ErrorAction Stop'
                        '    } catch {'
                        '        [Console]::Out.WriteLine(''KAANJSONFAIL|'' + $path + ''|'' + ($_.Exception.Message -replace ''[\r\n]+'', '' ''))'
                        '    }'
                        '}'
                    ) -join "`n"
                    $encodedParser = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($legacyParser))
                    $legacyOutput = @(& $windowsPowerShell.Source -NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand $encodedParser 2>&1)
                    foreach ($legacyLine in $legacyOutput) {
                        $legacyText = [string]$legacyLine
                        if ($legacyText.StartsWith('KAANJSONFAIL|', [StringComparison]::Ordinal)) {
                            $legacyParts = $legacyText.Split([char[]]@('|'), 3)
                            Add-KaanIntegrityIssue `
                                -Type 'JsonParseErrorWindowsPowerShell' `
                                -Message ("Windows PowerShell 5.1 cannot parse this file: " + $legacyParts[2]) `
                                -Path $legacyParts[1]
                        }
                    }
                }
                finally {
                    $env:KAANUTIL_INTEGRITY_JSON_PATHS = $previousJsonPaths
                }
            }
        }

        Write-Host '[3/7] Validating preset references against known config keys...' -ForegroundColor Cyan
        # What a preset can select mirrors Get-WinUtilSelectionIndex, the only reader of preset keys
        # (Invoke-WPFPresets stops on any key it does not resolve): the selection catalogs below,
        # minus '_' metadata entries and minus entries that are not checkboxes or toggles (buttons,
        # comboboxes). Applications answer to WPFInstall<key>. Other config files (themes, dns,
        # goodbyedpi, security, appnavigation, locales) also have top-level keys, and Invoke-WPFButton
        # handler names are no selections either: a preset naming one fails when it is applied.
        # OrdinalIgnoreCase like the resolver; the default @{} comparer follows the Turkish culture.
        $knownConfigKeys = New-Object 'System.Collections.Generic.Dictionary[string,string]' ([StringComparer]::OrdinalIgnoreCase)
        $selectionCatalogs = @('tweaks', 'feature', 'appx', 'kaanconfig', 'kaantweaks', 'crysisconfig', 'crysistweaks', 'applications')
        foreach ($document in $parsedJson.Values) {
            $baseName = $document.File.BaseName
            if (-not [string]::Equals($document.File.DirectoryName, $configRoot, [StringComparison]::OrdinalIgnoreCase) -or
                $selectionCatalogs -notcontains $baseName.ToLowerInvariant() -or
                -not $document.Raw.TrimStart().StartsWith('{')) {
                continue
            }

            foreach ($property in $document.Object.PSObject.Properties) {
                $propertyName = [string]$property.Name
                if ([string]::IsNullOrWhiteSpace($propertyName) -or $propertyName.StartsWith('_', [StringComparison]::Ordinal)) {
                    continue
                }

                if ([string]::Equals($baseName, 'applications', [StringComparison]::OrdinalIgnoreCase)) {
                    $bareName = $propertyName
                    while ($bareName.Length -gt 'WPFInstall'.Length -and $bareName.StartsWith('WPFInstall', [StringComparison]::OrdinalIgnoreCase)) {
                        $bareName = $bareName.Substring('WPFInstall'.Length)
                    }
                    foreach ($alias in @("WPFInstall$bareName", $bareName, "WPFInstallWPFInstall$bareName")) {
                        $knownConfigKeys[$alias] = $document.File.FullName
                    }
                    continue
                }

                if (-not [string]::Equals($baseName, 'appx', [StringComparison]::OrdinalIgnoreCase)) {
                    $entryType = ''
                    if ($null -ne $property.Value -and $null -ne $property.Value.PSObject.Properties['Type']) {
                        $entryType = [string]$property.Value.PSObject.Properties['Type'].Value
                    }
                    $isSelectable = [string]::IsNullOrEmpty($entryType) -or
                        [string]::Equals($entryType, 'Checkbox', [StringComparison]::OrdinalIgnoreCase) -or
                        ([string]::Equals($baseName, 'tweaks', [StringComparison]::OrdinalIgnoreCase) -and [string]::Equals($entryType, 'Toggle', [StringComparison]::OrdinalIgnoreCase))
                    if (-not $isSelectable) {
                        continue
                    }
                }

                $knownConfigKeys[$propertyName] = $document.File.FullName
            }
        }

        foreach ($document in $parsedJson.Values) {
            if ($document.File.BaseName -ine 'preset' -or -not $document.Raw.TrimStart().StartsWith('{')) {
                continue
            }

            foreach ($presetProperty in $document.Object.PSObject.Properties) {
                $presetName = [string]$presetProperty.Name
                if ([string]::IsNullOrWhiteSpace($presetName)) {
                    continue
                }

                if ($null -eq $presetProperty.Value -or $presetProperty.Value -is [string] -or
                    -not ($presetProperty.Value -is [Collections.IEnumerable])) {
                    Add-KaanIntegrityIssue `
                        -Type 'PresetValueInvalid' `
                        -Message "Preset '$presetName' must be an array of config keys." `
                        -Path $document.File.FullName `
                        -Key $presetName
                    continue
                }

                $references = @($presetProperty.Value)
                if ($references.Count -eq 0) {
                    Add-KaanIntegrityIssue `
                        -Type 'PresetEmpty' `
                        -Message "Preset '$presetName' contains no config keys." `
                        -Path $document.File.FullName `
                        -Key $presetName
                    continue
                }

                $seenReferences = [System.Collections.Generic.Dictionary[string, bool]]::new([System.StringComparer]::OrdinalIgnoreCase)
                foreach ($referenceValue in $references) {
                    $counts.PresetReferences++
                    if ($null -eq $referenceValue -or -not ($referenceValue -is [string]) -or
                        [string]::IsNullOrWhiteSpace([string]$referenceValue)) {
                        Add-KaanIntegrityIssue `
                            -Type 'PresetReferenceInvalid' `
                            -Message "Preset '$presetName' contains an empty or non-string config key." `
                            -Path $document.File.FullName `
                            -Key $presetName
                        continue
                    }

                    $reference = ([string]$referenceValue).Trim()
                    if ($seenReferences.ContainsKey($reference)) {
                        Add-KaanIntegrityIssue `
                            -Type 'PresetDuplicateReference' `
                            -Message "Preset '$presetName' contains duplicate config key '$reference'." `
                            -Path $document.File.FullName `
                            -Key $reference
                    }
                    else {
                        $seenReferences[$reference] = $true
                    }

                    if (-not $knownConfigKeys.ContainsKey($reference)) {
                        Add-KaanIntegrityIssue `
                            -Type 'PresetReferenceMissing' `
                            -Message "Preset '$presetName' references unknown config key '$reference'." `
                            -Path $document.File.FullName `
                            -Key $reference
                    }
                }
            }
        }

        Write-Host '[4/7] Validating config function references against repository AST...' -ForegroundColor Cyan
        foreach ($document in $parsedJson.Values) {
            Find-KaanConfigFunctionReference `
                -Node $document.Object `
                -JsonPath $document.File.FullName `
                -ObjectPath ''
        }

        Write-Host '[5/7] Parsing XAML and checking namescope-aware Name/x:Name uniqueness...' -ForegroundColor Cyan
        $xamlFiles = @(
            Get-ChildItem -LiteralPath $RepositoryRoot -Filter '*.xaml' -Recurse -File -ErrorAction Stop |
                Where-Object { & $isScannedPath $_.FullName } |
                Sort-Object FullName
        )
        $counts.XamlFiles = $xamlFiles.Count

        if ($xamlFiles.Count -eq 0) {
            Add-KaanIntegrityIssue -Type 'XamlFilesMissing' -Message 'No XAML files were found.' -Path $RepositoryRoot
        }

        foreach ($file in $xamlFiles) {
            $reader = $null
            try {
                $settings = New-Object System.Xml.XmlReaderSettings
                $settings.DtdProcessing = [System.Xml.DtdProcessing]::Prohibit
                $settings.XmlResolver = $null
                $reader = [System.Xml.XmlReader]::Create($file.FullName, $settings)
                $xml = New-Object System.Xml.XmlDocument
                $xml.PreserveWhitespace = $true
                $xml.XmlResolver = $null
                $xml.Load($reader)
                Test-KaanXamlName -Path $file.FullName -Xml $xml
            }
            catch {
                $line = $null
                $column = $null
                if ($_.Exception -is [System.Xml.XmlException]) {
                    $line = $_.Exception.LineNumber
                    $column = $_.Exception.LinePosition
                }
                Add-KaanIntegrityIssue `
                    -Type 'XamlXmlError' `
                    -Message $_.Exception.Message `
                    -Path $file.FullName `
                    -Line $line `
                    -Column $column
            }
            finally {
                if ($null -ne $reader) {
                    $reader.Dispose()
                }
            }
        }

        Write-Host '[6/7] Checking runtime sources for upstream WinUtil URLs...' -ForegroundColor Cyan
        # KaanUtil must not send users to, or download from, the upstream project it was
        # forked from. Runtime sources: everything Compile.ps1 embeds, the launchers, and the
        # helper scripts that ship with them.
        $upstreamPattern = New-Object System.Text.RegularExpressions.Regex -ArgumentList @(
            'christitus\.com|christitustech',
            ([System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant)
        )
        $runtimeSourceFiles = New-Object System.Collections.Generic.List[string]
        foreach ($runtimeFolder in @(
                @{ Path = 'functions'; Filter = '*.ps1' },
                @{ Path = 'scripts'; Filter = '*.ps1' },
                @{ Path = 'tools\drivermanager'; Filter = '*.ps1' },
                @{ Path = 'config'; Filter = '*.json' },
                @{ Path = 'xaml'; Filter = '*.xaml' })) {
            $runtimeFolderPath = Join-Path $RepositoryRoot $runtimeFolder.Path
            if (Test-Path -LiteralPath $runtimeFolderPath -PathType Container) {
                foreach ($runtimeFile in @(Get-ChildItem -LiteralPath $runtimeFolderPath -Filter $runtimeFolder.Filter -Recurse -File -ErrorAction Stop | Sort-Object FullName)) {
                    $runtimeSourceFiles.Add($runtimeFile.FullName)
                }
            }
        }
        foreach ($runtimeRelativePath in @('Start-KaanUtil.ps1', 'KaanUtil-Baslat.cmd', 'run.ps1', 'tools\DriverManager.ps1')) {
            $runtimeFilePath = Join-Path $RepositoryRoot $runtimeRelativePath
            if (Test-Path -LiteralPath $runtimeFilePath -PathType Leaf) {
                $runtimeSourceFiles.Add($runtimeFilePath)
            }
        }
        foreach ($runtimeFilePath in $runtimeSourceFiles) {
            $runtimeLines = [IO.File]::ReadAllLines($runtimeFilePath, [Text.Encoding]::UTF8)
            for ($lineIndex = 0; $lineIndex -lt $runtimeLines.Length; $lineIndex++) {
                $upstreamMatch = $upstreamPattern.Match($runtimeLines[$lineIndex])
                if ($upstreamMatch.Success) {
                    $counts.UpstreamReferences++
                    Add-KaanIntegrityIssue `
                        -Type 'UpstreamReference' `
                        -Message "Runtime source references the upstream WinUtil project ('$($upstreamMatch.Value)'); point it at KaanUtil or a vendor URL." `
                        -Path $runtimeFilePath `
                        -Line ($lineIndex + 1) `
                        -Column ($upstreamMatch.Index + 1)
                }
            }
        }

        Write-Host '[7/7] Building result...' -ForegroundColor Cyan
    }
    catch {
        Add-KaanIntegrityIssue `
            -Type 'ScannerFailure' `
            -Message $_.Exception.Message `
            -Path $RepositoryRoot `
            -Line $_.InvocationInfo.ScriptLineNumber `
            -Column $_.InvocationInfo.OffsetInLine
    }

    $timer.Stop()
    $orderedIssues = @(
        $issues |
            Sort-Object Type, File, Line, Column, Key
    )
    $counts.Errors = $orderedIssues.Count
    $exitCode = if ($orderedIssues.Count -eq 0) { 0 } else { 1 }

    Write-Host '--------------------------------------------------------------------' -ForegroundColor DarkGray
    if ($exitCode -eq 0) {
        Write-Host "PASS: $($counts.PowerShellFiles) PS1, $($counts.JsonFiles) JSON and $($counts.XamlFiles) XAML files passed." -ForegroundColor Green
    }
    else {
        Write-Host "FAIL: $($orderedIssues.Count) integrity error(s) found." -ForegroundColor Red
        $orderedIssues |
            Select-Object Type, File, Line, Column, Key, Message |
            Format-Table -Wrap -AutoSize |
            Out-Host
    }
    Write-Host '====================================================================' -ForegroundColor Cyan

    $result = [pscustomobject][ordered]@{
        Passed         = ($exitCode -eq 0)
        ExitCode       = $exitCode
        RepositoryRoot = $RepositoryRoot
        StartedAtUtc   = $startedAt
        FinishedAtUtc  = [DateTime]::UtcNow
        DurationMs     = $timer.ElapsedMilliseconds
        Counts         = [pscustomobject]$counts
        Issues         = $orderedIssues
    }
    $result.PSObject.TypeNames.Insert(0, 'KaanUtil.IntegrityResult')
    Write-Output $result
} -RepositoryRoot $repositoryRoot) |
    Where-Object { $null -ne $_ -and $_.PSObject.TypeNames -contains 'KaanUtil.IntegrityResult' } |
    Select-Object -Last 1

Write-Output $integrityResult

if ($MyInvocation.InvocationName -ne '.') {
    $integrityExitCode = 1
    if ($null -ne $integrityResult -and $null -ne $integrityResult.PSObject.Properties['ExitCode']) {
        $integrityExitCode = [int]$integrityResult.ExitCode
    }
    exit $integrityExitCode
}
