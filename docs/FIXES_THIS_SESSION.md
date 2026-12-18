# Fix & Improvement Log — This Session (post 0fd0a3c)

## Critical
- **Boss freeze**: slam telegraph never ticked (`_slam_timer` only decremented in `_tick_attacks`, skipped by early return) — boss stood telegraphing forever. (boss.gd)
- **Save atomicity**: `save_game()` wrote in place; now writes `.tmp` + atomic rename. Also fixed rename error check (`err != OK`). (save_manager.gd)
- **Save migration**: legacy quality 0..3 was stamped `quality_schema=2` before migration could read it. (save_manager.gd)

## Gameplay / systems
- 15-minute default victory no longer fires during kill_boss/kill_count missions; `target_duration` resets to 900s when mission cleared (no more inherited mission timers on normal runs). (run_manager.gd)
- Expired timed stat modifiers now removed individually (previously kept applying until all expired). (stat_block.gd)
- `release_enemy()` guards `has_method("despawn")` — releasing the boss no longer crashes mid-fight. (enemy_manager.gd)
- Boss phase change no longer re-emits `boss_spawned` (no repeated entrance banner/SFX). (boss.gd)
- Elite scale (1.3x) survives the spawn-in tween. (enemy.gd)
- Level-jump elite cadence: one elite per crossed 10-level threshold (loop). (wave_manager.gd)
- Splitter/elite kill-burst no longer crashes when `current_scene` is null. (enemy.gd)

## Combat / weapons
- Meteor strike lightning VFX: non-pooled instances `queue_free()` on expiry (leak). (lightning_strike.gd)
- AOE lightning: emptiness guard on pool index; hit loop validates enemy + health. (weapon_controller.gd, lightning_strike.gd)
- Projectiles: health-null guard in `_on_body_entered`. (generic_projectile.gd)
- Time Freeze returns real `applied` flag (was always true). (ability_controller.gd)
- Juice manager: prefers idle pooled VFX nodes; safe color read with default. (juice_manager.gd)
- `PoolManager.clear_all()` also clears pending-release/queue (no permanent leaked nodes). (pool_manager.gd)

## Progression / meta
- **Armor actually works now**: player syncs `health.armor` from stat block. (player.gd)
- Meta Bulwark upgrade grants flat armor (percent-of-zero was a no-op); same fix for Holy Aegis / Favored Fortune. (meta_shop.gd, progression_manager.gd)
- Evolved weapons no longer re-offered as NEW (base-id tracking). (progression_manager.gd)
- Hordebreaker (survive_15min) only unlocks on real 15-min survival, not short mission wins. (achievement_system.gd)
- Kills banked once per run end (was a disk write per kill). (achievement_system.gd)
- NEW BEST TIME badge compares against the pre-run best. (game_over_overlay.gd)
- Cleric (2 wins) and Ranger (4 wins) now announce unlocks too. (game_over_overlay.gd)
- Selected character persists across sessions (unlock check is victories-driven). (game_manager.gd, character_select verified)
- Campaign missions unlock by completing the previous mission (victory-count fallback kept). (mission_data.gd, campaign_menu.gd)
- Removed duplicate `m3_warden.tres` mission file (identical to m4).

## UI / input
- Touch input cleared on run start and on leaving PLAYING/BOSS (no sticky movement after pause). (main.gd, touch_controls.gd, input_manager.gd)
- Win countdown only shown for survive_time missions. (hud.gd)
- Settings sliders persist once per drag (debounced), not per tick. (settings_menu.gd)
- XP orbs re-apply value-based size/color on pool reuse. (xp_orb.gd)
- Heart pickup: `_collected` flag prevents double heal. (heart_pickup.gd)
- MusicDirector uses bound method connection (no leaked lambda on scene change). (main.gd)

## Polish (Phase 2)
- Relic beacon emission pulse (looping tween, killed on exit). (relic_pickup.gd)
- Achievement panel: gold ★ / gray ○ status badges per row. (achievement_panel.gd)
- Endless milestone tracker: 5-minute intervals, signal + `endless_best_minutes` save. (run_manager.gd)

## Store subsystem (integration gap)
- **`StoreManager` was never registered as an autoload.** `scripts/store/` shipped with `tests/test_store.gd` expecting `root.get_node("StoreManager")`, so the test died on a null instance and timed out; the store was unreachable from the game too. Registered in `project.godot` autoloads. (project.godot)
- **`test_store.gd` parse error**: `var gold_before := store.gems()` / `var gems_before_fail := store.gems()` could not infer a type because `gems()` has no declared return type through the untyped `store` node reference. Given explicit `: int`. (tests/test_store.gd)

## Verification
- 47 headless test suites green (test_phase8 known timing flake, passes on rerun — flake predates this session).
- All changed .gd files pass `gdparse` (gdtoolkit 4.5).
- Godot 4.3 headless import: 0 script errors.
- Re-run at 2026-12-16 on Godot 4.7.2: **66/66 suites PASS** (`tools/run_tests.py`), including `test_store.gd` after the two fixes above. Leak-at-exit warnings remain in several suites (`test_phase3a_assets` also leaks physics RIDs) and are reported separately by the runner, not as passes.

## Exit-leak cleanup (2026-12-17)
- **`AudioManager.shutdown()`** (scripts/audio/audio_manager.gd): stops the music and every SFX player, clears the tone cache and SFX gate, and resets `prewarm_done`, so no playback or cached stream survives to exit.
- **`SceneLoader.can_thread()` is false in headless** (scripts/core/scene_loader.gd): a threaded scene load leaves 10–16 `RefCounted` GDScript loader objects alive at process exit. Headless runs (the test suite) now take the direct `load()` path; Web keeps its single-thread fallback and desktop keeps the threaded path.
- **Shared teardown helper** (`tests/_teardown.gd`): `Teardown.release(self, main, [extra])` frees the run scene/menus, pumps frames, then clears the pools, shuts the audio manager down and pumps again. Called before `quit()` by 50 test scripts (Main/Menu-based tests, phase tests, store/UI/meta tests).
- Order matters: pool nodes are `queue_free`d only after the owning scene is gone. Clearing the pools in the same frame as the scene made the dummy renderer log `Parameter "material" is null`. `EnemyManager.clear_all()` is deliberately not called in the helper for the same reason on runs that never spawned.
- `test_task_a4` also releases the fresh run scene that `GameManager.start_game()` puts in as `current_scene`.
- Pre-existing flakes observed, not caused by this work: `test_visibility_fix` and `test_task_a4` occasionally hang in their own body (reproduced on unmodified HEAD), and `test_v2_enemy` can time out under load.

### Verification
- `python tools/run_tests.py --godot Godot_v4.7.2-stable_win64_console.exe`: **68/68 suites PASS, 0 `cleanup_warnings`** (build/test-results-final3/summary.json).
- Root cause isolation probes: menu-only and main-only probes were clean; `Boot.tscn` leaked 10 (SceneLoader threaded load), Enemy +1, PerformanceManager auto-tick +4; a bare `load_threaded_request(MainMenu.tscn)` leaked 11–16 while a `.tres` threaded load leaked 0.

## Device-test fixes v2.1.1 (2026-12-17, Android phone report)
- **Stand-still dash went backward** (`scenes/ui/hud.gd`, `scenes/player/player.gd`): the Dash button (shown as `[F] Dash`) used `(-sin(rotation.y), -cos(rotation.y))` as its no-input fallback, but the hero heading is `rotation.y = atan2(dir.x, dir.z)` → `(+sin, +cos)`. Added `Player.get_facing_dir()` and the HUD uses it for the idle dash.
- **No enemies visible at LOW/MEDIUM** (`scenes/enemies/enemy.gd`, throttle branch >22 m): that branch never calls `move_and_slide()`, so `is_on_floor()` stayed false, `velocity.y -= GRAVITY * delta` piled up every physics frame and the old `global_position += velocity * delta` sank the whole far horde through the floor. Now the throttled drift zeroes `velocity.y` and moves X/Z only; `stationary` archetypes no longer drift.
- **FPS 110–120 on a 60 Hz phone** (`scripts/performance/performance_manager.gd`, `project.godot`): the GLES3 swap chain ignored the panel refresh. `PerformanceManager._apply_frame_cap()` sets `Engine.max_fps = MOBILE_MAX_FPS (60)` on touch in `_ready()`; `window/vsync/vsync_mode=1` is now explicit in `project.godot`.
- **ULTRA 30 fps + hot phone** (same file): on touch `prefer_dynamic_lights()` is now false on every tier; `should_throttle_enemy_ai()` is true on every touch/web tier (far-enemy LOD at ULTRA too); MSAA is desktop/web-only; shadows on touch only at ULTRA (HIGH is off); touch render scale is 0.85 (HIGH) / 0.9 (ULTRA) instead of 1.0; touch ULTRA enemy cap clamped to `TOUCH_ULTRA_ENEMY_CAP_MAX = 110` (was 143).
- Regression test `tests/test_v32a_device_fixes.gd` (idle HUD dash forward at two headings, frame cap, touch ULTRA budget flags, throttled enemy stays at y≈0 and closes in).
- Known flake observed once in the full run: `test_v12_depth` — "burn detonation boosts lightning (21.1 vs 29.2)" (a random crit on the clean target); passes 3/3 standalone and is unrelated to these changes.

## Web deploy CI fix (2026-12-18)
- `Deploy Web Build` run 195 (`c268bc2`) failed at "Import assets (headless)": Godot 4.7.2 aborted with `double free or corruption (!prev)` (exit 134) while reimporting `locale/fa.csv`, preceded by `Unicode parsing error ... Invalid unicode codepoint` lines (garbage from the corrupted heap). `fa.csv` is valid UTF-8; the same import step passed on runs 190–192 and in the Android workflow, so this is an intermittent engine crash, not a broken asset.
- Run 194 (`36f4208`, docs-only) failed later, at "Run headless tests" — one of the known flaky bodies.
- Fix: both `deploy-web.yml` and `build-android.yml` now wrap the import in a 3-attempt loop that clears `.godot` between attempts and fails only on a clean exit with `^ERROR:`/`SCRIPT ERROR:` in the log; the headless test step retries the whole suite once.
- `locale/en.en.translation` and `locale/fa.fa.translation` were regenerated with Godot 4.7.2: the committed binaries had identical messages (`fa` 69/69 keys compared) but a different serialization (3128→3400 and 4147→4487 bytes), i.e. they came from another engine build. Verified idempotent (second import hash identical) and `test_v28a_localization`, `test_v7_ui`, `test_v9_meta` pass.

## UI/mobile pass + bird companions (2026-12-18, v2.2.0)
- **Android back closed the app instantly.** `InputManager` already forwarded
  `NOTIFICATION_WM_GO_BACK_REQUEST` to `GameManager.handle_back_request()`, but
  `project.godot` never set `display/window/handheld/quit_on_go_back`, whose
  engine default is `true`: the process died before the notification reached
  the game, so the pause menu and the "quit?" sheet were unreachable. Fixed by
  setting it to `false` plus a new `back_handler` group: settings, tutorial and
  the exit prompt each consume the press while visible, and only then does the
  state machine act (PLAYING→pause, PAUSED→resume, LEVEL_UP→close, menu→close
  panel or ask to quit).
- **Settings overflowed on a phone.** The sheet was a plain VBox ~1140 px tall
  in a 720 px viewport, so CLOSE was off-screen. `Center/Panel` is now a
  ScrollContainer capped to the safe area, rows are grouped under
  AUDIO/GRAPHICS/CONTROLS/GAME headers, and every slider shows its value.
- **UI rewrite.** New `scripts/ui/ui_kit.gd` (palette, glass styleboxes, 48 px
  touch targets) and `scripts/ui/flow_columns.gd` (a Container that lays its
  children in 1–2 columns while keeping them *direct children*, so every
  `Center/Layout/<Button>` path the tests use still resolves). The main menu is
  a two-column card grid over a layered animated backdrop with gold/gems/best
  chips; the pause overlay is a stats card with a destructive action behind a
  confirmation; HUD bars/buttons use the same palette (ability 104 px, pause
  56 px).
- **Flock (5 birds).** `scripts/player/companion_catalog.gd` holds the numbers;
  `pet.gd` is now data-driven (rapid / pierce / heavy / bolt / scatter, each
  with its own damage, cooldown, projectile speed, hover height and model).
  StoreCatalog mirrors each bird as a gem-priced non-consumable; buying equips
  it, owned birds get a USE button.
- **Model gotchas fixed while integrating the GLBs** (Poly Pizza, CC BY 3.0):
  the flyers carry colour in vertex colours only, so they rendered pure white
  until `vertex_color_use_as_albedo` was enabled; the skinned hawk measured a
  0.05-unit AABB and blew up to 473 units when scaled, so it was replaced by
  the static hawk and aircraft are normalised by their largest dimension in
  world space; the static crow/hawk get a code-driven bank + hover so they read
  as gliding rather than perched.
- **Test**: `tests/test_v33a_ui_flock.gd` (back routing, menu grid geometry and
  touch sizes, scrollable settings, pause confirmation, catalog integrity,
  shop purchase/equip, per-bird pet stats, 3-shot eagle fan vs 1-shot crow,
  leash still holds).
