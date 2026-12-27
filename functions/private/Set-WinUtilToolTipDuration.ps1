function Set-WinUtilToolTipDuration {
    <#
        .SYNOPSIS
            Gives tooltips a finite open time, so an open tooltip no longer stops every timer

        .DESCRIPTION
            Current WPF builds default ToolTipService.ShowDuration to Int32.MaxValue. The tooltip's
            close timer then gets a due time of Environment.TickCount + Int32.MaxValue, which wraps
            around, and the dispatcher, comparing due times in wrapping int arithmetic, schedules its
            one Win32 timer about 24.8 days ahead. Until that tooltip closes no DispatcherTimer on the
            interface thread fires: the search delay, Invoke-WinUtilWhenIdle callbacks, background
            queues and tab warm-up all wait. One hour keeps a tooltip open for as long as anyone
            reads it and stays far inside the int range. Process-wide and in memory only; nothing on
            the system changes.

        .PARAMETER Milliseconds
            How long a tooltip may stay open.
    #>
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [ValidateRange(1000, 86400000)]
        [int]$Milliseconds = 3600000
    )

    $property = [System.Windows.Controls.ToolTipService]::ShowDurationProperty
    foreach ($elementType in @([System.Windows.FrameworkElement], [System.Windows.FrameworkContentElement])) {
        if ([int]$property.GetMetadata($elementType).DefaultValue -ne [int]::MaxValue) {
            continue
        }
        try {
            $property.OverrideMetadata($elementType, [System.Windows.FrameworkPropertyMetadata]::new($Milliseconds))
        } catch {
            # Metadata can be overridden once per type and process; a second window keeps the first
            Write-WinUtilLog -Level "DEBUG" -Component "UI" -Message "ToolTip ShowDuration for $($elementType.Name) left as is: $($_.Exception.Message)"
        }
    }
}
