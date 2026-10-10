function Initialize-KaanRunspacePool {
    <#
    .SYNOPSIS
        Arka plan RunspacePool'unu acar; isi Initialize-WinUtilRunspacePool'a birakir.
    .DESCRIPTION
        Eski ad icin ince bir yonlendiricidir ve KENDI havuzunu KURMAZ. GUI
        (Start-WinUtilUserInterface, Invoke-WPFRunspace) ve headless yol (scripts\main.ps1)
        havuzu zaten Initialize-WinUtilRunspacePool ile acar; oturum durumunu
        New-WinUtilSessionState uretir. Bu fonksiyonun eski surumu ayri ve daha dar bir
        fonksiyon kumesiyle ikinci bir havuz kuruyordu, ama hicbir yerden cagrilmiyordu.
    .OUTPUTS
        [System.Management.Automation.Runspaces.RunspacePool]
    #>
    [CmdletBinding()]
    param()

    return (Initialize-WinUtilRunspacePool)
}
