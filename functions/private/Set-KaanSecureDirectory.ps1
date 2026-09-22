function Set-KaanSecureDirectory {
    <#
    .SYNOPSIS
        Bir dizini olusturur ve standart kullanicilarin YAZAMAYACAGI sekilde sertlestirir.
    .DESCRIPTION
        C:\ProgramData mirasla su haklari tasir:
            BUILTIN\Users:(OI)(CI)(RX)
            BUILTIN\Users:(CI)(WD,AD,WEA,WA)   <-- dosya/klasor OLUSTURMA
        Yani "New-Item -Force" ile acilan C:\ProgramData\KaanToolbox alt agacina
        STANDART bir kullanici dosya birakabilir. KaanUtil bu agactan calistirilabilir
        ikili (Sysmon64.exe, goodbyedpi.exe) calistirdigi ve bunlari YONETICI olarak
        baslattigi icin bu, klasik bir yerel yetki yukseltme zinciridir:
        standart kullanici ikiliyi onceden yerlestirir -> yonetici araci calistirir ->
        saldirganin kodu SYSTEM/cekirdek duzeyinde calisir.

        Bu fonksiyon miras zincirini keser ve yalnizca SYSTEM + Administrators'a
        yazma hakki birakir; Users yalnizca okuma/calistirma alir.
    .PARAMETER Path
        Olusturulacak/sertlestirilecek dizin.
    .OUTPUTS
        [bool] Dizin mevcut ve sertlestirilmisse $true.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [string]$Component = "Security",

        [switch]$DryRun
    )

    if ($DryRun) {
        Write-KaanUiLog -Level "INFO" -Component $Component -Message "[DryRun] Dizin olusturulup sertlestirilecek: $Path"
        return $true
    }

    try {
        if (-not (Test-Path -LiteralPath $Path -PathType Container)) {
            New-Item -Path $Path -ItemType Directory -Force -ErrorAction Stop | Out-Null
        }
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component $Component -Message "Dizin olusturulamadi ($Path): $($_.Exception.Message)"
        return $false
    }

    try {
        $acl = Get-Acl -LiteralPath $Path -ErrorAction Stop

        # Mirasi KES ve mevcut kurallari kopyalamadan at.
        $acl.SetAccessRuleProtection($true, $false)
        foreach ($rule in @($acl.Access)) { [void]$acl.RemoveAccessRule($rule) }

        $inherit = [System.Security.AccessControl.InheritanceFlags]"ContainerInherit, ObjectInherit"
        $none = [System.Security.AccessControl.PropagationFlags]::None
        $allow = [System.Security.AccessControl.AccessControlType]::Allow

        # Tam yetki: SYSTEM ve yerel yoneticiler.
        foreach ($sid in @('S-1-5-18', 'S-1-5-32-544')) {
            $identity = New-Object System.Security.Principal.SecurityIdentifier($sid)
            $acl.AddAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule(
                $identity, [System.Security.AccessControl.FileSystemRights]::FullControl, $inherit, $none, $allow)))
        }

        # Kullanicilar: YALNIZ okuma ve calistirma - yazma YOK.
        $users = New-Object System.Security.Principal.SecurityIdentifier('S-1-5-32-545')
        $acl.AddAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule(
            $users, [System.Security.AccessControl.FileSystemRights]::ReadAndExecute, $inherit, $none, $allow)))

        Set-Acl -LiteralPath $Path -AclObject $acl -ErrorAction Stop
        Write-KaanUiLog -Level "SUCCESS" -Component $Component -Message "Dizin sertlestirildi (standart kullanici yazamaz): $Path"
        return $true
    } catch {
        # Sertlestirme basarisizsa bunu SESSIZ gecmeyiz: cagiran, yazilabilir bir
        # dizinden ikili calistirip calistirmayacagina bilerek karar vermelidir.
        Write-KaanUiLog -Level "WARN" -Component $Component -Message "Dizin sertlestirilemedi ($Path): $($_.Exception.Message)"
        return $false
    }
}
