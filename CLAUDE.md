# KaanUtil Pro — Claude Architecture & Token Optimization Directives

## 1. High-F/P Token Efficiency & Prompt Cache Optimization
- **Prompt Cache Alignment**: All system instructions and project rules are positioned at the root prefix to trigger Claude's prompt caching (reducing latency by 80% and input token costs by 90%).
- **AST & Symbol First**: Never read large files into context blindly. Always use code intelligence tools (`semble`, `graft`, `symbra`, `codebase-memory-mcp`, or PowerShell AST) to locate exact declarations, signatures, and call chains.
- **Targeted Line-Sliced Reads**: Restrict file views to line ranges (under 200 lines).
- **Minimal Diffs & Zero Refactor Creep**: Touch only the exact lines required for the fix or feature. Never run global auto-formatters that pollute git diffs.
- **Context Compression**: When analyzing build logs or test outputs, filter out passing items and noise. Extract only the failing file, line, and root cause.
- **External Intelligence Routing**: For heavy text parsing or repetitive boilerplate drafting, leverage MCP tools (`freellmapi`, `cerebras`, `openrouter`) to preserve Claude Opus context tokens.

---

## 2. KaanUtil Invariants & System Safety Rules
- **Naming**: Every function name MUST contain `winutil`, `WPF`, `Kaan` or `SecureCore` (case-insensitive match on the name, not a required prefix; e.g. `WPFTweak...`, `Invoke-WinUtil...`, `Invoke-KaanLolbasShield`). `Get-KaanRunspaceFunctionEntry` selects background-runspace functions with exactly this pattern (`winutil|WPF|Kaan|SecureCore`), so a name that matches none of them is left out of any session state built from it.
- **Mandatory Undo**: Every system tweak MUST have a matching revert/undo mechanism (`WPFUndo...`). Never introduce one-way system modifications. Always store original registry values or service startup types.
- **Zero Command Injection**: Never build commands by string concatenation into `Invoke-Expression` (`iex`). Use typed argument arrays (`& $cmd @args`).
- **UI Dispatcher Safety**: Update WPF controls exclusively via `$syncHash.Dispatcher.Invoke` or `Invoke-WPFUIThread`. Never block the STA UI thread.
- **AST Verification**: Validate script syntax via `[System.Management.Automation.Language.Parser]::ParseInput` before completing any file modification.
- **Untracked Generated Artifacts**: Treat local `winutil.ps1` changes as disposable compile output. Never stage or commit `winutil.ps1`, `binary/`, or anything matching `.gitignore`. Edit source files in `functions/`, `xaml/`, `scripts/`.
- **Session Logging**: Keep WinUtil runtime logging in the existing timestamped `%LocalAppData%\winutil\logs\winutil_*.log` session file; do not create a separate root `winutil.log`.
- **UI & Job Decoupling**: Use `Test-WinUtilUIAlive` rather than manual `$sync.Form` checks. Long operations belong on `Start-WinUtilJob` and report with `Step-WinUtilJob`. Drain background interface work through `Start-WinUtilBackgroundQueue`.
- **Pester 5.8.0 Import**: Always ensure Pester 5.8.0 is imported (`Import-Module Pester -RequiredVersion 5.8.0`) before running tests so execution does not resolve to Windows inbox Pester 3.4.0.

---

## 3. Subagent Delegation Personas & Slash Commands
When executing complex workflows in Claude, assume the corresponding persona or invoke slash commands:
- `/kaanutil` — **KaanUtil Systems Engineer**: Lead Windows kernel tuning, low-latency gaming optimization, DPC latency elimination, and WPF GUI runspaces.
- `/critic` — **Adversarial Critic (Red-Team Auditor)**: Audits diffs for security injection, Dispatcher deadlocks, memory leaks, breaking preset changes, and scope creep.
- `/ast-scout` — **AST Scout**: Locates functions, variables, and call hierarchies via Semble, Graft, and Codebase Memory without reading entire files.
- `/compress` — **Context Compressor**: Token firewall that compresses huge outputs and traces into concise actionable tables.
- `/test-run` — **Sandbox Runner**: Automates compilation, integrity checks, and Pester tests.
- `/speculate` — **Speculative Drafter**: Drafts boilerplate templates and XAML layouts via fast/free models.
- `/skills` — **Skill Loader**: Accesses the 46 specialized domain skills located at `C:\Users\sence\.claude\skills\`.

---

## 4. Verification & Testing Workflow
Before declaring any task complete in KaanUtil:
1. **Syntax / AST Check**:
   ```powershell
   $errors = $null
   [System.Management.Automation.Language.Parser]::ParseInput((Get-Content -Raw $filePath), [ref]$null, [ref]$errors)
   if ($errors) { throw ($errors | Out-String) }
   ```
2. **Compilation**:
   ```powershell
   pwsh -NoProfile -File .\Compile.ps1
   ```
3. **Integrity Test**:
   ```powershell
   pwsh -NoProfile -File .\Test-KaanIntegrity.ps1
   ```
4. **Git Hygiene**:
   Verify with `git status --short` that only intended source files were touched and `winutil.ps1` remains untracked.
