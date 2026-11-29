function ConvertTo-KaanProcessArgumentString {
    <#
    .SYNOPSIS
        Bir arguman dizisini Start-Process'in -ArgumentList parametresi icin TEK, dogru tirnakli satira cevirir.
    .DESCRIPTION
        Windows PowerShell 5.1'de Start-Process -ArgumentList <dizi> ogeleri
        aralarina bosluk koyarak birlestirir ve HICBIRINI tirnaklamaz. Bosluk
        iceren bir oge (or. "C:\Users\John Doe\...") hedef programa birden cok
        arguman olarak ulasir. Bu yardimci, CommandLineToArgvW/CRT kurallarina
        gore her ogeyi tirnaklar: bosluk veya tirnak iceren ve bos ogeler cift
        tirnaga alinir, gomulu tirnaklar ve onlari izleyen ters bolu dizileri
        kacirilir, kapanis tirnaginden onceki ters boluler ikiye katlanir.
        Tirnak gerektirmeyen ogeler oldugu gibi birakilir.

        Komut satiri string birlestirmesiyle KURULMAZ ve Invoke-Expression ile
        calistirilmaz; sonuc yalnizca Start-Process -ArgumentList'e verilir.
    .PARAMETER Argument
        Hedef programa gececek arguman ogeleri.
    .OUTPUTS
        [string] Bosluklarla ayrilmis, tirnaklanmis arguman satiri.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)][AllowEmptyString()][AllowEmptyCollection()][string[]]$Argument
    )

    $parts = foreach ($item in $Argument) {
        if ($item.Length -gt 0 -and $item -notmatch '[\s"]') {
            $item
            continue
        }
        # Yalnizca tirnaktan ONCEKI ters boluler anlam tasir: ikiye katla, tirnagi kacir.
        $escaped = $item -replace '(\\*)"', '$1$1\"'
        # Kapanis tirnagini kacirmasinlar diye sondaki ters boluleri ikiye katla.
        $escaped = $escaped -replace '(\\+)$', '$1$1'
        '"' + $escaped + '"'
    }

    return (@($parts) -join ' ')
}
