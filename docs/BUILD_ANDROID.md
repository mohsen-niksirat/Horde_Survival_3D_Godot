# BUILD ANDROID

The project is Android-export-ready:
- Compatibility (GL) renderer works on GLES3 devices
- Touch input fully abstracted (floating joystick + right-half look +
  zoom buttons — all via InputManager)
- PerformanceManager defaults to **Very Low** graphics on first run (fast load);
  players raise to Low/Medium/High/Ultra/Auto in Settings. Touch devices still
  auto-detect; Auto steps quality down under FPS/horde stress.
- No native-only plugins or GDExtensions

## Export preset

The `Android` preset already lives in `export_presets.cfg`:

| Setting | Value |
|---|---|
| Package name | `com.mohsenhorde.hordesurvival3d` |
| Architectures | ARM64 (`arm64-v8a`) enabled; ARMv7 disabled — enable it for pre-2018 devices |
| Version | `2.1.0` (code `2`) |
| Orientation | Landscape (from `project.godot`) |
| Renderer | Compatibility (GL) |
| Screen | Immersive mode on |
| Permissions | None (the game is fully offline) |

## Steps (local build)

1. **Install build tools**: Android Studio (SDK + NDK), JDK 17. In Godot: Editor → Editor Settings → Export → Android → set SDK path and debug keystore.
2. **Install Android build template**: Project → Install Android Build Template.
3. Export APK/AAB via the `Android` preset; test on a mid-range device:
   target 30+ FPS with the MEDIUM cap.

## Steps (CI build)

`.github/workflows/build-android.yml` runs on every push to `main` and on
`v*` tag pushes:

1. Installs Godot 4.7.2 + export templates + JDK 17
2. Imports assets headless and refuses to build on import errors
3. Runs the headless test suite (`tools/run_tests.py`)
4. Exports a **release-signed** APK to `build/android/HordeSurvival3D-release.apk`
   when the signing secrets exist, otherwise a **debug-signed** APK to
   `build/android/HordeSurvival3D.apk`
5. Uploads it as the `HordeSurvival3D-apk` artifact (14-day retention)
6. On a `v*` tag (or a manual run with the `tag` input), also attaches the APK
   to the GitHub Release (permanent)

Download it from the Actions run summary → Artifacts → unzip → install the APK
on a device (Android may ask to allow "install from unknown sources"). For a
tagged release (`v2.1.0`, …) the same APK is attached to the GitHub Release
page.

## Release APK signing (CI)

The `Android` release build is signed in CI from three repository secrets
(Settings → Secrets and variables → Actions):

| Secret | Value |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | base64 of the PKCS12 release keystore |
| `ANDROID_KEYSTORE_PASSWORD` | keystore password |
| `ANDROID_KEY_ALIAS` | key alias (`horde`) |

When the secrets are present the workflow decodes the keystore to
`build/signing/horde-release.keystore`, appends the `keystore/release*` options
to the working copy of `export_presets.cfg` (never committed) and runs
`godot --headless --export-release "Android" build/android/HordeSurvival3D-release.apk`.
Without the secrets it falls back to a debug-signed APK so forks still build.

Keystore creation (one-off; keep the file and password safe — losing them
means a new package identity for store updates):

```bash
keytool -genkeypair -v -keystore horde-release.keystore -storetype PKCS12 \
  -alias horde -keyalg RSA -keysize 2048 -validity 10000 \
  -dname "CN=HordeSurvival 3D, O=Mohsen Niksirat, C=IR"
base64 -w0 horde-release.keystore   # -> ANDROID_KEYSTORE_BASE64
```

After adding the secrets, rebuild an existing tag from the Actions tab:
**Build Android APK → Run workflow → `tag` = `v2.1.0`** (or push a new `v*`
tag). The signed APK is attached to that tag's GitHub Release.

## Mobile checklist (implemented)

- [x] Virtual floating joystick (left half)
- [x] Right-half camera look, independent of movement
- [x] Zoom +/− buttons (pinch removed by user request)
- [x] Touch-friendly pause button
- [x] Safe-area insets applied to the HUD and the touch overlay (`scripts/ui/safe_area.gd`)
- [x] Android back button: pauses in-game, steps back in sub-menus, asks for confirmation on the main menu
- [x] App lifecycle: backgrounding the app auto-pauses the run and flushes the save immediately
- [x] Touch dash/ability buttons report their state through `InputManager.set_touch_action()`
- [ ] Haptics via `Input.vibrate_handheld()` (optional, add later)

## Web-first caveat

The MVP targets Web; Android export is validated by CI and headless tests but
has not been play-tested on real hardware yet. Budget-tune after a device test
session.
