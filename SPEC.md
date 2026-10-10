# SPEC.md

Project contract for WinUtil — what the project is, how it's built, and how it runs. Written for anyone, human or AI, who needs to understand the project itself.

`AGENTS.md` in the repository root points here for these facts, and separately covers how an agent should behave while working in this repo. This file does not change based on who's reading it.

## Project Context

WinUtil is a Windows PowerShell utility with a WPF interface. The repository is maintained as modular source, but the distributed artifact is one compiled PowerShell script.

### Stack

- Language: Windows PowerShell / PowerShell.
- UI: WPF via `xaml/inputXML.xaml`.
- Configuration: JSON files under `config/`.
- Tests: Pester tests under `pester/`.
- Lint: PowerShell Script Analyzer with settings in `lint/PSScriptAnalyser.ps1`.
- Release artifact: generated `output\KaanUtil.ps1` (git-ignored build output).

### Repository Layout

- `Compile.ps1`: build script that creates `output\KaanUtil.ps1`.
- `scripts/start.ps1`: startup/bootstrap segment used at the beginning of the compiled script.
- `scripts/main.ps1`: main entrypoint appended at the end of the compiled script.
- `functions/public/`: public/UI-facing PowerShell functions.
- `functions/private/`: internal helper PowerShell functions.
- `config/`: JSON configuration consumed at compile time and embedded into `$sync.configs`.
- `xaml/inputXML.xaml`: WPF UI markup embedded into the compiled script.
- `tools/autounattend.xml`: unattended setup XML embedded for Windows ISO workflows.
- `tools/DriverManager.ps1`: standalone driver scan and repair tool (Windows Update Agent API and the local `Drivers/` store); embedded in the compiled script as base64 in `$sync.KaanEmbeddedScripts` (see Build Model).
- `assets/KaanProfile.ps1`: PowerShell profile helper; embedded in the compiled script the same way as `tools/DriverManager.ps1`.
- `scripts/driverguncelle.ps1`: portable one-step driver repair that wraps DriverManager; dot-sourcing it defines `driverguncelle` and `Register-KaanDriverCommand` for the PowerShell profile. Not compiled.
- `Drivers/`: local driver store (`Chipset`, `GPU`, `Network`, `Audio`, `Storage`, `Other`). Only its README and empty folders are tracked; packages stay local.
- `pester/`: Pester tests for config and function checks.
- `lint/PSScriptAnalyser.ps1`: PowerShell Script Analyzer settings.
- `output/`: build output. `output\KaanUtil.ps1` is the generated, git-ignored artifact; `output\release-checksums.txt` (SHA-256 of it, written by release builds) is the only tracked file. A root `winutil.ps1` is a stale artifact of the old compiler: git-ignored and not scanned as source by `Test-KaanIntegrity.ps1`.

## Goals

- Provide a single-script Windows utility that can be launched from PowerShell.
- Keep development modular enough for contributors to work on functions, config, UI and tooling independently.
- Make install, tweak, feature, repair, update, and ISO workflows discoverable from the WPF UI.
- Keep common lists and options declarative in JSON config where possible.
- Preserve a repeatable compile process so local builds and GitHub Actions builds produce the distributable script from the same inputs.

## Non-Goals

- `output\KaanUtil.ps1` is not hand-maintained.
- The project is not structured as a PowerShell module at runtime.
- The GUI is not a separate packaged desktop application in this repository's normal release path.
- Generated files should not be reviewed as source changes.

## Build Model

`Compile.ps1` combines the repository sources into `output\KaanUtil.ps1` (UTF-8 with BOM, CRLF line endings). Every input is read as UTF-8 relative to `Compile.ps1`, file lists are sorted ordinally, and nothing is written unless every required input exists, every embedded JSON file parses and the compiled result itself parses. The output holds, in this order:

1. A `# KaanCompileInputs: functions=N;config=N;locales=N` stamp line, which `Start-KaanUtil.ps1` compares with the source tree.
2. `scripts/start.ps1`, with `#{replaceme}` replaced by the `yy.MM.dd` build date and `#{islocalcompile}` by `true` (`false` when `GITHUB_ACTIONS` is `true`).
3. Every file under `functions/`, recursively.
4. Each `config/*.json` file as a single-quoted here-string of its raw text piped through `ConvertFrom-Json` into `$sync.configs.<file name>`. JSON is embedded exactly as written; `scripts/main.ps1` adds the `WPFInstall` prefix to the `config/applications.json` keys at startup.
5. Each `config/locales/*.json` file, added the same way as a property of the `$sync.configs.locales` object.
6. `assets/offline/manifest.json` (optional) as `$sync.KaanOfflineManifest`.
7. `$sync.KaanEmbeddedScripts = @{}`, then `tools/DriverManager.ps1` and `assets/KaanProfile.ps1` (each must parse; a missing file only warns) as the Base64 of the file's raw bytes: `$sync.KaanEmbeddedScripts['DriverManager.ps1']` and `$sync.KaanEmbeddedScripts['KaanProfile.ps1']`. `Resolve-KaanBundledScript` decodes them at run time when the source files are not beside the script.
8. `xaml/inputXML.xaml` as the here-string `$inputXML`.
9. `tools/autounattend.xml` (optional) as the here-string `$WinUtilAutounattendXml`.
10. `scripts/main.ps1`.

`-Release`, and any GitHub Actions run, also write `output\release-checksums.txt` (SHA-256 of `KaanUtil.ps1`).

Because the final script is concatenated, code cannot rely on runtime module imports or source-relative dot-sourcing unless the compiled script will also contain the required code/data.

## Runtime Model

- WinUtil runs in PowerShell on Windows and uses WPF for the UI.
- Shared mutable state is stored in `$sync`, including configs, UI element references, runspace state, selections, and progress.
- Long-running operations use runspaces or existing async patterns so the UI remains responsive.
- UI updates from background work are dispatched back to the WPF UI thread.
- Declarative features such as apps, tweaks, presets, DNS providers, and navigation stay in `config/*.json` unless code is required.

## UI And Event Contract

- UI layout lives in `xaml/inputXML.xaml`.
- Named WPF controls are discovered and stored in `$sync`.
- Button/action wiring follows a naming convention: an element named like `WPFThingButton` maps to a function named like `Invoke-WPFThingButton`.

## Configuration Contract

- Config files must remain valid JSON and compile cleanly through `ConvertFrom-Json`.
- `config/applications.json` defines installable applications; each entry includes the fields expected by tests and UI code, such as package manager IDs, category, display content, description, and link.
- `config/tweaks.json` defines Windows tweaks; registry and service changes include original values or original states when applicable so undo workflows can restore user systems.
- Preset and navigation files reference valid config keys. Renaming a config key requires updating all presets, UI references and code paths together.

## Safety Requirements

- Registry, service, package manager, Windows Update, AppX removal, and ISO operations affect the host system and are treated as high-risk.
- Tweak changes include undo metadata when the schema supports it, so changes stay reversible.
- ISO workflows never modify the user's original ISO file; they work on copied/mounted content.

## Testing And CI

- `.\Compile.ps1` verifies the compiler can generate `output\KaanUtil.ps1`.
- `.\Compile.ps1 -Run` compiles and launches the generated utility for manual GUI verification.
- Pester 5.8.0 runs the suite under `pester/*.Tests.ps1`. GitHub Actions (`unittests.yaml`) installs Pester 5.8.0 fresh and runs with `-CI`, which produces `testResults.xml` and exits non-zero on failure.
- GitHub Actions also runs PowerShell Script Analyzer with `lint/PSScriptAnalyser.ps1` on every push, and `build.yml` runs `Test-KaanIntegrity.ps1`, the compile, AST and XAML-load checks on every push and pull request. `ci-release.yml` publishes a `v*` tag only after the Pester suite passes.
- The generated `output\KaanUtil.ps1` appears locally after compile. It remains ignored build output (see root `.gitignore`) and must not be committed; only `output\release-checksums.txt` is tracked.

## Release Artifact

GitHub Actions is responsible for producing the release `output\KaanUtil.ps1` and `output\release-checksums.txt` from repository sources. A release is considered valid only if the generated script came from the compile process, not from direct manual edits to `output\KaanUtil.ps1`.
