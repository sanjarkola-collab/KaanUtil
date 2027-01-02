function Invoke-WPFtweaksbutton {
  <#

    .SYNOPSIS
        Invokes the functions associated with each group of checkboxes

  #>

  $syncRef = if (Test-Path 'variable:sync') { $sync } elseif (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) } else { $null }

  if ((Get-Command -Name 'Test-KaanDryRunBlocked' -ErrorAction SilentlyContinue) -and (Test-KaanDryRunBlocked -Action 'Tweaks')) {
    return
  }

  $rawTweaks = if ($null -eq $syncRef) {
    $null
  } elseif ($syncRef -is [System.Collections.IDictionary]) {
    $syncRef['selectedTweaks']
  } elseif ($null -ne $syncRef.PSObject.Properties['selectedTweaks']) {
    $syncRef.selectedTweaks
  } else {
    $null
  }
  $Tweaks = @(if ($null -ne $rawTweaks) { $rawTweaks } else { @() })

  $dnsProvider = "Default"
  $dnsControlKey = "WPF" + "changedns"
  $tweakDns = if ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary])) {
    $syncRef[$dnsControlKey]
  } else {
    $null
  }

  if ($null -ne $tweakDns) {
    $form = if ($syncRef -is [System.Collections.IDictionary]) { $syncRef['Form'] } elseif ($null -ne $syncRef.PSObject.Properties['Form']) { $syncRef.Form } else { $null }
    $hasUIAlive = if (Get-Command -Name Test-WinUtilUIAlive -ErrorAction SilentlyContinue) {
      Test-WinUtilUIAlive
    } else {
      $null -ne $form
    }

    $dispatcher = if ($null -ne $form -and $null -ne $form.PSObject.Properties['Dispatcher']) { $form.Dispatcher } else { $null }
    $needsDispatch = $hasUIAlive -and $null -ne $dispatcher -and $null -ne $dispatcher.PSObject.Methods['CheckAccess'] -and -not $dispatcher.CheckAccess() -and (Get-Command -Name 'Invoke-WPFUIThread' -ErrorAction SilentlyContinue)
    if ($needsDispatch -and -not ($tweakDns -is [string]) -and -not ($tweakDns -is [System.Collections.IDictionary])) {
      $dnsValue = Invoke-WPFUIThread -PassThru -Parameters @{ Key = $dnsControlKey } -ScriptBlock {
        param($Key)
        $ctrl = $sync[$Key]
        if ($null -ne $ctrl -and $null -ne $ctrl.PSObject.Properties['Text']) { $ctrl.Text } else { $null }
      }
      if (-not [string]::IsNullOrWhiteSpace($dnsValue)) {
        $dnsProvider = [string]$dnsValue
      }
    } elseif ($hasUIAlive -or ($null -eq $form)) {
      $dnsValue = if ($tweakDns -is [string]) {
        $tweakDns
      } elseif ($tweakDns -is [System.Collections.IDictionary]) {
        if ($tweakDns.Contains('text')) { $tweakDns['text'] } elseif ($tweakDns.Contains('Text')) { $tweakDns['Text'] } else { $null }
      } elseif ($null -ne $tweakDns.PSObject.Properties['text']) {
        $tweakDns.text
      } elseif ($null -ne $tweakDns.PSObject.Properties['Text']) {
        $tweakDns.Text
      } else {
        [string]$tweakDns
      }

      if (-not [string]::IsNullOrWhiteSpace($dnsValue)) {
        $dnsProvider = [string]$dnsValue
      }
    }
  }

  if (@($Tweaks).Count -eq 0 -and $dnsProvider -eq "Default") {
    Show-WinUtilMessage -Message "Uygulanacak ayarlari isaretleyin." -Title "KaanUtil - Ayarlar" -Button "OK" -Icon "Warning"
    return
  }

  $isUiLive = (Get-Command -Name 'Test-WinUtilUIAlive' -ErrorAction SilentlyContinue) -and (Test-WinUtilUIAlive)
  $isDryRun = ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary]) -and $syncRef['DryRun'] -eq $true)
  if ($isUiLive -and -not $isDryRun -and $null -ne $syncRef -and $null -ne $syncRef.configs -and $null -ne $syncRef.configs.tweaks) {
    $advancedSelected = @($Tweaks | Where-Object {
      $e = $syncRef.configs.tweaks.$_
      $null -ne $e -and $null -ne $e.PSObject.Properties['Risk'] -and [string]$e.Risk -eq 'advanced'
    })
    if ($advancedSelected.Count -gt 0) {
      $confirmAdv = Show-WinUtilMessage -Message ("Secilenler arasinda $($advancedSelected.Count) adet ileri duzey (Advanced) ayar var:`n`n" + ($advancedSelected -join ", ") + "`n`nDevam etmek istiyor musunuz?") -Title "KaanUtil - Yuksek Riskli Ayarlar" -Button "YesNo" -Icon "Warning"
      if ($confirmAdv -ne "Yes") {
        return
      }
    }
  }

  Write-WinUtilLog -Component "Tweaks" -Message "Tweaks requested: $(@($Tweaks).Count) selected tweak(s), DNS provider: $dnsProvider"

  Start-WinUtilJob -Name "Tweaks" -Description "Applying tweaks" -Parameters @{
    Tweaks = @($Tweaks)
    DnsProvider = $dnsProvider
  } -ScriptBlock {
    param($Tweaks, $DnsProvider)

    if (Get-Command -Name 'Test-KaanPreflightCheck' -ErrorAction SilentlyContinue) {
      $preflight = Test-KaanPreflightCheck
      foreach ($warn in @($preflight.Warnings)) {
        Write-WinUtilLog -Level "WARN" -Component "Preflight" -Message $warn
      }
    }

    # The restore point has to be taken before anything else changes
    $restorePointTweak = "WPFTweaksRestorePoint"
    $tweaksToRun = @($Tweaks | Where-Object { $_ -ne $restorePointTweak })
    $totalSteps = [Math]::Max(@($Tweaks).Count, 1)
    $completedSteps = 0

    $hasCompat = $null -ne (Get-Command -Name 'Test-KaanTweakOsCompatibility' -ErrorAction SilentlyContinue)
    $compatibleTweaksToBackUp = @($tweaksToRun | Where-Object {
      if (-not $hasCompat) { return $true }
      $e = if ($null -ne $sync -and $null -ne $sync.configs -and $null -ne $sync.configs.tweaks) { $sync.configs.tweaks.$_ } else { $null }
      if ($null -eq $e) { return $true }
      (Test-KaanTweakOsCompatibility -TweakEntry $e -TweakKey $_).Compatible
    })

    $batchBackupSaved = $false
    if ($compatibleTweaksToBackUp.Count -gt 0 -and (Get-Command -Name 'Save-KaanTweakBackup' -ErrorAction SilentlyContinue)) {
      Step-WinUtilJob -Status "Saving pre-tweak backup" -Percent 0
      try {
        $bkpRes = Save-KaanTweakBackup -TweakKeys $compatibleTweaksToBackUp
        $batchBackupSaved = ($null -ne $bkpRes -and $bkpRes.Success -eq $true)
      } catch {
        Write-WinUtilLog -Level "WARN" -Component "Backup" -Message "Pre-tweak backup failed: $($_.Exception.Message)"
      }
    }

    if ($Tweaks -contains $restorePointTweak) {
      Step-WinUtilJob -Status "Creating restore point" -Percent 0
      Write-WinUtilLog -Component "Tweaks" -Message "Creating restore point before applying selected tweaks."
      Measure-WinUtilStep -Scope "Tweaks" -Name $restorePointTweak -ScriptBlock {
        Invoke-WinUtilTweaks $restorePointTweak
      }
      $completedSteps = 1
    }

    if ($DnsProvider -ne "Default") {
      $dnsResult = Measure-WinUtilStep -Scope "Tweaks" -Name "Set DNS to $DnsProvider" -ScriptBlock {
        @(Set-WinUtilDNS -DNSProvider $DnsProvider)
      }

      # Carrying on after the DNS change failed leaves the machine half configured, so the run
      # ends here and the job layer reports it
      if (@($dnsResult)[-1] -ne $true) {
        throw "The DNS change to $DnsProvider failed, so the remaining tweaks were not applied."
      }
    }

    $runReport = [System.Collections.Generic.List[object]]::new()
    $appliedCount = 0
    $skippedCount = 0
    $failedCount = 0
    $hasCompat = $null -ne (Get-Command -Name 'Test-KaanTweakOsCompatibility' -ErrorAction SilentlyContinue)
    $batchTx = $null
    if ($batchBackupSaved -and (Get-Command -Name 'Start-KaanRevertTransaction' -ErrorAction SilentlyContinue)) {
      try {
        $batchTx = Start-KaanRevertTransaction -Name "TweaksBatch"
      } catch {
        $batchTx = $null
      }
    }

    try {
    foreach ($tweak in $tweaksToRun) {
      Step-WinUtilJob -Status "Applying $tweak ($($completedSteps + 1)/$totalSteps)" -Percent ([int](($completedSteps / $totalSteps) * 100))

      $tweakEntry = if ($null -ne $sync -and $null -ne $sync.configs -and $null -ne $sync.configs.tweaks) { $sync.configs.tweaks.$tweak } else { $null }
      if ($hasCompat -and $null -ne $tweakEntry) {
        $compat = Test-KaanTweakOsCompatibility -TweakEntry $tweakEntry -TweakKey $tweak
        if (-not $compat.Compatible) {
          $skippedCount++
          $runReport.Add([pscustomobject]@{ Key = $tweak; Status = 'Skipped'; Reason = $compat.Reason })
          Write-WinUtilLog -Level "WARN" -Component "Tweaks" -Message "Skipped $tweak : $($compat.Reason)"
          $completedSteps++
          Step-WinUtilJob -Percent ([int](($completedSteps / $totalSteps) * 100))
          continue
        }
      }

      $errorsBeforeStep = [int](Get-Variable -Name 'WinUtilJobErrorCount' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
      try {
        Measure-WinUtilStep -Scope "Tweaks" -Name $tweak -ScriptBlock {
          Invoke-WinUtilTweaks $tweak
        }
        if ([int](Get-Variable -Name 'WinUtilJobErrorCount' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) -gt $errorsBeforeStep) {
          $failedCount++
          $runReport.Add([pscustomobject]@{ Key = $tweak; Status = 'Failed'; Reason = 'Runtime error recorded' })
        } else {
          $appliedCount++
          $runReport.Add([pscustomobject]@{ Key = $tweak; Status = 'Applied'; Reason = '' })
        }
      } catch {
        $failedCount++
        $runReport.Add([pscustomobject]@{ Key = $tweak; Status = 'Failed'; Reason = $_.Exception.Message })
        throw
      }

      $completedSteps++
      Step-WinUtilJob -Percent ([int](($completedSteps / $totalSteps) * 100))
    }
    } finally {
      if ($null -ne $batchTx -and (Get-Command -Name 'Complete-KaanRevertTransaction' -ErrorAction SilentlyContinue)) {
        try {
          $null = Complete-KaanRevertTransaction -Transaction $batchTx -Cancel
        } catch {
          Write-Verbose $_.Exception.Message
        }
      }
    }

    if ($null -ne $sync -and ($sync -is [System.Collections.IDictionary])) {
      $sync['LastTweakRunReport'] = @($runReport)
    }
    Write-WinUtilLog -Component "Tweaks" -Message "Tweaks summary: Applied=$appliedCount, Skipped=$skippedCount, Failed=$failedCount"
  }
}
