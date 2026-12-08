# Character Animation Layer Stack

Presentation-only procedural animation for the graybox character meshes.
This slice adds **no** skeletal rig, no animation clips, and no imported
assets: it re-composes the pose that `CharacterVisual` already produced from
its own graybox meshes. A rig/`AnimationTree` migration remains a separate
asset-pipeline decision.

## Scope and hard constraint

The stack is **presentation only**. It writes child transforms of
`CharacterVisual` and nothing else. It never writes actor state, health,
movement speed, collision, shot resolution, timeline events, authored
outcomes, or the simulation RNG.

The data flow is one-directional:

```text
Actor (authoritative)                       CharacterVisual (presentation)
  posture / body_height   --sync_posture-->   presentation scalars
  current_state           --set_actor_state-> _actor_state, _motor_degradation
  motor_degradation       --set_actor_state-> _motor_degradation
  move_footstep_style     --set_movement_style-> _movement_style
  global_position delta   --advance_animation-> world_velocity
  impulse direction       --set_death_impulse-> _death_impulse_local
                                    |
                                    +-> _apply_pose() -> layer stack -> node transforms
```

Nothing in that chain writes back into the simulation. `CharacterVisual` holds
no reference to `Actor` and reads only scalars pushed in through the methods
above.

## Why the previous system needed this

Before this slice every pose input was an **overwrite**: `_apply_pose` wrote
each pivot transform with `=`, and every state flag (`is_wounded`,
`is_incap`, `is_dead`, `seated_w`) was a bare boolean consumed by `if`
branches that *replaced* earlier results. `aim_w` overwrote the locomotion
spine pitch; `is_incap` hard-assigned the spine and legs; `is_wounded`
hard-replaced the relaxed-arm angles. Death hard-zeroed `walk_w` and `aim_w`.

That is why the layers could not coexist: the last branch to run won, and
there was no weight with which to say "mostly".

## The stack

Each layer produces a `PoseDelta` and a scalar **weight** in `[0, 1]`. The
deltas are accumulated in the fixed order below, each multiplied by its own
weight, and only then applied. A layer whose weight is zero contributes
nothing and changes nothing about any other layer's contribution.

| # | Layer | Weight | Contributes |
| --- | --- | --- | --- |
| 1 | `base` | 1.0 (always) | Neutral anatomical rest pose. The reference every other layer adds to. |
| 2 | `locomotion` | `_walk_blend` | Gait cycle: pelvis bob, leg swing, arm counter-swing, stride phase. Cadence and length are derived from measured speed. |
| 3 | `posture` | smooth per-posture blend | Seated / standing / crouch / crawl / incapacitated / dead body configuration. |
| 4 | `aim` | `_aim_blend` | Weapon offset, two-handed grip, spine aim pitch and yaw. |
| 5 | `wound` | `_motor_degradation` | Limp, arm drop, weapon sway, stride asymmetry. Presentation only. |
| 6 | `breath` | `1.0` (time-driven) | Chest pitch and head nod from presentation time. |
| 7 | `recoil` | `_recoil_impulse` | Weapon kick, chest and head impulse. |
| 8 | `impact` | `_impact_flinch` | Flinch on being struck. |

### Why this order

The order is **base -> locomotion -> posture -> aim -> wound -> breath ->
recoil -> impact**, and it is chosen so that later layers are corrections
applied *on top of* a coherent body, never replacements of it.

1. **`base` first** because every other layer is defined as a delta from a
   known neutral pose. Without a fixed reference the deltas would be
   order-dependent in an unrecoverable way.
2. **`locomotion` before `posture`** because the gait cycle is the primary
   motion and posture is a constraint on it. The posture layer can then scale
   locomotion down (a seated actor does not swing its legs) by reducing the
   locomotion weight, rather than by being overwritten by it.
3. **`posture` before `aim`** because aiming must be able to rotate a body
   that is already in the right configuration. Aim reads the postured spine
   and adds to it; it does not need to know which posture produced it.
4. **`aim` before `wound`** so that a wounded actor's weapon sway is an offset
   from the aimed pose, not from the rest pose. This is what makes the sway
   read as *tremor on an aim* rather than as a different pose.
5. **`wound` before `breath`** because breath is the ambient signal. It must
   remain visible on a wounded body, which it cannot do if wound replaces it.
6. **`breath` before `recoil`** so a recoil kick is visible as a disturbance
   of the breathing body, and so the recoil layer's weight can decay to zero
   without disturbing the breath phase.
7. **`recoil` before `impact`** because recoil is self-inflicted and
   short-lived, while an impact flinch is external and should be the last word
   on the frame: the body flinches away regardless of what it was doing.

The order is a documented constant (`LAYER_ORDER`) in `character_visual.gd`,
not an implicit consequence of statement order.

### Independence

Zeroing any one layer's weight leaves every other layer's contribution
**bit-identical**. This is asserted, not assumed: the verifier evaluates the
stack twice, once with the layer disabled, and compares every other layer's
delta. This is only achievable because the layers read a shared `PoseDelta`
accumulator and never write each other's output.

## Determinism

Every layer is a **pure function of simulation state plus presentation time**.
There is no hidden accumulation, no internal clock that advances outside
`advance_animation`, and no dependence on frame order. `_apply_pose` may be
called any number of times per frame (it is, from every setter) and always
produces the same pose for the same inputs.

No layer consumes the simulation RNG. The only randomness anywhere in the
project's simulation path is `Actor._random_generator`; `CharacterVisual`
never references it.

## Transitions

Every posture change is smoothed through an explicit blend time. No posture
snaps.

| Transition | Blend time |
| --- | --- |
| Seated <-> standing | `POSTURE_BLEND_SECONDS` (0.30) |
| Standing <-> crouch | `POSTURE_BLEND_SECONDS` (0.30) |
| Any <-> incapacitated | `POSTURE_BLEND_SECONDS` (0.30) |
| Any -> crawl | `POSTURE_BLEND_SECONDS` (0.30) |
| Any -> dead | driven by `Actor.DEATH_FALL_DURATION` (0.28), already eased |

The blend is a presentation-side scalar that eases toward its target, so the
pose is continuous across a state change. Previously the seated weight was
derived from a boolean (`_is_seated`), which snapped in one frame even though
`body_height` was being eased underneath it.

## Locomotion

Stride cadence and length are derived from **measured** horizontal speed
(`world_velocity`), not from a state flag:

- cadence `= speed / STRIDE_LENGTH`, so the foot travel per cycle matches the
  ground covered and the feet do not slide;
- phase advances by `dt * TAU * cadence`, so a stationary actor does not cycle
  in place.

The previous code substituted a fabricated `2.4 m/s` whenever the state was
`MOVING` and the speed was near zero, so a blocked or tween-held actor played a
full walk cycle without moving.

## Foot planting

The standing and crouch leg poses are solved with the existing two-bone IK
against a **raycast ground probe**. The probe is presentation-only: it reads
the world through the visual's own `World3D` and never alters the actor's
collision, capsule, or movement.

- A foot target is placed at the ray hit, so feet neither float nor sink.
- When no ground is found within the probe range, the pose falls back to the
  authored flat-ground height. The fallback is explicit, not silent.

## Direction-aware death fall

The death pose is a function of the **impulse direction** recorded at the
moment of death (`set_death_impulse`), expressed in the visual's local frame.
The fall leans away from the impulse and the limbs splay along it. An actor
with no recorded impulse uses the previous neutral fall.

This is presentation only: `Actor._sync_death_pose` still owns the pivot's
whole-body `rotation.z`, and this layer only adds a local-frame limb and
spine response on top of it.

## Mireles's back-crawl (MODELED animation, SOURCED motion)

`movement_style == "crawl"` now drives a back-crawl layer. Mireles's own
account, retrieved from
[American Handgunner](https://americanhandgunner.com/our-experts/the-fbi-dadeland-shootout-hero-agent-ed-mireles-speaks/):

> "I started to use my shoulders and heels to crawl on my back. I would stretch one shoulder up and then the other. I also used my heels to push myself up in the direction that I wanted to move."

> "As I slowly crawled on my back, my shattered arm was dragged on the ground and I left a trail of blood in the dirt."

**SOURCED:** the motion is described by the participant. **MODELED:** every
joint angle, the alternation period, the travel per cycle, and the blood-trail
presentation. The account describes the motion, not joint angles.

## What this slice deliberately does not do

- **No vehicle entry/exit animation.** The blockout has no door or window
  apertures, and the egress route crosses the vehicle's roof through an absent
  opening. Blocked on geometry.
- **No change to Platt's Tween movement.** The two movement systems
  (`tactical_showcase.gd` Tween on `global_position` vs
  `seated_egress_transition.gd` step-validated) remain divergent. Recorded as
  debt.
- **No first-person viewmodel.** Superseded: `scripts/core/first_person_presence.gd`
  now renders a procedural first-person viewmodel from these same graybox meshes.
  It carries its own recoverable recoil kick, which is presentation only and never
  writes the camera transform the shot ray is read from.
- **`motor_degradation` does not affect accuracy, movement speed, reload, or
  any simulation value.** It drives presentation asymmetry only. The
  simulation-side effect is a separate deferred gap.
