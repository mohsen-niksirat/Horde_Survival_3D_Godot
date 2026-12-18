# Changelog

All notable changes to HordeSurvival 3D are documented here.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/)
and the project uses [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [v2.2.1] - 2026-12-18

### Fixed
- **Flock credits were incomplete**: the settings credits line named an author
  whose model is not shipped and omitted the one whose art is. The falcon is
  the static "Hawk" by **jeremy** (CC BY 3.0), not the skinned Sherkiz rig
  (evaluated, rejected because its skeleton-bound bounds could not be scaled
  reliably). `CREDITS_ART`, `assets/models/companions/LICENSE.txt`,
  `docs/ASSET_CREDITS.md` and the research note now list exactly the four
  authors who ship: Google Data Arts Team, Poly by Google and jeremy
  (CC BY 3.0) via Poly Pizza.

## [v2.2.0] - 2026-12-18

### Added
- **Bird companions (the flock)**: the sphere pet is replaced by five rigged
  birds — Crow, Raven, Owl, Falcon, Eagle — each with its own shot pattern
  (rapid / pierce / heavy / bolt / scatter), damage, cooldown, projectile speed,
  hover height and 3D model. Buying a bird in the store equips it immediately;
  owned birds get a USE button. Models: Poly Pizza (CC BY 3.0) plus the Google
  Data Arts Team flyers with morph-target flap cycles; credits in
  `docs/ASSET_CREDITS.md` and in the Settings sheet.
- **Store: BIRD COMPANIONS section** listing each bird with its shot pattern,
  damage, DPS estimate and gem price.
- **Shared UI kit** (`scripts/ui/ui_kit.gd`) — one palette, glass panels, gold
  CTA, cyan accents, 48 px touch targets — now drives the main menu, settings,
  store, pause overlay and HUD.
- **Responsive main menu**: two-column card grid (`FlowColumns`), animated
  layered backdrop (gradient sky, aurora ribbons, parallax stars, embers,
  vignette), gold/gems/best chips and safe-area insets.
- **Scrollable settings sheet** with AUDIO / GRAPHICS / CONTROLS / GAME sections
  and live value readouts.

### Fixed
- **Android back button closed the game instantly (phone report)**: the engine's
  default `quit_on_go_back` terminated the process before
  `NOTIFICATION_WM_GO_BACK_REQUEST` reached the game, so
  `GameManager.handle_back_request()` never ran. The setting is now off, and a
  new `back_handler` group lets the topmost visible overlay (settings, tutorial,
  exit prompt) consume the press before the state machine does.
- **Settings sheet overflowed a 720 px phone screen** — CLOSE sat below the
  fold; the panel is now a height-capped scroll container.
- **Web deploy CI red (Godot 4.7.2 Linux import crash)**: `Deploy Web Build`
  failed at "Import assets (headless)" with `double free or corruption (!prev)`
  (SIGABRT, exit 134) while reimporting `locale/fa.csv` — an intermittent
  engine crash on the Linux runner (the same commit family passed before and
  the Android import step passed). `deploy-web.yml` and `build-android.yml`
  now retry the import up to 3 times from a clean `.godot` cache, and retry
  the headless test run once. The tracked `locale/*.translation` binaries were
  regenerated with Godot 4.7.2 (same messages, serialization from another
  engine build).

### Changed
- HUD bars, buttons and labels use the shared palette; ability buttons grew to
  104 px and the pause button to 56 px for thumb use.
- Pause overlay is a proper card (run stats, gold RESUME, quieter secondary
  actions) and asks for confirmation before ending a run.
- Localization: 19 new EN/FA strings (quit prompt, flock shop, stats footer).

## [v2.1.1] - 2026-12-17

### Fixed
- **Stand-still dash went backward (phone report)**: the HUD Dash button's
  idle fallback used `(-sin(rotation.y), -cos(rotation.y))`, the exact opposite
  of the hero heading (`rotation.y = atan2(dir.x, dir.z)` → `(+sin, +cos)`).
  `Player.get_facing_dir()` now supplies the heading, so an idle dash goes
  forward.
- **No enemies visible at LOW/MEDIUM (phone report)**: the far-enemy LOD
  throttle branch (> 22 m) skipped `move_and_slide()`, so `is_on_floor()`
  never became true, gravity kept accumulating in `velocity.y` and
  `global_position += velocity * delta` sank the whole far horde through the
  floor. The throttled drift now zeroes vertical velocity and moves X/Z only;
  `stationary` archetypes no longer drift toward the player.
- **FPS read 110–120 on a 60 Hz phone (phone report)**: the GLES3 swap chain
  did not respect the panel refresh. `PerformanceManager._apply_frame_cap()`
  caps touch devices at `MOBILE_MAX_FPS = 60` (`Engine.max_fps`), and
  `project.godot` sets `window/vsync/vsync_mode=1` explicitly.

### Changed
- **ULTRA no longer overheats phones (phone report)**: on touch devices
  `prefer_dynamic_lights()` is off on every tier (was ULTRA-only),
  `should_throttle_enemy_ai()` keeps the far-enemy LOD at every tier, MSAA is
  desktop/web-only, shadows on touch become ULTRA-only (HIGH is off), touch
  render scale is 0.85 (HIGH) / 0.9 (ULTRA) instead of 1.0, and the touch
  ULTRA enemy cap is clamped to 110 (was 143).
- **Android CI release signing**: `build-android.yml` builds a release-signed
  APK (`HordeSurvival3D-release.apk`) when the repository secrets
  `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD` and
  `ANDROID_KEY_ALIAS` exist, and falls back to the debug-signed APK otherwise.
  A manual run with the new `tag` input rebuilds an existing tag and attaches
  the APK to its GitHub Release. Tag builds use a per-ref concurrency group
  so a push to `main` no longer cancels them.

## [v2.1.0] - 2026-12-17

### Added
- **Android export preset** (`Android` in `export_presets.cfg`): ARM64,
  Compatibility renderer, landscape, immersive mode, no runtime permissions.
- **Android CI workflow** (`.github/workflows/build-android.yml`): headless
  import → headless test suite → debug-signed APK → GitHub Actions artifact.
- **Safe-area support** (`scripts/ui/safe_area.gd`): converts
  `DisplayServer.get_display_safe_area()` into viewport-space insets and
  applies them to the HUD, the touch overlay and the settings panel, so
  notches, punch-holes and gesture bars never cover the UI.
- **Android back button routing**: pauses during a run, resumes from pause,
  closes the level-up overlay, closes the topmost open menu panel, and asks
  for exit confirmation on the main menu.
- **App lifecycle handling**: backgrounding the app auto-pauses the run and
  flushes the save synchronously.
- **Touch action state** (`InputManager.set_touch_action()`): the Dash and
  ability buttons now report their held state through the input abstraction
  instead of only firing on press.
- **Localization** (`scripts/core/localization.gd` + `locale/*.csv`): English
  and Persian catalogues parsed at runtime, a language switcher in Settings,
  and right-to-left layout mirroring for Persian. UI strings use `tr()`.
- **Weapon DPS table** (`tools/balance_table.gd` + `docs/WEAPON_BALANCE.md`)
  and a shared model (`scripts/weapons/weapon_balance.gd`).
- **Balance guard test** (`tests/test_v26a_balance_table.gd`).
- **Save robustness test** (`tests/test_v25a_save_robust.gd`).
- **Android port test** (`tests/test_v24a_android.gd`, 35 checks).
- **Release test** (`tests/test_v27a_release.gd`) and **localization test**
  (`tests/test_v28a_localization.gd`).
- **In-game feedback**: a **SEND FEEDBACK** button in the Settings menu that
  opens the GitHub issue form (`scripts/utilities/external_links.gd`).
- **Issue templates** (`.github/ISSUE_TEMPLATE/feedback.yml`,
  `bug_report.yml`).
- **CHANGELOG.md** following Keep a Changelog + Semantic Versioning.
- **Tag workflow** (`.github/workflows/tag-release.yml`) that creates a
  GitHub release from a `v*` tag and refuses to tag when the changelog has
  no matching section.
- **Independent music/SFX mute** toggles in Settings.

### Performance (V31A — first-load / run-start pass)
- **Menu-time audio baking.** All SFX and music waveforms are now plain data
  (`AudioManager.SFX_RECIPES`, `AudioManager.MUSIC_LAYERS`) synthesised in
  512–1024-sample slices while the menu is open, instead of synchronously the
  first time a sound is played. On the dev machine the old path cost ~0.6 s
  of GDScript PCM work (first shot, first kill, first level-up each paid a
  30–250 ms frame) plus 0.24–0.62 s of music synthesis at the start of *every*
  run. Both are now off the frame loop; a cache miss still falls back to the
  one-shot builder so nothing can go silent.
- **Music pads are cached for the session** (previously `MusicDirector` was
  rebuilt per run and re-synthesised its three 2-second loops every time).
- **Cheaper PCM synthesis**: incremental glide/envelope (two multiplies per
  sample) instead of `pow()`/`exp()` per sample, plus per-block encoding.
  Output is verified sample-identical to the old synthesiser outside the
  randomised attack window (`tests/test_v31a_load.gd`).
- **Boot no longer loads the menu twice**: `Boot` queued `MainMenu.tscn` with
  `ResourceLoader.load_threaded_request` and then loaded it again through
  `change_scene_to_file`. Only the small data resources are prefetched now.
- **Dead web warmup removed**: `_waiting_for_click` / `_web_warmup()` were
  unreachable (the click gate lives in the HTML shell), so the synchronous
  GLB parses they contained never ran on any platform.
- **Render-setting re-applies are coalesced**: `node_added` used to queue a
  full re-apply (two whole-tree scans, MSAA set, adaptive-resolution reset)
  for every directional light / environment added during a scene load.
- **Menu background redraws at 30 Hz** instead of every frame (~120 circle
  draws per redraw); ember motion still uses the real elapsed time.
- **Enemy pool prewarm and native rig preloads start after the first rendered
  frame** instead of competing with the arena's own GLB parses in it.
- **`ui_hover` and `dash` SFX actually play** — both ids were requested by the
  menu and the dash component but had no recipe, so they were silent.

### Changed
- **Dash key moved from Space to F.** Space re-triggered the focused HUD
  button, which bounced the player out of fullscreen.
- **HUD buttons no longer take keyboard focus** (`FOCUS_NONE` + explicit
  `release_focus()`), so Space/Enter can never re-fire them.
- **Weapon balance (data files only)**: Lightning, Thunderstorm and Orbiting
  Shield received custom `tier_damage_mult` curves. AoE and orbit weapons
  never get `tier_projectile_bonus`, so they used to fall behind the
  projectile weapons by tier 5. See `docs/WEAPON_BALANCE.md`.
- **Web Medium tier is cheaper** on web: lower enemy/projectile/particle
  caps and enemy AI throttling now extend to Medium.
- **Adaptive 3D resolution** (V30A): the tier scale is now a ceiling; while
  FPS stays below ~46 the render scale steps down (to a floor of 0.4) and
  climbs back after sustained headroom. If a downscale does not improve FPS
  (CPU-bound device), it restores sharpness and pauses probing for 20 s.
- **HUD updates are throttled to 10 Hz** and only re-shape text / re-apply
  theme overrides when a value actually changed (timer, kills, HP, level,
  ability and dash buttons, hints). The dash button now returns to `F Dash`
  when ready instead of keeping a stale countdown.
- **Per-system timing is opt-in** (F3 overlay or F4 capture), removing
  dictionary bookkeeping and `Time.get_ticks_usec()` calls from every enemy,
  weapon and wave tick during normal play.
- **Pooled VFX and per-enemy components sleep** when idle: damage numbers,
  bursts, muzzle flashes and lightning strikes disable `_process` between
  uses; `StatusComponent` and `EliteComponent` only process while active.
- **Cheaper rendering probes**: platform/settings lookups are cached;
  fog is HIGH+ on web/touch; MEDIUM shadows are desktop-only.
- **Allocation-free target spread**: nearest-N selection replaces the
  per-volley filter/sort closures; the enemy spatial grid rebuilds at
  100 ms instead of 40 ms.
- **VFX dynamic lights** are opt-in above ULTRA on web/mobile; all pooled
  OmniLight3D nodes start hidden.
- **Service worker** no longer intercepts the large `index.wasm` /
  `index.pck` payloads — a pending service-worker response left the engine
  stuck on "Compiling engine" forever.
- **Enemy animation LOD cache** (V31): the per-archetype micro-motion
  branch (`EnemyVisuals.animate`) reads part references from metadata set at
  build time instead of re-running `get_node_or_null` / child scans for every
  animated enemy every physics frame. A `has_meta` guard keeps pooled/GLB
  visuals error-free (a missing meta key with a null default pushes an
  engine error per call, which itself stalls dense hordes).
- **Enemy steering math**: the wobble/sine/kite strafe vector is now the
  direct horizontal perpendicular (`Vector3(dir.z, 0, -dir.x)`) instead of
  `UP.cross(dir).normalized()` — identical result, no cross/normalize churn
  per enemy per frame.
- **XP orb pickup-radius probe cached per life** — `has_method()` no longer
  runs on every orb every frame.

### Fixed
- **Web startup hang**: `engine.startGame()` is no longer gated on
  `navigator.serviceWorker.ready` (capped at 4 s) and a 5-minute watchdog
  surfaces a retry prompt instead of an endless timer.
- **Stale audio worklet**: the service worker serves Godot's audio worklets
  with `cache: no-store`, so a previous deployment's worklet can no longer
  be mixed with a new `index.js` (`GodotAudio.sampleNodes is null`).
- **Corrupt save** no longer spams the engine error log; a malformed or
  truncated save file falls back to defaults with a warning.
- **Test isolation**: `tools/run_tests.py` now isolates the Godot save
  directory on every platform. Previously only `XDG_DATA_HOME` was set, so on
  Windows all tests shared one save file and results depended on execution
  order.
- **Phase-5 wave test** no longer asserts a tight spawn count (≥7 instead of
  ≥10) — the spawn cadence is threat-budget driven.
- **Run analytics recorded zeros**: the run-end hook read the nonexistent
  `RunManager.total_kills` and a nonexistent `level` StatBlock stat, so
  opt-in local analytics always logged 0 kills / 0 level. It now reads
  `RunManager.kills` and the XP component's level.
- **HUD gold was unreadable during a run**: `kills_changed` wrote a
  competing "Kills: N  Gold: M" format that the 10 Hz label refresh
  instantly overwrote. The refreshed line now carries kills, gold and run
  phase in one place.
- **Headless test suite exit leaks**: tests that build `Main.tscn` or the
  menus now tear them down before `quit()` through a shared
  `tests/_teardown.gd` (free scene → clear pools → `AudioManager.shutdown()`
  → pump frames), so deferred frees and audio playbacks no longer survive to
  exit as `ObjectDB instances were leaked at exit`. `AudioManager.shutdown()`
  is new: it stops every player and drops the stream caches.
  `SceneLoader.can_thread()` is false in headless runs, so the test suite
  takes the direct `load()` path; threaded scene loads finish on worker
  threads whose GDScript loader objects are still alive at exit (10–16
  leaked `RefCounted` per load). Desktop/Web builds keep the threaded path.

### Removed
- `web/index.html` — a stale duplicate of the real export shell
  (`web/custom_shell.html`). It was copied into the deploy artifact but
  never referenced.
