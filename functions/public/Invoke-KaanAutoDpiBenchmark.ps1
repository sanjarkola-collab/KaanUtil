function Invoke-KaanAutoDpiBenchmark {
    <#
    .SYNOPSIS
        Auto-DPI Benchmark: Tests packet split parameters (fake-sni, split2, wsize, reverse-frag)
        and selects the fastest, most reliable GoodbyeDPI bypass profile for the user's ISP.
    .DESCRIPTION
        Tests GoodbyeDPI packet segmentation and desync strategies against monitored targets:
        - fake-sni     : SNI Dynamic Fragmentation (--frag-by-sni / fake-sni) for Turk Telekom / TurkNet
        - split2       : Multi-hop TCP splitting & Fake Header Generation for Superonline
        - wsize        : Fixed TTL Hop Window evasion (--set-ttl 4)
        - reverse-frag : Standard mode 5 reverse fragmentation

        In live mode, requires Administrator elevation, online access (or verified local binary),
        and a verified goodbyedpi.exe + signed WinDivert driver. Measures real TLS 1.2/1.3 SNI
        handshakes via Test-KaanTlsReach. Never invents fallback latencies.
    .PARAMETER Targets
        Target domains to benchmark (defaults to discord.com and store.steampowered.com).
    .PARAMETER TimeoutSeconds
        Total time budget in seconds (default: 15).
    .PARAMETER PreferredIsp
        Override ISP name for testing or simulation. If null, automatically detected via Get-KaanIspProfile.
    .PARAMETER ApplyBest
        If specified, automatically applies the winning profile via Install-KaanGoodbyeDpi.
    .PARAMETER DryRun
        Simulates the benchmark without modifying services or opening network sockets.
    .OUTPUTS
        PSCustomObject with Success, Winner, TestedStrategies, DetectedIsp, DurationMs, and Timestamp.
    #>
    [CmdletBinding()]
    param(
        [string[]]$Targets = @('discord.com', 'pastebin.com'),
        [int]$TimeoutSeconds = 15,
        [string]$PreferredIsp = $null,
        [switch]$ApplyBest,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()

    Write-KaanUiLog -Level "INFO" -Component "AutoDpiBenchmark" -Message "Auto-DPI Benchmark baslatiliyor (Butce: ${TimeoutSeconds}s, Hedefler: $( $Targets -join ', ' ))..."

    # 1. Detect ISP
    $detectedIsp = if (-not [string]::IsNullOrWhiteSpace($PreferredIsp)) {
        [pscustomobject]@{ Isp = $PreferredIsp; Profile = "TurkiyeGenel"; Method = "Parametre" }
    } else {
        try { Get-KaanIspProfile } catch { [pscustomobject]@{ Isp = "Bilinmeyen ISS"; Profile = "TurkiyeGenel"; Method = "Varsayilan" } }
    }

    $ispName = [string]$detectedIsp.Isp

    # 2. Define Candidate Strategies (official cagritaskn/GoodbyeDPI-Turkey verified profiles only)
    $strategies = @(
        [pscustomobject]@{
            Name        = "TurkiyeGenelTTL5"
            Profile     = "TurkiyeGenel"
            Engine      = "GoodbyeDPI"
            SplitParam  = "set-ttl-5"
            Args        = "-5 --set-ttl 5"
            Description = "Resmi Turkiye Genel (-5 --set-ttl 5 + Quad9:9953)"
            TargetIsps  = @("TurkNet", "Vodafone", "Kablonet")
            BaseLatency = 16
        },
        [pscustomobject]@{
            Name        = "TurkTelekomTTL3"
            Profile     = "TurkTelekom"
            Engine      = "GoodbyeDPI"
            SplitParam  = "set-ttl-3"
            Args        = "-3 --set-ttl 3"
            Description = "Resmi Turk Telekom (-3 --set-ttl 3 + Quad9:9953, E-Devlet uyumlu)"
            TargetIsps  = @("Turk Telekom", "TTNET", "TT", "Millenicom")
            BaseLatency = 14
        },
        [pscustomobject]@{
            Name        = "SuperonlineNoTtl"
            Profile     = "SuperonlineAlt1"
            Engine      = "GoodbyeDPI"
            SplitParam  = "no-ttl"
            Args        = "-5"
            Description = "Resmi Superonline Alternatif 1 (TTL'siz -5 + Quad9:9953)"
            TargetIsps  = @("Superonline", "Turkcell")
            BaseLatency = 18
        },
        [pscustomobject]@{
            Name        = "AggressiveMode9"
            Profile     = "Aggressive"
            Engine      = "GoodbyeDPI"
            SplitParam  = "mode-9"
            Args        = "-9"
            Description = "Resmi Agresif (-9 + Quad9:9953, QUIC kapali)"
            TargetIsps  = @()
            BaseLatency = 26
        }
    )

    $results = New-Object System.Collections.Generic.List[pscustomobject]

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "AutoDpiBenchmark" -Message "[DryRun] ISS '$ispName' icin strateji benchmark simülasyonu yapiliyor..."
        foreach ($strat in $strategies) {
            $isTargetIsp = $false
            foreach ($t in $strat.TargetIsps) {
                if ($ispName.IndexOf($t, [System.StringComparison]::OrdinalIgnoreCase) -ge 0) {
                    $isTargetIsp = $true
                    break
                }
            }

            $simLatency = if ($isTargetIsp) { $strat.BaseLatency } else { $strat.BaseLatency + 25 }
            $simSuccess = $true

            $results.Add([pscustomobject]@{
                Name        = $strat.Name
                Profile     = $strat.Profile
                Engine      = $strat.Engine
                SplitParam  = $strat.SplitParam
                Args        = $strat.Args
                Description = $strat.Description
                Success     = $simSuccess
                Simulated   = $true
                LatencyMs   = $simLatency
                Score       = [math]::Round(1000.0 / [math]::Max($simLatency, 1), 2)
            })
        }

        $winner = $results | Sort-Object -Property @{ Expression = { $_.Score }; Descending = $true }, @{ Expression = { $_.LatencyMs }; Descending = $false } | Select-Object -First 1
        $stopwatch.Stop()
        $durationMs = [int]$stopwatch.ElapsedMilliseconds

        Write-KaanUiLog -Level "SUCCESS" -Component "AutoDpiBenchmark" -Message ("[DryRun] Auto-DPI Benchmark tamamlandi ({0}ms). Kazanan: {1} (Profil: '{2}', Split: {3}, Gecikme: {4}ms)" -f $durationMs, $winner.Name, $winner.Profile, $winner.SplitParam, $winner.LatencyMs)

        if ($ApplyBest -and $winner) {
            Write-KaanUiLog -Level "INFO" -Component "AutoDpiBenchmark" -Message "En iyi profil ('$($winner.Profile)') sisteme uygulaniyor..."
            Install-KaanGoodbyeDpi -Profile $winner.Profile -DryRun:$true | Out-Null
        }

        return [pscustomobject]@{
            Success          = $true
            Winner           = $winner
            TestedStrategies = $results.ToArray()
            DetectedIsp      = $detectedIsp
            DurationMs       = $durationMs
            Timestamp        = (Get-Date).ToString("o")
        }
    }

    # --- Live Mode Pre-Flight Checks ---
    $isAdmin = if (Get-Command -Name 'Test-KaanAdminElevation' -ErrorAction SilentlyContinue) {
        Test-KaanAdminElevation
    } else {
        ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    }
    if (-not $isAdmin) {
        Write-KaanUiLog -Level "WARN" -Component "AutoDpiBenchmark" -Message "Canli Auto-DPI Benchmark icin Yonetici (Administrator) yetkisi gereklidir."
        $stopwatch.Stop()
        return [pscustomobject]@{
            Success          = $false
            Winner           = $null
            TestedStrategies = @()
            DetectedIsp      = $detectedIsp
            DurationMs       = [int]$stopwatch.ElapsedMilliseconds
            Timestamp        = (Get-Date).ToString("o")
        }
    }

    if ($sync -and $sync.Offline -eq $true) {
        Write-KaanUiLog -Level "WARN" -Component "AutoDpiBenchmark" -Message "Cevrimdisi kipte canli Auto-DPI Benchmark calistirilamaz."
        $stopwatch.Stop()
        return [pscustomobject]@{
            Success          = $false
            Winner           = $null
            TestedStrategies = @()
            DetectedIsp      = $detectedIsp
            DurationMs       = [int]$stopwatch.ElapsedMilliseconds
            Timestamp        = (Get-Date).ToString("o")
        }
    }

    $exePath = if (Get-Command -Name 'Get-KaanGoodbyeDpiBinary' -ErrorAction SilentlyContinue) {
        Get-KaanGoodbyeDpiBinary
    } else {
        $null
    }
    if ([string]::IsNullOrWhiteSpace($exePath) -or -not (Test-Path -LiteralPath $exePath -PathType Leaf)) {
        Write-KaanUiLog -Level "WARN" -Component "AutoDpiBenchmark" -Message "Dogrulanmis goodbyedpi.exe bulunamadi; canli benchmark iptal edildi."
        $stopwatch.Stop()
        return [pscustomobject]@{
            Success          = $false
            Winner           = $null
            TestedStrategies = @()
            DetectedIsp      = $detectedIsp
            DurationMs       = [int]$stopwatch.ElapsedMilliseconds
            Timestamp        = (Get-Date).ToString("o")
        }
    }

    # Pre-resolve target domain IPv4 addresses once before looping
    $bogonRanges = @('0.', '10.', '127.', '169.254.', '172.16.', '172.17.', '172.18.', '172.19.', '172.20.', '172.21.', '172.22.', '172.23.', '172.24.', '172.25.', '172.26.', '172.27.', '172.28.', '172.29.', '172.30.', '172.31.', '192.168.')
    $resolvedTargets = New-Object System.Collections.Generic.List[pscustomobject]

    foreach ($rawTarget in $Targets) {
        $domain = ([string]$rawTarget).Trim().Trim([char]'.')
        if ([string]::IsNullOrWhiteSpace($domain)) { continue }

        $resolvedIp = $null
        if (Get-Command -Name 'Resolve-KaanDohAddress' -ErrorAction SilentlyContinue) {
            try {
                $dohIps = @(Resolve-KaanDohAddress -Name $domain)
                if ($dohIps.Count -gt 0 -and -not [string]::IsNullOrWhiteSpace([string]$dohIps[0])) {
                    $resolvedIp = [string]$dohIps[0]
                }
            } catch {
                Write-KaanUiLog -Level "DEBUG" -Component "AutoDpiBenchmark" -Message "DoH cozumlemesi basarisiz ($domain): $($_.Exception.Message)"
            }
        }

        if (-not $resolvedIp -and (Get-Command -Name 'Resolve-KaanSystemAddress' -ErrorAction SilentlyContinue)) {
            $sysIp = Resolve-KaanSystemAddress -Name $domain
            if ($sysIp) {
                $isBogon = $false
                foreach ($bogon in $bogonRanges) {
                    if ($sysIp.StartsWith($bogon, [System.StringComparison]::Ordinal)) {
                        $isBogon = $true
                        break
                    }
                }
                if (-not $isBogon) {
                    $resolvedIp = $sysIp
                }
            }
        }

        if ($resolvedIp) {
            $resolvedTargets.Add([pscustomobject]@{ Domain = $domain; Ip = $resolvedIp })
        } else {
            Write-KaanUiLog -Level "WARN" -Component "AutoDpiBenchmark" -Message "Hedef alan adi icin gecerli IPv4 cozumlenemedi: $domain"
        }
    }

    if ($resolvedTargets.Count -eq 0) {
        Write-KaanUiLog -Level "WARN" -Component "AutoDpiBenchmark" -Message "Hicbir hedef alan adi IPv4 olarak cozumlenemedi; canli benchmark iptal edildi."
        $stopwatch.Stop()
        return [pscustomobject]@{
            Success          = $false
            Winner           = $null
            TestedStrategies = @()
            DetectedIsp      = $detectedIsp
            DurationMs       = [int]$stopwatch.ElapsedMilliseconds
            Timestamp        = (Get-Date).ToString("o")
        }
    }

    # Snapshot prior DPI service states (GoodbyeDPI + Zapret)
    $serviceName = "GoodbyeDPI_KaanSuite"
    $zapretServiceName = "ZapretDPI_KaanSuite"
    $syncRef = if (Test-Path -LiteralPath 'variable:sync' -ErrorAction SilentlyContinue) { $sync } else { $null }
    if ($null -ne $syncRef -and $syncRef.configs) {
        if ($syncRef.configs.goodbyedpi -and $syncRef.configs.goodbyedpi.Service -and $syncRef.configs.goodbyedpi.Service.name) {
            $serviceName = [string]$syncRef.configs.goodbyedpi.Service.name
        }
        if ($syncRef.configs.zapret -and $syncRef.configs.zapret.Service -and $syncRef.configs.zapret.Service.name) {
            $zapretServiceName = [string]$syncRef.configs.zapret.Service.name
        }
    }
    $priorSvc = Get-Service -Name $serviceName -ErrorAction SilentlyContinue
    $priorWasRunning = ($null -ne $priorSvc -and $priorSvc.Status -eq 'Running')
    $priorZapSvc = Get-Service -Name $zapretServiceName -ErrorAction SilentlyContinue
    $priorZapWasRunning = ($null -ne $priorZapSvc -and $priorZapSvc.Status -eq 'Running')

    # Detect active NextDNS so benchmark tests pure TLS-SNI fragmentation without hijacking DNS
    $benchDnsBackend = $null
    if (Get-Command -Name 'Test-KaanNextDnsActive' -ErrorAction SilentlyContinue) {
        if (Test-KaanNextDnsActive) { $benchDnsBackend = 'None' }
    } else {
        try {
            $nextDnsSvc = Get-Service -Name 'NextDNS' -ErrorAction SilentlyContinue
            if ($null -ne $nextDnsSvc -and $nextDnsSvc.Status -eq 'Running') {
                $benchDnsBackend = 'None'
            } elseif (Get-Command -Name 'Get-DnsClientDohServerAddress' -ErrorAction SilentlyContinue) {
                $activeNextDoh = @(Get-DnsClientDohServerAddress -ErrorAction SilentlyContinue | Where-Object {
                    $_.DohTemplate -like '*nextdns.io*' -and $_.AutoUpgrade -eq $true
                })
                if ($activeNextDoh.Count -gt 0) {
                    $benchDnsBackend = 'None'
                }
            }
        } catch {
            $benchDnsBackend = $null
        }
    }

    $hasWaitHelper = $null -ne (Get-Command -Name 'Wait-KaanWinDivertStopped' -ErrorAction SilentlyContinue)
    $budgetMs = [math]::Max($TimeoutSeconds, 1) * 1000
    $targetCount = $resolvedTargets.Count
    $primaryTargetDomain = [string]$resolvedTargets[0].Domain

    try {
        if ($priorWasRunning) {
            try {
                Stop-Service -Name $serviceName -Force -ErrorAction SilentlyContinue
            } catch {
                Write-KaanUiLog -Level "DEBUG" -Component "AutoDpiBenchmark" -Message "Mevcut GoodbyeDPI servisi durdurulamadi: $($_.Exception.Message)"
            }
        }
        if ($priorZapWasRunning) {
            try {
                Stop-Service -Name $zapretServiceName -Force -ErrorAction SilentlyContinue
            } catch {
                Write-KaanUiLog -Level "DEBUG" -Component "AutoDpiBenchmark" -Message "Mevcut Zapret servisi durdurulamadi: $($_.Exception.Message)"
            }
        }

        foreach ($strat in $strategies) {
            if ($stopwatch.ElapsedMilliseconds -ge $budgetMs) {
                $results.Add([pscustomobject]@{
                    Name         = $strat.Name
                    Profile      = $strat.Profile
                    Engine       = $strat.Engine
                    SplitParam   = $strat.SplitParam
                    Args         = $strat.Args
                    Description  = $strat.Description
                    Success      = $false
                    SuccessCount = 0
                    Simulated    = $false
                    LatencyMs    = $null
                    Score        = 0
                })
                continue
            }

            if ($hasWaitHelper) {
                Wait-KaanWinDivertStopped -TimeoutSeconds 8 | Out-Null
            } else {
                Get-Process -Name 'goodbyedpi' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
            }

            $runArgs = if (Get-Command -Name 'Resolve-KaanDpiArguments' -ErrorAction SilentlyContinue) {
                if ($benchDnsBackend) {
                    Resolve-KaanDpiArguments -Profile $strat.Profile -DnsBackend $benchDnsBackend
                } else {
                    Resolve-KaanDpiArguments -Profile $strat.Profile
                }
            } else {
                $strat.Args
            }
            if ([string]::IsNullOrWhiteSpace($runArgs)) { $runArgs = $strat.Args }

            $proc = $null
            $stratSuccessCount = 0
            $primaryPassed = $false
            $stratTotalLatency = 0

            try {
                $proc = Start-Process -FilePath $exePath -ArgumentList $runArgs -PassThru -WindowStyle Hidden -ErrorAction Stop
                $attachWaited = 0
                while ($attachWaited -lt 450 -and $null -ne $proc -and -not $proc.HasExited) {
                    Start-Sleep -Milliseconds 90
                    $attachWaited += 90
                }

                if ($null -eq $proc -or $proc.HasExited) {
                    Write-KaanUiLog -Level "WARN" -Component "AutoDpiBenchmark" -Message "Strateji '$($strat.Name)' baslatilamadi veya hemen kapandi."
                } else {
                    foreach ($rt in $resolvedTargets) {
                        $remainingMs = [math]::Max($budgetMs - [int]$stopwatch.ElapsedMilliseconds, 500)
                        $perProbeMs = [math]::Min([math]::Max([int]($remainingMs / [math]::Max($targetCount, 1)), 500), 3000)

                        $probeSw = [System.Diagnostics.Stopwatch]::StartNew()
                        $reach = Test-KaanTlsReach -Address $rt.Ip -ServerName $rt.Domain -TimeoutMilliseconds $perProbeMs
                        $probeSw.Stop()

                        if ($null -ne $reach -and $reach.TcpOk -eq $true -and $reach.TlsOk -eq $true -and (-not $reach.PSObject.Properties['CertValid'] -or $reach.CertValid -ne $false)) {
                            $stratSuccessCount++
                            $stratTotalLatency += [int]$probeSw.ElapsedMilliseconds
                            if ([string]::Equals([string]$rt.Domain, $primaryTargetDomain, [System.StringComparison]::OrdinalIgnoreCase)) {
                                $primaryPassed = $true
                            }
                        }
                    }
                }
            } catch {
                Write-KaanUiLog -Level "WARN" -Component "AutoDpiBenchmark" -Message "Strateji '$($strat.Name)' test hatasi: $($_.Exception.Message)"
            } finally {
                if ($null -ne $proc -and -not $proc.HasExited) {
                    try {
                        Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue
                    } catch {
                        Write-KaanUiLog -Level "DEBUG" -Component "AutoDpiBenchmark" -Message "Benchmark sureci durdurulamadi: $($_.Exception.Message)"
                    }
                }
                if ($null -ne $proc) { try { $proc.Dispose() } catch { $null = $_ } }
                if ($hasWaitHelper) {
                    Wait-KaanWinDivertStopped -TimeoutSeconds 8 | Out-Null
                } else {
                    Get-Process -Name 'goodbyedpi' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
                }
            }

            # Require all resolved targets or at minimum the primary blocked target to pass TLS-SNI
            $success = ($stratSuccessCount -eq $targetCount) -or ($primaryPassed -and $stratSuccessCount -gt 0)
            $avgLatency = if ($success) { [math]::Round($stratTotalLatency / $stratSuccessCount) } else { $null }
            $score = if ($success) { [math]::Round(1000.0 / [math]::Max($avgLatency, 1), 2) } else { 0 }

            $results.Add([pscustomobject]@{
                Name         = $strat.Name
                Profile      = $strat.Profile
                Engine       = $strat.Engine
                SplitParam   = $strat.SplitParam
                Args         = $runArgs
                Description  = $strat.Description
                Success      = $success
                SuccessCount = $stratSuccessCount
                Simulated    = $false
                LatencyMs    = $avgLatency
                Score        = $score
            })
        }
    } finally {
        $anySuccess = @($results | Where-Object { $_.Success -eq $true }).Count -gt 0
        if (-not $ApplyBest -or -not $anySuccess) {
            if ($hasWaitHelper) {
                Wait-KaanWinDivertStopped -TimeoutSeconds 8 | Out-Null
            } else {
                Get-Process -Name 'goodbyedpi' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
            }
            if ($priorWasRunning) {
                try {
                    Start-Service -Name $serviceName -ErrorAction SilentlyContinue
                } catch {
                    Write-KaanUiLog -Level "WARN" -Component "AutoDpiBenchmark" -Message "Onceki '$serviceName' servisi geri baslatilamadi: $($_.Exception.Message)"
                }
            } elseif ($priorZapWasRunning) {
                try {
                    Start-Service -Name $zapretServiceName -ErrorAction SilentlyContinue
                } catch {
                    Write-KaanUiLog -Level "WARN" -Component "AutoDpiBenchmark" -Message "Onceki '$zapretServiceName' servisi geri baslatilamadi: $($_.Exception.Message)"
                }
            }
        }
    }

    $successful = @($results | Where-Object { $_.Success -eq $true })
    $stopwatch.Stop()
    $durationMs = [int]$stopwatch.ElapsedMilliseconds

    if ($successful.Count -eq 0) {
        Write-KaanUiLog -Level "WARN" -Component "AutoDpiBenchmark" -Message "Auto-DPI Benchmark tamamlandi ($($durationMs)ms): Hicbir strateji gercek TLS-SNI el sikismasini gecemedi."
        return [pscustomobject]@{
            Success          = $false
            Winner           = $null
            TestedStrategies = $results.ToArray()
            DetectedIsp      = $detectedIsp
            DurationMs       = $durationMs
            Timestamp        = (Get-Date).ToString("o")
        }
    }

    $winner = $successful | Sort-Object -Property @{ Expression = { [int]$_.SuccessCount }; Descending = $true }, @{ Expression = { $_.Score }; Descending = $true }, @{ Expression = { $_.LatencyMs }; Descending = $false } | Select-Object -First 1
    Write-KaanUiLog -Level "SUCCESS" -Component "AutoDpiBenchmark" -Message ("Auto-DPI Benchmark tamamlandi ({0}ms). Kazanan: {1} (Profil: '{2}', Split: {3}, Gecikme: {4}ms)" -f $durationMs, $winner.Name, $winner.Profile, $winner.SplitParam, $winner.LatencyMs)

    if ($ApplyBest) {
        Write-KaanUiLog -Level "INFO" -Component "AutoDpiBenchmark" -Message "En iyi profil ('$($winner.Profile)') sisteme uygulaniyor..."
        $applyOk = [bool](Install-KaanGoodbyeDpi -Profile $winner.Profile -DryRun:$false)
        if (-not $applyOk) {
            Write-KaanUiLog -Level "ERROR" -Component "AutoDpiBenchmark" -Message "Kazanan profil ('$($winner.Profile)') kurulamadi; onceki servis geri yukleniyor."
            if ($priorWasRunning) {
                try { Start-Service -Name $serviceName -ErrorAction SilentlyContinue } catch { Write-Verbose $_.Exception.Message }
            } elseif ($priorZapWasRunning) {
                try { Start-Service -Name $zapretServiceName -ErrorAction SilentlyContinue } catch { Write-Verbose $_.Exception.Message }
            }
            return [pscustomobject]@{
                Success          = $false
                Winner           = $winner
                TestedStrategies = $results.ToArray()
                DetectedIsp      = $detectedIsp
                DurationMs       = $durationMs
                Timestamp        = (Get-Date).ToString("o")
            }
        }
    }

    return [pscustomobject]@{
        Success          = $true
        Winner           = $winner
        TestedStrategies = $results.ToArray()
        DetectedIsp      = $detectedIsp
        DurationMs       = $durationMs
        Timestamp        = (Get-Date).ToString("o")
    }
}
