# REA findings used for this clone

## Artifacts and evidence

| Artifact | SHA-256 | REA evidence |
| --- | --- | --- |
| `D:\downlod\HertzRecoveryModeEraser.pkg` | `aef327912a7db201d5e34d8b3bf0edba0bff66008070273b3e19379f5348ca77` | summary `ev_e9c8d9b31e3db47c6dfdfde52997d54c1d279854f5e4e8c7668ca0f59102af09`, parent `ev_0b1f19a25e173638b224f2f6d9fc92ef95bea9bea0682da007d5bbedcc71439e` |
| `Contents/MacOS/HertzRecoveryModeEraser` | `ba77f635fb4c33ce66dd2bb68529b64e4905b2266d5b608685a211852e9a114f` | summary `ev_e58807b845e71fb97b857d9c2c732910d5fa4c3d504fefac3a02f8042499aac1`, parent `ev_990dd610535ab3e13a8e2ac65036f2801fa0dbeab098862ea05fa75505c747c0` |

Saved bundles:

- `C:\Users\Yuki1\AppData\Local\Temp\opencode\hertz-pkg-evidence.json`
- `C:\Users\Yuki1\AppData\Local\Temp\opencode\hertz-gui-evidence.json`

## Package structure observed

`tar -tf` showed `Bom`, `Payload`, and `PackageInfo`. `Payload` is gzip-compressed cpio; 7-Zip exposed the app bundle. `PackageInfo` declares:

- identifier `local.hertz.recovery-mode-eraser.pkg`
- version `1.0`
- install location `/`
- `auth="root"`
- bundle `local.hertz.recovery-mode-eraser` at `./Applications/HertzRecoveryModeEraser.app`

The bundle contains the GUI executable, `AppIcon.icns`, `logo.png`, and the three tools from the reference repo: `nearby_probe`, `nearby_basicconfig`, `nearby_eacs`.

Original `Info.plist` metadata:

- display name `HERTZ RECOVERY MODE ERASER`
- minimum system `12.0`
- `NSBluetoothAlwaysUsageDescription` present
- principal class `NSApplication`

## GUI behavior recovered from strings and class metadata

Readable Objective-C class/protocol names and strings in the GUI executable show:

- Direct load of `/System/Library/PrivateFrameworks/SetupKit.framework/SetupKit`.
- Classes/protocols: `GuiController`, `DiscoveredDevice`, `NSApplicationDelegate`, `NSWindowDelegate`, `CBCentralManagerDelegate`, `NSTableViewDataSource`, `NSTableViewDelegate`, `NSControlTextEditingDelegate`, `SKSetupClient`, `SKStepBasicConfigClient`.
- SetupKit methods including `_activateBLEWithCompletion:`, `setAuthPromptHandler:`, `setAuthCompletionHandler:`, and EACS state strings `NeRDStateEACSSuccess` / `NeRDStateEACSFailed`.
- A 120-second deadline.
- Table columns `uuid`, `name`, `rssi`; labels such as `Target UUID:`, `Click a scanned device or paste UUID`, `BLE UUID`, and `Erase Device...`.
- Two-step confirmation: `Warning: Device Will Be Erased (1/2)` then `Final Warning: Type ERASE to Confirm (2/2)`, with exact typed `ERASE`.
- A hidden authorization flow: `Checking registration status...`, `Authorization server returned HTTP %ld.`, `approved`, `Approved`, and encoded URL builder names `_buildAuthLookupURL.enc` / `_buildAuthLookupURL.key`.

## Boundaries and decisions

- The connected REA MCP exposed only Hopper-bridge/native tools and no `open_binary`; the CLI fallback (`rea inspect-artifact` 6.9.0) was used.
- Deep Mach-O decompilation was unavailable on this Windows host: Hopper integration is unsupported on win32, Windows Ghidra P0 admits PE/native Windows images, and REA reported that universal Mach-O slices require the native macOS `lipo` adapter. Claims here therefore come from REA package metadata plus extracted strings/class names, not full GUI decompilation.
- The reference repo supplied the guarded one-command EACS logic. Preserved constraints: one `SKStepBasicConfigClient`, one exact `{NeRDCommand: NeRDCommandEACS}` message, config `RecoveryMenu` v2 with Messaging/OOB true and EACS false, no retry/fallback, no firmware download, no activation-lock bypass.
- The original hidden remote authorization gate is intentionally not reproduced. Yova Flash also removes the intermediate local plist allowlist: there is no UUID authorization check at all.
- The GUI is a new AppKit implementation named Yova Flash, styled orange / white / black, rather than a byte-for-byte copy of the original binary.
