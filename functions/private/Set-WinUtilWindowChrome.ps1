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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [switch]$Dark
    )

    $form = if ($null -ne $sync -and ($sync -is [System.Collections.IDictionary])) { $sync['Form'] } else { $null }
    if ($null -eq $form) {
        return
    }

    try {
        $handle = [System.Windows.Interop.WindowInteropHelper]::new($form).Handle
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

        # Windows 11 Mica backdrop: DWMWA_SYSTEMBACKDROP_TYPE (38) = 2 (DWMSBT_MAINWINDOW)
        # Fallback for Windows 11 21H2 (Build 22000): DWMWA_MICA_EFFECT (1029) = 1
        $backdropType = 2
        $hrBackdrop = [KaanUtil.WinUtilDwmNative]::DwmSetWindowAttribute($handle, 38, [ref]$backdropType, 4)
        $micaApplied = ($hrBackdrop -eq 0)
        if (-not $micaApplied) {
            $micaFallback = 1
            $hrFallback = [KaanUtil.WinUtilDwmNative]::DwmSetWindowAttribute($handle, 1029, [ref]$micaFallback, 4)
            $micaApplied = ($hrFallback -eq 0)
        }

        $windowChrome = [System.Windows.Shell.WindowChrome]::GetWindowChrome($form)
        $hwndSource = [System.Windows.Interop.HwndSource]::FromHwnd($handle)

        if ($micaApplied) {
            $form.Background = [System.Windows.Media.Brushes]::Transparent
            if ($null -ne $hwndSource -and $null -ne $hwndSource.CompositionTarget) {
                $hwndSource.CompositionTarget.BackgroundColor = [System.Windows.Media.Colors]::Transparent
            }
            if ($null -ne $windowChrome) {
                $windowChrome.GlassFrameThickness = [System.Windows.Thickness]::new(-1)
            }
            if ($null -ne $form.Resources) {
                $shellBrush = $form.Resources["ShellBackgroundColor"]
                $micaColor = if ($shellBrush -is [System.Windows.Media.SolidColorBrush]) {
                    [System.Windows.Media.Color]::FromArgb(0xB8, $shellBrush.Color.R, $shellBrush.Color.G, $shellBrush.Color.B)
                } else {
                    $micaColorHex = if ($Dark) { "#B80F1217" } else { "#B8EDF1F7" }
                    [System.Windows.Media.Color]([System.Windows.Media.ColorConverter]::ConvertFromString($micaColorHex))
                }
                $micaBrush = [System.Windows.Media.SolidColorBrush]::new($micaColor)
                if ($micaBrush.CanFreeze) { $micaBrush.Freeze() }
                $form.Resources["MicaShellBackgroundColor"] = $micaBrush
            }
        } else {
            if ($null -ne $windowChrome) {
                $windowChrome.GlassFrameThickness = [System.Windows.Thickness]::new(1)
                $windowChrome.NonClientFrameEdges = [System.Windows.Shell.NonClientFrameEdges]::None
            }
            if ($null -ne $form.Resources) {
                $opaqueBrush = $form.Resources["ShellBackgroundColor"]
                if ($null -eq $opaqueBrush) {
                    $opaqueHex = if ($Dark) { "#0F1217" } else { "#EDF1F7" }
                    $opaqueBrush = [System.Windows.Media.SolidColorBrush]::new(([System.Windows.Media.Color]([System.Windows.Media.ColorConverter]::ConvertFromString($opaqueHex))))
                    if ($opaqueBrush.CanFreeze) { $opaqueBrush.Freeze() }
                }
                $form.Resources["MicaShellBackgroundColor"] = $opaqueBrush
                $form.Background = $opaqueBrush
            }
        }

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
