function Undo-KaanAiDebloat {
    <#
    .SYNOPSIS
        Windows 11 Recall, Copilot, Paint/Notepad AI ve reklam ayarlarını Windows varsayılanlarına döndürür.
    .DESCRIPTION
        Invoke-KaanAiDebloat degisikliklerini "AiDebloat" ilke demeti uzerinden
        geri alir: Restore-KaanPolicyBundle, uygulamadan ONCE kaydedilen gercek
        onceki degerleri yazar ve deger o sirada YOKSA ('__ABSENT__') sifira
        cekmek yerine SILER.

        Onceki surum elle yazilmis kismi bir listeydi: Invoke tarafinin yazdigi
        ~30 degerden yalnizca 6'sina dokunuyor, Edge AI ilkelerine ve OFGB reklam
        degerlerine HIC dokunmuyor, buna ragmen "varsayilan durumuna getirildi"
        deyip $true donuyordu. Ayrica Paint ve WindowsNotepad ilke anahtarlarini
        Remove-Item -Recurse ile TAMAMEN siliyordu; bu, ayni anahtarda bulunan
        kurumsal GPO degerlerini de yok ederdi.
    .OUTPUTS
        [bool]
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "Debloat" -Message "Windows 11 AI ve reklam ayarları varsayılanlara döndürülüyor..."

    # Demet tanimi: tum bolumler acikken Invoke-KaanAiDebloat'in yazdigi degerler
    $definition = @(Invoke-KaanAiDebloat -ValuesOnly)
    $result = Restore-KaanPolicyBundle -BundleName "AiDebloat" -Values $definition -Component "Debloat" -DryRun:$isDryRun
    if ($result -is [bool] -and -not $result) {
        Write-KaanUiLog -Level "ERROR" -Component "Debloat" -Message "AI ve reklam ayarları geri alınamadı; ayrıntı için günlüğe bakın."
        return $false
    }

    Write-KaanUiLog -Level "SUCCESS" -Component "Debloat" -Message "Windows 11 AI ve reklam ayarları varsayılan durumuna getirildi."
    return $true
}
