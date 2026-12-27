function Invoke-KaanNativeTool {
    <#
    .SYNOPSIS
        bcdedit / powercfg gibi yerel araclari CIKIS KODU KONTROLUYLE calistirir.
    .DESCRIPTION
        Bulgu K-07 duzeltmesi.

        Onceki kod su desende yaziliydi:

            & bcdedit.exe /deletevalue useplatformclock 2>&1 | Out-Null
            Write-KaanUiLog -Level "SUCCESS" ...

        Yerel araclar PowerShell istisnasi FIRLATMAZ - cikis kodu dondururler.
        $LASTEXITCODE hic okunmadigi icin; yonetici degilse, Secure Boot/BitLocker
        BCD'yi kilitlediyse veya guc plani salt okunursa komut sessizce basarisiz
        oluyor, fonksiyon yine de SUCCESS basip $true donuyordu.

        Bu, rollback motorunu da zehirliyordu: uygulanmamis bir degisiklik
        "uygulandi" diye kaydediliyor, geri alma da olmayan bir seyi geri almaya
        calisiyordu.
    .OUTPUTS
        PSCustomObject: Success, ExitCode, Output
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$FilePath,
        [Parameter(Mandatory = $true)][string[]]$Arguments,
        [string]$Component = "Native",
        [string]$What,
        [switch]$DryRun
    )

    $label = if ($What) { $What } else { "{0} {1}" -f (Split-Path $FilePath -Leaf), ($Arguments -join ' ') }

    if ($DryRun) {
        Write-KaanUiLog -Level "INFO" -Component $Component -Message "[DryRun] $label"
        return [pscustomobject]@{ Success = $true; ExitCode = 0; Output = "[DryRun]" }
    }

    $global:LASTEXITCODE = 0
    try {
        $output = & $FilePath @Arguments 2>&1
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component $Component -Message ("{0} -> calistirilamadi: {1}" -f $label, $_.Exception.Message)
        return [pscustomobject]@{ Success = $false; ExitCode = -1; Output = $_.Exception.Message }
    }

    $code = if ($null -ne $LASTEXITCODE) { [int]$LASTEXITCODE } else { 0 }
    $text = ($output | Out-String).Trim()

    if ($code -ne 0) {
        Write-KaanUiLog -Level "ERROR" -Component $Component -Message ("{0} -> BASARISIZ (cikis kodu {1}): {2}" -f $label, $code, $text)
        return [pscustomobject]@{ Success = $false; ExitCode = $code; Output = $text }
    }

    Write-KaanUiLog -Level "SUCCESS" -Component $Component -Message "$label -> uygulandi."
    return [pscustomobject]@{ Success = $true; ExitCode = 0; Output = $text }
}


function Test-KaanIsMobileChassis {
    <#
    .SYNOPSIS
        Sistemin dizustu / tablet / donusturulebilir olup olmadigini soyler.
    .DESCRIPTION
        Bulgu K-06 duzeltmesi. Eski kod $isLaptop degiskenini hesapliyor ama
        BIR DAHA HIC OKUMUYORDU; disabledynamictick ve EPP=0 gibi ayarlar
        dizustunde kosulsuz uygulaniyordu.

        Ayrica eski sasi listesi eksikti (yalniz 9 ve 10). Tam mobil kume:
          8  Portable        9  Laptop          10 Notebook
          11 Hand Held      12 Docking Station  14 Sub Notebook
          30 Tablet         31 Convertible      32 Detachable
    .OUTPUTS
        [bool] - okunamazsa GUVENLI tarafta kalir ve $true doner.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param()

    $mobileChassis = @(8, 9, 10, 11, 12, 14, 30, 31, 32)
    try {
        $types = @((Get-KaanCachedCimInstance -ClassName 'Win32_SystemEnclosure' -ErrorAction Stop | Select-Object -First 1).ChassisTypes)
        if ($types.Count -eq 0) { throw "ChassisTypes bos dondu." }
        return (@($types | Where-Object { $mobileChassis -contains [int]$_ }).Count -gt 0)
    } catch {
        Write-KaanUiLog -Level "WARN" -Component "Hardware" -Message "Sasi tipi okunamadi ($($_.Exception.Message)); guvenli tarafta kalinip MOBIL varsayiliyor."
        return $true
    }
}


function Test-KaanTimerResolutionSupported {
    <#
    .SYNOPSIS
        GlobalTimerResolutionRequests kernel degerinin bu Windows surumunde
        var olup olmadigini soyler.
    .DESCRIPTION
        PC-Tuning arastirmasi (docs/research.md), IDA + kernel karsilastirmasiyla
        bu sembolun Windows 10'un HICBIR surumunde (2004 - 22H2, LTSC dahil)
        bulunmadigini kanitliyor. Yalnizca Windows 11 ve Server 2022+ kernellerinde var.

        Yani Win10'da bu anahtari yazmak plasebodur ve uygulanmaz.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param()

    try {
        $cv = Get-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction SilentlyContinue
        $build = if ($cv -and $cv.CurrentBuildNumber) { [int]$cv.CurrentBuildNumber } else { [int]((Get-KaanCachedCimInstance -ClassName 'Win32_OperatingSystem' -ErrorAction Stop | Select-Object -First 1).BuildNumber) }
        # 22621 = Windows 11 22H2 esigi (GlobalTimerResolutionRequests'in eklendigi surum)
        return ($build -ge 22621)
    } catch {
        Write-KaanUiLog -Level "WARN" -Component "Kernel" -Message "Windows surumu okunamadi; Timer Resolution ayari guvenlik icin ATLANIYOR."
        return $false
    }
}
