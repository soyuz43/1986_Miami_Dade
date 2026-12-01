# Miami Shootout Simulation Prototype Roadmap

## Purpose

Build a first-person-capable, source-aware historical simulation prototype for the April 11, 1986 FBI Miami shootout. It should let someone inspect a reconstruction, replay a selected account, take control of an actor, and compare controlled counterfactuals.

This is a forensic visualization and simulation project, not a conventional score-driven game. The initial goal is not to simulate every detail. It is to make one small, understandable, repeatable slice work from beginning to end.

## Working Principles

- **Start with a visible slice.** Build a simple crash opening before expanding the roster, map, or weapon systems.
- **Separate presentation from simulation.** A scripted opening can establish the crash visually; the event timeline remains the record of simulated events.
- **Keep it deterministic.** The same initial state, timeline, settings, and random seed should produce the same result.
- **Attribute historical claims.** Label a timeline by its source account. Do not present a disputed or approximate detail as settled fact; record uncertainty and competing accounts as the research develops.
- **Use placeholders first.** Primitive meshes, simple colors, and basic controls are enough to test scale and behavior.
- **Add detail only when it serves a test.** Avoid realistic vehicle physics, detailed models, elaborate UI, and complex AI until a smaller version is working.
- **Stay with the project’s actual engine version.** The project was created with Godot 4.7.2; older Godot 4.3 references in the initial notes are obsolete.

## Current Project State

The project already has a useful code foundation:

- Typed resources for weapons, actor profiles, timeline events, and timelines.
- A base actor script with health, ammo, state, damage, and weapon actions.
- Ballistic and wound calculation utilities and result resources.
- A `SimulationManager` autoload and a small test timeline.
- Three weapon resources and two actor profile resources.

The project provides a role-selection startup menu, deterministic crash sequence, source-tagged opening positions for all ten participants, and a run choice after the crash. **Replay Baseline** runs the source-labeled timeline in overview mode. **Try Tactical Run** disables the canonical timeline and enables a separate live FPS branch with physical vehicle cover, weapon cadence and reloads, live opponents, traversal objectives, and an intervention log. Both modes use the modeled subject seats: Matix drives and Platt rides front passenger. The baseline replay later shows Matix recovering and following Platt; the tactical branch does not implement that separate follow movement. The reconstruction remains a graybox based on written sources, not validated vehicle physics or a historically validated combat model.

The spawn slice distinguishes two historical phases. The pursuit/car-stop phase uses the vehicle and seat assignments already carried by `CrashLayout`. The gunfight-opening phase uses the settled crash arrangement because that is when the FBI narrative places the first exchange of fire. On-foot coordinates are grayout estimates derived from those descriptions and are labeled as such; they are not transcribed from Exhibit A.

### Known Gaps to Address Before Relying on Replay

- The timeline manager now detects every event crossed between simulation updates, preserves stable equal-timestamp order, and executes each event exactly once per run.
- Seeking resets and replays timeline-driven state from zero. Frame-level physics and AI are not reconstructed.
- Actor and ballistic random number generators are reset centrally at the start of each replay.
- `MOVE_TO` moves the actor over a duration derived from `ActorProfile.movement_speed`; the position is interpolated on the simulation clock, and arrival restores the pre-move state.
- The ballistic solver currently uses a simple barrier value and randomized hit location; it does not yet raycast through multiple scene barriers.
- Timeline events now carry source account/reference, confidence, description, stable ID/order, and dispute metadata.
- Weapon and wound values are prototype inputs. They should not be treated as validated historical or medical conclusions without supporting sources.

## Roadmap

### Milestone 1 — Launch Into a Graybox Crash (COMPLETE)

**Goal:** Pressing Play opens the crash sequence through a lightweight role-selection menu.

- Create a minimal `scenes/main.tscn` and a crash/blockout scene.
- Use simple road geometry and box-shaped vehicles; choose a camera viewpoint that is clear and consistent with the intended first-person experience.
- Animate a short approach, impact, and settling moment with keyed transforms. Use an `AnimationPlayer` or similarly controlled sequence rather than trying to make a physically accurate crash on the first attempt.
- Let the player inspect or control the scene after the vehicles settle. Initially, a fixed camera is acceptable; full actor possession can come later.
- Add a reliable restart so the opening can be repeated.

**Done when:** Pressing Play opens a role-selection menu; choosing any rostered agent or subject loads the same understandable crash sequence, ends in the same positions, and can be restarted. Primitive shapes are sufficient. The camera is a visualization choice, not evidence that an actual camera view existed.

**Status:** Complete. Pressing Play opens a role-selection menu before the crash sequence. The
opening is a deterministic, keyframed animation of the pursuit and crash on Southwest 82nd
Avenue, built from the sources documented in `docs/RESEARCH_crash.md`. Selecting any of the
eight FBI agents or either subject sets the character shown in the crash HUD; it does not yet
provide first-person control or alter the scripted playback. `R` restarts the opening and `C`
toggles the camera. See `docs/MILESTONE_1.md` for the implementation notes, the assumptions
made, and how to verify it.

### Milestone 2 — Make Time and Replay Reliable (COMPLETE)

**Goal:** A short sequence of timeline events plays once, in order, and can be repeated.

- Fix event dispatch to detect timestamps crossed between simulation updates, rather than requiring the clock to land close to an event timestamp.
- Define event ordering for events with equal timestamps and ensure each event executes exactly once per run.
- Specify what pause, speed changes, reset, and seek mean. For early development, reset-and-replay from the beginning is preferable to pretending arbitrary seeking works before actor-state reconstruction exists.
- Centralize random-seed handling and reset it at the start of each replay.
- Add a simple event log showing simulation time, actor, event, and result.

**Done when:** A small test timeline produces the same ordered log and actor state on repeated runs at normal and faster playback speeds. Reset is reliable; unsupported seek behavior is clearly disabled or limited.

**Status:** Complete. `SimulationManager` uses reset-and-replay semantics, restores
actor position/state/health/weapon/ammo/bleed/motor state, resets coordinated RNGs,
executes timestamp-zero events exactly once, crosses every event inside a large
time step, logs executed events, and reconstructs timeline-driven seek state by
replaying from zero. `scenes/simulation_clock_verifier.tscn` verifies these rules.

### Milestone 3 — Build One Source-Labeled Historical Slice (COMPLETE)

**Goal:** Connect the crash scene to a short, researched sequence after the impact.

- Choose a bounded passage that can be checked against the sources available to the project; include only the actors, vehicles, and events needed for that passage.
- Store the passage as a timeline resource and label its account/source. Treat the initial FBI account as one source-backed reconstruction, not as an unquestionable canonical truth.
- As research grows, add event-level source notes, page/diagram references, confidence, and disputed/unknown status rather than burying those distinctions in code.
- Keep a clear separation between what a source reports, what the simulation assumes, and what the model calculates.

**Done when:** The selected passage plays in the graybox scene, its events are visible in the log, and a reviewer can tell which source or assumption supports each important event.

**Status:** Complete. After the settled crash, choosing **Replay Baseline** loads
the source-labeled relative timeline (`data/timelines/miami_shootout_relative.tres`)
and starts the simulation clock in overview mode. The 20 events split into 17 executable actions (MOVE_TO,
WEAPON_TRANSITION, STATE_CHANGE) and 3 annotations kept for sourced outcomes the
ballistic model cannot reproduce without fabricating results; `FIRE_WEAPON` stays
out until shot outcomes are source-governed. The handoff HUD shows a live event
log with simulation time, event kind, id, and result, and every event carries
source account/reference, confidence, and dispute flags.
`scenes/historical_timeline_verifier.tscn` verifies data integrity, full-run
execution, route waypoint integrity and arrival posture, optional facing
semantics, and that every MOVE_TO actor reaches its target.


### Milestone 4 — Improve the Blockout and Actor Movement

**Goal:** Make positions and movement understandable enough to evaluate the selected passage.

- Refine only the relevant part of the road/intersection and nearby landmarks using diagrams, photographs, and other documented materials as available.
- Document the coordinate axes, units, estimated dimensions, and uncertain placements. Treat coordinates as adjustable estimates until corroborated.
- Add only the vehicles and actor profiles required by the selected slice; expand the roster when later events require them.
- ~~Replace instant position changes with time-based movement where the timeline needs movement.~~ Done: `Actor.move_to` interpolates over `distance / movement_speed` on the simulation clock; snapshots capture and restore move state for replay.

**Done when:** A viewer can understand where the relevant actors and vehicles are, which movements occur, and which placements remain uncertain.

**Status:** Movement is complete. Timeline movement is clock-driven and
deterministic, `ActorProfile.movement_speed` (default 2.5 m/s, an explicit
upper estimate — the sources measure no one's pace) paces every move, and the
historical timeline verifier asserts each mover arrives within 0.1 m. The working
coordinate frame, nominal scale, principal graybox dimensions, and uncertainty
register are documented in `docs/SCENE_COORDINATES.md`. The current east-side
yard placement is an inference, not a sourced certainty. Spatial validation
against Exhibit A and aerial photographs remains open because those materials
have not been transcribed; do not treat the current dimensions as surveyed.
Mireles' documented approximately 15-foot final advance is now an explicit
source-labeled estimate, and movement events may optionally rotate actors
smoothly toward the current route tangent. Movement remains authored
waypoint animation; no NavMesh or automatic pathfinding is used.

### Milestone 5 — Refine Weapons, Barriers, and Wounds

**Goal:** Make shot outcomes inspectable and tied to the scene, without claiming more precision than the model supports.

- Add scene raycasts from the appropriate firing point and identify barriers along the shot path.
- Model penetration across multiple barriers and preserve the reason a shot was blocked or passed through.
- Make hit-location randomness reproducible and configurable; separate random model outcomes from fixed historical events when an account specifies an observed outcome.
- Expand injury behavior only when needed by a sourced scenario. Represent uncertain or disputed injury details as assumptions or alternatives, not as special-case “historical” rules.
- Log each shot’s shooter, weapon, target, barriers, hit result, and model settings.

**Done when:** A small number of test shots produce repeatable, inspectable results, and the log explains the model’s decision. The model is described as an approximation unless validated against evidence.

### Milestone 6 — Add Actor Possession

**Goal:** Let the user intervene without silently corrupting the baseline replay.

- Start with an overview selection method and switch the camera to the selected actor.
- Add only the basic movement and interaction controls needed to test the scenario.
- Define timeline ownership: when an actor is possessed, that actor’s scripted events are paused or overridden while the other actors continue according to a clearly specified rule.
- Record player interventions as a separate branch or run log so the baseline remains unchanged.

**Done when:** The user can take control of one actor, intervene, return to overview, and compare the resulting run with the untouched baseline.

**Status:** A focused vertical slice is implemented. Tactical runs leave the active timeline at `null`, so scripted events cannot race live combat. The player can move, sprint, crouch, lean, shoot, reload, use physical vehicle cover, exit through the driver-side window from the front passenger seat, cross the Cutlass hood, engage Grogan and Dove, and reach the Buick escape position. Movement checkpoints, shots, reloads, objective changes, and modeled loadout overrides are recorded separately from the baseline event log. Returning to baseline restores the untouched opening snapshot. Production-quality navigation, animation, sound, validated shot probability/penetration, and persistent side-by-side run comparison remain open.

### Milestone 7 — Compare Accounts and Counterfactuals

**Goal:** Make differences between sources and user changes explicit.

- Add another source-labeled timeline only after the first timeline format and replay behavior are reliable.
- Provide a basic comparison of event timing, positions, shots, and outcomes between runs.
- Add a small, controlled set of counterfactual options—such as a loadout, starting position, or event timing—and record exactly which settings changed.
- Keep each run’s timeline, seed, settings, and outcomes together so results can be reproduced.

**Done when:** A user can identify what changed between a baseline and a comparison run and reproduce both runs from their recorded inputs.

## Deliberately Deferred

Until the earlier milestones work, do not prioritize detailed character or weapon models, complex animations, full-scene art, sophisticated AI/perception, a complete historical event timeline, pellet-by-pellet ballistics, elaborate menus, or extensive UI. These may be useful later, but they do not prove that the core simulation works.

## Next Practical Steps

1. Play the baseline and tactical branches in the editor and review camera framing, traversal reachability, and HUD readability.
2. Add collision- and cover-aware movement for newly documented routes before expanding beyond the Platt vertical slice; retain authored waypoints rather than automatic pathfinding.
3. Add run export/comparison only when the intervention log schema is stable and source review supports it.

## Long-Term Success Criteria

The prototype is successful when it can:

- Start in the crash opening and replay a selected, source-labeled historical passage reliably.
- Show actors, vehicles, event timing, and shot outcomes in a spatially understandable scene.
- Make assumptions, uncertainty, and account differences visible rather than hiding them.
- Allow actor possession and controlled counterfactual runs without overwriting the baseline.
- Reproduce a run from its timeline, settings, and random seed.

“Every shot matches the historical record” is not a useful early acceptance criterion: accounts may differ, evidence may be incomplete, and model outputs are approximations. The tool should instead show what source supports an event, what assumptions were made, and how the simulation reached its result.
