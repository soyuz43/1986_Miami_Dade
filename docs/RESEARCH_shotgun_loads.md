# Shotgun Loads and Matix's Discharge

Scope: establishing Matix's shotgun load, his discharge count, and whether the muzzle
position of the shot that struck Manauzzi can be established from the retrieved record.
The load differentiation itself is modeled; the designation and count are sourced with
their conflicts recorded.

Retrieval note: the FBI primary used here is the archive.org OCR of *Shooting Incident,
4/11/86 Miami, FL*, Parts 1-4 of 4. `vault.fbi.gov` returns 403 and is not cited. Local
copies and the manifest that verifies these quotes live under `verification/citations/`
(gitignored). A re-retrieval during this pass briefly overwrote three text extracts with
raw HTML; they were regenerated as text and the citation verifier passes.

---

## 1. Load designation: the primary says "#6 shot", not "buckshot"

The FBI primary never attaches "buckshot" to Matix. Every Matix load reference says
"#6 shot":

- Part 1 summary: *"It has been determined that Matix fired one and possibly two loads
  of #6 shot from a shotgun"*
- Part 2 ballistics: *"Two and possibly three rounds of 12 -gauge #6 shot were discharged
  by Matix from his S&W model 3000 shotgun."*
- Part 2: *"SA Manauzzi suffered superficial wounds from 12-gauge #6 shotgun pellets"*
- Part 2, the Manauzzi shot: *"fired a shotgun blast at SA Manauzzi. The shot, determined
  to be #6 shot, penetrated the window of the Bureau car and struck SA Manauzzi in the
  back and the back of the head as he was exiting his vehicle on the driver's side."*

In the same primary, "buckshot" belongs to Mireles and to unrelated robberies:

- Part 2: *"five rounds 00 buckshot from his shotgun"*
- Anderson: *"5 rounds 2 3/4 inch 00 buckshot fired"*

**Resolution: BIRDSHOT.** `#6` is a birdshot size. "#6 buckshot" is not a standard
designation, so the Police1/Law Dogs phrasing is read as a secondary error rather than
evidence of buck. The recovered evidence supports shot shells: the exhibit lists
*"(4) 12-Gauge W-W shot shells / |6 Shot in Shotgun"* and *"(1) 12 -Gauge W-W Shot she 11
/ Cawing 16 Shot from Subject's Car"*, and *"(2} pellets Consistent with |6 Shot /
Removed free Driver' e Side of SAe Grogan's/ Dove's Bureau Car"*.

**Recorded conflict.** The primary is not perfectly clean. One exhibit line attributes a
buck-consistent pellet to Matix: *"(i) Pellet Consistent with 00 Buck froe Mattie"* (OCR
of Matix). This contradicts the "#6 shot" narrative and is recorded rather than resolved.
Both readings are preserved on `data/weapons/sw_model_3000.tres`.

## 2. Discharge count

| Source | Count |
|---|---|
| FBI Part 1 summary | "one and possibly two loads of #6 shot" |
| FBI Part 1 ballistics | "Two and possibly three rounds of #6 shots were discharged by Matix" |
| FBI Part 2 ballistics | "Two and possibly three rounds of 12 -gauge #6 shot" |
| Anderson weapons table | "(1 round #6 shot fired)" |
| LMGFL | "Matix fired once and possibly twice from a shotgun" |
| Officer.com | "striking Agent Manauzzi twice" |
| FBI Part 3a | "SA Manauzzi was hit bv two separate shotgun blasts es he ^exited" |

**Modeled count: 2.** This is the lower bound of the FBI ballistics section, the most
specific primary statement. The FBI report is internally inconsistent between its own
summary and its ballistics sections; the conflict is recorded on the beat detail string.

**Possible reconciliation.** Law Dogs' single shot "hitting Grogan's car" and the
Manauzzi pellet wounds are plausibly SEPARATE discharges, not contradictory accounts of
one shot. The FBI documents both targetings independently: the Manauzzi blast above, and
a separate *"pattern of #6 shot which was found on the driver's side of Grogan's
vehicle"*. Anderson describes the Grogan shot as one that *"hit the grill of Grogan's
car"*. Under that reading, "one shot" refers to the Grogan-car discharge only.

## 3. Muzzle position: NOT ESTABLISHED

No retrieved source states that the muzzle was outside the vehicle for the shot that
struck Manauzzi. The primary points the other way:

> "Both of the subjects initiated firing from within their vehicle before SA's could
> completely exit their respective units." — FBI Part 3a

The Law Dogs line — *"As he extended the weapon out of the window of the Monte Carlo,
Grogan hit him in the arm, preventing him from doing any more damage"* — describes a
later attempt that was stopped. It does not describe the shot that landed, and it is not
used to establish muzzle position.

Anderson supports a muzzle outside the vehicle only for the **Grogan** shot, and only as
a secondary analytical reconstruction:

> "Matix could only partially open his door. He leaned out from his sitting position and
> fired one round of #6 shot towards Grogan and Dove, which hit the grill of Grogan's
> car."

## 4. Modeled values and geometry decision

`WeaponData` gained `load_type` (`NONE`/`BIRDSHOT`/`BUCKSHOT`) and `load_designation`.
The designation is identification only: it never overrides a weapon's modeled
ballistics, which stay on the resource.

| Weapon | `load_type` | `load_designation` | `penetration_power` | `damage_base` |
|---|---|---|---|---|
| `sw_model_3000` (Matix) | `BIRDSHOT` | `"#6 shot (12-gauge)"` | `14.0` | `42.0` |
| `remington_870` (Mireles) | `BUCKSHOT` | `"00 buckshot (12-gauge)"` | `70.0` | `95.0` |

`14.0`/`42.0` are **MODELED approximations anchored to the birdshot designation**, not
sourced measurements. Mireles's values are unchanged from the pre-load pass. No handgun
or rifle profile was touched. The vehicle BODY density remains `18.0`; the glazing
shape later gained its own per-shape density of `11.0` (see "Current behavior"
below).

### Geometry: option (i), origin unchanged

The prompt's two honest options were (i) keep the current origin and record that
birdshot must then defeat the shell, or (ii) place the muzzle at the aperture as a
labeled MODELED reconstruction. **Option (i) was chosen**, for a measured reason:
option (ii) does not change the outcome.

`_fire_modeled_round` computes the origin as
`shooter.global_position + Vector3.UP * shooter.get_eye_height()`, giving
`(9.18, 1.34, -22.45)` for the seated Matix. That point is **inside** his own
`CabinCollision` box (x `[8.7735, 10.4265]`, y `[0.97, 1.59]`, z `[-23.08, -21.12]`).
Because Godot's ray cast starts inside a convex box, **the ray never registers Matix's
own shell at all**. The first and only barrier on the path belongs to Manauzzi's car:

```
G: FIRST_HIT collider=VehicleCollision OWNER_VEHICLE=manauzzi_car travel=0.7124
G: walk[0] VehicleCollision OWNER=manauzzi_car
G: walk[1] AgentCollider    actor=true   (Manauzzi)
```

Moving the muzzle to the driver-side aperture was measured at four offsets
(`0.02`, `0.05`, `0.10`, `0.20` m outside the cabin's `-x` face). At **every** offset
the first hit is still `manauzzi_car` and the birdshot result is identical:

```
A: step=0.02  first_hit_owner=manauzzi_car  sw_model_3000 hit=false blocked=true
A: step=0.05  first_hit_owner=manauzzi_car  sw_model_3000 hit=false blocked=true
A: step=0.10  first_hit_owner=manauzzi_car  sw_model_3000 hit=false blocked=true
A: step=0.20  first_hit_owner=manauzzi_car  sw_model_3000 hit=false blocked=true
```

An aperture origin would therefore be a labeled reconstruction that changes nothing,
while implying a muzzle position the sources do not establish. The origin is left
unchanged and the aperture option is recorded as measured-and-rejected.

### The finding at the time: birdshot does not defeat the modeled shell

> **SUPERSEDED — these are PRE-GLAZING measurements, not current behavior.**
> They were taken when the whole vehicle body carried the single composite
> density `18.0`, before `CabinCollision` gained its own per-shape density of
> `11.0`. Under the current tree the same shot penetrates the glazing band.
> See "Current behavior" below; the pre-glazing numbers are kept because they
> are the measurements that justified adding the per-shape band.

With the differentiated load, Matix's shot is blocked by **Manauzzi's** car shell, not
his own:

```
L: weapon=sw_model_3000 load_type=1 designation='#6 shot (12-gauge)' pen=14.0 dmg=42.0
L:   hit_success=false blocked=true
     reason='Blocked by modeled sheet-metal/glass vehicle shell composite (insufficient penetration).'
```

This is reported, not tuned. `penetration_power` was **not** inflated to make the shot
land, and the shooter's vehicle shell was **not** excluded from the ray.

### Current behavior: the glazing band is defeatable, the steel band is not

The sourced outcome is that the blast *"penetrated the window of the Bureau car
and struck SA Manauzzi"*, which the pre-glazing result above contradicted: glass is
not steel, so a single composite density for the whole shell could not represent
both bands. `CabinCollision` (y `0.97`-`1.59`) now carries
`MODELED_VEHICLE_GLAZING_DENSITY = 11.0` while `LowerBodyCollision` (y `0.10`-`0.82`)
keeps the steel density `18.0`. No collider was added, removed, or moved; the
material stays a BODY property.

`ShotResolver` reads the struck shape's density via `hit["shape"]` ->
`shape_find_owner` -> `shape_owner_get_owner`, falling back to the body density for
shapes that declare none. Against the current tree, measured by
`res://scenes/glazing_band_checks.tscn`:

```
VERIFY: GLAZING BIRDSHOT - hit=true; blocked=false; damage=9.0000; pen_remaining=3.0000; reason=''
VERIFY: STEEL BIRDSHOT - hit=false; blocked=true; damage=0.0000; reason='Blocked by modeled sheet-metal/glass vehicle shell composite (insufficient penetration).'
VERIFY: MANAUZZI SHOT - hit=true; blocked=false; damage=9.0000; hit_location=TORSO; reason=''; damage_base=42.0
VERIFY: MANAUZZI RESOLVER-ONLY WOUND - state=ACTIVE; bleed=0.0; motor=0.000
```

So the shot now penetrates and reaches Manauzzi at `9.0` damage against a
`damage_base` of `42.0`, and it is still blocked by the steel band. That `9.0`
is neither zero nor lethal, but it does not reach `WoundCalculator`'s TORSO
wound threshold either, so the documented `WOUNDED` state still comes from the
authored record rather than from the resolver's number. The constraint sweep
behind that decision, and the pellet-model gap it belongs to, are recorded in
`docs/KNOWN_FIDELITY_GAPS.md`.

Manauzzi's wound is unaffected in the idle run because it is authored: the beat carries
`authored_wounds = {"richard_manauzzi": {"state": "RECORDED"}}`, and the timeline's
`phase_1_manauzzi_wounded` event applies the documented `WOUNDED` state through the
authored path rather than from a damage threshold. A `RECORDED` hit prints
*"has a recorded hit to TORSO; the authored timeline supplies its wound effect"* and
returns before any health is decremented. The idle-run comparison confirms every beat
result, outcome, and divergence count is unchanged; only the Matix beat's own shot
counters move (25 -> 26 fired, 12 -> 13 landed), which is the intended effect of
modeling two discharges instead of one.
