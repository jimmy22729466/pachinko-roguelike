# AGENTS.md

Night-market pachinko roguelike prototype. Godot 4.8, GDScript, GL Compatibility renderer,
720×1430 portrait, physics at 120 Hz. `README.md` (Traditional Chinese) is the detailed design log,
one section per version. Read the section for whatever system you touch.

## Specs first (OpenSpec)

- **Before developing:** read the spec of every system you will touch, in `openspec/specs/<name>/spec.md`. They describe what the game does now.
  `openspec list --specs` lists them, `openspec list` shows changes in progress. Read only the relevant ones, not all of them.
- **After changing behavior:** update the related specs so they match the code again.
- **Before pushing:** update `README.md` and commit it. It does not have to be updated with every commit.

## Project layout

- **Entry scene: `Game.tscn`** → `scripts/v4/game.gd`. Only `scripts/v4/` is live code.
- Legacy, keep untouched: `Build.tscn` + `scripts/build_main.gd` (v3.1), `Main.tscn` + `scripts/main.gd` (v1.3),
  `scripts/parts_db.gd`, `scripts/run_state.gd`.
- `scripts/v4/` modules:
  - `geom.gd`: shared geometry constants (board, grid, rail, ball, launch). The single source of truth for drawing and physics.
  - `part_db.gd`: `PARTS` (39 animal cards + the `stone` seed peg + 6 `hazard` facilities), `REGIONS` (sky / land / sea), `SCHOOLS` (3 starter decks: nail / split / mult).
    Use `DB.def(id)`, never raw `PARTS[id]`. Shop, codex and decks use `DB.card_ids()` (excludes `wild` entries: `stone` and the hazards).
  - `part_geom.gd`: shape → footprint / collider / outline (`circle rect poly arc badge rotor field zone`).
    Collider and drawing must use the same size source: `rotor` and `arc` use the data size (`DB.def` w/h), not the rotated footprint, so any angle matches what is drawn.
  - `board.gd`: grid occupancy, part bodies, seed pegs, frame, spotlight boost, pockets.
  - `ball_mgr.gd`: ball lifecycle, collisions, field effects, stuck rescue, settlement, trails, path recording.
  - `momentum.gd`: every "momentum" number (v7.9): relay → game rate, shot hype → level 0–4 → bounce height, minimum push speed, throw strength, hit-stop, squash.
    Read them through its functions so the test-mode overrides apply.
  - `impact_fx.gd`: level-4 radial blur and impact lines (the only blur allowed by the art style).
  - `states.gd`: the 5 pig states (`slime wet fishy volt heavy`): timers plus reversible side effects, no scoring.
  - `score_mgr.gd`, `deck_mgr.gd`: relay (combo × `relay_mul`), hype and multipliers; draw / discard / reshuffle.
  - `ball_db.gd`: ball types (`TYPES`, `SPECIALS`).
  - `relic_db.gd`, `relic_art.gd`: relics (抗爭道具) data and badges.
  - `animal_art.gd`: draws animal features from a part's `look` dict (`back` / `front` / `flock` / `pocket`), layered on the shape body;
    `sprite()` draws the animals that have a hand-drawn image (`sprite` field).
  - `pig_art.gd`, `hazard_art.gd`: pigs (balls) and facilities.
  - `comic.gd`: palette and drawing helpers (`rrect`, `rrect_outline`, `rays`, …).
  - `game.gd` (~7900 lines): state machine, input, **all** UI and FX drawing, coins, shop, codex, boss levels.
- `art/`: hand-drawn PNGs supplied by the user (elephant, sparrow, basic pig).
- `tests/`: headless sims and regression scenes, screenshot scenes, `make_font.py`.
- `shots/`: verification screenshots (committed).
- `docs/`: **published GitHub Pages web build** (committed on purpose). `docs/v11`, `v12`, `v13` are old builds.
- `addons/godot_ai/`: Godot AI MCP plugin (editor plugin + `_mcp_game_helper` autoload). Not game code.

## Core rules / conventions

- **Procedural by default.** All visuals are `_draw()` calls and all colliders are built at runtime.
  Exceptions are the font (`assets/ui_font.otf`) and the user's hand-drawn sprites in `art/` (elephant, sparrow, basic pig), which are also
  drawn inside `_draw()`: animals through the `sprite` field and `animal_art.sprite()`, the basic pig in `pig_art.gd`.
  Add an image only when the user supplies one, and don't build nodes in `.tscn` for game objects.
- **Data-driven parts and balls.** Parts are animals. A new part is one entry in `part_db.gd` `PARTS` (`shape`, `w/h` in _design cells_,
  shape params, `bounce/kick`, `pts/combo/eff/...`, `cat`, `region`, `look`), plus optionally a `SCHOOLS[i].deck` entry.
  A new ball type is one entry in `ball_db.gd` `TYPES` plus its id in `SPECIALS`. Ball behavior dispatches on the type's `eff`
  (cached as meta `beff`) and reads its numbers with `BDB.param(id, key, default)`; never branch on a ball id.
  Don't special-case them in `board` or drawing code.
  All balls share `BALL_MASS` (0.70) and the default physics material (v4.41, restored in v4.78): a ball type must not change speed or bounciness, so don't add per-type `mass`/`mat_bounce`/`bounce`/`friction`.
  Momentum (v7.9) applies to every ball type alike: relay changes only the game rate, a pig's own shot hype sets its bounce level.
  Pig states (`states.gd`) may change speed, gravity or mass temporarily, and must restore them when they expire.
- **Grid density:** `G.GS = 2`. Part data uses design cells; `DB.def()` multiplies `w,h` by `GS` (board is 28×41 cells,
  `CELL = 610/30`). Anything placed or scattered on the grid (pegs, coins, ban zones, arc-blocked area) must scale by `GS`.
  Tooltips still show design-cell sizes.
- **Regions (v4.39):** the board is split by rows into sky (rows 0–15), land (16–33) and sea (34–40)
  (`geom.gd` `REGION_*` are in design rows; `DB.region_rows_of()` gives real rows).
  Each animal may only be placed inside its `region`, or inside any one of its `regions` (cross-region animals, v4.70). Always check placement with
  `board.can_place(id, cx, cy, w, h, ignore, rot)` (region + same-layer cells); pass `rot` for tilted parts.
  Pockets are sea animals. Regions are spatial and independent of layers.
- **Three layers:** `L_TOP` (aux fields: eagle magnet and owl spotlight, which buff mid parts), `L_MID` (**the only colliding layer**),
  `L_BOTTOM` (pass-through fields + `zone` pockets). Occupancy is exclusive per layer, and layers may stack.
  `board.pocket_at()` only matches `shape == "zone"`.
- **Rotation:** free 0–355° in 5° steps (`ROT_STEP`; Q/E, wheel; R = 90°; tapping a placed animal rotates it 45° for touch screens).
  Footprint = the cells the rotated outline really covers (`PG.cell_mask`, v4.77; an empty mask means the whole bounding box).
  Physics, occupancy and pocket checks use `raw_rect_of/raw_center_of`. `rect_of/center_of` include the visual knockback offset.
- **Launch rail is guided, not simulated:** the ball is frozen and moved along a precomputed polyline, then released tangentially.
  The first ball has zero spin, so its trajectory is deterministic. Don't turn the rail back into pure physics.
- **Time (v7.9):** `game.gd` `_apply_time()` is the only writer of `Engine.time_scale` and the physics tick rate; every step stays 1/120 game second, so speed never changes the path.
  Register slow motion or hit-stop with `time_fx_add(name, mul, real_seconds)`. Rules count physics steps, never the system clock; pure display timers use `real_delta()`.
- **Knockback, squash, `> <` eyes and struggling are display only:** rules read `raw_center_of/raw_rect_of`, and display randomness uses `fx_rng`.
- **Physics callbacks:** never add or remove nodes inside `body_entered` and similar callbacks. Use `call_deferred`.
- **Anti-explosion caps:** keep them when you change scoring. They are: one effect per part per ball (peacock 2), ≤70 hits per ball, ≤96 hits per shot (including splits),
  ≤2 split depths, ≤6 balls, effect-chain depth ≤3 (`TRIGGER_DEPTH`), limited pocket re-entry per ball (`reentry`),
  stuck-nudge ×2 (`MAX_NUDGE`, then the ball scores 0), 45 s lifetime as a safety net (`HARD_LIFE`), split balls score `0.45^depth` (`SPLIT_DECAY`).
  The old ×2.2 multiplier cap is gone since v5.0 (`BALL_MULT_CAP` is 99), and `relay_mul` has no cap.
- **Scoring (v4.85, v5.0):** shot score = `score.relay()` (combo × `relay_mul`, at least 1) × `hype_pool`, computed after every ball has settled.
  A ball's landing hype lives only in `ball_mgr.ball_value()`; the in-flight HUD uses it through `shot_state()`. Header of `score_mgr.gd` has the full formula.
- **Lion roar (v5.0):** moves all `L_MID` animals to random cells in their region; `board.restore_homes()` puts them back when a ball lands in a pocket.
  Read positions from the board at run time, never cache them across a shot.
- **Deck loop (v4.18, v4.53–v4.56):** draw `DRAW_PER_BALL = 4`. The discard is reshuffled only when the draw pile is empty;
  if fewer than 4 cards are left, only those are drawn.
  Placement costs **dispatch points**: a level starts with the school's `dispatch_start`, each later ball adds `dispatch_gain`,
  and unused points carry over up to `place_cap()` (school `dispatch` + `place_extra` + relics).
  Each animal costs `DB.dp(id)` (`dp` field; `cost` is the shop price). Moving a placed animal is free;
  a placed animal leaves the hand at once and cannot be taken back or refunded (v6.9.5). The placed card leaves the cycle; the rest go to discard on launch.
  On a new level, alive board blueprints return to the deck and discard reshuffles in. Unique parts must never duplicate.
  `tests/consume_test.tscn` and `tests/dispatch_test.tscn` guard this.
- **Determinism:** seed pegs, coins, loadouts, boss modifiers, shop shelves and the deck shuffle (`deck.reseed` at level start) use level-based RNG seeds, so the same level reproduces.
  Keep new randomness seeded the same way. In-flight randomness (splits, nudges, lucky, fuse burst, portals) and the shop
  use the unseeded global `randf()`, so `sim5` scores differ run to run; use `tests/ball_type_test.tscn` (seeded) for exact regressions.
- **Run structure:** 9 levels, and every 3rd is a boss (`BOSS_EVERY`, target ×`BOSS_TARGET_MUL`, random restrictions).
  Reaching the target ends the level once the shot has settled. Target = `TARGET_BASE × TARGET_GROW^(level-1) × ACT_MUL^(bosses beaten)` (`level_target()`).
- **Hidden test level (v5.1, v5.3):** F2 toggles `test_mode` on any screen (endless balls and dispatch points, all 39 animals in paged hands).
  `scripts/v4/test_tools.gd` is its tool panel (T); spec `ui-test-mode`. Tools must do nothing outside `test_mode`. Turning it off starts a new run. Guard new level-flow code against it.
- **Art style** (`comic.gd` palette): flat fills, thick ink outline `#17142b`, cabinet magenta `#d81b70`,
  neon cyan `#5fe3e8` **only for interactive things**, hard single-offset shadows, no gradients and no soft glow.
  Black text gets no outline.
- **UI text is Traditional Chinese.** The font is a **subset**: after adding any new CJK character to a `.gd` file,
  run `python tests/make_font.py` (needs `fontTools` and `C:\Windows\Fonts\NotoSansTC-VF.ttf`), or the glyph renders as missing.
  `tests/font_check.tscn` renders sample text so you can spot glyphs falling back to the system font.
- Code comments are written in Traditional Chinese; follow the surrounding style. Tabs for indentation, typed GDScript.

## Running / testing

`godot` below means the Godot 4.8 editor executable. It is not on PATH on this machine, so use its full path.

```
# Balance sim: greedy bot plays N levels, prints LEVEL / CLEAR / OVER / LAND (school 0/1/2)
godot --headless --fixed-fps 120 --path . "res://tests/sim5.tscn" -- school=0 levels=6

# Deck-cycle regression (expect CHECK1..6 OK)
godot --headless --fixed-fps 120 --path . "res://tests/consume_test.tscn"

# Ball-type regression (expect RESULT OK; seeded fingerprints must stay identical across refactors)
godot --headless --fixed-fps 120 --path . "res://tests/ball_type_test.tscn"

# Momentum and hit feedback (expect RESULT OK); before/after stats: tests/momentum_sim.tscn (one CSV line per shot)
godot --headless --fixed-fps 120 --path . "res://tests/momentum_test.tscn"   # also impact_test

# Screenshot scenes (need a display; write to shots/)
godot --path . "res://tests/shots5.tscn"      # main UI set
godot --path . "res://tests/showcase.tscn"    # every part, scale/shape check
# others: boss_test, rot_test, grid_test, hitfx_test, tray_test, zoom_test, shop_shot

# Web export → docs/
godot --headless --path . --export-release "Web" docs/index.html
```

The Godot AI MCP (`godot-ai` server, editor plugin enabled) can also run the project, read logs and take screenshots
while the editor is open.

## Subagents

Project agents live in `.claude/agents/`. When a task touches one of these systems, **delegate it to the matching agent
without waiting to be asked** (this section is the user's standing request to do so):

| Agent | Use for |
|---|---|
| `ball-system` | balls: types, physics, launch rail, splits, stuck rescue, combo / multiplier / settlement scoring |
| `part-system` | animals and board: effects, colliders, footprint, regions, layers, hazards, pegs, deck, dispatch points |
| `relic-system` | 道具 = relics (抗爭道具): passive effects, hooks, relic shelf, prices, rarity, boss loot |
| `ui-ux` | every screen, input, HUD, tooltip, FX, UI copy, font |

Dispatching (main session):
- For any feature, behavior change or bug fix in the table, calling the agent is the **first step**: do not read the code or
  plan the change yourself first, the agent does that.
- Quick lookups, trivial edits (a typo, one constant) and work outside these systems (level targets, boss modifiers, export) stay in the main session.
- Cross-system work: split it by owner. Do the rules / data first, then hand the result to `ui-ux` for the screen.
- Never let two agents edit files at the same time if they share one. `game.gd` and `ball_mgr.gd` are shared by several agents,
  so run those one after another. Read-only questions may run in parallel.
- Agents start without this conversation: give them the goal, the user's constraints and any decision already made.
- The main session owns the version bump, `README.md` section, web export and commits.

Rules for every agent:
- Report stale docs you find.
- Stay in your own area. If the fix belongs to another system, report what is needed instead of changing it.
- Do not commit, push, bump the version, export to `docs/`, or stash / reset the working tree.
- Do not change balance numbers beyond what was asked; propose them instead.
- Run tests with the Godot console build, `D:\Desktop\程式\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64_console.exe`
  (the first `.exe` is a folder). Run independent tests and the three `sim5` schools in parallel, at most about 4 at a time.
- Judge a test by its printed `RESULT` / `CHECK` lines, not the exit code (failing tests can exit 0).
  There are no known failures: any failure is a regression. If one has to stay, list it here and remove it once fixed.
- Report back: files changed, behavior before / after, test results with numbers, new CJK characters or font rebuild,
  and anything left for another agent or for the README section.

## Parallel sessions

Several Claude sessions may develop different tasks in this repo at the same time, so uncommitted changes you did not make
may belong to another session.

- Before editing, check `git status` / `git diff` for changes that are not yours. Never overwrite, revert, stash or commit them.
- If your work overlaps or conflicts with another session's (same file or function, same spec, same version number),
  talk to it: find it with `ListAgents`, message it with `SendMessage`, and agree on who edits what and in which order.
- Say which files and functions you are touching, and tell the other session when you are done so it can re-read them.
- Re-read a shared file right before editing it, and stage only your own changes when committing.
- If the other session cannot be reached or you cannot agree, ask the user.

## Version / commit workflow

Each feature ships as a version bump `v4.NN`. Follow the existing pattern:

1. Code change plus the related spec updates. Add or adjust a `tests/*_test` scene and `shots/` screenshot when visual.
   Regenerate the font if new characters were added.
   Commit: `v4.NN short english description`.
2. Before pushing, append a `## v4.NN …` section to `README.md` (Chinese) for each version, describing the behavior
   plus sim / regression numbers, and commit it.
3. Re-export the web build into `docs/` and commit separately: `docs: export v4.NN web build`.

After balance-affecting changes, run `sim5` for all three schools (at least 3 levels) and report the scores.

**對話請用繁體中文回應我**
