# Known Fidelity Gaps

Deliberately deferred fidelity defects in the 1986 Miami-Dade shootout simulation.
Each entry names the implementation location, the source that contradicts it, and
the verbatim passage establishing the contradiction.

This file is a record of what is wrong, not a to-do list of things already fixed.
None of these gaps is corrected by the citation-correction pass that created this
document; that pass changed no timestamp and no assertion.

Source references:

- **FBI-1/2/3** — FBI, *Shooting Incident, 4/11/86 Miami, FL*, Parts 1, 2 and 3 of 4.
  Retrieved 2026-12-04 from archive.org OCR; local copies and the manifest that
  verifies their quotes live under `verification/citations/`.
- **ANDERSON** — W. French Anderson forensic chronology, via
  `https://holtz.org/Library/Social%20Science/History/Atomic%20Age/FBI%20Miami%201986%20shootout.htm`.
- **POLICE1** — Mike Wood, "12 lessons from the FBI Miami shootout",
  `https://www.police1.com/police-training/articles/12-lessons-from-the-fbi-miami-shootout-vedU6Uo2wkBFHQCt/`.

---

## 1. FINAL_BEAT_SEAT_ANCHORS teleports subjects at fire time

**Location:** `scripts/core/historical_scenario_director.gd:146` (anchor table),
`:526` (`authored_seat_anchors` gate), `:582` (`_place_targets_at_authored_seats`).

**Defect:** the final beat sets `target.global_position` directly to a hard-coded seat
anchor immediately before firing, with no movement, no path, and no elapsed time. Both
subjects are moved to the Buick's driver and passenger seats at the moment of the shot.
This is a discontinuity in the replay, not a representation of anything in the record.

**Contradicting source:** the timeline's own entry routes place both subjects at the
Buick's vehicle origin, which is why the anchor exists at all — the comment at
`historical_scenario_director.gd:575-580` says a round addressed at one subject "reaches
the other first, which the resolver rejects as a non-target interception". The teleport
works around that geometry rather than fixing it. No source describes subjects being
instantaneously repositioned.

**Why deferred:** fixing it means giving the entry routes distinct, non-overlapping
arrival positions inside the Buick so the resolver can address each subject without an
override. That is a movement and geometry change, outside the citation-correction pass.

---

## 2. Authored wounds do not decrement health (Mireles WOUNDED at 100.0)

**Location:** `scripts/core/historical_scenario_director.gd:989-1001`
(`_resolve_authored_wound`, `WOUNDED` branch).

**Defect:** the branch calls `actor.set_actor_state(Actor.ActorState.WOUNDED)` and sets
`actor.bleed_timer`, but never touches `current_health`. The actor is therefore in a
`WOUNDED` state at full health. Observed verbatim in
`verification/order_after/tactical_mission.log`:

```
VERIFY: MIRELES WOUND - result=APPLIED; state=4; health=100.0; bleed=396.0
```

`state=4` is `WOUNDED`; `health=100.0` is the unmodified starting value.

**Contradicting source:** POLICE1 describes Mireles's injury as life-threatening:

> "the bullet that would have torn into his heart was stopped by the bones in his
> just-raised left arm"

ANDERSON records the same for the fatal wounds of the subjects, e.g. Platt's chest/spine
wound J "penetrated Platt's chest just below the left collar bone, traveled through the
musculature of the shoulder and neck and stopped in the fifth cervical vertebra (C5)".

**Why deferred:** the branch is deliberate — its docstring at
`historical_scenario_director.gd:936-941` states that "The record states the outcome and
the bleed duration. Neither is derived from a damage threshold, so the state is applied
from the record directly." The emitted beat detail says the wound is applied "without
inventing a damage amount". Introducing a health decrement means choosing a
source-governed severity scale, which is a modelling decision, not a citation fix.

---

## 3. Final beat lands 6 of 6; the record documents 5 of 6

**Location:** `scripts/core/historical_scenario_director.gd:88-98`
(`phase_4_final_rounds` config, `"rounds": 6`), and the beat detail string at `:92`.

**Defect:** the beat's own detail text says "hit outcomes remain simulated", and the
simulated outcome is that all six rounds land. Observed verbatim in
`verification/order_after/tactical_mission.log`:

```
VERIFY: MIRELES FINAL BEAT - result=MODELED FIRE; detail=Edmundo Mireles Jr. Fired 6 modeled round(s); 6 landed. Modeled representation of Mireles's documented six final revolver rounds; hit outcomes remain simulated.
```

**Contradicting source:** ANDERSON, on the same six revolver rounds:

> "Mireles revolver shots 1 and 2 were fired at Platt, shots 3, 4 and 5 at Matix, and
> shot 6 at Platt. **Five of the six bullets hit Platt or Matix.**"

The miss is specific: "Mireles first shot at Platt hit the back of the front seat behind
Platt's left shoulder." A 6-of-6 result contradicts the documented 5-of-6.

**Why deferred:** the landed count is produced by the ballistic resolver, not authored.
Making it 5-of-6 requires either an authored miss for round 1 or resolver geometry that
reproduces the seat-back impact. Both are simulation changes, outside this pass.

---

## 4. Uniform 600-second bleed timers across differing severities

**Location:** `data/timelines/miami_shootout_relative.tres`, the
`"bleed_timer": 600.0` parameter on all eight authored `WOUNDED` events — lines 33, 75,
116, 171, 363, 377, 391, 433.

**Defect:** every authored wound uses the same 600-second bleed duration regardless of
injury. The affected events are `phase_1_manauzzi_wounded` (T:15), `phase_1_matix_forearm_wound`
(T:45), `phase_1_mcneill_wounded` (T:62), `phase_3_mireles_left_arm_wounded` (T:96),
`phase_3_hanlon_wounded` (T:100), `phase_3_hanlon_wounded_again` (T:121),
`phase_3_orrantia_wounded` (T:81), and `phase_4_platt_foot_wounded` (T:156).

**Contradicting source:** the FBI and Anderson distinguish these injuries sharply. FBI-1
classifies severity in the synopsis: "SA Manauzzi suffered superficial wounds from
shotgun pellets; SA Orrantia suffered superficial wounds believed to have been inflicted
by shrapnel". ANDERSON, by contrast, describes Matix's neck/chest wound B as one that
"would have ultimately been fatal, due to the severed blood vessels", with "Bleeding from
this injury during the next 2-3 minutes caused almost a liter of blood to accumulate in
the chest cavity". A superficial pellet wound and a severed subclavian vessel cannot
share a bleed duration.

**Why deferred:** no source supplies a per-injury bleed duration. Any differentiated
value is a modelling estimate and needs its own provenance note. The uniform value is
already labelled an explicit persistence estimate on the affected events.

---

## 5. Matix's 9-second unconscious window vs "the majority of the shootout"

**Location:** `data/timelines/miami_shootout_relative.tres:82`
(`phase_1_matix_incapacitated`, T:61.0) and `:230`
(`phase_2_matix_regains_consciousness`, T:70.0); playback scale at
`scripts/core/historical_scenario_director.gd` (`DEFAULT_TIMELINE_SPEED`).

**Defect:** the modelled unconscious window is 9 timeline seconds, which is now also
**9 real seconds** at the director's default 1x playback. (Under the former 6x default
this appeared as 1.5 real seconds; that figure was a playback-rate artifact and the
historical schedule was not changed.) Matix is also `INCAPACITATED` rather
than modelled with a graded impairment.

**Contradicting source:** ANDERSON, on Matix's head wound F and neck/chest wound B:

> "This hit bruised the brain (but did not penetrate the cranium or brain) and Dr.
> Anderson believes it most probably knocked Matix instantly unconscious."

and, on duration:

> "However, for the next minute, it is believed that Matix slumped over onto his back
> and lay unconscious on the front seat of the Monte Carlo."

ANDERSON separately states the gun battle "lasted over four minutes", so a one-minute
unconscious period is a substantial fraction of the fight, not 1.5 seconds of it. The
FBI-1 synopsis makes the same point about Mireles rather than Matix: "for a good portion
of this incident, he was unconscious or in a semidazed condition". The 9-second figure
is a modelled ordering estimate, and the event's own `source_note` records it as such.

**Why deferred:** Matix's recovery time is already flagged `disputed = true` and the
note states no source timestamps his recovery. Extending the window changes the
overlap with `phase_2_platt_window_hood_cover` (T:65) and `phase_2_matix_crawls_from_vehicle`
(T:75), and the latter is asserted against the former by
`scripts/core/historical_timeline_verifier.gd:249` ("Matix starts his slower exit within
15 timeline seconds of Platt"). This is a timestamp change, out of scope here.

---

## 6. Phase III label vs Anderson's Phase I placement of Mireles's wound

**Location:** `data/timelines/miami_shootout_relative.tres:164`
(`phase_3_mireles_left_arm_wounded`) and `:178` (`phase_3_platt_wounds_mireles`).

**Defect:** both events carry a `phase_3_` prefix, but Anderson places Mireles's forearm
wound in **Phase I**.

**Contradicting source:** ANDERSON, Phase I, reconstructing Platt's opening 13-round
sequence from inside the Monte Carlo:

> "…then at McNeill (hitting his shooting hand), and then at Mireles (who fell to the
> ground after being hit in his left forearm)."

Anderson recaps it in Phase III with the same placement:

> "Mireles fired the first of five rounds of 00 buckshot from the Remington 870 shotgun
> he was carrying when he was hit in the forearm **at the beginning of the gunfight** by
> one of Platt's bullets."

Anderson's phase definitions are explicit: Phase I is "Platt and Matix inside the Monte
Carlo (estimated duration: approximately 1 minute)"; Phase III is "Platt's devastating
attack: Platt outside the Monte Carlo".

**Status: recorded, deliberately unresolved.** The FBI narrative places Mireles's wound
as he approached McNeill's vehicle, before its later description of Platt leaving cover
to advance on car D — which is consistent with the wound preceding the Phase III attack
without settling the phase assignment, because the FBI narrative does not use Anderson's
phase scheme. The `phase_3_` labels are retained rather than silently relabelled to
Phase I: relabelling would assert a resolution the sources do not support, and the
ordering question between the FBI narrative and Anderson's Phase I timing is unresolved.
See the "Mireles wound timing: FBI vs Anderson" section in `docs/RESEARCH_timeline.md`
for the resolved exit/leave-cover distinction, the full quotes, and the source hierarchy.

---

## Out of scope for the citation-correction pass

---

## 7. Matix's shotgun load designation is disputed, and the muzzle position is not established

**Location:** `data/weapons/sw_model_3000.tres` (`load_type`, `load_designation`,
`penetration_power`, `damage_base`, `source_note`),
`data/weapons/remington_870.tres` (same fields),
`scripts/data/weapon_data.gd` (`LoadType` enum).

**Defect:** the two shotguns previously carried identical ballistic values
(`penetration_power = 70.0`, `damage_base = 95.0`) and `WeaponData` had no field that
could distinguish a load at all. The loads are now differentiated, but the designation
itself is contested across the retrieved record.

**Load designation.** The FBI primary never says "buckshot" for Matix. It says
"#6 shot":

> "Two and possibly three rounds of 12 -gauge #6 shot were discharged by Matix from his
> S&W model 3000 shotgun."

> "SA Manauzzi suffered superficial wounds from 12-gauge #6 shotgun pellets"

The recovered shells are logged as shot shells rather than buck. Against that, one FBI
exhibit line attributes a buck-consistent pellet to Matix, and the Police1/Law Dogs
excerpt says he was "armed with a Smith and Wesson model 3000 loaded with #6 buckshot".
`#6` is a birdshot size and "#6 buckshot" is not a standard designation, so the modelled
family is `BIRDSHOT` with the conflict recorded on the resource. Mireles's Remington 870
is `BUCKSHOT` on the FBI's own "five rounds 00 buckshot from his shotgun".

**Discharge count.** The FBI report contradicts itself: the Part 1 summary says Matix
fired "one and possibly two loads of #6 shot", while the Part 1 and Part 2 ballistics
sections say "Two and possibly three rounds". Anderson's weapons table says
"(1 round #6 shot fired)". The beat models **2**, the lower bound of the ballistics
section.

**Possible reconciliation.** The Law Dogs excerpt's single shot "hitting Grogan's car"
and the Manauzzi pellet wounds are plausibly SEPARATE discharges rather than
contradictory accounts of one shot. The FBI independently documents both targetings, and
Part 3a states that

> "SA Manauzzi was hit bv two separate shotgun blasts es he ^exited"

**Muzzle position: NOT ESTABLISHED.** No retrieved source states that the muzzle was
outside the vehicle for the shot that struck Manauzzi. The FBI points the other way:

> "Both of the subjects initiated firing from within their vehicle before SA's could
> completely exit their respective units."

The Law Dogs window line describes a later attempt that was stopped, not the shot that
landed. Anderson supports a muzzle outside the vehicle only for the *Grogan* shot, and
only from a secondary analytical source. The shot origin is therefore left unchanged at
the seated eye position; see `docs/RESEARCH_shotgun_loads.md` for the measured geometry
and the reason an aperture origin was rejected.

**Why deferred:** the geometry cannot be resolved from the record. Measured against the
current collision model, moving the muzzle to the driver-side aperture does not change
the outcome, because the ray never touches Matix's own shell — the only barrier in the
path belongs to Manauzzi's car.

---

## 8. A single-ray shot shell cannot represent multiple superficial pellet wounds

**Location:** `scripts/core/shot_resolver.gd` (`resolve`), `scripts/core/wound_calculator.gd`
(`apply_wound`), `scripts/core/historical_scenario_director.gd`
(`DOCUMENTED_PARTICIPANT_IDS`, `_authored_wound_for`, `_resolve_authored_wound`),
`scripts/actors/actor.gd` (`take_damage`).

**Defect:** the resolver models a shotgun discharge as ONE ray carrying ONE damage
number, and `WoundCalculator` applies thresholds calibrated for single projectiles:
`TORSO` wounds require `damage > 60.0`, and `HEAD`/`SPINE` deaths require
`damage > 50.0`. A shot shell is not one projectile. The record describes a pattern of
pellets, each individually minor, and the model has no way to express that.

**Measured result.** Resolving Matix's documented beat geometry against the real
collision model, with `sw_model_3000` at `penetration_power 14.0` and
`damage_base 42.0`:

> `VERIFY: MANAUZZI SHOT - hit=true; blocked=false; damage=9.0000; hit_location=TORSO; reason=''; damage_base=42.0`
> `VERIFY: MANAUZZI RESOLVER-ONLY WOUND - state=ACTIVE; bleed=0.0; motor=0.000`

The shot penetrates the glazing, is reduced by it, and lands at `9.0` damage — which is
non-zero and non-lethal, but below the `TORSO` threshold, so the resolver's own number
reports `ACTIVE`. Manauzzi's documented WOUNDED state therefore comes from the authored
timeline event `phase_1_manauzzi_wounded`, not from the resolver.

**What the record says.** The FBI primary documents the penetration and the severity:

> "The shot, determined to be #6 shot, penetrated the window of the Bureau car and
> struck SA Manauzzi in the back and the back of the head as he was exiting his vehicle
> on the driver's side."

> "SA Manauzzi suffered superficial wounds from 12-gauge #6 shotgun pellets and SA
> Orrantia suffered superficial wounds believed to have been inflicted by shrapnel from
> a .357 round entering the passenger's compartment of his vehicle."

> "Two and possibly three rounds of 12 -gauge #6 shot were discharged by Matix from his
> S&W model 3000 shotgun."

The Part 1 summary instead says Matix fired "one and possibly two loads of #6 shot", so
the discharge count is itself conflicted; see gap 7.

**Why a threshold change is the wrong fix.** The constraints were swept rather than
assumed. `WoundCalculator`'s `TORSO` branch needs `damage > 60.0`; the existing
weak-weapon guard forces the glazing density above `10.0`; steel must still block
birdshot, so `penetration_power` must stay below `18.0`. The maximum post-glazing ratio
is therefore `0.444`, and `damage_base` would have to exceed `135` (feasible combinations
`200`–`280`) to reach the threshold on its own. That would make birdshot out-damage
buckshot unbarriered, inverting the load differentiation and making the round the record
calls SUPERFICIAL the hardest-hitting load in the incident. `WoundCalculator`'s
thresholds are therefore left unchanged, the beat is not special-cased, and
`damage_base` is not raised.

**Consequence.** The separation is architectural, not accidental: for documented
casualties the wound severity comes from the authored record, while the resolver decides
only whether a round reached the actor and how much damage it carried. A check that
demanded the resolver independently produce WOUNDED was asserting a behaviour this
design deliberately does not have.

**Why deferred:** resolving this properly requires the deferred pellet/fragment model —
per-pellet rays, per-pellet hit locations, and an aggregate wound rule that can represent
many superficial penetrations. It is not a threshold recalibration, and no threshold
change can fix it without falsifying the load differentiation.

---

## 9. Freed crash scenes contaminate later tests in the same process

**Location:** any verifier that instantiates more than one scene in a single Godot
process — notably `scripts/core/glazing_band_checks.gd` together with
`scripts/core/authored_manauzzi_wound_checks.gd`.

**Defect:** freeing a previously instantiated `CrashScene` leaves stale physics state
behind. A later test in the same process that rebuilds the blockout and spawns the roster
does not get the geometry it expects.

**Observed.** `authored_manauzzi_wound_checks` was first written as a section inside
`glazing_band_checks.gd`, which instantiates `res://scenes/main.tscn` earlier in the same
run. The authored-wound section then reported:

> `VERIFY: AUTHORED FIRE BEAT - result=MODELED FIRE; detail='William Russell Matix Fired 2 modeled round(s); 0 landed. ...'`

`0 landed` is wrong; the beat lands 2 of 2. The same code in a clean process reports
`2 modeled round(s); 2 landed`. Matix's spawn position drifted by roughly `0.9` units
between the two runs, which moves the ray origin off the geometry the beat needs.

**Current workaround:** separate processes. `authored_manauzzi_wound_checks` was moved into
its own scene, `res://scenes/authored_manauzzi_wound_checks.tscn`, and is registered in
`AGENTS.md` as a required verifier that must run as its own invocation. This is a
workaround, not a fix.

**Risk:** any multi-scene verifier may be affected, not only this pair. A verifier that
silently inherits contaminated physics state can report a plausible-looking wrong number,
or pass for the wrong reason. Treat a surprising result from a multi-scene verifier as
suspect until it reproduces in a clean process.

**Why deferred:** the fix belongs to the scene-teardown path — making a freed crash scene
release its physics bodies deterministically — which is outside this pass. No production
code is affected, because each real run starts a fresh process.

---

## 10. The health == 100.0 assertion is a tripwire, not a desired outcome

**Location:** `scripts/core/authored_manauzzi_wound_checks.gd` (the `current_health`
assertion), and the underlying accounting behaviour recorded in gap 2.

**Defect:** the assertion that Manauzzi's `current_health` is exactly `100.0` after the
authored wound is applied does NOT assert that `100.0` is correct. It asserts that the
authored path did not deduct a modeled damage amount. Per gap 2, authored wounds do not
decrement health at all, which is itself a known fidelity gap: a documented casualty is
WOUNDED at full health.

**Why it is deliberate:** the assertion is a tripwire on the known health-accounting gap.
If the authored path ever starts deducting health, this check fails immediately, which
forces whoever fixes gap 2 to update this assertion deliberately rather than letting the
change pass unnoticed. It is labelled as a tripwire in the script comment for exactly that
reason.

**Consequence for future work:** a future fix for gap 2 MUST update this assertion
together with it. Do not "fix" the failure by relaxing the expected value, and do not
delete the assertion; decide what the post-wound health should be and assert that.

**Why deferred:** it depends on gap 2, which is not addressed by this pass.

---

## 11. The exact reduced-damage numbers were derived anchors, not source facts

**Location:** `scripts/core/tactical_mission_verifier.gd`, the two-band guard.

**Defect:** the guard pinned two absolute values, `47.0909` and `56.0000`, as the
damage a .357 carries through the steel and glazing bands. Both are exact outputs
of `damage_base * (penetration_power - density) / penetration_power` with
`damage_base` 70, `penetration_power` 55 and the authored densities 18 and 11.
No source establishes either figure. Nothing in
`docs/RESEARCH_modeled_vehicle_barrier.md` measures what a .357 loses passing a
vehicle door, and no retrieved document contains either number. They pinned the
implementation, not a fact about 1986.

**What changed:** the two pins are REMOVED and not retuned. The projectile system
multiplies the barrier result by an energy factor, so they could no longer hold by
construction, and choosing physics to reproduce a derived artifact would be
backwards. They are replaced by invariants that still fail on a regression:

- both bands resolve to their intended shapes BY NAME
  (`LowerBodyCollision` / `CabinCollision`), so a drop-induced band-boundary shift
  fails loudly instead of silently reporting the other band's damage;
- `0 < steel_damage < glazing_damage < damage_base`;
- the two bands still differ.

Exact-value regression coverage now lives in
`scripts/core/projectile_ballistics_verifier.gd`, labelled `[DERIVED]`, not in the
source-facing tactical guard.

**Consequence.** A future change to barrier math or to the drag model no longer
trips an arbitrary literal, but still trips the ordering and shape-identity
invariants.

**Why deferred:** nothing here is deferred. The pins were wrong in kind, not in
value, and are gone.

---

## 12. Drag scales delivered damage only; energy-aware penetration is deferred

**Location:** `scripts/core/shot_resolver.gd` (`resolve_projectile`) and
`scripts/core/projectile_trajectory.gd`.

**Defect:** delivered damage is
`barrier_reduced_damage * (v_impact / v_muzzle)^2`, but `penetration_power` is
NOT scaled by retained energy. Real barrier penetration depends on impact energy,
so a round that has lost energy should in principle also lose the ability to
defeat a barrier.

**Why it is scoped this way:** `sw_model_3000` (#6 birdshot) carries
`penetration_power` 14.0 against a glazing density of 11.0 — a 3-unit margin.
Scaling penetration by retained energy would push birdshot below 11.0 at modest
range and BLOCK the shot, contradicting FBI Part 2's sourced statement that
Matix's "#6 shot" blast "penetrated the window of the Bureau car and struck SA
Manauzzi". `glazing_band_checks` asserts that penetration, so energy-aware
penetration would fail a sourced check for the sake of a modelled refinement.

**Consequence.** At the incident's engagement distances the difference is
negligible: a .357 retains >99% of its velocity over 10 m, so the omitted coupling
is immaterial at CQB. The model becomes materially wrong only at long range, where
a slowed round would still defeat a barrier it should not.

**Why deferred:** making penetration energy-aware requires a barrier model
expressed in physical units. The current densities (18.0 steel, 11.0 glazing) are
authored gameplay approximations with no unit, so there is no defensible way to
convert retained energy into penetration depth. That is a barrier-model rewrite,
not a parameter change.

---

## 13. Impact is resolved at fire time; time of flight drives presentation only

**Location:** `scripts/core/shot_resolver.gd` (`resolve_projectile`),
`scripts/core/live_shot_result.gd` (`flight_time`), and
`scripts/effects/tracer_pool.gd`.

**Defect:** a round's whole flight is computed analytically and its impact is
applied SYNCHRONOUSLY at fire time. `flight_time` is recorded as a property of
the result and drives the tracer visual, but the simulation does not schedule the
impact for a later tick. A round that takes 0.06 s to arrive therefore damages its
target 0.06 s before the tracer is drawn reaching it.

**Why it is scoped this way:** `HistoricalScenarioDirector` resolves beats
synchronously, and the beat log's determinism and the authored-wound ordering
both depend on that. Deferring impacts would require a scheduling queue that the
director does not have, and would put simulation state behind wall-clock time.
At CQB time of flight — 0.026 s for the rifle and 0.060 s for the .357 at 25 m —
the desync is imperceptible.

**Consequence.** A fast-moving target cannot dodge a round that was resolved
against its position at fire time, and a target that moves into a round's path
after firing is not struck by it.

**Why deferred:** deferred-impact scheduling is a simulation-architecture change
that touches the director's beat ordering. It is out of scope for this pass and
is not attempted.

---

## 14. Modelled ballistics are typical-load approximations, not incident measurements

**Location:** `scripts/data/weapon_data.gd` (`muzzle_velocity`,
`projectile_mass`, `projectile_diameter`, `drag_coefficient`) and every resource
under `data/weapons/`.

**Defect:** the muzzle velocities, masses, diameters and drag coefficients are
MODELED typical-load values for each cartridge class. No retrieved source
establishes a muzzle velocity for any specific firearm in this roster, and the
ballistic coefficients are textbook-class approximations, not measurements of the
incident's weapons or ammunition.

**Consequence.** Absolute drop and time-of-flight figures are only as good as
those inputs. They are physically plausible in magnitude — which is what the
exterior-ballistics slice needs — but they must not be cited as evidence about
the 1986 incident. The provenance labelling matches the existing `load_type` /
`load_designation` convention so a modelled figure is never mistaken for a
sourced one.

**Why deferred:** establishing per-weapon measured ballistics would require
ballistic-test data that the retrieved sources do not contain.

---

## 15. The PLAYER-CONTROLLED short-circuit skipped documented recovery events

**Location:** `scripts/core/historical_scenario_director.gd:457` (the selected-actor
short-circuit in `_resolve_event`).

**Defect (now fixed for authored recovery):** `_resolve_event` reported every event
addressed to the selected actor as `PLAYER-CONTROLLED` and returned. That is correct for
a movement, reload, weapon-transition or firing beat the player is responsible for, but
it also swallowed `phase_2_matix_regains_consciousness`, which the record documents as an
outcome rather than an action. A selected actor was therefore knocked unconscious by an
authored wound and then never recovered, because the recovery event was skipped as
PLAYER-CONTROLLED while the run finalized at the incapacitation. This was invisible to
every existing verifier because none selected a role that the timeline incapacitates.

**What changed:** a documented recovery now carries its own `authored_recovery` flag in
the timeline, and the incapacitation event names its recovery through
`authored_recovery_event`. The director applies an authored recovery to the selected
actor through `_resolve_authored_recovery`, which requires the actor to be in the
documented `INCAPACITATED` state and not `DEAD`. An actor who was never incapacitated --
because the player prevented the documented attack -- is reported as a `SKIPPED`
divergence rather than forced into `IDLE`. `authored_wound` is deliberately NOT reused:
that path only ever moves an actor into an injured or terminal state.

**What remains:** the general short-circuit is unchanged. Every non-recovery event
addressed to the selected actor is still `PLAYER-CONTROLLED`. Only an event carrying
`authored_recovery` bypasses it. A future slice that needs another record-authored
outcome applied to a player actor must add its own explicit flag rather than widening
this one.

---

## 16. Temporary unconsciousness still counts as neutralized

**Location:** `scripts/core/tactical_showcase.gd` (`_is_neutralized`).

**Defect:** `_is_neutralized` treats `DEAD` or `INCAPACITATED` as neutralized. An actor
in a documented temporary incapacitation -- one the record says later regains
consciousness -- is therefore already counted as neutralized for objective resolution,
even though the run now correctly keeps simulating through the window.

**Why deferred:** changing `_is_neutralized` alters objective resolution for every
existing role flow and every existing verifier assertion about subject states. It is out
of scope for the recoverable-incapacitation slice, which deliberately leaves
`_is_neutralized` and `terminal_state_entered` semantics untouched. The consequence is
that a temporarily unconscious subject can satisfy an opponent's neutralize condition
while the record still documents him as a live participant.

---

## 17. A seated actor begins inside its own vehicle's collision volume

**Location:** `scripts/core/first_person_controller.gd` (`move_actor` / `_can_occupy`),
with `set_seated` in `scripts/actors/actor.gd`.

**Defect (now fixed):** `set_seated(false)` changed posture and body height only. Movement
still ran through `move_actor` -> `_can_occupy`, a shape query against collision mask 1. A
seated actor starts inside its own vehicle's collision volume, so walking out of a seat was
blocked on BOTH sides by geometry. Measured in a headless probe: a seated subject at the
driver seat took zero successful steps toward the driver side, the passenger side, the
front and the rear.

**What changed:** a seated actor's movement input is now routed to an authored egress
transition (`scripts/core/seated_egress_transition.gd`) instead of an un-seat followed by a
refused walk. The routes are authored data (`scripts/data/egress_route_registry.gd`,
`scripts/data/egress_anchor.gd`) carrying an explicit evidence tier and a per-route
availability flag.

The transition is not a teleport and does not bypass collision. The actor is advanced
along the authored waypoints in bounded steps and every step is validated with the same
shape query the walking controller uses; a step that would place the capsule inside solid
geometry is refused and the transition fails. The actor's own vehicle is deliberately NOT
excluded from those queries, so the route cannot pass through the body it leaves.

**What the record constrains, and how it is encoded:**

- Matix's driver door is documented as PINNED. The route is authored and marked
  unavailable, so the constraint is visible in data. Pushing toward the driver side
  selects that route and is refused with the pinned reason; the actor does not move and
  stays seated. This is a refusal by the record, not a collision accident.
- Matix's exit route is DISPUTED. Source D (Firearms News) says he "bailed out of the
  Monte Carlo on the passenger side"; the timeline's existing Anderson-based crawl uses
  the driver-side window. The usable route is labelled DISPUTED and its note names both
  accounts. Driver-side is NOT asserted as sourced.
- Platt's exit is CORROBORATED as the passenger window. His existing authored flow uses a
  scripted egress and is unchanged by this slice.
- Every other occupied seat is MODELED: the record names the occupants and their
  vehicles, not the side they exited.

**Why the route crosses the vehicle's own roof:** the blockout vehicles are solid collision
boxes with no door or window apertures, so there is no opening to walk through and the
0.05 m subject/Cutlass gap cannot physically accommodate a person. The authored waypoints
travel above the body's top face and set the actor down on ground measured to be free. For
the subject vehicle that ground is BEHIND the car: the bottlebrush tree stands directly
ahead of the nose, with its trunk front face flush with the front bumper, so the forward
ground is occupied. The route shape is MODELED and labelled as such.

**What remains:** the vehicles still have no modeled door or window geometry, so an egress
route is an authored transition through an absent aperture rather than a walk through a
modeled opening. The exterior anchor for the subject driver is the open ground behind the
vehicle rather than the side the record names, because the blockout cannot represent the
passenger-side gap at a walkable width. Both are blockout limitations, not record claims.

---

## 18. Gaps 2 and 5 remain unchanged by the recoverable-incapacitation slice

**Gap 2 (authored wounds do not decrement health):** unchanged. An authored wound still
sets state and bleed timer without touching `current_health`. The Matix-as-player probe
confirms this directly: `health=100.0` at the forearm wound, at the incapacitation, and
at the recovery. The gap 10 tripwire assertion is untouched.

**Gap 5 (Matix's 9-second unconscious window):** unchanged. The window is still T:61 to
T:70 on the timeline, which is 9 real seconds at the director's default 1x playback,
against Anderson's "for the next minute". The recoverable-incapacitation slice makes the
window survivable for a player actor; it does not lengthen it. The T:61 and T:70
timestamps are deliberately unmodified.

---

The following remain deferred and are not addressed by this document or by the pass that
created it: per-shot final sequence, paralysis as a distinct state, bullet fragments,
delayed death, the tangential forehead wound, crash head trauma, and Orrantia's
dashboard-fragment anatomy. Several are named in the "Limits" bullet of
`docs/RESEARCH_timeline.md`.

---

## 19. Animation layer: what the procedural pose slice deferred

The character animation layer (`scripts/actors/character_visual.gd`,
`docs/RESEARCH_animation_layers.md`) is presentation only. It replaced an
overwrite-style poser with an ordered additive layer stack. The following were
deliberately NOT done, and each is recorded here rather than silently dropped.

**Vehicle entry/exit animation — BLOCKED ON GEOMETRY.** The blockout vehicles are
solid collision boxes with no door or window apertures, and the egress route crosses
the vehicle's own roof through an absent opening. There is no aperture to animate an
actor passing through, so any entry/exit motion would be a pose with no geometry
behind it.

**Two movement systems remain divergent — DEBT.** Platt's scripted movement is a
`Tween` on `global_position` (`scripts/core/tactical_showcase.gd`), which is
frame-timing dependent and bypasses `Actor.move_along` entirely. Matix's egress is
`scripts/core/seated_egress_transition.gd`, which validates every 0.20 m step with
the walking controller's own shape query and is deterministic. Every other actor uses
a third mechanism, `Actor.move_along`/`_step_move`. Platt's Tween was explicitly out
of scope and is untouched; reconciling the three would change his movement.

**First-person viewmodel — IMPLEMENTED (presentation only).** Previously the
first-person path rendered a camera and nothing else, so the player saw none of the
pose system. `scripts/core/first_person_presence.gd` now builds a procedural viewmodel
from the SAME graybox weapon/hand/limb meshes the third-person body uses (no new
assets), hides the selected actor's third-person body while the first-person camera is
live, and restores it for third-person replay and the overview camera.

What remains true and deliberate:

- The viewmodel is a static grip pose plus a recoverable kick. It is NOT driven by the
  `CharacterVisual` pose stack, so a first-person player still does not see the
  locomotion, wound, breath or impact-flinch layers. Those remain third-person only.
- The body hide hides the visual MESH children of `VisualPivot` individually and never
  the `AgentCollider` beneath it, so the actor keeps participating in shot resolution
  and movement queries while its body is invisible.
- The empty-handed presentation is explicit: both hands are drawn with no weapon mesh,
  so an unarmed role is distinguishable from a missing viewmodel.

**`motor_degradation` is presentation-only here — DEFERRED SIMULATION EFFECT.** It
now drives visible asymmetry (limp, arm drop, weapon sway, reduced stride symmetry)
in the `wound` layer. It deliberately does NOT affect accuracy, movement speed,
reload, or any simulation value. A wounded actor still moves and shoots exactly as
before. Whether degradation should affect simulation is a separate decision.

**Aim yaw is owned by the actor root — NOT CHANGED.** The upper body receives aim
pitch and a spine aim offset, but horizontal aim yaw rotates the whole actor
(`FirstPersonController` sets `actor.rotation.y`, and `Actor._step_move` sets
`global_rotation.y` when facing travel). Decoupling lower-body yaw from aim would
change actor rotation, which is simulation-adjacent.
