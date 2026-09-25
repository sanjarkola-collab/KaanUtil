function Update-KaanUiDispatch {
    <#
    .SYNOPSIS
        Arka plan runspace'inden WPF kontrollerini UI ipliginde gunceller.
    .DESCRIPTION
        UI ipligindeyken blok yerinde calisir. Degilse Invoke-WPFUIThread -Async ile gonderilir:
        govde METIN olarak UI runspace'ine gecer ve orada yeniden derlenir, yani her zaman UI
        ipliginde ve UI oturumunun komutlariyla calisir.

        Onceki surum blogu [Action] delegate'i olarak Dispatcher.BeginInvoke'a veriyordu.
        PowerShell boyle bir delegate'i blogun bagli oldugu runspace'te calistirir; olculdugunde
        gonderilerin yarisi UI ipligi disinda calisti ve WPF erisimi "baska bir is parcacigina
        ait" hatasiyla dustu. Hic baslatilmayan ayri bir kuyruk pompasi da (Start-KaanUiDispatch
        Pump) artik yok.

        Blogun ihtiyac duydugu degerler -Parameters ile gelir (tercih edilen yol; blok bir param
        blogu bildirir). Mevcut cagiranlarin kullandigi .GetNewClosure() bloklari da calisir:
        kapanisin kopyaladigi degiskenler burada okunur, parametre olarak tasinir ve govde
        calismadan once UI tarafinda yeniden tanimlanir. Komut arama boylece kopyalanmis bir
        kapsama degil UI runspace'ine baglanir.
    .PARAMETER Action
        UI ipliginde calisacak blok.
    .PARAMETER Parameters
        Bloga adla gecen degerler.
    #>
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [scriptblock]$Action,

        [hashtable]$Parameters = @{}
    )

    if ($null -eq $sync -or -not (Test-WinUtilUIAlive)) { return }

    if ($sync.Form.Dispatcher.CheckAccess()) {
        & $Action @Parameters
        return
    }

    # GetNewClosure() kopyalari blogun dinamik modulunun kapsamindadir. Otomatik ve sabit
    # degiskenler UI tarafinda yeniden tanimlanamaz ya da orada kendi anlamlarini tasir.
    # (Olculdu: kopyada 'null' secenegi None olarak gelir, bu yuzden adiyla atlanir.)
    $captured = @{}
    if ($null -ne $Action.Module) {
        $automatic = [System.Collections.Generic.HashSet[string]]::new([string[]]@(
            'null', 'true', 'false', '?', '^', '$',
            '_', 'PSItem', 'args', 'input', 'this', 'foreach', 'switch', 'Matches', 'sync',
            'MyInvocation', 'PSBoundParameters', 'PSCmdlet', 'PSCommandPath', 'PSScriptRoot',
            'PSDefaultParameterValues', 'Error', 'StackTrace', 'LASTEXITCODE', 'ExecutionContext',
            'Host', 'PID', 'PWD', 'HOME', 'ShellId', 'PSHOME', 'PSVersionTable', 'PSCulture',
            'PSUICulture', 'PSEdition', 'NestedPromptLevel', 'ConsoleFileName', 'Event',
            'EventArgs', 'EventSubscriber', 'Sender', 'SourceArgs', 'SourceEventArgs'
        ), [System.StringComparer]::OrdinalIgnoreCase)
        foreach ($variable in @(& $Action.Module { Get-Variable -Scope Script })) {
            if ($automatic.Contains($variable.Name) -or $variable.Name -like 'Maximum*Count') { continue }
            $readOnly = [System.Management.Automation.ScopedItemOptions]::ReadOnly -bor [System.Management.Automation.ScopedItemOptions]::Constant
            if (($variable.Options -band $readOnly) -ne 0) { continue }
            $captured[$variable.Name] = $variable.Value
        }
    }

    Invoke-WPFUIThread -Async -Parameters @{
        KaanUiBody = $Action.ToString()
        KaanUiCaptured = $captured
        KaanUiArguments = $Parameters
    } -ScriptBlock {
        param($KaanUiBody, $KaanUiCaptured, $KaanUiArguments)

        $kaanUiWork = [scriptblock]::Create($KaanUiBody)
        foreach ($kaanUiEntry in $KaanUiCaptured.GetEnumerator()) {
            Set-Variable -Name $kaanUiEntry.Key -Value $kaanUiEntry.Value -ErrorAction SilentlyContinue
        }
        # Nokta ile calistirilir: yukarida tanimlanan degiskenler govdenin kapsaminda gorunur
        if ($KaanUiArguments -and $KaanUiArguments.Count -gt 0) {
            . $kaanUiWork @KaanUiArguments
        } else {
            . $kaanUiWork
        }
    }
}
