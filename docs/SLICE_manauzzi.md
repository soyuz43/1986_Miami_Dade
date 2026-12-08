# Manauzzi playable vertical slice

## Scope

This slice makes Special Agent Richard A. Manauzzi a playable role with a
complete loop: a bounded prologue, a single objective, a terminal result, and a
debrief that compares the player's outcome against the sourced one. It is a
GAME slice. It adds no new role flows, no dynamic NPC AI, no geometry apertures,
no assets, and no change to ballistics, wound vocabulary, health accounting,
timeline offsets, movement speeds, route waypoints, bleed timers, or animation
cadence.

Playback is 1x everywhere. Historical seconds equal real seconds, so the full
record is roughly 300 real seconds. The slice introduces no compression,
fast-forward, or skip.

## The experience

Dread and helplessness. Manauzzi is unarmed and under fire. He never shoots.
The player's verbs are egress, move, crouch/duck, and reach cover.

## Objective

**SURVIVE AND REACH COVER.**

### Win

Enter the cover zone alive. The run finalizes `SUCCEEDED` with outcome
`OBJECTIVE_MET`, and the debrief compares the player's outcome against the
sourced survival.

### Fail

Death, or the run timeout elapsing without cover being reached. The timeout is
the existing derived bound; this slice adds no new timeout and does not change
`TIMEOUT_HEADROOM_FACTOR`.

### Record endpoint without cover

If the timeline endpoint passes before the player reaches cover, the existing
bounded post-record phase applies. The objective remains reachable and the
debrief labels the timing divergence. No new timeout is invented for it.

## Verbs

- **Egress.** Manauzzi begins on foot immediately west of his driver's door.
  The prologue is therefore already past the egress step; see "Deferred" below.
- **Move.** Real-time first-person movement through `FirstPersonController`,
  collision-validated, at the 1x shared clock.
- **Crouch / duck.** Hold CTRL. A prompt surfaces under fire. Input is never
  forced and the prompt never gates or alters any simulation value.
- **No shooting.** Manauzzi's revolver was knocked to the floor in the crash and
  his profile supplies no backup weapon, so he stays unarmed. Fire denial
  remains the existing sourced/unarmed message. There is no weapon pickup.

## HUD and markers

- The objective marker reads `REACH COVER: WEST WALL` and sits over the
  timeline's authored cover endpoint.
- A crouch/duck prompt appears while incoming fire is being resolved at the
  player.
- No Platt-specific labels are presented for this role. The generic
  `ENGAGE BUICK` marker, the pinned-driver-door marker, the door-jam visual, and
  the "Platt is down" message are all suppressed for Manauzzi only. Other roles
  are unaffected.

## Briefing

> His revolver was knocked to the floor in the crash; he exited unarmed and was
> immediately taken under fire.

Source: FBI Shooting Incident (June 5, 1986), Part 1 of 4, narrative.

## Result and debrief

The debrief shows the player's outcome beside the sourced one. The sourced
baseline for Manauzzi is `MINOR_WOUND_TREATED_RELEASED`: he received minor
wounds and was treated and released. The run's own actor fate, objective status,
and any recorded divergences are reported as a player-controlled run that is
separate from the deterministic historical replay.

## The cover zone

The objective's target is the timeline's authored cover endpoint,
`phase_1_manauzzi_cover` at `Vector3(-10.5, 0.0, -15.0)`.

Completion requires BOTH:

1. Horizontal distance to the endpoint of at most `MANAUZZI_COVER_RADIUS`
   (1.0 m), and
2. The actor's centre west of the wall's west face, i.e.
   `x < CrashGeometry.WALL_POSITION.x - CrashGeometry.WALL_SIZE.x * 0.5`.

The second condition is not decoration. The wall is solid collision spanning
x -9.95 to -9.50, so an actor on the exposed east side cannot get its centre
closer than about x = -9.2, which is 1.3 m from the endpoint. A radius of 1.0 m
alone would therefore be unsatisfiable from the east, but only barely, and any
later radius increase would silently make the objective completable from the
exposed side. Stating the side explicitly keeps the objective honest: cover
means being behind the wall, not near it.

The player must walk around the wall's north end to reach it. That is a
consequence of the wall being solid collision, not a retune: the timeline's own
authored NPC route clips through the wall because NPC route movement is not
collision-validated, while the player's movement is.

## The authored wound

`phase_1_manauzzi_wounded` applies at its documented time (T:15) from the
authored timeline record, not from a damage threshold. It requires Matix's
documented shotgun beat, and for a selected actor it additionally requires that
a modeled round of that beat actually reached him. The slice changes neither
the health accounting nor any threshold.

## Deferred

- **Full witness mode.** The debrief summarizes the remainder of the record
  rather than letting the player witness it.
- **Seated start.** Manauzzi begins on foot. A seated start is not feasible
  without breaking two required-verifier assertions; see the measurement
  report. The difference is labeled rather than forced.

## Sourced passages relied on

All retrieved locally under `verification/citations/` and bound by the
citation verifier.

- "SA Richard A. Manauzzi had his revolver lying on the seat next to him"
  (FBI Part 1 of 4).
- "SA Manauzzi, wounded and unarmed, exited his vehicle and took shelter behind
  a wall on the west side of 82nd Avenue." (FBI Part 1 of 4).
- "Instantly seeing the threat, Manauzzi ducked as the rounds came at him."
  (Police1 / Law Dogs excerpt).
- "Manauzzi was unarmed throughout the rest of the gunfight." (Police1 / Law
  Dogs excerpt).
