function Get-KaanCliToolIds {
    <#
    .SYNOPSIS
        Modern CLI / TUI guc araclarinin winget kimliklerini dondurur.
    .DESCRIPTION
        TEK DOGRULUK KAYNAGI. Liste onceden yalnizca Install-KaanCliTools icinde
        gomuluydu; Show-KaanCliToolsMenu ise applications.json'da HIC BULUNMAYAN
        "CliPowerTools" anahtarina bakiyordu. Sonuc: menudeki numarali secim
        tamamen olu kaliyor, girilen numaralar sessizce yok sayiliyordu; yalniz
        [T] (hepsini kur) dali calisiyordu.

        Her iki taraf artik bu listeyi kullanir, dolayisiyla menude gorulen kume
        ile [T] ile kurulan kume ayni olmak zorundadir.
    .OUTPUTS
        [string[]] winget kimlikleri
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param()

    return @(
        "Fastfetch-cli.Fastfetch",
        "orf.gping",
        "MrKaran.Doggo",
        "ar51an.iPerf3",
        "sharkdp.bat",
        "eza-community.eza",
        "BurntSushi.ripgrep.MSVC",
        "sharkdp.fd",
        "junegunn.fzf",
        "JesseDuffield.lazygit",
        "Clement.bottom",
        "muesli.duf",
        "bootandy.dust",
        "Starship.Starship",
        "ajeetdsouza.zoxide",
        "schollz.croc",
        "jqlang.jq",
        "Ookla.Speedtest.CLI"
    )
}
