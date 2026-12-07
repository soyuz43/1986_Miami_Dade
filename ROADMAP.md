# Miami 1986 Shootout — Playable Scenario Roadmap

## Product Goal

Build a playable, first-person scenario of the April 11, 1986 Miami shootout. The player chooses a participant and plays from that character's perspective while the other participants act through authored behavior and limited AI. A source-labeled historical replay remains available as the authoritative reference; player-driven outcomes are counterfactuals, not claims about what happened.

**Counterfactual runs may diverge freely.** A player run is allowed to produce outcomes that contradict the record, including outcomes the record documents as having happened. Changed starting conditions — a weapon not lost in the crash, a different firearm, a different seat — are first-class scenario inputs. The record is the comparison target, never a constraint on what a run may become.

The project now has a complete character-selection and crash-to-gunfight structure, two playable post-crash branches, faction-level objective resolution, generated after-action reports, live divergence notifications, and a player-facing debrief. The next goal is to replace shared role behavior with genuinely distinct authored experiences while making the active objective guidance role-specific.

## Current Implementation

- The title menu offers all eight FBI agents and both subjects. Every role has a profile, weapon, faction, opening position, historical-spawn data, and a faction-appropriate objective.
- A deterministic pursuit and crash sequence presents the reconstruction. First-person control begins after the crash, and the source-labeled baseline remains separate from player-controlled runs.
- The post-crash UI offers the source-labeled baseline replay, evidence-guided Historical Scenario mode, and the separate live tactical sandbox.
- The baseline uses a replay-safe simulation clock, relative timeline, source and confidence metadata, actor snapshots, and an event log. The current gunfight timeline contains 20 events: eight movement events, four state changes, five weapon transitions, and three source-fact annotations.
- The tactical branch supports movement, sprint, crouch, lean, firing, reloading, collision-backed cover, Platt's window and hood traversal, limited opposing AI, a seeded weapon runtime, structured run events, and an intervention log.
- Subject roles use an escape objective. FBI roles use a neutralize-and-survive objective evaluated against Platt and Matix as the two opposing subjects, rather than against the combat-controller list.
- Neutralize-and-survive runs complete when both subjects are neutralized and the selected agent survives. Historical Scenario runs may use the recorded final subject fates when the timeline reaches its endpoint.
- Death and incapacitation are terminal tactical outcomes. Incapacitated agents are not reported as alive and cannot satisfy the survive condition.
- Tactical runs record objective status, terminal result, actor fate, elapsed time, and structured intervention events. Restarting clears the prior run state and reinitializes the same seeded scenario.
- The after-action report generator compares the selected role, objective status, actor fate, source-labeled historical outcome, objective milestone, and true historical divergences. Non-divergence beat entries no longer produce false divergence reports.
- Historical outcome matching handles honorific suffixes such as `Jr.`, allowing documented wounds to be matched to names including John F. Hanlon Jr. and Edmundo Mireles Jr.
- A lightweight divergence HUD listens for historical beat failures during live Historical Scenario play and presents temporary `HISTORY ALTERED` notifications with a restrained fade.
- A scene-backed debrief screen presents the historical baseline and player run side by side, lists up to three key divergences, retains the `SEPARATE FROM BASELINE` framing, and offers restart or return-to-menu actions.
- Tactical runs now transition from every terminal outcome into the debrief while preserving the generated after-action report and the source-labeled baseline separation.
- Headless verifiers cover the title menu, crash sequence, historical spawns, simulation clock, timeline, tactical objectives, historical scenario behavior, after-action reports, restart behavior, divergence HUD presentation, and debrief rendering.

Both playable branches remain vertical slices. Runs are not persisted across sessions, most non-Platt roles still share faction-level behavior, several FBI roles still share a generic combat prompt, the debrief currently emphasizes outcomes and divergences rather than a full event timeline, and combat damage, cover, movement, and suppressive fire remain simplified gameplay approximations.

## Milestone Status

| Area | Status | Current limitation |
| --- | --- | --- |
| Deterministic crash reconstruction | Complete | The crash remains a keyframed reconstruction rather than a physically validated simulation. |
| Ten-role selection and spawning | Complete | Roles share some faction-level behavior and objectives. |
| Source-labeled historical replay | Complete | Timeline seeking reconstructs from zero and does not restore frame-level AI or physics. |
| Evidence-guided Historical Scenario | Vertical slice complete | Only supported movement, state, weapon, and modeled-fire beats are authored; many participants remain passive between beats. |
| Live tactical sandbox | Vertical slice complete | AI, cover, suppression, wounds, and objective pacing are simplified. |
| Faction-level objective resolution | Complete | Subject escape and FBI neutralize-and-survive resolve correctly, but individual agent goals are not yet distinct. |
| Structured tactical run state | Complete | Runs are currently in memory only. |
| After-action report generation | Complete | The report is generated, verifier-tested, and presented in the debrief screen. |
| Live divergence presentation | Complete | Notifications identify failed historical beats but do not yet include a compact in-HUD divergence history. |
| Player-facing debrief | Complete | The screen presents outcomes and three key divergences but does not yet expose a full event timeline or export. |
| Persistent run history and export | Not started | No run record is saved, listed, imported, or exported. |
| Distinct authored role experiences | Not started | One selected character is playable per run, and most roles share generic prompts or scripted behavior. |

## Design Constraints

- **Keep the record authoritative, not inviolable.** A player run may diverge from the record in any way the simulation produces, including changing documented outcomes. The source-labeled baseline must remain intact and replayable as the comparison reference; runs mutate their own state, never the stored record. Divergence is a supported result, not a failure to prevent.
- **Make starting conditions editable.** Weapon loss, weapon selection, and seat assignment are scenario inputs a player may override. Every override must be labeled as a counterfactual so a run is never mistaken for the record.
- **Make role choice meaningful.** Preserve the selected character's modeled opening position and give each role a coherent playable objective and behavior plan. Any deliberate override must be labeled.
- **Let the player change events.** Historical beats should guide the encounter, not force an event after player actions have made it impossible. Where a beat can no longer apply, the run should continue from the simulated state rather than stalling at the record.
- **Label evidence and estimates.** Keep source-supported claims, disputed accounts, and gameplay approximations distinguishable in data and presentation.
- **Prefer a complete small encounter.** Finish and test one playable scenario before expanding the cast, AI, physics, or art scope.
- **Keep runs reproducible.** Store enough scenario settings and random seeds to repeat a run and explain its outcomes.
- **Do not imply historical validation.** A modeled outcome may be playable and internally consistent without being a reconstruction of what physically happened.

## Prioritized Roadmap

### P0 — Make the Tactical Loop Complete and Player-Visible

The tactical state machine now has a clear start-to-results loop. The remaining work is objective-specific presentation and distinct role flows.

- Keep the completed debrief presentation for objective met, killed, incapacitated, timeout, timeline ended, or failed runs.
- Remove generic faction prompts from the active HUD when a role-specific message is available.
- Make the objective marker and prompt describe the selected role's actual objective rather than the legacy suspect escape route.
- Verify the complete loop for both a subject role and an FBI role in modeled and Historical Scenario modes.
- Preserve clean restart, deterministic seeded setup, and separation from the baseline replay.

**Done when:** A player can select either faction, complete or fail the encounter, inspect a clear result and baseline comparison, and restart without stale state or contradictory objective text.

### P1 — Complete Distinct Subject and FBI Perspectives

Replace shared faction experiences with authored role flows while keeping the simulation narrow and testable.

- Define and implement the subject escape flow for both Platt and Matix, including each subject's starting constraints, vehicle approach, exit route, and objective completion state.
- Define at least one distinct FBI-agent flow with an authored position, task, interaction with another agent, and success or failure condition.
- Expand actor profiles with data for objective text, supported completion conditions, behavior role, and any labeled tactical overrides.
- Add small, testable NPC states such as hold, move to authored cover, engage, wounded, incapacitated, and completed.
- Use current position, posture, line of sight, cover, and actor state when resolving authored behavior.
- Add verifier cases for each completed role flow, including historical divergence and restart behavior.

**Done when:** Choosing Platt, Matix, and at least one FBI agent produces visibly different opening conditions, playable tasks, NPC reactions, and outcomes.

### P1.5 — What-If Overrides and Divergent Outcomes

Let a run begin from edited conditions and resolve outcomes from the simulation rather than from the record.

- Add a scenario-override layer over the roster: per-occupant weapon selection, weapon retention (`disarmed_by_crash`), and seat assignment. `SceneOccupant` already separates `vehicle_id` from `seat_id` for exactly this reason.
- Resolve wounds and fates from the modeled ballistics and actor state instead of applying authored timeline outcomes. Authored outcomes become the comparison target in the debrief, not the forced result.
- Let a beat that can no longer apply be superseded by a simulated alternative, so a divergence produces a different encounter rather than a hole in the log.
- Label every overridden condition and every simulated outcome as counterfactual, and keep the record visible beside it.
- Add verifier coverage for each override and for at least one fully divergent outcome.

**Done when:** Changing a starting condition measurably changes how the encounter resolves, the run still completes, and the debrief shows the divergence against an intact record.

### P2 — Persist, Inspect, and Reproduce Counterfactual Runs

Turn the current in-memory tactical run state into a durable and reviewable run record.

- Define a versioned run-record schema containing the selected role, branch, scenario version, timeline version, seed, opening state, structured events, objective result, actor fate, and after-action comparison.
- Persist completed and failed runs locally, including the overrides that produced them, without modifying the stored record.
- Add a run-history screen with role, mode, result, duration, and divergence summary.
- Add export to a documented, machine-readable format and import with validation for unknown or incompatible versions.
- Add deterministic replay from a saved record where the encounter inputs permit it.
- Keep source-supported timeline facts, player actions, modeled approximations, and divergence reasons visibly separate.

**Done when:** A player can review previous runs, understand how a selected run differed from the baseline, export the record, and reproduce the same inputs.

### P3 — Expand Historical Scenario Coverage

Author additional evidence-supported encounter beats without turning the record itself into free-form simulation.

- Convert supported annotations into explicit state or interaction outcomes where the sources establish them and the gameplay model can represent them.
- Add role-aware non-player behavior for the agents whose actions materially affect the selected character's objective.
- Make divergence reasons specific and actionable, distinguishing player interference, absent actors, impossible state transitions, and unsupported modeling.
- Improve timeline coverage for movement, weapon transitions, wounds, incapacitation, and terminal outcomes while preserving confidence and dispute metadata.
- Add verifier coverage for each newly authored beat and its divergence paths.

**Done when:** Historical Scenario mode gives the selected role a richer authored encounter while keeping historical fact and modeled adaptation visibly distinct.

### P4 — Improve Fidelity, Readability, and Presentation

Polish the encounter after the play loop, role flows, and run records are working.

- Refine the blockout, cover readability, camera transitions, animation, audio, objective presentation, and results-screen hierarchy where they improve play or interpretation.
- Improve tactical hit and barrier modeling only with clearly defined assumptions and tests; keep gameplay approximations separate from source-authored baseline events.
- Expand historical positions, actions, and alternative accounts only when supported by research.
- Add accessibility and input options for movement, aiming, crouch, lean, reload, and interaction prompts.
- Revisit broader cast coverage and visual detail based on what the completed role flows demonstrate is needed.

**Done when:** The encounter is easy to follow, uncertain details remain visible, and added simulation or presentation detail has a tested purpose.

## Explicitly Deferred

- Mid-encounter switching between characters. The current design is one selected character per run.
- Mutating the stored record. Runs may diverge from the record without limit, but the source-labeled baseline itself is never overwritten; it stays the comparison reference.
- Full squad command systems, general-purpose pathfinding, sophisticated perception, and autonomous behavior for every participant.
- Physically accurate crash simulation, validated ballistics, exact historical hit reconstruction, and detailed injury simulation.
- High-detail character and vehicle assets before the encounter flow, results presentation, and role differences are complete.
- Online leaderboards or shared run histories; local persistence and export come first.

## Immediate Next Work

1. Add a free orbital camera over the baseline replay. Camera is presentation-only and must not affect simulation state or determinism.
2. Add the scenario-override layer (weapon retention, weapon choice, seat) and the outcome resolution change that makes it meaningful. Do not ship the override UI before outcomes resolve from the simulation, or the feature implies agency it does not have.
3. Correct remaining objective marker and HUD copy so every branch displays the selected role's active goal.
4. Complete and verify the Matix subject escape flow, then define the first role-specific FBI-agent flow.
5. Introduce a versioned run-record schema and local persistence for completed runs, including overrides.
6. Add a run-history and export flow, then define deterministic replay expectations from the recorded inputs.
7. Expand Historical Scenario beats and authored NPC reactions now that the presentation and persistence loop is usable.

See `README.md` for current controls, limitations, and verification commands. Historical source reconciliation remains in `docs/RESEARCH_timeline.md`, `docs/RESEARCH_spawns.md`, and `docs/RESEARCH_crash.md`.
