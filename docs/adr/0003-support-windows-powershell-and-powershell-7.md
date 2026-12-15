# 3. Support Windows PowerShell 5.1 and PowerShell 7

- **Status:** Accepted
- **Date:** 2026-10-31 (manifest corrected 2026-12-15)
- **Recorded:** 2026-12-15, retrospectively

> **Reconstructed.** The context and reasons below are inferred from the code, comments and git history, not written down when the decision was made. Correct anything that doesn't match why it was actually decided.

## Context

People who name Azure resources run PowerShell in many places: Windows PowerShell 5.1, which is still the default shell on Windows and Windows Server, PowerShell 7 on Windows, Linux and macOS, Azure Cloud Shell, and CI agents. A naming module is most useful if a whole team can rely on it wherever their scripts run.

## Decision

The module supports Windows PowerShell 5.1 and PowerShell 7 on Windows, Linux and macOS. The Build workflow has tested this since 2026-10-31: one job runs the tests in Windows PowerShell, and a matrix runs them in PowerShell 7 on Windows, Ubuntu and macOS.

The manifest said `PowerShellVersion = '5.0'` until 2026-12-15, a version CI never tested. It now says `'5.1'` and declares `CompatiblePSEditions = @('Desktop', 'Core')`.

## Consequences

- The module's code can't use PowerShell 7-only features, such as the ternary and null-coalescing operators, `ForEach-Object -Parallel`, or newer parameters like `ConvertFrom-Json -AsHashtable`.
- Every change is tested on four platform and edition combinations, which makes CI slower.
- Differences between the editions, such as JSON parsing and file encoding defaults, have to be handled in the code.
