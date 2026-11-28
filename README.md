# Yova Flash

Yova Flash is a macOS AppKit app derived from the `nearby-recovery-eacs` source and the REA analysis of `HertzRecoveryModeEraser.pkg`. It targets the same Nearby Recovery EACS flow, but uses the name **Yova Flash** and an orange / white / black UI.

## No authorization check

This build intentionally has **no UUID allowlist and no server authorization check**. Any valid BLE UUID you enter or select can proceed to the guarded erase flow after you complete the on-screen confirmations.

Use it only on a device you own or are authorized to manage and whose data loss you accept.

## What it still requires

- Scan or paste a valid BLE UUID; nothing is auto-selected.
- Two explicit confirmations, including typing `ERASE` exactly.
- The 6-digit code displayed on the target device.
- Strict BasicConfig: `NeRDIntentRecoveryMenu`, protocol `2`, Messaging `YES`, OOB Messaging `YES`, EACS `NO`.
- Successful local event registration before sending anything.
- Exactly one `osrEventID` / `NeRDCommandEACS` message.

There is no retry, no fallback, no `NeRDCommandRecover`, no firmware download, and no Activation Lock bypass.

## UI colors

- Background: black
- Text and table values: white
- Accents, borders, selected UUID, and primary Erase button: orange

## Build

Requires macOS 12+, Xcode Command Line Tools, and a SetupKit version that exposes the audited selectors.

```sh
cd YovaFlashApp
make
make check
```

`make check` runs offline parser/config/command-guard tests and a SetupKit metadata check. It does not initialize Bluetooth, connect to a device, or send a command.

The Windows host used to create this repository cannot compile AppKit/CoreBluetooth or load a macOS Mach-O in REA deeply; build and test on macOS.

## Build from Windows (GitHub Actions)

You do not need a Mac. `.github/workflows/build.yml` builds on a GitHub-hosted macOS runner and uploads `YovaFlash.pkg` as an artifact.

**One command from PowerShell:**

```powershell
cd YovaFlashApp
.\build-pkg.ps1
```

That script installs the GitHub CLI if needed, logs you in (browser), creates the repo, commits and pushes, starts the workflow, waits for it, and downloads the result to `artifacts\YovaFlash.pkg`. Use `-Private` for a private repo or `-RepoName my-yova-flash` to change the name:

```powershell
.\build-pkg.ps1 -RepoName my-yova-flash -Private
```

**Manual route:**

1. Create a GitHub repository and push this folder to it.
2. Open the **Actions** tab, select **Build Yova Flash macOS package**, and click **Run workflow**.
3. When the run finishes, download **YovaFlash-macos** from the run page. It contains `YovaFlash.app` and `YovaFlash.pkg`.

Standard macOS runners are free on public repositories. On a private repository macOS minutes are charged against the included monthly compute allowance, so a couple of builds are usually covered.

Pushing a `v*` tag also attaches the `.pkg` to a GitHub Release automatically.

## Run and package

```sh
open build/YovaFlash.app
make package
```

`make package` ad-hoc signs the app and produces:

```text
build/YovaFlash.pkg
```

Install location is `/Applications`.

## Source map

| File | Purpose |
| --- | --- |
| `src/main.m` | Offline switches plus AppKit startup. |
| `src/HREAppDelegate.m` | Yova Flash menu and window lifecycle. |
| `src/HREGuiController.m` | Orange/white/black UI, scan list, UUID field, confirmations, pairing prompt. |
| `src/HREScanner.m` | Observation-only CoreBluetooth discovery. |
| `src/HRESetupSession.m` | Guarded SetupKit subclass; one EACS command only. |
| `src/HREOfflineChecks.m` | BLE parser, config/command guards, SetupKit metadata check, self-tests. |
| `docs/REA_FINDINGS.md` | Evidence from the shipped `.pkg` and differences in this clone. |

## Limitations

- Private SetupKit APIs are undocumented. `--check` verifies selector presence, not ABI or behavior.
- `NeRDStateEACSSuccess` only means the marking step was acknowledged. Verify the erase and OS version after reboot.
- A timeout or disconnect means the outcome is uncertain. Do not immediately retry.
- No authorization gate means mistakes are not blocked by a UUID list. Confirm the target device screen before continuing.
