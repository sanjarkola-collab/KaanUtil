function Get-KaanCurrentUserSid {
    # Gecerli kullanicinin SID'i. [Security.Principal.WindowsIdentity] testte taklit edilemez; bu yuzden ayri.
    [CmdletBinding()]
    [OutputType([string])]
    param()

    [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
}

function Test-KaanNoSplitAdminToken {
    # $true yalniz: surec yonetici olarak calisiyor VE bu kullanici icin bolunmus belirtec yok
    # (EnableLUA=0, ya da Admin Approval Mode'u kapali yerlesik Administrator / RID 500).
    # Bolunmus belirtec yokken bu kullanicinin calistirdigi HER surec zaten tam yoneticidir; onun
    # olusturdugu dosyaya guvenmek bir yetki sinirini asmaz. Baska kullanicilar guvenilmez kalir.
    # Kayit defteri yalniz okunur.
    [CmdletBinding()]
    [OutputType([bool])]
    param()

    try {
        if ((Test-KaanAdminElevation) -ne $true) { return $false }

        $policy = Get-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System' -ErrorAction SilentlyContinue
        # StrictMode altinda var olmayan uyeye erisim istisna firlatir: uye PSObject.Properties ile aranir.
        $enableLua = if ($policy -and $policy.PSObject.Properties['EnableLUA']) { $policy.PSObject.Properties['EnableLUA'].Value } else { 1 }
        if ($enableLua -eq 0) { return $true }

        $userSid = Get-KaanCurrentUserSid
        if ([string]::IsNullOrEmpty($userSid) -or -not $userSid.EndsWith('-500')) { return $false }
        $filterAdmin = if ($policy -and $policy.PSObject.Properties['FilterAdministratorToken']) { $policy.PSObject.Properties['FilterAdministratorToken'].Value } else { 0 }
        return ($filterAdmin -ne 1)
    } catch {
        return $false
    }
}

function Get-KaanTrustedOwnerSid {
    # Sahibine yonetici haklariyla guvenilen SID'ler: SYSTEM, Administrators, TrustedInstaller ve,
    # bolunmus belirtec yoksa (Test-KaanNoSplitAdminToken), gecerli kullanici.
    [CmdletBinding()]
    [OutputType([string[]])]
    param()

    $owners = @('S-1-5-18', 'S-1-5-32-544', 'S-1-5-80-956008885-3418522649-1831038044-1853292631-2271478464')
    try {
        if (Test-KaanNoSplitAdminToken) {
            $userSid = Get-KaanCurrentUserSid
            if (-not [string]::IsNullOrEmpty($userSid)) { $owners += $userSid }
        }
    } catch {
        Write-KaanUiLog -Level DEBUG -Component "SecureDir" -Message "Suppressed error: $($_.Exception.Message)"
    }
    return $owners
}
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

        Bu denetimlerle kilitleme ayni anda olmaz: arada standart kullanici bu ada bir baglanti
        noktasi koyabilir (Set-Acl baglanti noktasinin kendisini kilitler, hedefini degil;
        olculdu) ya da yeni dizine dosya birakabilir (dizin Set-Acl'e kadar ProgramData'nin
        olusturma hakkini tasir). Kilitten sonra kullanici ne ekleyebilir ne de yeniden
        adlandirabilir; dizine bu yuzden bir kez daha bakilir. Baglanti noktasiysa ya da bos
        olmasi gerekirken (yeni acildiysa ya da kenara alinip yeniden acildiysa) icinde bir sey
        varsa kullanilmaz, kenara alinir ve $false doner.
    .PARAMETER Path
        Olusturulacak/sertlestirilecek dizin.
    .OUTPUTS
        [bool] Dizin mevcut ve sertlestirilmisse $true.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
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

    # SYSTEM, Administrators, TrustedInstaller (+ bolunmus belirtec yoksa gecerli kullanici)
    $trustedOwners = @(Get-KaanTrustedOwnerSid)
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

    # Kilitten sonra icinde bir sey olabilecek tek dizin: onceden var olan, sahibi guvenilir dizin.
    $mustBeEmpty = $true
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
                $aside = "{0}.untrusted-{1}" -f $fullPath, (Get-Date -Format 'yyyyMMddHHmmssfff')
                if ($existing.PSIsContainer) { [System.IO.Directory]::Move($fullPath, $aside) } else { [System.IO.File]::Move($fullPath, $aside) }
                Write-KaanUiLog -Level "WARN" -Component $Component -Message "Sahibi guvenilmeyen onceden var olan dizin kullanilmadi, kenara alindi: $aside"
            } else {
                $mustBeEmpty = $false
            }
        }
    } catch {
        # Sertlestirme basarisizsa bunu SESSIZ gecmeyiz: cagiran, yazilabilir bir
        # dizinden ikili calistirip calistirmayacagina bilerek karar vermelidir.
        Write-KaanUiLog -Level "WARN" -Component $Component -Message "Dizin sertlestirilemedi ($Path): $($_.Exception.Message)"
        return $false
    }

    try {
        if (-not (Test-Path -LiteralPath $fullPath -PathType Container)) {
            New-Item -Path $fullPath -ItemType Directory -Force -ErrorAction Stop | Out-Null
        }
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component $Component -Message "Dizin olusturulamadi ($fullPath): $($_.Exception.Message)"
        return $false
    }

    try {
        & $protectDirectory $fullPath
    } catch {
        Write-KaanUiLog -Level "WARN" -Component $Component -Message "Dizin sertlestirilemedi ($fullPath): $($_.Exception.Message)"
        return $false
    }

    # Yukaridaki denetimlerle kilit arasinda standart kullanici bu ada baglanti noktasi koyabilir ya
    # da dizine dosya birakabilirdi. Artik ne ekleyebilir ne yeniden adlandirabilir: bir daha bakilir.
    try {
        $tampered = (& $isReparsePoint $fullPath) -or
            ($mustBeEmpty -and $null -ne (Get-ChildItem -LiteralPath $fullPath -Force -ErrorAction Stop | Select-Object -First 1))
        if ($tampered) {
            # Milisaniye: ayni saniyede yukarida kenara alinan dizinin adiyla cakismasin.
            $aside = "{0}.untrusted-{1}" -f $fullPath, (Get-Date -Format 'yyyyMMddHHmmssfff')
            [System.IO.Directory]::Move($fullPath, $aside)
            Write-KaanUiLog -Level "ERROR" -Component $Component -Message "Sertlestirme sirasinda dizine mudahale edildi (baglanti noktasi ya da birakilmis dosya); kullanilmadi, kenara alindi: $aside"
            return $false
        }
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component $Component -Message "Sertlestirilen dizin dogrulanamadi ($Path): $($_.Exception.Message)"
        return $false
    }

    Write-KaanUiLog -Level "SUCCESS" -Component $Component -Message "Dizin sertlestirildi (standart kullanici yazamaz): $Path"
    return $true
}
