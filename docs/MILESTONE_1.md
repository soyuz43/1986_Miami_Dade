# Milestone 1 Implementation Notes — Crash Opening

**Status:** Complete and verified.

**Research basis:** `docs/RESEARCH_crash.md` (read that first).

---

## What runs

Pressing Play opens a role-selection menu. Choosing any of the eight FBI agents or either
subject loads `scenes/main.tscn` and carries that roster identity into the crash HUD. The
crash remains a scripted, keyframed animation, not a physics simulation; role
selection does not change the historical playback or yet provide first-person control.

| Control | Action |
|---------|--------|
| `R` | Restart the opening from the beginning |
| `C` | Toggle between the tracking camera and the fixed inspection overview |

The HUD always states that the scene is a blockout reconstruction whose layout was estimated
from written sources rather than the FBI's official Exhibit A diagram, and it flags that the
phase timing is relative because the FBI incident report and the Miami Herald reconstruction
disagree about when the car stop occurred.

## Files

| File | Role |
|------|------|
| `scenes/title_menu.tscn` | Startup screen for selecting a historical character |
| `scenes/main.tscn` | Main scene: camera, lighting, environment, HUD |
| `scripts/core/game_session.gd` | Roster-backed selected-character state across scene changes |
| `scripts/ui/title_menu.gd` | Builds role buttons and starts the crash scene |
| `scripts/ui/title_menu_verifier.gd` | Headless menu-flow verifier |
| `scripts/crash/crash_scene.gd` | Scene controller: blockout setup, camera, HUD, key handling |
| `scripts/crash/crash_sequence.gd` | The deterministic keyframed crash sequence and phase state |
| `scripts/crash/crash_geometry.gd` | Estimated vehicle paths, timing, and final positions |
| `scripts/crash/crash_blockout.gd` | Static environment: road, sidewalks, yard, tree, wall, layout constants |
| `scripts/crash/vehicle_factory.gd` | Primitive box-shaped vehicle builder |
| `scripts/crash/crash_verifier.gd` | Headless verification harness |
| `scripts/crash/capture_shots.gd` | Screenshot tool for reviewing staging |

## Coordinate system

Godot defaults: `-X` west, `+X` east, `-Z` north, `+Z` south, `+Y` up.

Southwest 82nd Avenue runs north/south along the **Z** axis. The subject vehicle travels
**southbound** during the pursuit, then U-turns and ends **facing northbound**, which the FBI
incident report states explicitly. The current blockout places the subject-car yard and its
parked vehicles on the **east** side of the avenue. This is an editable inference from the
reported west-side retaining wall and the agents' reported street crossing; the source narrative
does not explicitly state the yard's cardinal side. The Hanlon/Mireles car rests against the
west-side wall.

The coordinate origin, nominal scale, principal layout dimensions, and uncertainty register are
in `docs/SCENE_COORDINATES.md`. Vehicle paths and principal layout constants live in
`scripts/crash/crash_geometry.gd`; presentation geometry is assembled in
`scripts/crash/crash_blockout.gd`.

## Sequence phases

Driven by `CrashSequence`, keyed against a relative timeline (no wall-clock time is claimed):

| Phase | Approx. sequence time | What it shows |
|-------|----------------------|---------------|
| Approach | 0.0 - 2.6 s | Four vehicles southbound in separate lanes |
| Car stop ordered | 2.6 - 4.2 s | Grogan orders the felony car stop; the subject car swerves right off the pavement |
| Initial collision | 4.2 - 4.8 s | The subject car clips Hanlon's unit as it moves alongside |
| U-turn | 4.8 - 7.6 s | The subject car swings around to face northbound |
| Second ram | 7.6 - 8.8 s | Manauzzi rams the driver side again |
| Impact | 8.8 - 12.2 s | The pair go over the sidewalk into the yard, striking the tree and the parked car |
| Settled | 12.2 s onward | Vehicles at their documented resting places; inspection camera takes over |

This playback uses the Miami Herald's ordering for the initial contacts: the subject car hits
Hanlon's unit before Manauzzi's later ram. The verifier detects those contacts at approximately
4.23 s and 8.42 s. FBI-2 describes a Manauzzi ram before Hanlon's contact, so the playback is
one account-dependent variant, not a settled historical timeline. These are animation times,
not measured elapsed times from 1986.

## Verification

Run the headless harness:

```
godot --headless --path . res://scenes/title_menu_verifier.tscn
godot --headless --path . --script res://scripts/crash/crash_verifier.gd
```

It asserts:

1. **Determinism** - two independent runs produce identical vehicle transforms.
2. **End state** - the subject vehicle faces northbound, is west of the road, is wedged
   against the tree and the parked civilian car, and is in contact with Manauzzi's car;
   the Hanlon/Mireles car rests on the west side south of the subject vehicle; the Grogan/Dove
   car rests behind (south of) it.
3. **Restart** - after a completed run, `start()` returns the moving vehicles to their
   opening positions, resets the clock, clears the finished flag, and a second full run
   reaches the same end state.
4. **No pass-through** - the verifier records all ten unique pairs among the five vehicles and
   rejects a complete center-through-center crossing while the oriented vehicle bounds overlap.
   A synthetic full pass-through case exercises this failure path.
5. **Contact bounds** - the settled subject is checked against the tree trunk and both cars;
   Hanlon/Mireles' car is checked against the wall using body bounds and a 0.25 m tolerance.
6. **Motion and phase checks** - the verifier checks the account-dependent phase order and
   rejects per-frame speed changes greater than 0.60 m/s.

The harness was validated by mutation testing: deliberately breaking `start()` makes the
restart check fail, and deliberately dropping a keyframe makes the path validator report a
mismatched path. Both were confirmed to produce failures, so the checks are not vacuous.

Review staging visually with:

```
godot --path . scenes/capture_shots.tscn --resolution 1280x720
```

Output is written to the user data directory under `crash_shots`.

---

## What this is and is not

**Is:** a deterministic, repeatable, source-informed blockout of the pursuit and crash that
opens the simulation.

**Is not:** a validated reconstruction. Specifically:

- **Absolute scale is not authoritative.** The FBI's Exhibit A diagram (final vehicle
  positions) and the aerial photographs were not transcribed, so all distances are estimates
  derived from written descriptions. The relative arrangement is the sourced part; the
  metres are not.
- **No wall-clock time is shown.** The FBI incident report puts the car stop near 9:32 a.m.
  and the April 20 Miami Herald reconstruction puts it near 9:19 a.m. A separate April 12
  Herald report places the shooting near 9:35 a.m. The discrepancy is surfaced rather than hidden.
- **The camera is a visualization choice.** There was no camera at the actual event. The
  tracking camera during playback and the inspection overview are presentational.
- **Not modelled:** radiator fluid, the three-foot posts, melaleuca trees, vehicle paint
  transfer, glass breakage, injuries, the gunfight, and the disputed round count. These
  belong to later milestones.
- **Account-dependent initial-contact order.** FBI-2 places a Manauzzi ram before Hanlon's
  contact; MH-1 describes the subject car striking Hanlon's unit before Manauzzi's later ram.
  This playback follows the MH-1 ordering and does not present that choice as settled fact.

## Known follow-ups for later milestones

- The old prototype `scripts/core/simulation_driver.gd` and its scene wiring are no longer
  used by `main.tscn`; the `data/` resources and `SimulationManager` autoload remain in place
  for Milestone 2.
- `SimulationManager` now provides replay-safe event dispatch, coordinated seed resets,
  actor-state restoration, relative seek, and an event log. See `docs/RESEARCH_timeline.md`.
- Event-level provenance now exists for the first relative gunfight timeline. The crash
  sequence itself remains a separate keyframed presentation and should eventually be
  folded into the timeline structure.

## Sources

- **FBI-1** - FBI, *Shooting Incident, 4/11/86 Miami, FL*, Report of Inspector, June 5, 1986.
  BUFile 62-121996. (FBI Vault, Part 1 of 4)
- **FBI-2** - FBI, *William Russell Matix, et al.*, Part 08 (case synopsis and exhibits)
- **MH-1** - *The Miami Herald*, April 20, 1986, The FBI Shoot-Out: A Reconstruction
- **MH-2** - *The Miami Herald*, April 12, 1986, Worst shootings in Miami, Florida
See `docs/RESEARCH_crash.md` for the full extraction, the disagreement table, and the
per-source vehicle-role mapping.
