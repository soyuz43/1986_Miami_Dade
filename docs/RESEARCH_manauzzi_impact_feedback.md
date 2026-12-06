# Manauzzi Impact Feedback

Presentation-only feedback for rounds that strike cover near the player.
This slice exists to make Manauzzi's situation read as **dread and
helplessness**: he is unarmed, pinned, and the rounds that land near him are
the loudest thing in the scene.

## Scope and hard constraint

The slice is **presentation only**. It reads the resolver's blocked-shot
result and surfaces it as sound and a screen flash. It never writes damage,
hit resolution, actor state, or the simulation RNG.

The data flow is one-directional:

```text
ShotResolver.resolve(...)  ->  LiveShotResult.barrier_material
                              LiveShotResult.impact_position
      |
      +-> TacticalAIController.cover_impact(world_position, material)
      +-> TacticalShowcase.fire -> _present_cover_impact(...)
                    |
                    +-> SoundEffects.play_cover_impact(...)      (audible)
                    +-> ScreenEffects.trigger_cover_impact(...) (visual)
```

Nothing in that chain writes back into the simulation.

## Priority order as built

The original scope ranked three items and instructed the pass to stop after
the first two if the slice grew. What shipped:

| Priority | Item | Status |
| --- | --- | --- |
| A | Impact feedback on nearby cover | **Built.** Material-aware cue plus a cover flash, both distance-gated. |
| B | Unarmed-state feedback | **Built.** The player is told they are unarmed and why, and the HUD reports the unarmed loadout. |
| C | Directional threat | **Not built.** The scope said to stop after A and B. No directional cue was added. |

## Barrier material

`ShotResolver` reports the barrier material from collider metadata. The only
material any collider in this project declares is the modeled vehicle shell
published by `CrashVehicleFactory`:

```gdscript
const MODELED_VEHICLE_SHELL_DENSITY: float = 18.0
const MODELED_VEHICLE_SHELL_MATERIAL: String = "modeled sheet-metal/glass vehicle shell composite"
```

`SoundEffects.play_cover_impact` recognizes exactly that string. Every other
blocked shot carries no barrier metadata and falls back to the generic
`cover_impact` cue.

There are deliberately **no** cues for materials no emitter produces. An
anticipatory material branch that claims to be sourced is the same failure
class as a fabricated citation, so the unreachable branches were removed
rather than kept and labelled.

## Distance gates

The audible and visual channels have separate gates, owned by different
systems:

| Channel | Gate | Owner | Radius |
| --- | --- | --- | --- |
| Audible cue | `TacticalShowcase.COVER_IMPACT_AUDIO_RADIUS` | `scripts/core/tactical_showcase.gd` | 18 m |
| Visual cover flash | `ScreenEffects.COVER_FLASH_MAX_DISTANCE` | `scripts/effects/screen_effects.gd` | 24 m |

The visual gate is the wider one and is the older of the two. The visual is
the more legible signal when a round lands close enough to read, so it must
not be suppressed by the narrower audio radius. A blocked shot between 18 m
and 24 m therefore flashes without sounding.

## Audio-intensity coupling

`AudioIntensityController` matches cue names exactly. The vehicle cue is the
one that actually fires in game, so it must be listed there explicitly or the
blocked round produces no intensity response at all. This was a live defect:
the material cues were added without extending the match, so the vehicle cue
did nothing while the generic cue still worked.

## Unarmed state

Whether an actor is unarmed because the crash took their gun is decided by
the roster's `disarmed_by_crash` flag, which
`HistoricalSpawnSystem._apply_weapon_state` reads. An actor is disarmed by
the crash when the flag is set **and** their profile supplies no backup
weapon. Manauzzi is flagged and has no backup, so he is unarmed; Hanlon and
Mireles are flagged and have backups, so they are re-armed.

The player's feedback distinguishes the two cases. An actor whose gun was
lost in the crash is told so; an actor who is unarmed for some other modeled
reason is told only that they are unarmed. The distinction matters because
asserting a sourced crash weapon loss for a character the data does not
describe would be an unsupported claim.

## Verification

`res://scenes/manauzzi_impact_checks.tscn` is a headless scene that asserts:

- a near blocked shot surfaces a cue and a far one does not;
- the cue path still fires when called directly, so the far-distance check
  cannot pass against a dead cue path;
- the visual channel still flashes between the audio radius and the visual
  radius, and the audible channel does not;
- the vehicle material selects the vehicle cue, other materials fall back to
  the generic cue, and no cue exists for a material no emitter produces;
- the vehicle cue drives the audio-intensity system;
- a started tactical run with impact feedback enabled and the same run with
  it disabled produce identical actor health, state, position, and
  intervention log;
- two seeded idle historical runs are byte-identical, including the beat log.

Each of those checks has been shown to fail when the behavior it covers is
removed. The verifier also refuses to run a comparison against a showcase
that failed to start, because a check against an unstarted showcase is worse
than no check.

Run it with:

```bash
"$godot" --headless --path . res://scenes/manauzzi_impact_checks.tscn > verification/manauzzi_impact.log 2>&1
echo "manauzzi_impact EXIT=$?"
```

## Effect node churn

Presentation effects create a node per event and free it when it finishes.
Under the realistic suppression cadence (one round every 0.12 s) the peak
live child count under `SoundEffects` was 8 for a 145-round burst, and both
the sound and showcase child counts returned to 0 after the burst settled.
There is no pooling, but there is also no unbounded accumulation: every
one-shot player frees itself on `finished`.

## Known limits

- The cue is a synthesized impact, not a recording of a specific vehicle.
  The ring frequencies and decay rates are modeled.
- The audio-intensity response treats the vehicle cue and the generic cue
  with the same event weight.
- The slice does not add directional threat indication, by design.
- The player cannot fire while unarmed, so a blocked-shot cue for Manauzzi's
  own weapon is not reachable in his run; the cue is reached by rounds that
  strike the cover near him.
