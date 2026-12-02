# FieldReportApp 0.9.6 BUILD88 - notebook/desktop portable development

BUILD88 keeps the BUILD85 shared-signing/portable-development setup and adds the BUILD88 cross-trade estimating rules.

## BUILD88 estimating changes

- Separates freight and unloading in both the estimate and Excel direct-cost sheets.
- Applies Gwangju-based transport distance by site coordinate (straight-line × 1.20, rounded up to the next freight band) or a Jeonnam city/county fallback band.
- Fixes drain-pump kW installation matching.
- Applies check-valve D<300 valve/cock installation basis when an applicable row exists; otherwise uses gate-valve installation basis.
- Uses gate-valve installation basis for flexible flanges and expansion joints.
- Adds vertical-pump axial/mixed-flow type and 1/2-stage checks.
- Adds electric butterfly-valve stage checks without cross-substitution.
- Linearly interpolates double-suction pump material prices between adjacent head values; no extrapolation.
- Prevents duplicate screen fabrication/installation pricing.
- Estimate engine version is 20; older auto-estimates are archived and recalculated once.


## What BUILD88 fixes

1. **One permanent signing identity across PCs**
   - Release builds no longer use each PC's random debug key directly.
   - The project uses `android/fieldreport-shared.jks` through `android/key.properties`.
   - The Android `applicationId` remains locked at `com.example.field_report_mvp`.

2. **Existing BUILD84 update path**
   - If a BUILD84 APK is already installed and its app data must be preserved, run `1_INIT_SHARED_SIGNING.bat` first on the PC that built that installed BUILD84.
   - Choose option 1. The script copies that PC's existing `%USERPROFILE%\.android\debug.keystore` into the project as the permanent shared key.
   - Then copy the whole BUILD88 source folder, including the shared key, to the notebook.
   - If you initialize a brand-new key on a different PC, Android may require uninstalling the old APK once because the signatures differ.

3. **Flutter baseline**
   - `.fvmrc` and `.flutter-version` pin the recommended SDK to Flutter `3.44.0`.
   - If FVM is installed, the scripts use `fvm flutter` automatically.
   - Without FVM, PATH Flutter is used and the script warns if its version differs.

4. **Dependency consistency**
   - The first `flutter pub get` creates `pubspec.lock` if it is absent.
   - Keep `pubspec.lock` with the source from then on. Do not delete it when moving between PCs.

5. **Gradle cache isolation**
   - `MAKE_APK.bat` uses a project-local `.gradle-user-home` so one PC's global Gradle cache does not silently affect the other PC.

## First use

### If BUILD84 is installed and you want to keep its app data

On the PC that built the installed BUILD84:

1. Extract BUILD88.
2. Run `1_INIT_SHARED_SIGNING.bat`.
3. Choose **1**.
4. Run `CHECK_BUILD_ENV.bat`.
5. Run `MAKE_APK.bat` once.
6. Run `3_EXPORT_TO_OTHER_PC.bat`.
7. Copy the generated `FieldReportApp_0.9.6_BUILD88_PORTABLE_READY.zip` to the notebook and continue from that exact ZIP.

### If old app data does not matter

On either PC:

1. Run `1_INIT_SHARED_SIGNING.bat`.
2. Choose **2** to generate a new permanent project key.
3. Run `CHECK_BUILD_ENV.bat`.
4. Run `MAKE_APK.bat`.

## Files that must travel together

- `android/fieldreport-shared.jks`
- `android/key.properties`
- `pubspec.lock`
- the rest of the source folder

Never run the signing initializer again on the second PC once the shared key exists.

The portable export ZIP contains the private signing key. Keep it private and do not upload it to a public repository.
