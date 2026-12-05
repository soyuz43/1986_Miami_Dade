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
`scripts/core/historical_scenario_director.gd:15` (`DEFAULT_TIMELINE_SPEED = 6.0`).

**Defect:** the modelled unconscious window is 9 timeline seconds, which is **1.5 real
seconds** at the director's default 6x playback. Matix is also `INCAPACITATED` rather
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

The following remain deferred and are not addressed by this document or by the pass that
created it: per-shot final sequence, paralysis as a distinct state, bullet fragments,
delayed death, the tangential forehead wound, crash head trauma, and Orrantia's
dashboard-fragment anatomy. Several are named in the "Limits" bullet of
`docs/RESEARCH_timeline.md`.
