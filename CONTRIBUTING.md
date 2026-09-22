# Contributing to KaanUtil

Thank you for contributing to KaanUtil! Our mission is to provide the world's most reliable, scientifically verified, and non-destructive Windows optimization and security suite.

---

## 🏛️ Core Principles

1. **Zero-Placebo Policy ([`docs/PLACEBO.md`](docs/PLACEBO.md)):**
   - Every registry tweak or kernel modification proposed must be verified via WinDbg symbols, Microsoft Docs, or ETW / xperf traces.
   - Tweaks that lack empirical proof or degrade throughput will be rejected.
2. **100% Rollback Guarantee:**
   - Every modification MUST have an exact, clean inverse rollback routine (`$Undo` or `__ABSENT__`).
3. **Zero-Disk In-Memory Architecture:**
   - External diagnostic tools and security modules must support in-memory execution (`Import-KaanInMemoryModule`) without cluttering user disks.
4. **AST Integrity Gate:**
   - All PowerShell files, JSON configs, and XAML views must pass `.\Test-KaanIntegrity.ps1` with **0 errors**.

---

## 🧪 Testing Your Changes Locally

Before submitting a Pull Request, run the complete local test gate:

```powershell
.\Test-KaanIntegrity.ps1               # Must pass with 0 errors
.\tools\Audit-KaanPlacebo.ps1           # Must report 0 placebo
.\tools\Audit-KaanAdversarialChaos.ps1 # Must pass with 0 errors
.\Compile.ps1                          # Must compile output/KaanUtil.ps1 successfully
```
