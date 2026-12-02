# FieldReportApp 0.9.6 BUILD86 - notebook/desktop portable development

BUILD86 retains the BUILD85 portable development/signing environment and fixes auxiliary vacuum/packing-water pump estimating.

## BUILD86 estimating fix

- Vacuum pump and packing-water pump installation no longer use the main-pump flow-based `펌프 설치 (1대당)` rows.
- Installation is restricted to `일반펌프(육상용 진공펌프, 입형 펌프 등 설치, 대당)` and selected by motor kW.
- Because those rows are written as `kW 이하`, the smallest bracket that contains the entered motor power is selected.
- If motor kW is missing, a misleading flow-based installation price is not auto-selected.
- Existing BUILD85/older vacuum-pump estimates are archived and recalculated once when the estimate screen is opened.


## What BUILD86 fixes

1. **One permanent signing identity across PCs**
   - Release builds no longer use each PC's random debug key directly.
   - The project uses `android/fieldreport-shared.jks` through `android/key.properties`.
   - The Android `applicationId` remains locked at `com.example.field_report_mvp`.

2. **Existing BUILD84 update path**
   - If a BUILD84 APK is already installed and its app data must be preserved, run `1_INIT_SHARED_SIGNING.bat` first on the PC that built that installed BUILD84.
   - Choose option 1. The script copies that PC's existing `%USERPROFILE%\.android\debug.keystore` into the project as the permanent shared key.
   - Then copy the whole BUILD86 source folder, including the shared key, to the notebook.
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

1. Extract BUILD86.
2. Run `1_INIT_SHARED_SIGNING.bat`.
3. Choose **1**.
4. Run `CHECK_BUILD_ENV.bat`.
5. Run `MAKE_APK.bat` once.
6. Run `3_EXPORT_TO_OTHER_PC.bat`.
7. Copy the generated `FieldReportApp_0.9.6_BUILD86_PORTABLE_READY.zip` to the notebook and continue from that exact ZIP.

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
