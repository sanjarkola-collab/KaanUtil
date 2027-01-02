function Get-KaanBcdEnumText {
    <#
    .SYNOPSIS
        'bcdedit /enum {current}' ciktisini cikis kodu kontroluyle okur.
    .DESCRIPTION
        Salt okunur; DryRun'da da calisir. Set-KaanTimerResolutionBcd ve
        Restore-KaanTimerResolutionBcd ayni okumayi kullanir ve testler bunu
        taklit edebilir.
    .OUTPUTS
        PSCustomObject: Success, ExitCode, Text
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$BcdExe
    )

    $global:LASTEXITCODE = 0
    try {
        $output = & $BcdExe /enum "{current}" 2>&1
    } catch {
        return [pscustomobject]@{ Success = $false; ExitCode = -1; Text = $_.Exception.Message }
    }
    $code = if ($null -ne $LASTEXITCODE) { [int]$LASTEXITCODE } else { 0 }
    return [pscustomobject]@{ Success = ($code -eq 0); ExitCode = $code; Text = ($output | Out-String) }
}

function Get-KaanBcdElementValue {
    <#
    .SYNOPSIS
        'bcdedit /enum' metninden tek bir boolean ogenin durumunu okur.
    .DESCRIPTION
        Oge satiri yoksa Present=$false doner. Varsa degeri 'Yes' veya 'No'
        olarak normalize eder; bcdedit'in '/set' ile geri kabul etmeyecegi
        taninmayan bir deger icin Value=$null doner ve cagiran oge DEGISTIRMEZ,
        cunku onu birebir geri yazamaz.

        Eslesme CultureInvariant yapilir: tr-TR'de IgnoreCase 'i' harfini
        noktasiz 'I' ile eslestirmez (disabledynamictick, useplatformclock).
    .OUTPUTS
        PSCustomObject: Name, Present, Value
    #>
    [CmdletBinding()]
    param(
        [AllowEmptyString()][string]$EnumText,
        [Parameter(Mandatory = $true)][string]$Name
    )

    $options = [System.Text.RegularExpressions.RegexOptions]'IgnoreCase, CultureInvariant, Multiline'
    $match = [regex]::Match([string]$EnumText, ('^\s*{0}\s+(\S+)\s*$' -f [regex]::Escape($Name)), $options)
    if (-not $match.Success) {
        return [pscustomobject]@{ Name = $Name; Present = $false; Value = $null }
    }

    $raw = $match.Groups[1].Value
    $value = $null
    foreach ($yes in @('Yes', 'On', 'True', '1')) {
        if ([string]::Equals($raw, $yes, [System.StringComparison]::OrdinalIgnoreCase)) { $value = 'Yes' }
    }
    foreach ($no in @('No', 'Off', 'False', '0')) {
        if ([string]::Equals($raw, $no, [System.StringComparison]::OrdinalIgnoreCase)) { $value = 'No' }
    }
    return [pscustomobject]@{ Name = $Name; Present = $true; Value = $value }
}

function Save-KaanTimerBcdUndoState {
    <#
    .SYNOPSIS
        Timer/BCD ogelerinin DEGISIKLIKTEN ONCEKI durumunu TimerBcdState_*.json'a yazar.
    .DESCRIPTION
        ILK KAYIT KAZANIR, oge bazinda: kayit zaten varsa yeni dosya yazilmaz,
        yalniz dosyada henuz OLMAYAN ogeler eklenir. Boylece ikinci uygulamada
        okunan (artik bizim yazdigimiz) deger gercek orijinalin uzerine yazmaz,
        ama ilk uygulamada dokunulmamis bir oge (orn. sonradan acilan
        -EnableDynamicTickTweak) yine de kaydedilir. Oge listesi bos olsa bile
        dosya yazilir: geri alma, uygulanmis ama hicbir seye dokunmamis bir
        islemi eski surumun kayitsiz uygulamasindan ayirt edebilsin.
    .OUTPUTS
        [bool] Kayit yazildiysa (ya da zaten tamsa) $true.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [Parameter(Mandatory = $true)][string]$BackupDirectory,
        [AllowEmptyCollection()][object[]]$Items = @(),
        [Parameter(Mandatory = $true)][string]$Timestamp
    )

    try {
        if (Get-Command -Name 'Set-KaanSecureDirectory' -ErrorAction SilentlyContinue) {
            if ((Set-KaanSecureDirectory -Path $BackupDirectory -Component 'Kernel') -ne $true) {
                throw "Guvenli yedek dizini hazirlanamadi: $BackupDirectory"
            }
        } elseif (-not (Test-Path -LiteralPath $BackupDirectory -PathType Container)) {
            New-Item -ItemType Directory -Path $BackupDirectory -Force -ErrorAction Stop | Out-Null
        }

        $merged = New-Object System.Collections.Generic.List[object]
        $statePath = Join-Path $BackupDirectory "TimerBcdState_$Timestamp.json"
        $existing = Get-KaanOriginalBackupFile -BackupDirectory $BackupDirectory -Filter 'TimerBcdState_*.json'
        if ($existing) {
            if ((Get-Command -Name 'Test-KaanStateFileUsable' -ErrorAction SilentlyContinue) -and -not (Test-KaanStateFileUsable -Path $existing.FullName -Component 'Kernel')) {
                throw "Mevcut Timer/BCD yedek kaydinin sahibi guvenilir degil: $($existing.FullName)"
            }
            $statePath = $existing.FullName
            # foreach ile acilir: 5.1'de ConvertFrom-Json diziyi TEK nesne olarak yayar.
            foreach ($old in (Get-Content -LiteralPath $statePath -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop)) {
                if ($null -ne $old) { $merged.Add($old) }
            }
        }

        $added = 0
        foreach ($item in $Items) {
            $known = @($merged | Where-Object { $_.Kind -eq $item.Kind -and $_.Name -eq $item.Name }).Count -gt 0
            if (-not $known) { $merged.Add($item); $added++ }
        }
        if ($existing -and $added -eq 0) { return $true }

        $jsonOut = ConvertTo-Json -InputObject @($merged.ToArray()) -Depth 5
        $tmpPath = "$statePath.$([guid]::NewGuid().ToString('N')).tmp"
        try {
            [IO.File]::WriteAllText($tmpPath, $jsonOut, [Text.UTF8Encoding]::new($false))
            if ([IO.File]::Exists($statePath)) {
                try {
                    [IO.File]::Replace($tmpPath, $statePath, [NullString]::Value)
                } catch [System.IO.IOException] {
                    $bakPath = "$statePath.$([guid]::NewGuid().ToString('N')).bak"
                    [IO.File]::Move($statePath, $bakPath)
                    try {
                        [IO.File]::Move($tmpPath, $statePath)
                    } catch {
                        [IO.File]::Move($bakPath, $statePath)
                        throw
                    }
                    if ([IO.File]::Exists($bakPath)) { [IO.File]::Delete($bakPath) }
                }
            } else {
                [IO.File]::Move($tmpPath, $statePath)
            }
        } finally {
            if ([IO.File]::Exists($tmpPath)) { [IO.File]::Delete($tmpPath) }
        }
        Write-KaanUiLog -Level "INFO" -Component "Kernel" -Message "Timer/BCD geri alma kaydi yazildi: $statePath"
        return $true
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "Kernel" -Message "Timer/BCD geri alma kaydi yazilamadi: $($_.Exception.Message)"
        return $false
    }
}
