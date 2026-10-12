function Set-WinUtilWindowChrome {
    <#
    .SYNOPSIS
        Gives the window the native Windows 11 frame: rounded corners and a border that follows the
        theme.

    .DESCRIPTION
        Sets three DWM attributes on the KaanUtil window only; nothing else on the system changes,
        and closing the window ends them. On Windows 10 the corner and border attributes do not
        exist and DWM refuses them, which is ignored: the window keeps its square frame.

          20 DWMWA_USE_IMMERSIVE_DARK_MODE  dark or light system frame parts, from -Dark
          33 DWMWA_WINDOW_CORNER_PREFERENCE  2 = round
          34 DWMWA_BORDER_COLOR              the theme's CardBorderColor

        The window needs a handle, so before it is shown this does nothing; the caller runs it again
        once the window is on screen. The native declaration is compiled the first time it is
        needed, which is why the window calls this at background priority after the first paint.

    .PARAMETER Dark
        Whether the theme in use is the dark one.

    .EXAMPLE
        Set-WinUtilWindowChrome -Dark
    #>
    param(
        [switch]$Dark
    )

    if ($null -eq $sync -or $null -eq $sync.Form) {
        return
    }

    try {
        $handle = [System.Windows.Interop.WindowInteropHelper]::new($sync.Form).Handle
        if ($handle -eq [IntPtr]::Zero) {
            return
        }

        if (-not ('KaanUtil.WinUtilDwmNative' -as [type])) {
            Add-Type -Namespace KaanUtil -Name WinUtilDwmNative -MemberDefinition @'
[DllImport("dwmapi.dll")]
public static extern int DwmSetWindowAttribute(IntPtr hwnd, int attribute, ref int value, int size);
'@
        }

        $darkValue = [int][bool]$Dark
        [void][KaanUtil.WinUtilDwmNative]::DwmSetWindowAttribute($handle, 20, [ref]$darkValue, 4)

        $roundCorners = 2
        [void][KaanUtil.WinUtilDwmNative]::DwmSetWindowAttribute($handle, 33, [ref]$roundCorners, 4)

        $borderBrush = $sync.Form.Resources["CardBorderColor"]
        if ($borderBrush -is [System.Windows.Media.SolidColorBrush]) {
            # COLORREF is 0x00BBGGRR
            $color = $borderBrush.Color
            $colorRef = [int]$color.R -bor ([int]$color.G -shl 8) -bor ([int]$color.B -shl 16)
            [void][KaanUtil.WinUtilDwmNative]::DwmSetWindowAttribute($handle, 34, [ref]$colorRef, 4)
        }
    } catch {
        # Cosmetic only: a policy that blocks Add-Type, or an older DWM, leaves the plain frame
        Write-WinUtilLog -Level "DEBUG" -Component "UI" -Message "Native window frame not applied: $($_.Exception.Message)"
    }
}
