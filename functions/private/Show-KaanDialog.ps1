function Show-KaanDialog {
    <#
    .SYNOPSIS
        WPF veya WinForms tabanlı bilgi / uyarı / soru diyalog penceresi gösterir.
    #>
    param(
        [Parameter(Mandatory = $true)]
        [string]$Message,

        [string]$Title = "Kaan Windows Toolbox",

        [ValidateSet("Info", "Warning", "Error", "Question")]
        [string]$Icon = "Info"
    )

    try {
        [System.Windows.MessageBox]::Show($Message, $Title, [System.Windows.MessageBoxButton]::OK, [System.Windows.MessageBoxImage]::$Icon) | Out-Null
    } catch {
        [System.Windows.Forms.MessageBox]::Show($Message, $Title) | Out-Null
    }
}
