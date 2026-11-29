# Miami Shootout Simulation Prototype

A first-person-capable, source-aware historical simulation prototype of the April 11, 1986 FBI Miami shootout. Built in Godot 4.7.

The current build is a forensic visualization prototype: it offers a role-selection menu and a deterministic crash reconstruction. First-person control and actor possession remain future work.

---

## Current Status: Milestone 1 Complete

**Press Play = role-selection menu.** Choose any of the eight FBI agents or either subject, Michael Lee Platt or William Russell Matix, to open the crash reconstruction.

| Control | Action |
|---------|--------|
| Role buttons | Start as the selected character |
| R | Restart the opening sequence |
| C | Toggle tracking camera <-> fixed inspection overview |

The sequence is a **keyframed animation**, not a physics simulation. It runs deterministically -- same seed, same result every time.

### What Runs Now
- A graybox reconstruction of the pursuit and crash on Southwest 82nd Avenue
- A grouped role-selection menu for all eight FBI agents and both subjects; the selected roster identity appears in the crash HUD
- Four vehicles (suspect Monte Carlo + three FBI cars) with occupant rosters from the historical record
- Deterministic, repeatable keyframe animation across six phases: Approach -> Car Stop -> First Ram -> U-Turn -> Second Ram -> Impact/Settle
- Headless verification harness (crash_verifier.gd) asserting determinism, end-state geometry, restart behavior, and collision validity
- HUD that explicitly labels: blockout reconstruction, estimated from written sources (not Exhibit A), time is account-dependent

---

## Project Structure

new-game-project/
|-- project.godot                 # Godot 4.7 project config
|-- icon.svg                      # Window icon
|-- ROADMAP.md                    # Full milestone plan & working principles
|-- README.md                     # This file
|-- docs/
|   |-- MILESTONE_1.md           # Implementation notes, verification, sources
|   |-- RESEARCH_crash.md        # Source extraction, vehicle roles, disagreements
|-- scripts/
|   |-- core/                    # Simulation engine (Milestone 2+)
|   |   |-- game_session.gd          # Selected role across scene changes
|   |   |-- simulation_manager.gd    # Autoload: timeline, seed, replay
|   |   |-- simulation_driver.gd     # Legacy prototype (unused by main.tscn)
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
    |-- main.tscn                # Crash sequence: camera, lighting, environment, HUD

---

## Running the Project

### Prerequisites
- Godot 4.7.2 (Forward Plus renderer, Jolt Physics)

### Editor
godot --path .

Press Play (F5) to open the role-selection menu. Open `scenes/title_menu.tscn` to run the menu directly.

### Headless Verification
godot --headless --path . res://scenes/title_menu_verifier.tscn
godot --headless --path . --script res://scripts/crash/crash_verifier.gd

The menu verifier checks role buttons, invalid-role handling, selection persistence, and the launch/HUD flow. The crash verifier checks determinism, end-state geometry, restart behavior, no vehicle pass-through, and contact bounds.

### Staging Screenshots
godot --path . scenes/capture_shots.tscn --resolution 1280x720

Outputs to user data directory under crash_shots/.

---

## Design Principles

| Principle | What It Means Here |
|-----------|-------------------|
| Determinism first | Same timeline + seed + settings = identical result. RNG coordinated via seed policy (Milestone 2). |
| Source attribution | Every timeline carries a source label (FBI-1, FBI-2, MH-1). Disagreements are surfaced, not hidden. |
| Blockout before detail | Primitive shapes, simple colors, basic controls. Detail added only when a test requires it. |
| Presentation != simulation | The crash opening is a scripted animation. The timeline replay (Milestone 2+) is the simulation. |
| Uncertainty is data | HUD flags: layout estimated, time account-dependent, Mini-14 carrier disputed. |
| No premature claims | Every shot matches the record is not a criterion. Show the model, the sources, the assumptions. |

---

## Roadmap Summary

| Milestone | Goal | Status |
|-----------|------|--------|
| 1 -- Graybox Crash | Play -> deterministic crash opening, restart, camera toggle | Complete |
| 2 -- Reliable Time & Replay | Timeline events fire in order, seek reconstructs state, seed reset | Next |
| 3 -- Source-Labeled Timeline | Event-level provenance, uncertainty flags, compare accounts | Planned |
| 4 -- Blockout & Movement | Spatial clarity for selected passage, time-based movement | Planned |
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
| MH-1 | The Miami Herald, April 12, 1986, A Reconstruction: The Bloodiest Day in FBI History | Secondary -- contemporaneous reconstruction |

Key disagreements surfaced in the simulation:
- Time of car stop: FBI approx 9:32 AM vs. MH-1 approx 9:19 AM (HUD marks time as account-dependent)
- First contact: FBI-1 = Manauzzi rammed first; MH-1 = Hanlon pulled alongside, Platt swerved into him
- Mini-14 carrier: FBI ballistics = Platt; MH-1 scene agents = Matix (flagged as disputed)
- Total rounds: FBI-1 internally inconsistent (approx 131-145)

The official Exhibit A diagram and aerial photographs were not transcribed -- all spatial layout is estimated from written descriptions.

---

## Known Limitations (Milestone 1)

- Not a validated reconstruction. Spatial layout = estimates from text, not Exhibit A transcription.
- No wall-clock time. FBI and Herald disagree by approx 13 minutes; HUD surfaces this.
- Camera is a visualization choice. No camera existed at the actual event.
- Not modeled: radiator fluid, bollards/posts, tree species, vehicle paint, glass, injuries, gunfight, round count.
- Vehicle letter designations (FBI Car A/B/C/D/E) are inconsistent in FBI-1 -- simulation uses occupant names instead.

---

## Next Steps

1. Milestone 2: Fix SimulationManager event dispatch (no skips at high speed), add coordinated seed reset, make MOVE_TO time-based, add seek-time state reconstruction.
2. Connect a short test timeline to the crash opening.
3. Verify deterministic replay before expanding historical events.

See ROADMAP.md for full detail and docs/MILESTONE_1.md for implementation notes on the current crash opening.

---

## License

This project is a historical research prototype. Source materials are public records (FBI Vault, newspaper archives). Code and simulation output are for educational/forensic visualization purposes.
