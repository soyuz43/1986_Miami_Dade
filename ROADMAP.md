# Miami 1986 Shootout — Playable Scenario Roadmap

## Product Goal

Build a playable, first-person scenario of the April 11, 1986 Miami shootout. The player chooses a participant and plays from that character's perspective while the other participants act through authored behavior and limited AI. A source-labeled historical replay remains available as a separate reference; player-driven outcomes are counterfactuals, not claims about what happened.

The project already supports choosing and embodying a character in the tactical branch. The main goal now is to turn the post-crash graybox encounter into a coherent, complete playthrough and then broaden role coverage. Rebuilding basic possession is not a roadmap milestone.

## Current Implementation

- The title menu offers all eight FBI agents and both subjects. The selected role is spawned as an actor with profile, weapon, and historical-spawn data.
- A deterministic, keyframed sequence presents the pursuit and crash. The player watches this sequence; first-person control begins after the crash.
- After the crash, the player can choose the source-labeled baseline replay, the evidence-guided Historical Scenario, or the separate live tactical sandbox.
- The baseline uses a replay-safe simulation clock, relative event timeline, source/confidence metadata, actor snapshots, and an event log. The current timeline has 17 executable events and three annotations.
- The tactical branch binds a first-person controller to one selected actor per run. It supports movement, sprint, crouch, lean, firing, reloading, collision-backed cover, Platt's window/hood traversal, limited opposing AI, objectives, and a separate intervention log.
- The Historical Scenario branch reuses the source timeline as a scenario spine. It applies supported non-player movement, weapon, wound, and modeled firing beats while leaving the selected actor under player control and recording impossible or changed beats as divergences.
- Headless verifiers cover the title menu, crash sequence, historical spawns, simulation clock, timeline, and tactical mission systems.

Both live branches are still vertical slices, not complete simulations of the encounter. Historical Scenario mode now provides authored event direction, but role-specific objectives, after-action comparison, and persistent run records remain incomplete. The tactical sandbox still relies on static or scripted participants, generic faction positions for many selections, simplified combat damage, and approximate suppressive fire.

## Design Constraints

- **Keep the baseline separate.** Player actions must not rewrite the source-labeled historical replay.
- **Make role choice meaningful.** Preserve the selected character's modeled opening position and give the role a coherent playable objective. Any deliberate position or loadout override should be labeled.
- **Let the player change events.** Historical beats should guide the encounter, not force an event after player actions have made it impossible.
- **Label evidence and estimates.** Keep source-supported claims, disputed accounts, and gameplay approximations distinguishable in data and presentation.
- **Prefer a complete small encounter.** Finish and test one playable scenario before expanding the cast, AI, physics, or art scope.
- **Keep runs reproducible.** Store enough scenario settings and random seeds to repeat a run and explain its outcomes.

## Prioritized Roadmap

### P0 — Complete One Playable Encounter

Turn the current post-crash tactical showcase into a start-to-resolution scenario for a selected character.

- Define the encounter's start, playable beats, objective, success/failure conditions, and end state.
- Preserve the selected actor's historical-spawn setup unless a documented, explicitly labeled gameplay override is required.
- Connect role, faction, starting state, and loadout to an understandable objective.
- Ensure relevant non-player actors can act, take damage, become incapacitated, and reach a resolved state; avoid requiring every roster member to have complex AI.
- Support clean restart from the same opening state and keep the baseline replay unchanged.

**Done when:** A player can select a role, play through a complete post-crash encounter, reach a clear outcome or failure, restart reliably, and see that the historical baseline was not modified.

### P1 — Make Playable Roles and Reactions Distinct

Build outward from the existing Platt route and the current FBI-versus-subject encounter setup.

- Complete one FBI perspective and one subject perspective before extending behavior across every role.
- Give each supported role an appropriate start, objective, and basic behavior from the historical-spawn and profile data.
- Add small, testable behavior states for active NPCs—such as hold, move to authored cover, engage, wounded, and incapacitated—rather than broad autonomous tactics.
- Use each participant's current position, posture, line of sight, cover, and state when resolving behavior.
- Add verifier cases for role-specific starting state, active NPC behavior, and outcomes.

**Done when:** Choosing between the first FBI and subject perspectives changes the playable situation in a clear, reproducible way, and active NPCs react to the encounter rather than remaining scenery.

### P2 — Record and Review Counterfactual Runs

Make player interventions explainable and comparable without conflating them with historical evidence.

- Replace free-form-only intervention records with structured events containing actor, action, simulation time, relevant settings, and outcome.
- Associate each run with its selected role, scenario version, seed, and starting state.
- Add a concise after-action review showing key actions, actor outcomes, and where the run diverged from the baseline.
- Keep uncertainty and modeled assumptions visible; do not describe a counterfactual result as a historical fact.
- Add replay or export only after the run-event format is stable.

**Done when:** A player can understand how their run differed from the baseline and reproduce the same run from its recorded inputs.

### P3 — Improve Fidelity, Readability, and Presentation

Polish the encounter after the play loop and role behavior are working.

- Refine the blockout, cover readability, camera transitions, animation, audio, and mission feedback where they improve play or interpretation.
- Improve tactical hit and barrier modeling only with clearly defined assumptions and tests; keep gameplay approximations separate from source-authored baseline events.
- Expand historical positions, actions, and alternative accounts only when supported by research, preserving confidence and dispute metadata.
- Revisit additional playable roles and broader scene detail based on what the completed scenarios demonstrate is needed.

**Done when:** The encounter is easy to follow, its uncertain details are visible, and added simulation or presentation detail has a tested purpose.

## Explicitly Deferred

- Mid-encounter switching between characters. The current design is one selected character per run; switching can be added later if it improves the intended play experience.
- Full squad command systems, general-purpose pathfinding, sophisticated perception, and autonomous behavior for every participant.
- Physically accurate crash simulation, validated ballistics, exact historical hit reconstruction, and detailed injury simulation.
- High-detail character/vehicle assets and broad visual polish before the encounter flow is complete.

## Immediate Next Work

1. Define a short encounter flow and end conditions around the existing post-crash tactical branch.
2. Finish that flow for the existing Platt route, then make one FBI role a distinct playable perspective.
3. Preserve and test role-specific starting states; make relevant NPC actions produce a clear encounter outcome.
4. Update the README and verifiers as each capability becomes real rather than leaving future plans described as current features.

See `README.md` for current controls, limitations, and verification commands. Historical source reconciliation remains in `docs/RESEARCH_timeline.md`, `docs/RESEARCH_spawns.md`, and `docs/RESEARCH_crash.md`.
