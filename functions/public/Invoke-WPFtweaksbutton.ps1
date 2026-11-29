function Invoke-WPFtweaksbutton {
  <#

    .SYNOPSIS
        Invokes the functions associated with each group of checkboxes

  #>

  $syncRef = if (Test-Path 'variable:sync') { $sync } elseif (Test-Path 'variable:global:sync') { $global:sync } else { $null }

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
  $tweakDns = if ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary])) {
    $syncRef['WPFchangedns']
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
      $dnsValue = Invoke-WPFUIThread -ScriptBlock {
        $ctrl = $sync['WPFchangedns']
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

  Write-WinUtilLog -Component "Tweaks" -Message "Tweaks requested: $(@($Tweaks).Count) selected tweak(s), DNS provider: $dnsProvider"

  Start-WinUtilJob -Name "Tweaks" -Description "Applying tweaks" -Parameters @{
    Tweaks = @($Tweaks)
    DnsProvider = $dnsProvider
  } -ScriptBlock {
    param($Tweaks, $DnsProvider)

    # The restore point has to be taken before anything else changes
    $restorePointTweak = "WPFTweaksRestorePoint"
    $tweaksToRun = @($Tweaks | Where-Object { $_ -ne $restorePointTweak })
    $totalSteps = [Math]::Max(@($Tweaks).Count, 1)
    $completedSteps = 0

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

    foreach ($tweak in $tweaksToRun) {
      Step-WinUtilJob -Status "Applying $tweak ($($completedSteps + 1)/$totalSteps)" -Percent ([int](($completedSteps / $totalSteps) * 100))
      Measure-WinUtilStep -Scope "Tweaks" -Name $tweak -ScriptBlock {
        Invoke-WinUtilTweaks $tweak
      }
      $completedSteps++
      Step-WinUtilJob -Percent ([int](($completedSteps / $totalSteps) * 100))
    }
  }
}
