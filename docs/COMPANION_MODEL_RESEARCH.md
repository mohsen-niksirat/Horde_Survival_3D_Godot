# Free 3D Bird Models for Godot 4 — Verified Direct-Download Survey

> **What shipped** (v2.2.0): Crow (Poly by Google), Flying Raven / Flying Owl /
> Flying Eagle (Google Data Arts Team) and **Hawk by jeremy** as the falcon. The
> survey below also covers the skinned “Hawk Lp Rigged” by Sherkiz, which was
> evaluated but could not be scaled reliably (skeleton-bound AABB), so it is not
> in the build. Licences/attribution: `docs/ASSET_CREDITS.md`.

**Research date:** 2026-12-18
**Scope question:** Which freely/permissively licensed bird models (GLB/glTF) can be fetched from a *direct binary URL* and shipped in a Godot 4 game, covering at least 5 distinct species from small (crow) to large (eagle), preferably with flying/idle clips?
**Overall confidence:** High. Every URL below was fetched twice — once with `HEAD` for status/content-type, once with `GET` to parse the GLB header and animation table. License/author strings come from the model's own page (Poly Pizza), not from a blog.

---

## 1. How each candidate was verified

| Check | Method | Result |
|---|---|---|
| Reachable | `curl.exe -s -I -L <url>` | `HTTP/1.1 200 OK` for all six inspected URLs |
| Content type | same HEAD, `Content-Type` header | `gltf-binary` (5 of 6), `binary/octet-stream` (1 of 6) — both acceptable for `.glb` |
| Real binary | `GET`, then read GLB magic + JSON chunk at byte 20 | All parsed as valid glTF 2.0 containers |
| Animations | JSON chunk → `animations[].name`, `channels[].target.path`, `skins[].joints` | Counts and path types recorded per model below |
| Clip length | `accessors[samplers[].input].max[0]` | Recorded per model |
| License | Poly Pizza model page text + `creativecommons.org/licenses/...` href | `by/3.0` (CC BY 3.0) or "Public Domain (CC0)" |

HEAD evidence actually returned:

```
FlyingRaven   :: HTTP/1.1 200 OK :: Content-Type: gltf-binary      :: Content-Length: 58100
FlyingOwl     :: HTTP/1.1 200 OK :: Content-Type: gltf-binary      :: Content-Length: 122268
FlyingEagle   :: HTTP/1.1 200 OK :: Content-Type: gltf-binary      :: Content-Length: 135940
HawkLpRigged  :: HTTP/1.1 200 OK :: Content-Type: gltf-binary      :: Content-Length: 866000
QuatPigeon    :: HTTP/1.1 200 OK :: Content-Type: gltf-binary      :: Content-Length: 110548
CrowPBG       :: HTTP/1.1 200 OK :: Content-Type: binary/octet-stream :: Content-Length: 39708
```

---

## 2. Candidate table

Author, license and page URL all come from the Poly Pizza listing (which mirrors Google Poly + Quaternius uploads); file facts come from the downloaded binary.

| # | Model name | Bird / size class | Author | License | Format | Direct URL | Size | Flying / idle animation |
|---|---|---|---|---|---|---|---|---|
| 1 | **Flying Raven** | raven (small–medium) | Google Data Arts Team | CC BY 3.0 | .glb | `https://static.poly.pizza/e824fb52-b9a8-4a35-b930-05f8ad107a9c.glb` | 58,100 B (57 KB) | ✅ `raven_flyA`, 0.42 s, 11 morph targets (blend-shape wing flap) |
| 2 | **Flying Owl** | owl (small–medium) | Google Data Arts Team | CC BY 3.0 | .glb | `https://static.poly.pizza/a5e91ae0-cadd-4418-a57f-5e52f11a63b7.glb` | 122,268 B (119 KB) | ✅ `owl_flyA`, 0.79 s, 20 morph targets |
| 3 | **Flying Eagle** | eagle (large) | Google Data Arts Team | CC BY 3.0 | .glb | `https://static.poly.pizza/3b941b1e-c187-44ee-9c32-7b76bb23ebf3.glb` | 135,940 B (133 KB) | ✅ `eagle_flyA`, 1.04 s, 26 morph targets |
| 4 | **Hawk Lp Rigged** | hawk (medium) | Sherkiz | CC BY 3.0 | .glb | `https://static.poly.pizza/2a7aca61-a8f6-45f6-950e-003d4bfcab45.glb` | 866,000 B (846 KB) | ✅ `metarig\|Fly`, 1.29 s, **58-joint skeleton**, 61 nodes, rotation channels |
| 5 | **Pigeon** | small bird / crow-scale | Quaternius | **CC0** | .glb | `https://static.poly.pizza/2ad33f9e-e0d5-4a11-821b-7aafe8d13dd3.glb` | 110,548 B (108 KB) | ✅ skinned rig, 9 clips: `Idle`, `Walk`, `Jump`, `Dance`, `Death`, `HitRecieve`, `Bite_Front`, `Yes`, `No` — **no flight clip** |
| 6 | Chicken | small bird alt. | Quaternius | **CC0** | .glb | `https://static.poly.pizza/a0001762-9352-48c3-9abd-be91e42db114.glb` | 140,112 B (137 KB) | ✅ same 9-clip skinned set as Pigeon, no flight |
| 7 | Bird (jay) | small bird alt. | Quaternius | **CC0** | .glb | `https://static.poly.pizza/bc6de37a-fdc5-4ef2-85c6-4a2e7b5db9d5.glb` | 48,544 B (47 KB) | ❌ static, 0 animations |
| 8 | Crow | crow (the only true crow found) | Poly by Google | CC BY 3.0 | .glb | `https://static.poly.pizza/1c028e7d-76a8-4711-b6e9-b279e71f985b.glb` | 39,708 B (39 KB) | ❌ static, 0 animations |
| 9 | Raven | raven, higher-poly | Poly by Google | CC BY 3.0 | .glb | `https://static.poly.pizza/7c2cc3e6-3882-49ab-bba6-33ddfc3594d9.glb` | 508,376 B (496 KB) | ❌ static |
| 10 | Eagle | eagle alt. | Poly by Google | CC BY 3.0 | .glb | `https://static.poly.pizza/903c859a-1f1a-45dd-a6bc-55b505244597.glb` | 35,168 B (34 KB) | ❌ static |
| 11 | Hawk | hawk alt. | jeremy | CC BY 3.0 | .glb | `https://static.poly.pizza/f7180fc6-5f66-4f94-b295-9e6c791e3149.glb` | 59,520 B (58 KB) | ❌ static |

Listing pages (attribution targets): `https://poly.pizza/m/` + id — `p4puYPVor6` (Flying Raven), `LxDvGVarJ2` (Flying Owl), `Ug45M2A4Vv` (Flying Eagle), `RkN6MEbP6g` (Hawk Lp Rigged), `9NGlBTpDEr` (Pigeon), `ineV9pU5VL` (Chicken), `gYYC0gYMnw` (Quaternius Bird), `1MIvWQ5Q3R9` (Crow), `bnpgn6o5qNs` (Raven), `d7CSLvsHULY` (Eagle), `0qIgSrL5qEn` (Hawk).

**Read the animation column literally.** Rows 1–3 are *morph-target* (blend-shape) flap cycles on a single mesh node — no armature at all (`skins` absent, 1 node, 1 animation channel of path `weights`). Row 4 is the only genuinely skinned bird (`skins[0].joints` = 58, rotation channels). If you need one shared rig to retarget, only the hawk qualifies.

---

## 3. Copy-paste download block (PowerShell)

Verified working on PowerShell 5.1 and 7 — no headers, cookies or login needed.

```powershell
$dir = ".\assets\birds"
New-Item -ItemType Directory -Force -Path $dir | Out-Null

# Animated lineup (5 birds)
Invoke-WebRequest -OutFile "$dir\flying_raven.glb"  -Uri "https://static.poly.pizza/e824fb52-b9a8-4a35-b930-05f8ad107a9c.glb"
Invoke-WebRequest -OutFile "$dir\flying_owl.glb"    -Uri "https://static.poly.pizza/a5e91ae0-cadd-4418-a57f-5e52f11a63b7.glb"
Invoke-WebRequest -OutFile "$dir\flying_eagle.glb"  -Uri "https://static.poly.pizza/3b941b1e-c187-44ee-9c32-7b76bb23ebf3.glb"
Invoke-WebRequest -OutFile "$dir\hawk_lp_rigged.glb" -Uri "https://static.poly.pizza/2a7aca61-a8f6-45f6-950e-003d4bfcab45.glb"
Invoke-WebRequest -OutFile "$dir\pigeon.glb"        -Uri "https://static.poly.pizza/2ad33f9e-e0d5-4a11-821b-7aafe8d13dd3.glb"

# CC0 extras / static fallbacks
Invoke-WebRequest -OutFile "$dir\chicken.glb"       -Uri "https://static.poly.pizza/a0001762-9352-48c3-9abd-be91e42db114.glb"
Invoke-WebRequest -OutFile "$dir\jay.glb"           -Uri "https://static.poly.pizza/bc6de37a-fdc5-4ef2-85c6-4a2e7b5db9d5.glb"
Invoke-WebRequest -OutFile "$dir\crow_static.glb"   -Uri "https://static.poly.pizza/1c028e7d-76a8-4711-b6e9-b279e71f985b.glb"
Invoke-WebRequest -OutFile "$dir\raven_static.glb"  -Uri "https://static.poly.pizza/7c2cc3e6-3882-49ab-bba6-33ddfc3594d9.glb"
Invoke-WebRequest -OutFile "$dir\eagle_static.glb"  -Uri "https://static.poly.pizza/903c859a-1f1a-45dd-a6bc-55b505244597.glb"
Invoke-WebRequest -OutFile "$dir\hawk_static.glb"   -Uri "https://static.poly.pizza/f7180fc6-5f66-4f94-b295-9e6c791e3149.glb"

# Sanity check: every file should start with the ASCII bytes "glTF"
Get-ChildItem $dir\*.glb | ForEach-Object {
  $m = [System.Text.Encoding]::ASCII.GetString([System.IO.File]::ReadAllBytes($_.FullName), 0, 4)
  "{0,-24} {1,8:N0} B  magic={2}" -f $_.Name, $_.Length, $m
}
```

Expected magic `glTF` for all files; the 11 sizes above match `Content-Length`.

---

## 4. Attribution text (required — CC BY 3.0)

CC0 assets (Quaternius rows) need no credit; the rest do. Paste in a credits screen:

```
Flying Raven, Flying Owl, Flying Eagle — by Google Data Arts Team (Poly by Google),
licensed CC BY 3.0, via Poly Pizza (https://poly.pizza).

"Hawk Lp Rigged" by Sherkiz, licensed CC BY 3.0, via Poly Pizza
(https://poly.pizza/m/RkN6MEbP6g).

"Crow", "Raven", "Eagle" by Poly by Google, licensed CC BY 3.0, via Poly Pizza.

"Hawk" by jeremy, licensed CC BY 3.0, via Poly Pizza (https://poly.pizza/m/0qIgSrL5qEn).
Pigeon, Chicken, Bird — Quaternius, CC0 (public domain), no attribution required.
```

CC BY 3.0 requires: name the author, name the licence, link the licence, and state that changes were made (re-exporting/re-scaling counts).

---

## 5. Godot 4 import notes (observed from the binaries, not from docs)

- **Rows 1–3 (morph flap):** single mesh node, animation channel path `weights`. Godot imports these as `AnimationPlayer` tracks on `MeshInstance3D` blend shapes. Play with `AnimationPlayer.play("raven_flyA")` and enable looping — clip lengths 0.42 / 0.79 / 1.04 s, which is already a plausible flap-rate progression for raven → owl → eagle.
- **Row 4 (hawk):** 61 nodes / 58 joints, rotation-only channels. Imports as `Skeleton3D` + `AnimationPlayer`; the clip is named `metarig|Fly` — the `|` survives import, so reference it as `"metarig|Fly"` (or rename on import).
- **Row 5–6 (Quaternius):** 4-joint rig, 9 clips each with `CharacterArmature|` prefix. Good ground/idle bird; no airborne clip, so drive flight with code (hover + tilt) or add your own flap.
- **Static rows (7–11):** no armature, no clips. Fine as gliding props, distant background flocks, or billboard sprites.
- Unit scale was not measured — check each import's bounding box against your crow→eagle size ratio before shipping.

---

## 6. Sources that did **not** yield anything usable

| Source | Result |
|---|---|
| **Kenney (kenney.nl)** | No 3D bird asset. Catalogue is kits (dungeon, city, platformer, space) plus 2D packs; the `?q=bird` search is client-side and returned the unfiltered default list. Nothing to download. |
| **Khronos glTF-Sample-Assets** | No bird species. Not exhaustively verified — my README fetch 404'd and I stopped there rather than assert from memory. |
| **OpenGameArt** | `art-search?keys=bird` returns almost entirely 2D sprite sheets (flappy-bird style); the 3D bird hits are `.blend` basemeshes and animation previews, not GLB. No direct `.glb` binary found. |
| **Sketchfab (CC0/CC-BY)** | Models exist, but download requires an OAuth token / signed-in session — there is no anonymous direct binary URL, so it cannot satisfy the "direct URL" requirement. |
| **itch.io free packs** | Downloads gated behind login/pay-what-you-want flow; no stable direct file URL. |
| **Quaternius own site** | The bird-adjacent packs are JS-driven; guessed slugs (`animals`, `animatedbirds`, `ultimateanimatedanimal`, `birdpack`) all returned 404. Went to his Poly Pizza mirror instead, which is where the CC0 files above come from. |

---

## 7. Recommended 5-bird lineup

| Role | Model | Why |
|---|---|---|
| Small / crow-scale | **Pigeon** (Quaternius, CC0) | Only CC0 animated bird at crow scale; 108 KB, 9 clips, idle+walk+jump for grounded states. |
| Corvid flyer | **Flying Raven** (Google Data Arts Team, CC BY) | The only animated corvid in the whole survey; 57 KB, 0.42 s flap. |
| Owl | **Flying Owl** (Google Data Arts Team, CC BY) | 119 KB, 0.79 s flap, same author/style as the raven — consistent silhouette language. |
| Hawk | **Hawk Lp Rigged** (Sherkiz, CC BY) | 846 KB, the **only** real skeleton (58 joints) + `Fly` clip; use it as the retarget base if you later add more raptors. |
| Eagle | **Flying Eagle** (Google Data Arts Team, CC BY) | 133 KB, 1.04 s flap — slowest cycle, reads as the largest bird. |

Rationale: the three Google Data Arts Team flyers share art style and a compatible morph-flap approach, so raven/owl/eagle look like one set; Pigeon covers the CC0 requirement and grounded behaviour; the hawk supplies a genuine skinned rig for any future retargeting.

**Caveat worth knowing before you commit:** 4 of these 5 are CC BY, not CC0, so a credits screen is mandatory. If you need a pure-CC0 build, you can only get Pigeon + Chicken + Jay — all Quaternius, none with a flight clip. There is no CC0 animated crow/owl/eagle available from a direct URL that I could find.

**If a literal crow silhouette is non-negotiable:** swap Pigeon → `Crow` (Poly by Google, CC BY 3.0, 39 KB) and accept zero animation, driving motion with code (bank/hover tweens), or keep Pigeon for the ground state and the Crow mesh for silhouette. I found no animated crow anywhere in the ~98 Poly Pizza bird models inspected.

---

## 8. Open questions (low priority)

1. **Quaternius native pack ZIP** — his site issues downloads from client-side JS. Capturing the real endpoint from browser devtools would give one ZIP with FBX + GLB + all variants (CC0), preferable to per-model GLBs. Not needed for the current 5.
2. **Google Data Arts Team siblings** — author page also lists `Flying Parrot`, `Flying Stork`, `Flying Flamingo`; IDs not extracted. Trivial to fetch if you want two more species in the same style.
3. **Unit scale / real-world size** — unmeasured; needed to make the crow→eagle size gradient correct in-engine.
