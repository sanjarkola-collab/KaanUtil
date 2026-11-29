function Set-KaanTimerResolutionNt {
    <#
    .SYNOPSIS
        Applies high-precision Windows NT Timer Resolution (0.5ms / 5000 100-nanosecond units)
        via direct ntdll.dll P/Invoke, minimizing DPC/ISR jitter and input latency.
    .PARAMETER DesiredResolutionMs
        Desired timer resolution in milliseconds (default: 0.5ms).
    .PARAMETER SetResolution
        Whether to enable (true) or revert/disable (false) the high precision timer.
    .PARAMETER DryRun
        If specified, simulates the action without calling ntdll.dll.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory = $false)]
        [double]$DesiredResolutionMs = 0.5,

        [Parameter(Mandatory = $false)]
        [bool]$SetResolution = $true,

        [Parameter(Mandatory = $false)]
        [switch]$Undo,

        [Parameter(Mandatory = $false)]
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    if ($Undo) {
        $SetResolution = $false
    }

    if (-not ("KaanNtTimerNative" -as [type])) {
        Add-Type @"
using System;
using System.Runtime.InteropServices;

public static class KaanNtTimerNative
{
    [DllImport("ntdll.dll")]
    public static extern int NtQueryTimerResolution(
        out uint MinimumResolution,
        out uint MaximumResolution,
        out uint CurrentResolution);

    [DllImport("ntdll.dll")]
    public static extern int NtSetTimerResolution(
        uint DesiredResolution,
        bool SetResolution,
        out uint CurrentResolution);
}
"@
    }

    if (-not $PSCmdlet.ShouldProcess("ntdll.dll", "NtSetTimerResolution ($DesiredResolutionMs ms)")) {
        return New-KaanResult -Success $true -Changed $false -Message "Timer cozunurlugu islemi ShouldProcess tarafindan atlandi."
    }

    $addTimerProps = {
        param($ResultObj, [double]$AppliedMs, [double]$MinMsVal, [double]$MaxMsVal, [bool]$Clamped)
        $ResultObj | Add-Member -NotePropertyName AppliedResolutionMs -NotePropertyValue $AppliedMs -Force
        $ResultObj | Add-Member -NotePropertyName MinResolutionMs -NotePropertyValue $MinMsVal -Force
        $ResultObj | Add-Member -NotePropertyName MaxResolutionMs -NotePropertyValue $MaxMsVal -Force
        $ResultObj | Add-Member -NotePropertyName ClampedByHardware -NotePropertyValue $Clamped -Force
        return $ResultObj
    }

    try {
        [uint32]$min = 0
        [uint32]$max = 0
        [uint32]$cur = 0

        $queryStatus = [KaanNtTimerNative]::NtQueryTimerResolution([ref]$min, [ref]$max, [ref]$cur)
        if ($queryStatus -ne 0) {
            Write-KaanUiLog -Level "WARN" -Component "KernelTimer" -Message "NtQueryTimerResolution uyari (NTSTATUS: $queryStatus)"
        }
        $curMs = [math]::Round($cur / 10000.0, 4)
        $minMs = [math]::Round($min / 10000.0, 4)
        $maxMs = [math]::Round($max / 10000.0, 4)

        if ($isDryRun) {
            $dryRes = New-KaanResult -Success $true -Changed $false -Message "[DryRun] Mevcut Timer: $curMs ms (Min: $minMs ms, Max: $maxMs ms). Hedef: $DesiredResolutionMs ms."
            return (& $addTimerProps $dryRes $curMs $minMs $maxMs ($maxMs -gt $DesiredResolutionMs))
        }

        if ($SetResolution) {
            # Convert ms to 100ns units (e.g. 0.5ms -> 5000 units), clamped to hardware [max, min]
            [uint32]$desiredUnits = [math]::Min($min, [math]::Max($max, [uint32]($DesiredResolutionMs * 10000.0)))
            [uint32]$newCur = 0
            $setStatus = [KaanNtTimerNative]::NtSetTimerResolution($desiredUnits, $true, [ref]$newCur)
            $newMs = [math]::Round($newCur / 10000.0, 4)
            $clamped = ($newMs -gt $DesiredResolutionMs) -or ($maxMs -gt $DesiredResolutionMs)

            if ($setStatus -eq 0) {
                # NtSetTimerResolution applies per-process (EPROCESS); track active state in $sync
                if ($null -ne $sync -and ($sync -is [System.Collections.IDictionary])) {
                    $sync['KaanTimerState'] = @{
                        Active       = $true
                        DesiredUnits = $desiredUnits
                        AppliedMs    = $newMs
                        MinMs        = $minMs
                        MaxMs        = $maxMs
                    }
                }

                Write-KaanUiLog -Level "SUCCESS" -Component "KernelTimer" -Message "NtSetTimerResolution $newMs ms olarak ayarlandi."
                $res = New-KaanResult -Success $true -Changed $true -Message "Timer cozunurlugu $newMs ms olarak ayarlandi." -RollbackAction {
                    Set-KaanTimerResolutionNt -SetResolution:$false | Out-Null
                }
                return (& $addTimerProps $res $newMs $minMs $maxMs $clamped)
            } else {
                Write-KaanUiLog -Level "WARN" -Component "KernelTimer" -Message "NtSetTimerResolution NTSTATUS: $setStatus"
                $errRes = New-KaanResult -Success $false -Changed $false -Message "NtSetTimerResolution basarisiz oldu: NTSTATUS $setStatus"
                return (& $addTimerProps $errRes $curMs $minMs $maxMs $clamped)
            }
        } else {
            [uint32]$revertCur = 0
            $revertStatus = [KaanNtTimerNative]::NtSetTimerResolution(156250, $false, [ref]$revertCur)
            $revertMs = [math]::Round($revertCur / 10000.0, 4)
            if ($revertStatus -ne 0 -and $revertStatus -ne -1073741243 -and $revertStatus -ne 0xC0000245) {
                Write-KaanUiLog -Level "WARN" -Component "KernelTimer" -Message "NtSetTimerResolution revert uyari: NTSTATUS $revertStatus"
            }
            if ($null -ne $sync -and ($sync -is [System.Collections.IDictionary])) {
                $sync['KaanTimerState'] = @{
                    Active       = $false
                    DesiredUnits = 0
                    AppliedMs    = $revertMs
                    MinMs        = $minMs
                    MaxMs        = $maxMs
                }
            }
            Write-KaanUiLog -Level "INFO" -Component "KernelTimer" -Message "Timer cozunurlugu varsayilana ($revertMs ms) donduruldu."
            $revRes = New-KaanResult -Success $true -Changed $true -Message "Timer cozunurlugu varsayilana ($revertMs ms) donduruldu."
            return (& $addTimerProps $revRes $revertMs $minMs $maxMs $false)
        }
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "KernelTimer" -Message "Timer ayarlanamadi: $($_.Exception.Message)"
        return New-KaanResult -Success $false -Changed $false -Message "Timer cozunurluk hatasi: $($_.Exception.Message)"
    }
}
