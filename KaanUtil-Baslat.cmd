@echo off
rem ============================================================================
rem  KAANUTIL - MINIMAL BOOTSTRAPPER (ASCII, no BOM, CRLF)
rem  All argument parsing, shortcuts, help text, and elevation live in
rem  Start-KaanUtil.ps1 / scripts\start.ps1 (single source of truth).
rem ============================================================================
setlocal EnableExtensions DisableDelayedExpansion

set "SELF_CMD=%~f0"
set "LAUNCHER_DIR=%~dp0"
set "KAANUTIL_CALLER_CWD=%CD%"
set "PS1=%~dp0Start-KaanUtil.ps1"
set "PS1_FALLBACK=%~dp0output\KaanUtil.ps1"

set "KAANUTIL_ARG_COUNT=0"
:CAPTURE_ARG
if not "%~1"=="" goto :TAKE_ARG
if "%~2%~3%~4%~5%~6%~7%~8%~9"=="" goto :CAPTURE_DONE
echo   [HATA] Bos arguman kabul edilmez: bir arguman yalnizca tirnak cifti.
exit /b 4
:TAKE_ARG
set /a KAANUTIL_ARG_COUNT+=1
if %KAANUTIL_ARG_COUNT% GTR 64 (
    echo   [HATA] En fazla 64 komut satiri argumani kabul edilir.
    exit /b 4
)
set "KAANUTIL_ARG_%KAANUTIL_ARG_COUNT%=%~1"
shift
goto :CAPTURE_ARG
:CAPTURE_DONE

setlocal EnableDelayedExpansion
set "_DX=ok"
if not "!_DX!"=="ok" (
    echo   [HATA] Gecikmeli genisletme etkinlestirilemedi.
    exit /b 1
)
set "_DX="

set "SYS=%SystemRoot%\System32"
if exist "!SYS!\chcp.com" "!SYS!\chcp.com" 65001 >nul 2>&1

set "TARGET_PS1=!PS1!"
if not exist "!TARGET_PS1!" set "TARGET_PS1=!PS1_FALLBACK!"
if not exist "!TARGET_PS1!" (
    echo   [HATA] KaanUtil baslatici betigi bulunamadi: !PS1!
    if "!KAANUTIL_ARG_COUNT!"=="0" pause
    exit /b 1
)

set "PSEXE=!SYS!\WindowsPowerShell\v1.0\powershell.exe"
if not "!KAANUTIL_PS5!"=="1" (
    set "PWSH_CAND="
    if defined ProgramW6432 if exist "!ProgramW6432!\PowerShell\7\pwsh.exe" set "PWSH_CAND=!ProgramW6432!\PowerShell\7\pwsh.exe"
    if not defined PWSH_CAND if defined ProgramFiles if exist "!ProgramFiles!\PowerShell\7\pwsh.exe" set "PWSH_CAND=!ProgramFiles!\PowerShell\7\pwsh.exe"
    if not defined PWSH_CAND if defined LOCALAPPDATA if exist "!LOCALAPPDATA!\Microsoft\WindowsApps\pwsh.exe" (
        for /f "usebackq delims=" %%P in (`"!PSEXE!" -NoLogo -NoProfile -NonInteractive -Command "$pkg = Get-AppxPackage -Name 'Microsoft.PowerShell' -ErrorAction SilentlyContinue | Sort-Object Version -Descending | Select-Object -First 1; if ($pkg -and $pkg.InstallLocation) { $exe = Join-Path $pkg.InstallLocation 'pwsh.exe'; if (Test-Path -LiteralPath $exe -PathType Leaf) { $sig = Get-AuthenticodeSignature -LiteralPath $exe; if ($sig.Status -eq 'Valid' -and $sig.SignerCertificate -and $sig.SignerCertificate.Subject -match 'CN=Microsoft Corporation') { $exe } } }" 2^>nul`) do (
            if exist "%%P" set "PSEXE=%%P"
        )
    ) else if defined PWSH_CAND (
        for /f "usebackq delims=" %%S in (`"!PSEXE!" -NoLogo -NoProfile -NonInteractive -Command "$sig = Get-AuthenticodeSignature -LiteralPath $env:PWSH_CAND; if ($sig.Status -eq 'Valid' -and $sig.SignerCertificate -and $sig.SignerCertificate.Subject -match 'CN=Microsoft Corporation') { 'OK' }" 2^>nul`) do (
            if "%%S"=="OK" set "PSEXE=!PWSH_CAND!"
        )
    )
    set "PWSH_CAND="
)

if not exist "!PSEXE!" (
    echo   [HATA] PowerShell calistirilabilir dosyasi bulunamadi.
    exit /b 1
)

pushd "!LAUNCHER_DIR!" 2>nul || (
    echo   [HATA] Calisma dizini ayarlanamadi: !LAUNCHER_DIR!
    exit /b 1
)

if !KAANUTIL_ARG_COUNT! GTR 0 (
    set "KAANUTIL_FROM_CMD=1"
    "!PSEXE!" -NoLogo -NoProfile -ExecutionPolicy Bypass -STA -File "!TARGET_PS1!"
) else (
    "!PSEXE!" -NoLogo -NoProfile -ExecutionPolicy Bypass -STA -File "!TARGET_PS1!"
)
set "RC=!ERRORLEVEL!"
popd
exit /b !RC!
