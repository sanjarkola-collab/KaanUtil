#===========================================================================
# Tests - Remove-KaanRegistryValueLiteral (one value, its name taken literally)
#===========================================================================
# Works on a throwaway key under HKCU\Software that AfterEach deletes.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\private\Remove-KaanRegistryValueLiteral.ps1")
}

Describe "Remove-KaanRegistryValueLiteral" {
    BeforeEach {
        $script:subKey = "Software\KaanUtilPester-$([guid]::NewGuid().ToString('N'))"
        $script:keyPath = "HKCU:\$script:subKey"
        $key = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey($script:subKey)
        $key.SetValue('*', '*')
        $key.SetValue('Other', 'kept')
        $key.Dispose()
    }

    AfterEach {
        [Microsoft.Win32.Registry]::CurrentUser.DeleteSubKeyTree($script:subKey, $false)
    }

    It "removes the value named '*' and leaves every other value of the key" {
        Remove-KaanRegistryValueLiteral -Path $script:keyPath -Name '*'

        $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($script:subKey)
        try {
            @($key.GetValueNames()) | Should -Be @('Other')
        } finally {
            $key.Dispose()
        }
    }

    It "treats a value or key that is already gone as removed" {
        { Remove-KaanRegistryValueLiteral -Path $script:keyPath -Name 'Missing' } | Should -Not -Throw
        { Remove-KaanRegistryValueLiteral -Path "$script:keyPath\NoSuchKey" -Name '*' } | Should -Not -Throw
    }

    It "refuses a path outside HKLM and HKCU" {
        { Remove-KaanRegistryValueLiteral -Path 'C:\Windows' -Name '*' } | Should -Throw
    }
}
