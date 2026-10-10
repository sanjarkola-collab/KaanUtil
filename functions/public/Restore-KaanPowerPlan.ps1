function Restore-KaanPowerPlan {
    <#
    .SYNOPSIS
        Set-KaanUltimatePowerPlan'den onceki aktif guc planina doner.
    .DESCRIPTION
        Set-KaanUltimatePowerPlan plani degistirmeden ONCE eski aktif planin GUID'ini
        power-plan.json'a yazar. Bu fonksiyon o plani yeniden etkinlestirir, etkin oldugunu
        dogrular ve yalniz KaanUtil'in kendi kopyaladigi "Nihai Performans" planini siler;
        kullanicinin onceden var olan planlarina dokunmaz.

        Kayit yoksa geri alinacak bir sey yoktur ve $true doner. Sahibi guvenilir degilse
        (Test-KaanTrustedStateFile), okunamiyorsa ya da kayittaki plan artik yoksa hicbir sey
        degismez ve $false doner: bilinmeyen bir plana gecmek geri alma degildir. Basarili geri
        almadan sonra kayit silinir.
    .PARAMETER StatePath
        Onceki plan kaydi (varsayilan: %ProgramData%\KaanToolbox\state\power-plan.json).
    .PARAMETER DryRun
        Sistemi degistirmeden yapilacaklari bildirir.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [string]$StatePath = "$env:ProgramData\KaanToolbox\state\power-plan.json",
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    $guidPattern = '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'

    # No record means nothing was switched: the plan was already Ultimate Performance, the undo
    # already ran, or no change was made. Nothing to put back is not a failure.
    if (-not (Test-Path -LiteralPath $StatePath -PathType Leaf)) {
        Write-KaanUiLog -Level "INFO" -Component "Power" -Message "Guc plani icin geri alma kaydi yok; geri alinacak bir degisiklik yok."
        return $true
    }
    # The record names the plan an elevated powercfg activates: a file a standard user planted is not believed
    if (-not (Test-KaanTrustedStateFile -Path $StatePath)) {
        Write-KaanUiLog -Level "ERROR" -Component "Power" -Message "Guc plani geri alma kaydi guvenilir degil (sahip); plan degistirilmedi: $StatePath"
        return $false
    }

    try {
        $state = Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "Power" -Message "Guc plani geri alma kaydi okunamadi: $($_.Exception.Message)"
        return $false
    }

    $previousGuid = [string]$state.PreviousSchemeGuid
    $createdGuid = [string]$state.CreatedSchemeGuid
    if ($previousGuid -notmatch $guidPattern) {
        Write-KaanUiLog -Level "ERROR" -Component "Power" -Message "Guc plani geri alma kaydinda gecerli bir plan GUID'i yok; plan degistirilmedi."
        return $false
    }
    if (-not [string]::IsNullOrWhiteSpace($createdGuid) -and $createdGuid -notmatch $guidPattern) { $createdGuid = $null }

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "Power" -Message "[DryRun] Onceki guc plani etkinlestirilecek: $previousGuid$(if ($createdGuid) { "; KaanUtil'in olusturdugu plan silinecek: $createdGuid" })"
        return $true
    }

    $schemes = (powercfg /list 2>&1 | Out-String)
    if ($schemes -notmatch [regex]::Escape($previousGuid)) {
        Write-KaanUiLog -Level "ERROR" -Component "Power" -Message "Onceki guc plani artik yok ($previousGuid); plan degistirilmedi, kayit korundu."
        return $false
    }

    $null = powercfg /setactive $previousGuid 2>&1
    $active = (powercfg /getactivescheme 2>&1 | Out-String)
    if ($active -notmatch [regex]::Escape($previousGuid)) {
        Write-KaanUiLog -Level "ERROR" -Component "Power" -Message "Onceki guc plani etkinlestirilemedi ($previousGuid); kayit korundu."
        return $false
    }
    Write-KaanUiLog -Level "SUCCESS" -Component "Power" -Message "Onceki guc plani yeniden etkin: $previousGuid"

    # Only the copy KaanUtil made is deleted, and never the plan just reactivated
    if ($createdGuid -and -not [string]::Equals($createdGuid, $previousGuid, [StringComparison]::OrdinalIgnoreCase)) {
        $global:LASTEXITCODE = 0
        $deleteOutput = (powercfg /delete $createdGuid 2>&1 | Out-String)
        if ($LASTEXITCODE -eq 0) {
            Write-KaanUiLog -Level "INFO" -Component "Power" -Message "KaanUtil'in olusturdugu Nihai Performans plani silindi: $createdGuid"
        } else {
            Write-KaanUiLog -Level "WARN" -Component "Power" -Message "KaanUtil'in olusturdugu plan silinemedi ($createdGuid): $($deleteOutput.Trim())"
        }
    }

    Remove-Item -LiteralPath $StatePath -Force -ErrorAction SilentlyContinue
    return $true
}
