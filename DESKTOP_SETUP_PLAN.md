# Plan: Run Easify (trinty-pos) as a Windows Desktop App

**Goal:** Get the app running natively on this PC for development/testing, without touching the
tablet (Android) target. UI, logic, and data stay 100% shared with the future tablet build.

**Estimated time:** ~30–45 min (mostly downloads)

---

## Phase 1 — Install the toolchain

| # | Step | Command / Action | Verify |
|---|------|------------------|--------|
| 1.1 | Install Flutter SDK | `winget install --id=Google.Flutter -e` (fallback: git clone to `C:\dev\flutter`) | `flutter --version` in a **new** terminal |
| 1.2 | Install VS Build Tools 2022 (C++ workload, ~4 GB) | `winget install --id Microsoft.VisualStudio.2022.BuildTools -e --override "--add Microsoft.VisualStudio.Workload.VCTools --includeRecommended --passive --norestart"` | `flutter doctor` shows "Visual Studio - develop Windows apps" ✅ |
| 1.3 | Add Flutter to PATH | installer usually does it; otherwise add `%USERPROFILE%\flutter\bin` manually | `where.exe flutter` finds it |
| 1.4 | Full health check | `flutter doctor` | Android warning is OK to ignore for now |

> **Fallback if winget misbehaves** (it had msstore region prompts earlier):
> - Flutter: `git clone https://github.com/flutter/flutter.git -b stable C:\dev\flutter`
> - Build Tools: direct download from https://visualstudio.microsoft.com/downloads/
>   → "Build Tools for Visual Studio 2022" → check **"Desktop development with C++"**

## Phase 2 — Project setup (no existing code touched)

| # | Step | Command | Notes |
|---|------|---------|-------|
| 2.1 | Fetch packages | `flutter pub get` | ObjectBox `objectbox.g.dart` is already generated & committed → no `build_runner` needed |
| 2.2 | Add Windows platform folder | `flutter create --platforms=windows .` | Creates `windows/` only; does **not** modify `lib/`, `android/`, or any existing file |
| 2.3 | Set tablet-sized window | edit `windows/runner/main.cpp` | Default window **1280×800** (tablet landscape) so fixed-column grids look right; still resizable |

## Phase 3 — Code patch (1 file, ~10 lines, Android unaffected)

**File:** `lib/service/activation_service.dart`

The app identifies devices by **Android ID** (`getAndroidId()`), so on Windows activation
always fails (`"unsupported_platform"` → app stays locked).

- [ ] Patch `getAndroidId()`:
  - `Platform.isAndroid` → existing behavior (unchanged)
  - `Platform.isWindows` → use `deviceInfo.windowsInfo` and hash a stable fingerprint
    (`computerName + productId` → SHA-256, same 32-hex format as Android ID)
- [ ] Generate a valid activation short-key for the Windows fingerprint using the same
  RSA logic already embedded in the app (small throwaway Dart script, run with `dart run`)
- [ ] `flutter analyze` — must show no **new** warnings vs `analysis_output.txt`

> **Alternative (if you prefer):** a debug-only bypass (`kDebugMode` → auto-activate).
> Plan default = real key, since the verification logic stays fully exercised.

## Phase 4 — Build, run & smoke test

| # | Test | Expected |
|---|------|----------|
| 4.1 | `flutter run -d windows` | App window opens at 1280×800, blue activation dialog |
| 4.2 | Activate with generated key | Dashboard appears |
| 4.3 | Navigate all 5 screens (Order, Dashboard, History, Management, Settings) | No crashes, French UI |
| 4.4 | Management: add category + product with image | File picker opens; image saved via ObjectBox + path_provider |
| 4.5 | Order screen: build an order, take payment | Landscape split layout (grid + order panel) |
| 4.6 | Settings: save store config | Persists across app restart (ObjectBox) |
| 4.7 | Printer test (optional) | Needs a real ESC/POS printer on the same LAN — TCP works identically on Windows |
| 4.8 | Release build | `flutter build windows --release` → `build\windows\runner\Release\` |

## Phase 5 — (Later, optional) Android tablet path

Deferred until desktop dev is up and running. When needed:
1. Install Android Studio (SDK + JDK 17) + NDK 29.0.13846066 (already pinned in gradle)
2. `flutter doctor --android-licenses`
3. `flutter run` on tablet via USB — **no extra code changes**, same codebase

---

## Risks & notes

- **No web build** — `dart:io` (File/Socket/Platform) in 8 files + `esc_pos_printer`;
  web would need a rewrite. Desktop needs neither.
- `charset_converter` / `network_info_plus` are declared in `pubspec.yaml` but never
  imported → harmless on Windows.
- `esc_pos_printer` is pure Dart TCP sockets → works on Windows as-is.
- ObjectBox ships Windows native libs via `objectbox_flutter_libs` (already in pubspec).
- VS Build Tools download ≈ 4 GB — the slowest step.
- The `windows/` folder is generated Flutter boilerplate; it will show in git status and
  should be **committed** (it's part of the app now).

## Definition of done

- [ ] `flutter doctor` clean for Windows development
- [ ] App launches on this PC, activation succeeds, all screens usable
- [ ] Only 2 diffs in the repo: activation patch (`lib/service/activation_service.dart`)
      + generated `windows/` folder (+ this plan file)
- [ ] `flutter analyze` — no new issues
