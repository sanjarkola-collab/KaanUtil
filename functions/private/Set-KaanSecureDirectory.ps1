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
        yazma hakki birakir; Users yalnizca okuma/calistirma alir. Sahip de
        Administrators yapilir: sahip izinleri her zaman degistirebilir (WRITE_DAC), yani
        dizini onceden olusturan kullanici sahip kalsaydi yazma hakkini kendine geri verirdi.

        ProgramData altindaki UST dizinler de denetlenir. Standart kullanicinin olusturdugu
        bir dizinin sahibi o kullanicidir ve CREATOR OWNER'dan tam yetki alir (olculdu); o
        kullanici alttaki sertlestirilmis dizini yeniden adlandirip yerine kendi dizinini
        koyabilirdi. Boyle bir ust dizin de ayni sekilde sertlestirilir. Baglanti noktasi
        (junction) olan bir ust dizin hedefini sonradan degistirebilecegi icin reddedilir.

        Hedef dizin onceden VARSA ve sahibi guvenilir degilse (ya da bir baglanti noktasiysa)
        icindekilere de guvenilmez: '<ad>.untrusted-<zaman>' adiyla kenara alinir ve temiz bir
        dizin acilir. Icerik tek tek duzeltilmez: sabit bag (hard link) uzerinden ACL
        degistirmek baska bir dosyanin izinlerini degistirir, baglanti noktasi da islemi
        dizinin disina tasirdi.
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

    # SYSTEM, Administrators, TrustedInstaller
    $trustedOwners = @('S-1-5-18', 'S-1-5-32-544', 'S-1-5-80-956008885-3418522649-1831038044-1853292631-2271478464')
    $getOwnerSid = {
        param([string]$Directory)
        (Get-Acl -LiteralPath $Directory -ErrorAction Stop).GetOwner([System.Security.Principal.SecurityIdentifier]).Value
    }
    $isReparsePoint = {
        param([string]$Item)
        [bool]((Get-Item -LiteralPath $Item -Force -ErrorAction Stop).Attributes -band [System.IO.FileAttributes]::ReparsePoint)
    }
    $protectDirectory = {
        param([string]$Directory)
        $acl = Get-Acl -LiteralPath $Directory -ErrorAction Stop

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

        $acl.SetOwner((New-Object System.Security.Principal.SecurityIdentifier('S-1-5-32-544')))
        Set-Acl -LiteralPath $Directory -AclObject $acl -ErrorAction Stop
    }

    try {
        $fullPath = [System.IO.Path]::GetFullPath($Path).TrimEnd('\')
        $programData = if ($env:ProgramData) { [System.IO.Path]::GetFullPath($env:ProgramData).TrimEnd('\') } else { $null }

        if ($programData -and $fullPath.StartsWith($programData + '\', [StringComparison]::OrdinalIgnoreCase)) {
            $ancestor = $programData
            $segments = $fullPath.Substring($programData.Length + 1).Split('\')
            for ($index = 0; $index -lt $segments.Count - 1; $index++) {
                $ancestor = Join-Path $ancestor $segments[$index]
                if (-not (Test-Path -LiteralPath $ancestor)) { break }
                if (& $isReparsePoint $ancestor) {
                    Write-KaanUiLog -Level "ERROR" -Component $Component -Message "Ust dizin bir baglanti noktasi (junction/symlink); hedefi degistirilebilecegi icin kullanilmadi: $ancestor"
                    return $false
                }
                if ($trustedOwners -notcontains (& $getOwnerSid $ancestor)) {
                    & $protectDirectory $ancestor
                    Write-KaanUiLog -Level "WARN" -Component $Component -Message "Standart bir kullanicinin olusturdugu ust dizin sertlestirildi: $ancestor"
                }
            }
        }

        if (Test-Path -LiteralPath $fullPath) {
            $existing = Get-Item -LiteralPath $fullPath -Force -ErrorAction Stop
            $untrusted = (& $isReparsePoint $fullPath) -or -not $existing.PSIsContainer -or ($trustedOwners -notcontains (& $getOwnerSid $fullPath))
            if ($untrusted) {
                $aside = "{0}.untrusted-{1}" -f $fullPath, (Get-Date -Format 'yyyyMMddHHmmss')
                if ($existing.PSIsContainer) { [System.IO.Directory]::Move($fullPath, $aside) } else { [System.IO.File]::Move($fullPath, $aside) }
                Write-KaanUiLog -Level "WARN" -Component $Component -Message "Sahibi guvenilmeyen onceden var olan dizin kullanilmadi, kenara alindi: $aside"
            }
        }
    } catch {
        # Sertlestirme basarisizsa bunu SESSIZ gecmeyiz: cagiran, yazilabilir bir
        # dizinden ikili calistirip calistirmayacagina bilerek karar vermelidir.
        Write-KaanUiLog -Level "WARN" -Component $Component -Message "Dizin sertlestirilemedi ($Path): $($_.Exception.Message)"
        return $false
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
        & $protectDirectory $Path
        Write-KaanUiLog -Level "SUCCESS" -Component $Component -Message "Dizin sertlestirildi (standart kullanici yazamaz): $Path"
        return $true
    } catch {
        Write-KaanUiLog -Level "WARN" -Component $Component -Message "Dizin sertlestirilemedi ($Path): $($_.Exception.Message)"
        return $false
    }
}
