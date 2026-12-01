# Miami Shootout Simulation Prototype

A first-person-capable, source-aware historical simulation prototype of the April 11, 1986 FBI Miami shootout. Built in Godot 4.7.

The current build is a forensic visualization prototype with a playable first-person tactical branch: it offers a role-selection menu, a deterministic crash reconstruction, a source-labeled historical replay, and a graybox FPS mission around Platt's vehicle exit, Cutlass hood crossing, advance on the Buick, and escape attempt. After the crash, choose **Replay Baseline** to run the untouched relative timeline or **Try Tactical Run** to enter live combat in a separate, repeatable intervention branch.

### Tactical Controls

- `WASD` moves, `Shift` sprints, `Ctrl` crouches, and `Q` / `E` lean.
- Mouse look aims; left click fires; `R` reloads; `F` performs the current traversal action.
- `C` toggles the overview camera, `B` returns to baseline replay, `T` restarts the tactical run, and `Esc` releases the mouse.

The replay and tactical mission use a **modeled reconstruction** of the subject seats: **Matix drives and Platt occupies the front passenger seat**. Platt leans across Matix and fires the Mini-14 through the driver-side window, then exits first through the driver-side window and crosses the Cutlass hood. The historical replay then shows Matix, wounded and incapacitated, regaining consciousness and following Platt before both enter Grogan and Dove's Buick. The seat assignment, exact second-level timing, and movement waypoints are modeled estimates, not directly documented FBI facts.

---

## Current Status: Historical Replay + Tactical Vertical Slice

**Press Play = role-selection menu.** Choose any of the eight FBI agents or either subject, Michael Lee Platt or William Russell Matix, to open the crash reconstruction.

| Control | Action |
|---------|--------|
| Role buttons | Start as the selected character |
| Replay Baseline / Try Tactical Run | Choose a run after the crash |
| B | Start/replay the baseline, or return from the tactical branch |
| T | Start/restart the tactical branch |
| R | Restart the crash before the run; replay baseline or reload during a run |
| C | Toggle tracking/fixed view during crash; overview/first-person in tactical mode |
| WASD + mouse | Move and look during the tactical branch |
| Left click | Fire a modeled raycast shot at the target or cover |
| Esc | Release the captured mouse cursor |

The crash sequence is a **keyframed animation**, not a physics simulation. The baseline timeline is deterministic and source-labeled. Tactical mode restores the same post-crash actor snapshot, disables the historical timeline, and records player movement, shots, and reloads in a separate intervention log. Other participants remain static except Platt, who automatically performs the modeled suppression burst, blocked-door escape, window exit, Cutlass-hood vault, and advance to cover whenever another role is selected. The showcase uses one opposing target and temporary cover geometry explicitly labeled as modeled, not historical.

### What Runs Now
- A graybox reconstruction of the pursuit and crash on Southwest 82nd Avenue
- A grouped role-selection menu for all eight FBI agents and both subjects; the selected roster identity appears in the crash HUD
- Ten participant profiles with source-supported weapon records and vehicle-seat assignments
- Deterministic, repeatable keyframe animation across six phases: Approach -> Car Stop -> First Ram -> U-Turn -> Second Ram -> Impact/Settle
- A post-crash choice between the source-labeled baseline replay and a separate tactical branch
- An overview-only historical baseline replay that leaves the canonical event log intact
- A deterministic tactical reset to the cached gunfight opening state, with the canonical timeline paused
- One controllable participant, live opposing targets with raycast fire, reload, and collision-backed modeled cover that blocks AI hits without silencing AI fire
- A suppressive-fire model in the tactical branch: both the player and the AI fire dispersed rounds in bursts, the AI keeps firing at a target's last known position while it is behind cover, and the HUD reports rounds fired and hits landed for each side
- A deterministic Platt companion route for non-Platt roles: 13-round vehicle suppression burst, jammed driver-door cue, driver-side window exit from the front passenger seat, Cutlass-hood vault, and fender cover advance
- A separate intervention log for movement checkpoints, shots, reloads, and any modeled loadout override
- Fixed-damage tactical hits and explicit miss/cover-block outcomes; this is not yet the ballistic or multi-barrier model
- Tactical volume is modeled, not validated: the roughly 131-145 round count in FBI-1 is a sourced figure, but the tactical branch reaches that volume through an approximate burst cadence and dispersion cone rather than a source-governed account of who fired what
- Source labels and explicit estimates for approximate on-foot coordinates
- Headless verification harness (crash_verifier.gd) asserting determinism, end-state geometry, restart behavior, and collision validity
- A second headless harness asserting all ten historical spawns, profiles, weapon resources, and tactical role setup
- A replay-safe simulation clock with large-step event dispatch, deterministic seed resets, actor-state restoration, relative seek, and a source-aware event log
- A source-tagged relative Miami gunfight timeline with explicit confidence and disputed-claim flags
- Seventeen executable timeline events (movement, weapon arming, wound state) plus three annotations kept for sourced outcomes the ballistic model cannot yet reproduce; no FIRE_WEAPON events until shot outcomes are source-governed
- A live event-log HUD showing simulation time, event kind, id, and result for the most recent events
- A third headless harness asserting the Miami timeline data is executable, every event resolves, each MOVE_TO actor ends within 0.1 m of its target, and authored routes have finite non-duplicate waypoints, positive duration, valid arrival posture, and matching endpoints
- HUD that explicitly labels: blockout reconstruction, estimated from written sources (not Exhibit A), time is account-dependent

---

## Project Structure

```text
new-game-project/
|-- project.godot                 # Godot 4.7 project config
|-- icon.svg                      # Window icon
|-- ROADMAP.md                    # Full milestone plan & working principles
|-- README.md                     # This file
|-- docs/
|   |-- MILESTONE_1.md           # Implementation notes, verification, sources
|   |-- RESEARCH_crash.md        # Source extraction, vehicle roles, disagreements
|   |-- SCENE_COORDINATES.md    # Coordinate frame, graybox dimensions, uncertainties
|-- scripts/
|   |-- core/                    # Simulation engine (Milestone 2+)
|   |   |-- game_session.gd          # Selected role across scene changes
|   |   |-- simulation_manager.gd    # Autoload: timeline, seed, replay
|   |   |-- simulation_driver.gd     # Legacy prototype (unused by main.tscn)
|   |   |-- first_person_controller.gd # Collision-aware WASD/mouse possession
|   |   |-- tactical_showcase.gd     # Tactical target, cover, raycasts, and branch log
|   |   |-- historical_spawn_system.gd # Actor instantiation and weapon state
|   |   |-- historical_spawn_verifier.gd # Spawn/profile/weapon checks
|   |   |-- historical_timeline_verifier.gd # Source timeline checks
|   |   |-- actor.gd                 # Base actor: health, ammo, weapons, damage
|   |   |-- actor_profile.gd         # Actor data resource
|   |   |-- weapon_data.gd           # Weapon data resource
|   |   |-- timeline_event.gd        # Timeline event resource
|   |   |-- timeline_data.gd         # Timeline resource (source-labeled)
|   |   |-- ballistic_solver.gd      # Ballistics & barrier penetration
|   |   |-- wound_calculator.gd      # Wound modeling
|   |   |-- shot_result.gd           # Shot outcome resource
|   |   |-- wound_result.gd          # Wound outcome resource
|   |-- data/                    # Weapon/actor profile resources (.tres)
|   |   |-- historical_spawn.gd     # Position data with source/confidence fields
|   |   |-- historical_spawn_layout.gd # Ten-person historical opening layout
|   |   |-- actor_profile_registry.gd # Profile resource lookup
|   |   |-- weapon_registry.gd      # Weapon resource lookup
|   |-- crash/                   # Milestone 1: crash opening
|       |-- crash_scene.gd           # Main controller: blockout, camera, HUD, keys
|       |-- crash_sequence.gd        # Keyframed animation & phase state
|       |-- crash_blockout.gd        # Static geometry: road, sidewalk, yard, tree, wall
|       |-- vehicle_factory.gd       # Primitive box vehicle builder
|       |-- crash_roster.gd          # Vehicle + occupant assignments
|       |-- crash_verifier.gd        # Headless determinism & geometry checks
|       |-- capture_shots.gd         # Screenshot tool for staging review
|   |-- ui/
|       |-- title_menu.gd             # Role-selection menu
|       |-- title_menu_verifier.gd    # Headless menu-flow checks
|-- scenes/
    |-- title_menu.tscn          # Startup role-selection screen
    |-- title_menu_verifier.tscn # Menu-flow test scene
    |-- historical_spawn_verifier.tscn # Historical spawn test scene
    |-- simulation_clock_verifier.tscn # Deterministic clock test scene
    |-- historical_timeline_verifier.tscn # Source timeline test scene
    |-- main.tscn                # Crash sequence: camera, lighting, environment, HUD
```

---

## Running the Project

### Prerequisites
- Godot 4.7.2 (Forward Plus renderer, Jolt Physics)

### Editor
```sh
godot --path .
```

Press Play (F5) to open the role-selection menu. Open `scenes/title_menu.tscn` to run the menu directly.

### Headless Verification
```sh
godot --headless --path . res://scenes/title_menu_verifier.tscn
godot --headless --path . --script res://scripts/crash/crash_verifier.gd
godot --headless --path . res://scenes/historical_spawn_verifier.tscn
godot --headless --path . res://scenes/simulation_clock_verifier.tscn
godot --headless --path . res://scenes/historical_timeline_verifier.tscn
```

The menu verifier checks role buttons, invalid-role handling, selection persistence, and the launch/HUD flow. The crash verifier checks determinism, end-state geometry, restart behavior, no vehicle pass-through, and contact bounds. The spawn verifier checks all ten participant profiles and opening positions, then exercises baseline/tactical isolation, cover blocking, a clear raycast hit, and repeatability. The clock verifier checks event crossing, ordering, pause/speed behavior, exactly-once execution, reset restoration, relative seek, and repeated replay determinism.

### Staging Screenshots
```sh
godot --path . scenes/capture_shots.tscn --resolution 1280x720
```

Outputs to user data directory under crash_shots/.

---

## Design Principles

| Principle | What It Means Here |
|-----------|-------------------|
| Determinism first | Same timeline + seed + settings = identical result. Actor and ballistic RNGs are reset centrally. |
| Source attribution | Every timeline carries source labels (FBI-1, FBI-2, MH-1, MH-2). Disagreements are surfaced, not hidden. |
| Blockout before detail | Primitive shapes, simple colors, basic controls. Detail added only when a test requires it. |
| Presentation != simulation | The crash opening is a scripted animation. The timeline replay (Milestone 2+) is the simulation. |
| Uncertainty is data | HUD flags: layout estimated, time account-dependent, Mini-14 carrier disputed. |
| No premature claims | Every shot matches the record is not a criterion. Show the model, the sources, the assumptions. |

---

## Roadmap Summary

| Milestone | Goal | Status |
|-----------|------|--------|
| 1 -- Graybox Crash | Play -> deterministic crash opening, restart, camera toggle | Complete |
| 2 -- Reliable Time & Replay | Timeline events fire in order, reset restores state, seed reset, relative seek | Complete |
| 3 -- Source-Labeled Timeline | Event-level provenance, uncertainty flags, timeline plays after handoff, visible event log | Complete |
| 4 -- Blockout & Movement | Spatial clarity for selected passage, time-based movement | In progress -- movement done; blockout refinement open |
| 5 -- Weapons, Barriers, Wounds | Scene raycasts, multi-barrier penetration, reproducible hits | Planned |
| 6 -- Actor Possession | Take control of one actor, branch log, baseline preserved | Planned |
| 7 -- Compare & Counterfactuals | Side-by-side runs, controlled changes, reproducible from inputs | Planned |

Deliberately deferred: detailed models, complex animations, full-scene art, sophisticated AI, pellet-by-pellet ballistics, elaborate UI.

---

## Sources

| ID | Source | Type |
|----|--------|------|
| FBI-1 | FBI, Shooting Incident, 4/11/86 Miami, FL, Report of Inspector, June 5, 1986. BUFile 62-121996 (FBI Vault, Part 1 of 4) | Primary -- official report |
| FBI-2 | FBI, William Russell Matix, et al., Part 08 (case synopsis with Exhibits) | Primary -- case file |
| MH-1 | The Miami Herald, April 20, 1986, The FBI Shoot-Out: A Reconstruction | Secondary -- contemporaneous reconstruction |
| MH-2 | The Miami Herald, April 12, 1986, Worst shootings in Miami, Florida | Secondary -- same-day news report |

Key disagreements surfaced in the simulation:
- Time of car stop: FBI approx 9:32 AM vs. April 20 Herald reconstruction approx 9:19 AM; April 12 Herald report places gunfire approx 9:35 AM
- First contact: FBI-1 = Manauzzi rammed first; MH-1 = Hanlon pulled alongside, Platt swerved into him
- Mini-14 carrier: FBI ballistics = Platt; MH-1 scene agents = Matix (flagged as disputed)
- Total rounds: FBI-1 internally inconsistent (approx 131-145)

The official Exhibit A diagram and aerial photographs were not transcribed -- all spatial layout is estimated from written descriptions.

---

## Known Limitations

- Not a validated reconstruction. Spatial layout = estimates from text, not Exhibit A transcription.
- No wall-clock time in the gunfight timeline. The first-gunfire relative anchor is used because the contemporary accounts differ in both clock time and editorial version.
- Camera is a visualization choice. No camera existed at the actual event.
- Not modeled: radiator fluid, bollards/posts, tree species, vehicle paint, glass, injuries, gunfight, round count.
- The tactical branch approximates suppressive fire: `spread_degrees` drives a geometric dispersion cone and the AI uses a modeled burst cadence to produce high volume and a low hit rate. The dispersion figures are approximations, the AI aim point is a modeled estimate, and the resulting round counts are not validated against the sourced 131-145 round range.
- Vehicle letter designations (FBI Car A/B/C/D/E) are inconsistent in FBI-1 -- simulation uses occupant names instead.
- Movement speeds are estimates. `ActorProfile.movement_speed` defaults to 2.5 m/s as an explicit upper bound; the sources measure no one's pace.
- Timeline wound events carry an explicit `bleed_timer` estimate (600 s) so the state persists; it is not a sourced medical fact.
- `MOVE_TO` positions are graybox estimates. Routes remain authored waypoint arrays with optional smooth travel-facing behavior; there is no NavMesh, automatic pathfinding, collision validation, or barrier-aware movement.

---

## Next Steps

1. Milestone 4 remainder: refine the blockout around the documented passage and record coordinate axes, units, and uncertain placements.
2. Milestone 5: add source-governed shot events (FIRE_WEAPON) with scene raycasts and multi-barrier penetration before any simulated fire; keep outcomes the record states as annotations until then.
3. Add time-based movement for any newly documented positions, keeping the crash cinematic separate.

See ROADMAP.md for full detail, docs/MILESTONE_1.md for the crash opening, and docs/RESEARCH_timeline.md for the event-clock research and source reconciliation.

---

## License

This project is a historical research prototype. Source materials are public records (FBI Vault, newspaper archives). Code and simulation output are for educational/forensic visualization purposes.
