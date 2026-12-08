# Miami Shootout Simulation Prototype

A first-person-capable, source-aware historical simulation prototype of the April 11, 1986 FBI Miami shootout. Built in Godot 4.7.

The current build is a forensic visualization prototype with three post-crash modes: a role-selection menu and deterministic crash reconstruction; an untouched source-labeled baseline replay; an evidence-guided **Historical Scenario** where sourced beats drive non-player actors while the player remains responsible for their own character; and a separate **Try Tactical Run** free-combat sandbox. After the crash, choose the mode that matches whether you want to observe the record, play against it, or explore combat without historical direction.

### Tactical Controls

- `WASD` moves, `Shift` sprints, `Ctrl` crouches, and `Q` / `E` lean.
- Mouse look aims; left click fires; `R` reloads; `F` performs the current traversal action.
- `C` toggles the overview camera, `B` returns to baseline replay, `H` starts/restarts the historical scenario, `T` starts/restarts the tactical sandbox, and `Esc` releases the mouse.

The subject seats—**Matix driving and Platt in the front passenger seat**—are **CORROBORATED** by external accounts, not locally transcribed FBI seat passages (see `docs/RESEARCH_provenance_addendum.md`). Platt's passenger-side window exit is **CORROBORATED** by one secondary account; the eyewitness and Officer.com accounts do not specify the exit side. The current route climbs directly from that window onto the adjacent Cutlass roof, then crosses its hood; that body path is **MODELED**. The blockout leaves only 0.05 m between the vehicles, so it cannot physically represent a person walking through the reported gap. The former driver-side route remains a **MODELED** alternative, not a sourced account. At T:180, the timeline authors Matix entering the Buick before Platt; that order is **MODELED** and **DISPUTED** by conflicting external accounts.

---

## Current Status: Historical Replay + Tactical Vertical Slice

**Press Play = role-selection menu.** Choose any of the eight FBI agents or either subject, Michael Lee Platt or William Russell Matix, to open the crash reconstruction.

| Control | Action |
|---------|--------|
| Role buttons | Start as the selected character |
| Replay Baseline / Historical Scenario / Try Tactical Run | Choose a run after the crash |
| B | Start/replay the baseline, or return from the tactical branch |
| H | Start/restart the evidence-guided historical scenario |
| T | Start/restart the tactical branch |
| R | Restart the crash before the run; replay baseline or reload during a run |
| C | Toggle tracking/fixed view during crash; overview/first-person in tactical mode |
| WASD + mouse | Move and look during the tactical branch |
| Left click | Fire a modeled raycast shot at the target or cover |
| Esc | Release the captured mouse cursor |

The crash sequence is a **keyframed animation**, not a physics simulation. The baseline timeline is deterministic and source-labeled. Historical Scenario mode restores the same post-crash actor snapshot and uses the existing relative timeline as a scenario spine: documented movement, weapon transitions, wounds, and firing beats guide non-player actors, while the selected actor stays under player control. If a player makes a documented beat impossible, the director records the divergence instead of forcing the historical outcome. Tactical sandbox mode restores the same opening snapshot, disables historical direction, enables limited opposing AI, and records player movement, shots, and reloads in a separate intervention log.

### What Runs Now
- A graybox reconstruction of the pursuit and crash on Southwest 82nd Avenue
- A grouped role-selection menu for all eight FBI agents and both subjects; the selected roster identity appears in the crash HUD
- Ten participant profiles with source-supported weapon records and CORROBORATED subject-seat assignments
- Deterministic, repeatable keyframe animation across six phases: Approach -> Car Stop -> First Ram -> U-Turn -> Second Ram -> Impact/Settle
- A post-crash choice between the source-labeled baseline replay, evidence-guided Historical Scenario, and free tactical sandbox
- An overview-only historical baseline replay that leaves the canonical event log intact
- A deterministic tactical reset to the cached gunfight opening state, with the canonical timeline paused
- A Historical Scenario director that reuses the source timeline, applies supported non-player beats, models representative firing volleys, and logs player-controlled or skipped beats as divergences
- Historical Scenario models Anderson's reconstructed 13-round in-car sequence as an uneven 7+6 volley across 64.08 timeline seconds; at the director's default 1x playback (historical seconds coincide with real seconds) this yields 2.88-5.76-second shot gaps, a 16.98-second pause, and a 64.08-second volley, all explicitly modeled rather than sourced
- Manauzzi is playable as an unarmed, under-fire role whose objective is SURVIVE AND REACH COVER; see docs/SLICE_manauzzi.md
- A restrained live divergence HUD that temporarily identifies historical beats altered during Historical Scenario play
- One controllable participant, live opposing targets with raycast fire, reload, and collision-backed modeled cover that blocks AI hits without silencing AI fire
- A suppressive-fire model in the tactical branch: both the player and the AI fire dispersed rounds in bursts, the AI keeps firing at a target's last known position while it is behind cover, and the HUD reports rounds fired and hits landed for each side
- A deterministic Platt companion route for non-Platt roles: modeled 8-round vehicle burst, 2.5-second pause, then 6 more rounds; CORROBORATED pinned driver door with MODELED Manauzzi-side adjacency; CORROBORATED passenger-side window exit animated over 2.8 seconds; MODELED climb onto the Cutlass roof and hood, and fender cover advance
- Combat presentation feedback layered over existing combat outcomes: escalating crash shake, first-person camera wobble, wound tint/tilt, cover-hit flashes, and positional gunfire/impact audio
- An audio-intensity controller that briefly ducks the master mix, low-passes SFX and ambience during nearby volleys, and plays a decaying tinnitus tone after close impacts or rifle fire; this changes presentation only
- Opposing-agent AI burst cadence and shot resolution remain unchanged; visible aim posture tracks line of sight, while cover impacts, suppression flashes, and nearby incoming fire add feedback without changing hit or divergence outcomes
- Cover-impact feedback on nearby cover: a blocked shot surfaces a material-aware impact cue and a cover flash, with separate distance gates for sound (18 m) and vision (24 m). Presentation only; see `docs/RESEARCH_manauzzi_impact_feedback.md`
- Unarmed-state feedback: an actor whose gun was lost in the crash is told so explicitly, and the tactical HUD reports the unarmed loadout. Whether a gun was lost is decided by the roster's crash-loss flag rather than by the absence of a weapon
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
- A post-mission debrief that compares the historical baseline with the player's outcome, lists up to three key divergences, retains the `SEPARATE FROM BASELINE` framing, and offers restart or return-to-menu actions
- A third headless harness asserting the Miami timeline data is executable, every event resolves, each MOVE_TO actor ends within 0.1 m of its target, and authored routes have finite non-duplicate waypoints, positive duration, valid arrival posture, and matching endpoints
- A headless harness for the cover-impact feedback slice: near/far distance gating, material cue selection, audio-intensity coupling, a presentation-only comparison across a started tactical run, and seeded-run determinism. Each check has been shown to fail when the behavior it covers is removed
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
|   |-- RESEARCH_manauzzi_impact_feedback.md # Cover-impact feedback slice
|   |-- SCENE_COORDINATES.md    # Coordinate frame, graybox dimensions, uncertainties
|-- scripts/
|   |-- core/                    # Simulation, actor control, and tactical systems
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
|   |-- audio/
|   |   |-- audio_intensity_controller.gd # Dynamic filtering, ducking, and tinnitus
|   |-- effects/
|       |-- screen_effects.gd       # Shake, wobble, wound, and cover feedback
|   |-- data/                    # Weapon/actor profile resources (.tres)
|   |   |-- historical_spawn.gd     # Position data with source/confidence fields
|   |   |-- historical_spawn_layout.gd # Ten-person historical opening layout
|   |   |-- actor_profile_registry.gd # Profile resource lookup
|   |   |-- weapon_registry.gd      # Weapon resource lookup
|   |-- crash/                   # Crash sequence and scene orchestration
|       |-- crash_scene.gd           # Main controller: blockout, camera, HUD, keys
|       |-- crash_sequence.gd        # Keyframed animation & phase state
|       |-- crash_blockout.gd        # Static geometry: road, sidewalk, yard, tree, wall
|       |-- vehicle_factory.gd       # Primitive box vehicle builder
|       |-- crash_roster.gd          # Vehicle + occupant assignments
|       |-- crash_verifier.gd        # Headless determinism & geometry checks
|       |-- manauzzi_impact_checks.gd # Cover-impact feedback checks
|       |-- capture_shots.gd         # Screenshot tool for staging review
|   |-- ui/
|       |-- title_menu.gd             # Role-selection menu
|       |-- title_menu_verifier.gd    # Headless menu-flow checks
|       |-- divergence_hud.gd          # Temporary live history-altered notifications
|       |-- debrief_screen.gd          # Player-facing after-action report screen
|       |-- debrief_screen_verifier.gd # Headless debrief/HUD checks
|-- scenes/
    |-- title_menu.tscn          # Startup role-selection screen
    |-- debrief_screen.tscn      # Post-mission historical/run comparison
    |-- debrief_screen_verifier.tscn # Debrief and HUD test scene
    |-- title_menu_verifier.tscn # Menu-flow test scene
    |-- historical_spawn_verifier.tscn # Historical spawn test scene
    |-- simulation_clock_verifier.tscn # Deterministic clock test scene
    |-- historical_timeline_verifier.tscn # Source timeline test scene
    |-- manauzzi_impact_checks.tscn # Cover-impact feedback test scene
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
godot --headless --path . res://scenes/tactical_mission_verifier.tscn
godot --headless --path . res://scenes/debrief_screen_verifier.tscn
godot --headless --path . res://scenes/manauzzi_impact_checks.tscn
```

The menu verifier checks role buttons, invalid-role handling, selection persistence, and the launch/HUD flow. The crash verifier checks determinism, end-state geometry, restart behavior, no vehicle pass-through, and contact bounds. The spawn verifier checks all ten participant profiles and opening positions, then exercises baseline/tactical isolation, cover blocking, a clear raycast hit, and repeatability. The clock verifier checks event crossing, ordering, pause/speed behavior, exactly-once execution, reset restoration, relative seek, and repeated replay determinism. The tactical verifier checks objectives, traversal, combat, historical scenarios, and after-action report generation. The debrief verifier checks outcome comparison, the three-divergence limit, baseline framing, navigation controls, and the live divergence notification. The Manauzzi impact verifier checks the cover-impact feedback slice: near/far distance gating, material cue selection, audio-intensity coupling, a presentation-only comparison across a started tactical run, and seeded-run determinism. Each of its checks has been shown to fail when the behavior it covers is removed.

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
| Presentation != simulation | The crash opening is scripted; the historical timeline and live tactical intervention are separate run modes. |
| Uncertainty is data | HUD flags: layout estimated, time account-dependent, Mini-14 carrier disputed. |
| No premature claims | Every shot matches the record is not a criterion. Show the model, the sources, the assumptions. |

---

## Roadmap

Role selection and first-person control of one selected character per tactical run are already implemented. The next major goal is a complete, role-responsive playthrough of the post-crash encounter—not basic character possession. See `ROADMAP.md` for the current priorities: complete one encounter, differentiate playable roles and NPC reactions, then add structured counterfactual review and targeted polish.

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

- This is not a validated reconstruction. Spatial layout and on-foot coordinates are estimates from written descriptions; Exhibit A and aerial photographs have not been transcribed.
- The crash is a keyframed presentation, not a vehicle-physics simulation. First-person control begins after the crash in the separate tactical branch; each run has one selected player character and no mid-run character switching.
- The baseline is a source-labeled relative timeline, not a complete event-by-event reconstruction. The current timeline contains 17 executable events and three annotations.
- Historical Scenario mode is an evidence-guided counterfactual, not a literal replay of the player's actions. Its firing geometry, hit outcomes, and compressed beat timing remain gameplay approximations; the factual baseline is still the authoritative historical presentation.
- Player runs are **not** constrained to reproduce the record. A run may end in any outcome the simulation produces, including outcomes that contradict documented events. The record is the comparison reference, not a limit on play. The stored baseline is never mutated by a run.
- Vehicle penetration uses a modeled density of 18 units for the complete sheet-metal/glass vehicle shell; this is an approximation, not sourced material data, and each vehicle is treated as one composite barrier rather than resolving individual panels. Walls, trees, and other untagged geometry remain opaque; see [the modeled vehicle-barrier note](docs/RESEARCH_modeled_vehicle_barrier.md) and [the corrected final-beat occlusion note](docs/RESEARCH_final_beat_occlusion.md).
- The seeded idle Historical Scenario endpoint reaches SUCCEEDED: Mireles takes his authored left-arm wound, stays in the `WOUNDED` state, and still fires the final beat, which neutralizes both subjects. A documented casualty's authored outcome is applied by its timeline event rather than by a stochastic damage roll, so a `RECORDED` hit skips random damage and no health is decremented; Mireles is therefore `WOUNDED` at full health, which is recorded as a separate fidelity gap in `docs/KNOWN_FIDELITY_GAPS.md`. A player-controlled documented casualty is only given the recorded fate when the documented attack actually reached him, so a missed or misaddressed fire leaves that actor alive and logs a divergence.
- The tactical sandbox remains a graybox vertical slice, not a complete playthrough of the shootout. Most non-player participants are static; active behavior is limited to scripted actions and a small opposing-AI set. Most non-Platt selections currently use a generic faction position and objective.
- Tactical hit damage and suppressive fire are simplified. Burst cadence, dispersion, aim points, and round totals are modeled approximations, not a source-governed reconstruction of who fired each shot.
- Vehicle-seat assignments, timing, movement routes, and exact positions include modeled estimates. The relative arrangement is better supported than the absolute coordinates.
- Vehicle letter designations (FBI Car A/B/C/D/E) are inconsistent in FBI-1; the simulation uses occupant names instead.
- Movement speeds, wound timers, and weapon values are prototype inputs, not validated historical or medical conclusions.
- Timeline `MOVE_TO` routes use authored waypoints; there is no general-purpose navigation or barrier-aware pathfinding.
- Cameras are presentation choices; no camera view of the actual event existed. The baseline replay is a source-labeled reconstruction, not a recording of the event.

---

## Next Steps

1. Add a free orbital camera over the baseline replay.
2. Add a what-if override layer (weapon retention, weapon choice, seat assignment) and resolve outcomes from the simulation so overrides actually change results.
3. Give each role a distinct objective and resolution condition inside Historical Scenario mode.
4. Add role-specific authored reactions for the FBI agents and subjects who matter to those scenarios.
5. Define a versioned local run-record format so completed debriefs can be reviewed and exported.

See `ROADMAP.md` for the staged plan and `docs/RESEARCH_timeline.md` for event-clock research and source reconciliation.

---

## License

This project is a historical research prototype. Source materials are public records (FBI Vault, newspaper archives). Code and simulation output are for educational/forensic visualization purposes.
