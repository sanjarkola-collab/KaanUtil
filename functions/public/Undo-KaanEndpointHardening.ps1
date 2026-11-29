function Undo-KaanEndpointHardening {
    <#
    .SYNOPSIS
        Yalnız istenen ASR/LSA/WDigest ayarlarını kaydedilmiş önceki durumuna döndürür.
    #>
    [CmdletBinding()]
    param(
        [string[]]$AsrRuleKeys,
        [switch]$DisableLsaProtection,
        [switch]$IncludeExclusions,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    $asrCatalog = @{
        "BlockVulnerableSignedDrivers"       = "56a863a9-875e-4185-98a7-b882c64b5ce5"
        "BlockLsassCredentialTheft"          = "9e6c4e1f-7d60-472f-ba1a-a39ef669e4b2"
        "BlockWmiPersistence"                = "e6db77e5-3df2-4cf1-b95a-636979351e5b"
        "BlockObfuscatedScripts"             = "5beb7efe-fd9a-4556-801d-275e5ffc04cc"
        "BlockScriptDownloadedExe"           = "d3e037e1-3eb8-44c8-a917-57927947596d"
        "BlockAdvancedRansomware"            = "c1db55ab-c21a-4637-bb3f-a12568109d35"
        "BlockAdobeReaderChildProcesses"     = "7674ba52-37eb-4a4f-a9a1-f0f9a1619a2c"
        "BlockOfficeChildProcesses"          = "d4f940ab-401b-4efc-aadc-ad5f3c50688a"
        "BlockOfficeMacroWin32Api"           = "92e97fa1-2edf-4476-bdd6-9dd0b4dddc7b"
        "BlockOfficeCodeInjection"           = "75668c1f-73b5-4cf0-bb93-3ecf5cb7cc84"
        "BlockOfficeExecutableContent"       = "3b576869-a4ec-4529-8536-b80a7769e899"
        "BlockOfficeCommAppChildProcesses"   = "26190899-1602-49e8-8b27-eb1d0a1ce869"
        "BlockEmailExecutableContent"        = "be9ba2d9-53ea-4cdc-84e5-9b1eeee46550"
        "BlockUntrustedExecutableCriterion"  = "01443614-cd74-433a-b99e-2ecdc07bfc25"
        "BlockPsExecWmiCommands"             = "d1e49aac-8f56-4280-b9ba-993a6d77406c"
        "BlockSafeModeReboot"                = "33ddedf1-c6e0-47cb-833e-de6133960387"
        "BlockUsbUnsignedProcesses"          = "b2b3f03d-6a65-4f7b-a9c7-1c7ef74a9ba4"
        "BlockImpersonatedSystemTools"       = "c0033c00-d16d-4114-a5a0-dc9b3a7d2ceb"
        "BlockWebshellCreation"              = "a8f5898e-1dc8-49a9-9878-85004b8a61e6"
    }

    $explicitAsrScope = $PSBoundParameters.ContainsKey("AsrRuleKeys")
    if (-not $explicitAsrScope) { $AsrRuleKeys = @($asrCatalog.Keys) }
    $restoreLsa = if ($PSBoundParameters.ContainsKey("DisableLsaProtection")) {
        [bool]$DisableLsaProtection
    } else {
        -not $explicitAsrScope
    }

    $restoreExclusions = if ($PSBoundParameters.ContainsKey("IncludeExclusions")) {
        [bool]$IncludeExclusions
    } else {
        -not $explicitAsrScope
    }

    $asrGuids = @()
    foreach ($key in @($AsrRuleKeys | Select-Object -Unique)) {
        if ($asrCatalog.ContainsKey($key)) {
            $asrGuids += $asrCatalog[$key]
        } else {
            Write-KaanUiLog -Level "WARN" -Component "Hardening" -Message "Bilinmeyen ASR anahtarı atlandı: $key"
        }
    }

    # WDigest, LSA ile AYNI islemde (Invoke-KaanEndpointHardening -EnableLsaProtection)
    # degistirildigi icin ayni kapsamda geri alinir; aksi halde UseLogonCredential=0
    # geri alinmadan kalir ve kullanici "geri aldim" sanir.
    Write-KaanUiLog -Level "INFO" -Component "Hardening" -Message "Kayıtlı endpoint durumu geri yükleniyor (ASR: $($asrGuids.Count), LSA/WDigest: $restoreLsa, Exclusions: $restoreExclusions)..."
    $result = Restore-KaanEndpointState -AsrGuids $asrGuids -IncludeLsa:$restoreLsa -IncludeWDigest:$restoreLsa -IncludeExclusions:$restoreExclusions -DryRun:$isDryRun

    if (($restoreLsa -or -not $explicitAsrScope) -and (Get-Command Restore-KaanPolicyBundle -ErrorAction SilentlyContinue)) {
        $pnDefault = New-Object psobject
        $pnDefault | Add-Member -NotePropertyName Path -NotePropertyValue 'HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\Printers\PointAndPrint'
        $pnDefault | Add-Member -NotePropertyName Name -NotePropertyValue 'RestrictDriverInstallationToAdministrators'
        $pnDefault | Add-Member -NotePropertyName Type -NotePropertyValue 'DWord'
        $pnDefault | Add-Member -NotePropertyName Value -NotePropertyValue '__ABSENT__'
        $pnRestore = Restore-KaanPolicyBundle -BundleName "Endpoint_PrintNightmare" -Defaults @($pnDefault) -Component "Hardening" -DryRun:$isDryRun
        if ($pnRestore -is [bool] -and -not $pnRestore) { $result = $false }
    }

    if ($result) {
        Write-KaanUiLog -Level "SUCCESS" -Component "Hardening" -Message "Endpoint sertleştirmesi seçili kapsamda geri alındı."
    } else {
        Write-KaanUiLog -Level "WARN" -Component "Hardening" -Message "Bazı endpoint ayarları için önceki durum kaydı bulunamadı veya geri alma başarısız oldu."
    }
    return $result
}
