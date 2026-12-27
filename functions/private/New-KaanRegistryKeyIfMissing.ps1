function New-KaanRegistryKeyIfMissing {
    <#
    .SYNOPSIS
        Kayit defteri anahtarini YALNIZCA yoksa olusturur; varsa DOKUNMAZ.
    .DESCRIPTION
        `New-Item -Path <var olan anahtar> -Force` kayit defteri saglayicisinda
        anahtari YENIDEN OLUSTURUR: icindeki TUM degerler ve TUM alt anahtarlar
        SILINIR. Bu davranis olculdu:

            New-Item HKCU:\...\Test -Force
            Set-ItemProperty ... -Name MevcutDeger -Value 42
            New-Item HKCU:\...\Test\AltAnahtar -Force
            New-Item HKCU:\...\Test -Force     # <-- ikinci kez
            -> MevcutDeger YOK, AltAnahtar YOK

        Guncelleme profilleri bunu
        HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate koku ve
        DeliveryOptimization\Config uzerinde yapiyordu; yani KaanUtil'in kendi
        yazmadigi kurumsal GPO degerlerini ve AU alt anahtarini yok ediyordu.

        Bu yardimci yikici olmayan dogru davranisi tek yerde toplar.
    .OUTPUTS
        [bool] - anahtar sonunda mevcutsa $true.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    if (Test-Path -LiteralPath $Path) { return $true }

    if ($isDryRun) {
        Write-WinUtilLog -Component "Updates" -Message "[DryRun] Kayit anahtari olusturulacak: $Path"
        return $true
    }

    try {
        # -Force burada GUVENLIDIR: anahtarin var OLMADIGI dogrulandi; -Force
        # yalnizca eksik ARA anahtarlarin da olusturulmasini saglar.
        New-Item -Path $Path -Force -ErrorAction Stop | Out-Null
        return $true
    } catch {
        Write-WinUtilLog -Component "Updates" -Message "Kayit anahtari olusturulamadi $Path : $($_.Exception.Message)"
        return $false
    }
}
