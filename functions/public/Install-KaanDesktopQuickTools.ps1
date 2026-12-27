function Install-KaanDesktopQuickTools {
    <#
    .SYNOPSIS
        Masaustune Bu Bilgisayar, Ag Bagdastiricilari, Denetim Masasi, Aygit Yoneticisi ve Programlari Yonet kisayollarini ekler.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param()

    Write-KaanUiLog "Masaustu hizli erisim araclari olusturuluyor..." -Level "INFO" -Component "UI"

    try {
        $desktop = [Environment]::GetFolderPath('Desktop')
        $wsh = New-Object -ComObject WScript.Shell

        $shortcuts = @(
            @{
                Name = "Bu Bilgisayar.lnk"
                TargetPath = "$env:SystemRoot\explorer.exe"
                Arguments = "shell:MyComputerFolder"
                IconLocation = "$env:SystemRoot\System32\imageres.dll,109"
                Description = "Bu Bilgisayar (This PC)"
            },
            @{
                Name = "Ag Bagdastiricilari.lnk"
                TargetPath = "$env:SystemRoot\System32\ncpa.cpl"
                Arguments = ""
                IconLocation = "$env:SystemRoot\System32\ncpa.cpl,0"
                Description = "Ag Baglantilari ve Adaptorler (ncpa.cpl)"
            },
            @{
                Name = "Denetim Masasi.lnk"
                TargetPath = "$env:SystemRoot\System32\control.exe"
                Arguments = ""
                IconLocation = "$env:SystemRoot\System32\shell32.dll,21"
                Description = "Windows Denetim Masasi"
            },
            @{
                Name = "Aygit Yoneticisi.lnk"
                TargetPath = "$env:SystemRoot\System32\devmgmt.msc"
                Arguments = ""
                IconLocation = "$env:SystemRoot\System32\devmgr.dll,4"
                Description = "Aygit Yoneticisi (Device Manager)"
            },
            @{
                Name = "Programlari Yonet.lnk"
                TargetPath = "$env:SystemRoot\System32\appwiz.cpl"
                Arguments = ""
                IconLocation = "$env:SystemRoot\System32\appwiz.cpl,0"
                Description = "Program Ekle veya Kaldir (appwiz.cpl)"
            }
        )

        foreach ($sc in $shortcuts) {
            $lnkPath = Join-Path $desktop $sc.Name
            $shortcut = $wsh.CreateShortcut($lnkPath)
            $shortcut.TargetPath = $sc.TargetPath
            if ($sc.Arguments) { $shortcut.Arguments = $sc.Arguments }
            if ($sc.IconLocation) { $shortcut.IconLocation = $sc.IconLocation }
            $shortcut.Description = $sc.Description
            $shortcut.Save()
        }

        Write-KaanUiLog "Masaustu hizli erisim kisayollari basariyla olusturuldu." -Level "SUCCESS" -Component "UI"
    } catch {
        Write-KaanUiLog "Masaustu kisayollari olusturulamadi: $_" -Level "ERROR" -Component "UI"
    }
}
