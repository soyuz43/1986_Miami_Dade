# Miami Shootout Timeline Research

## Scope

This document records the evidence used for
`data/timelines/miami_shootout_relative.tres`. The timeline covers the gunfight
after the vehicles stopped. It does not claim to reconstruct the pursuit or the
crash at wall-clock precision, and it does not yet encode every individual shot.

The timeline is deliberately **relative**. Time zero is the first gunfire in the
gunfight. Seconds after that anchor are editorial estimates used to order and
pace the simulation, not witnessed timestamps.

## Primary and contemporaneous sources

### FBI-1 — incident report

The FBI's June 5, 1986 *Shooting Incident, 4/11/86 Miami, FL* report states:

- At approximately **9:30 a.m.**, Grogan reported the subjects under observation.
- At approximately **9:32 a.m.**, agents attempted to stop the subjects near
  Southwest 122nd Street.
- The subjects opened fire as the vehicles stopped.
- Manauzzi was shot while exiting; McNeill fired across Manauzzi's hood;
  Mireles and Hanlon crossed toward the fight; Platt moved around the passenger
  side and attacked Grogan and Dove's vehicle. That reported movement does not
  establish which Monte Carlo window Platt used to exit. Both suspects entered that
  vehicle; Mireles used his shotgun and then his revolver to kill them.

The report also contains the FBI radio transcript. Its operational order is
important even where it has no clock time: felony car stop, subjects observed
loading something in the front, "PEOPLE DOWN", then emergency medical response.

Source (retrieved and verified 2026-12-04):
`https://archive.org/download/MiamiShootingIncident/shooting1a_djvu.txt`

Withdrawn citation: the former `vault.fbi.gov/...Part%2001/view` link returned HTTP 403 and
could not be retrieved, so it cannot be cited as a source anyone opened. The archive.org
OCR copy of Part 1 of 4 replaces it and is covered by the citation verifier.

### FBI historical summary

The FBI's later historical summary agrees with the report on the major sequence:
Manauzzi is wounded and seeks cover; McNeill returns fire and strikes Matix;
Mireles and Hanlon approach under rifle fire; Platt kills Grogan and Dove at
close range; the suspects enter Grogan and Dove's car; Mireles kills both while
they attempt to escape.

Source:
`https://www.fbi.gov/news/stories/fatal-firefight-in-miami`

### Participant outcomes

The debrief's historical outcome uses the FBI's incident-level casualty record,
not a name search through timeline prose. The June 5, 1986 report records
Grogan, Dove, Platt, and Matix killed; McNeill, Mireles, and Hanlon seriously
wounded; and Manauzzi and Orrantia with minor wounds. The FBI's later summary
says Manauzzi and Orrantia were treated and released, and that Risner was not
injured. These are outcomes of the April 11, 1986 incident, not claims about
each person's eventual lifetime fate.

The 2011 FBI summary's opening narrative calls Manauzzi "seriously wounded," but
its casualty breakdown lists him with the two other injured agents treated and
released. The contemporaneous 1986 report classifies his wound as minor, so the
debrief follows the report and casualty breakdown rather than that conflicting
narrative phrase.

Source:
`https://archive.org/stream/MiamiShootingIncident/shooting1a_djvu.txt`

### MH-2 — Miami Herald, April 12, 1986 report

This report says the shooting began at about **9:35 a.m.** and lasted **more than
five minutes**. Rescue units began arriving at **9:42 a.m.** It therefore
supports a gunfight duration of at least roughly five minutes, but does not
provide second-level timestamps for individual exchanges.

Source:
`https://www.miamiherald.com/news/local/crime/article247748275.html`

### MH-1 — Miami Herald, April 20, 1986 reconstruction

The later reconstruction gives a different wall-clock sequence: Grogan reported
the Monte Carlo at **9:17 a.m.**, ordered the felony car stop at **9:19 a.m.**,
and the shootout began seconds after the crash at about **9:20 a.m.** It also
states that FBI agents identified Matix as the Mini-14 carrier, while noting
that the identification remained in doubt and that ballistics had not settled
the question.

This is not the same article or editorial version as the April 12 report. The
two publications can therefore both be accurate about what their respective
versions reported.

Source:
`https://archive.org/stream/MiamiShootingIncident/shooting1c_djvu.txt`

### W. French Anderson — forensic chronology

Anderson's 1996 forensic analysis is a secondary synthesis built from the case
record. It estimates:

- Approximately **9.5 minutes** from the initial sighting to the last shot.
- More than **four minutes** of gun battle.
- Phase I, Platt and Matix in the Monte Carlo: approximately **one minute**.
- Phase II, Platt exiting: **several seconds**.
- Phase III, Platt's attack outside the vehicle: approximately **1.5 minutes**.
- Phase IV, the final fusillade: approximately **1.5–2 minutes**.

His reconstructed order is used for the timeline, but his shot-level attributions
remain analytical conclusions rather than direct observations.

For Phase I, Anderson reconstructs Platt firing 13 Mini-14 rounds from the
Monte Carlo, in sequence across Manauzzi, McNeill's approaching car, McNeill,
and Mireles. The FBI ballistics account attributes 40 Mini-14 rounds to Platt
over the full encounter; it does not supply a shot-by-shot timing breakdown.
The playable historical scenario therefore models the 13-round sequence as
seven shots, a pause, and six more shots with uneven intervals across 64.08
timeline seconds. At the director's default **1x** playback, historical seconds
and real seconds coincide, so this appears as 2.88-5.76 seconds between shots, a
16.98-second pause, and a total volley lasting 64.08 seconds. Those offsets are
deterministic animation choices, not historical timestamps. (The former 6x
default compressed these to 0.48-0.96 s gaps, a 2.83 s pause and a 10.68 s
volley; that was a playback-rate artifact, and the historical schedule itself
was never changed.) The broader Phase I remains approximately one minute,
with Platt's exit beginning at T:65 to represent the estimated several-second
transition after it. The playable reconstruction has Matix recover at T:70 and
begin a slower crawl-out at T:75, ten timeline seconds after Platt's exit starts.
That delay and 0.55 movement-speed multiplier are modeled, not sourced; at the
director's default **1x** playback, the crawl-out begins 10 seconds later. (Under
the former 6x default this appeared as about 1.67 seconds; that figure was a
playback-rate artifact, not a change to the historical schedule.)

Source:
`https://holtz.org/Library/Social%20Science/History/Atomic%20Age/FBI%20Miami%201986%20shootout.htm`

## Fire-beat targeting audit (2026-12-04)

`FIRE_BEATS.targets` is a modeled target pool; when a beat has fewer rounds than
targets, the director uses the first target(s) in order. Counts marked modeled
are not claims about the source's shot-by-shot count. The 13 opening rounds
cycle round-robin across the configured pool; Anderson's reconstruction does
not provide this per-target allocation or individual shot timestamps.

| Beat | Configured shooter, targets, rounds | Sourced account of hits/outcome |
|---|---|---|
| `phase_1_opening_fire` | Platt; Manauzzi, McNeill, Mireles; 13 | Anderson reconstructs 13 Mini-14 rounds across these positions, without a per-target hit count. McNeill's hand and later neck wounds are attributed to Platt; Manauzzi's shotgun-pellet wounds are attributed to Matix, not this beat. This timeline assigns Mireles's left-arm wound to a separate later Platt beat; the cited accounts do not uniformly establish its order relative to Platt's exit. The authored outcomes are `UNCHANGED` for Manauzzi and Mireles in this phase and `RECORDED` for McNeill. |
| `phase_1_matix_shotgun` | Matix; Manauzzi; 2 modeled | The FBI ballistics section describes "Two and possibly three rounds of 12-gauge #6 shot"; the FBI Part 1 summary instead says "one and possibly two loads of #6 shot" and Anderson's weapons table says "(1 round #6 shot fired)". Two discharges are modeled, the lower bound of the ballistics section. Matix's shotgun pellets wounded Manauzzi in the back/head. The load is BIRDSHOT on the primary's "#6 shot" wording; see `docs/RESEARCH_shotgun_loads.md`. |
| `phase_1_mcneill_hood_fire` | McNeill; Matix; 1 modeled | Anderson's reconstruction attributes Matix's head wound F and right neck/chest wound B to McNeill's revolver shots 5 and 6, leaving him unconscious. This attribution is **analytical**, not primary: the FBI incident report does not state it. The one-round beat is a representative fire event, not the historical round count. |
| `phase_3_platt_targets_risner_orrantia` | Platt; Orrantia, Risner; 1 modeled | Platt fired across the street; a bullet entering Orrantia's vehicle and shattering the dashboard caused fragment injuries to Orrantia. Risner was not injured. The first modeled round is directed at Orrantia; the source does not give this phase's round count. |
| `phase_3_platt_wounds_mireles` | Platt; Mireles; 1 modeled | The model places the left-arm hit after Platt's T:65 exit and Hanlon/Mireles crossing. The FBI's exit/leave-cover distinction is resolved and the implemented relative order is consistent with the primary source; the remaining disagreement is FBI vs Anderson (see "Mireles wound timing: FBI vs Anderson" below). Police1 gives the injury mechanism/severity but no sequence; American Handgunner describes Mireles recognizing the separate forehead wound after Platt escaped, which does not date the arm impact. The model's later placement is a reconstruction choice, not a sourced chronology. |
| `phase_3_platt_attacks_grogan_dove_vehicle` | Platt; Grogan, Dove, Hanlon; 1 modeled | Platt killed Grogan and Dove at close range and wounded Hanlon again. The beat represents the attack episode; the source does not establish a one-round total, and state changes carry the sourced outcomes. |
| `phase_4_mireles_shotgun` | Mireles; Platt, Matix; 1 modeled | The FBI report records five shotgun rounds; Platt was hit through both feet and Matix was not wounded by this blast. One modeled round represents the sourced Platt impact. |
| `phase_4_final_rounds` | Mireles; Platt, Matix; 6 | Mireles fired six final revolver rounds and killed both subjects. The six-shot count is sourced; target geometry remains resolved by the simulation. |

Sources: [FBI incident report Part 1 of 4](https://archive.org/download/MiamiShootingIncident/shooting1a_djvu.txt), [Part 2 of 4](https://archive.org/download/MiamiShootingIncident/shooting2_djvu.txt), [Part 3 of 4](https://archive.org/download/MiamiShootingIncident/shooting3a_djvu.txt), [FBI historical summary](https://www.fbi.gov/news/stories/fatal-firefight-in-miami), [LMGFL participant account](https://lmgfl.com/300-seconds-of-hell/), [Anderson chronology](https://holtz.org/Library/Social%20Science/History/Atomic%20Age/FBI%20Miami%201986%20shootout.htm), [Mireles's American Handgunner account](https://americanhandgunner.com/our-experts/the-fbi-dadeland-shootout-hero-agent-ed-mireles-speaks/), and [Police1 account](https://www.police1.com/police-training/articles/12-lessons-from-the-fbi-miami-shootout-vedU6Uo2wkBFHQCt/).

**Withdrawn citation.** Earlier revisions of this document and of
`data/timelines/miami_shootout_relative.tres` cited an "FBI Part 4 event sequence" at
`vault.fbi.gov/...Part%2004#page=37` for an ordering claim about Mireles's wound. That
citation was fabricated and has been removed. Two independent facts establish it:

- Part 4 of 4 (BUFILES 91-118245, 91-118092, 91-120636, 91-0-34404, 192-0-1041, 192-1850,
  192-1808) contains **zero** occurrences of `Mireles`, `Hanlon`, `McNeill`, `Grogan`,
  `Dove`, `Manauzzi`, `Orrantia`, or `Risner`. Its 4/11/86 material is prior-robbery and
  background investigation, not the shooting narrative.
- The shooting narrative is in **Parts 1, 2, and 3 of 4**. The `vault.fbi.gov` URL returns
  HTTP 403 and was never retrieved.

Note also that the archive.org item is not a single file. `shooting1a`–`shooting1d` are
newspaper clippings except `shooting1a`, which is Part 1 of 4; the report parts are
`shooting1a`, `shooting2`, `shooting3a`/`3b`, and `shooting4`.

### Corrections and authored outcomes

- **Opening-fire attribution:** the source-reconstructed target pool remains, but the modeled outcome is `UNCHANGED` for Manauzzi and Mireles in this phase. Manauzzi's wound event now requires Matix's shotgun beat; Mireles's wound is separately placed after Platt exits and Hanlon crosses. This prevents the resolver's random head hit from inventing either injury in the opening exchange.
- **Matix sequence:** Matix's shotgun beat is moved to T:10 before Manauzzi's T:15 wound. McNeill's return-fire beat at T:60 now precedes Matix's authored incapacity at T:61.
- **McNeill attribution:** Platt's opening beat supplies the hand/neck wound effect at the authored event; the neck wound's temporary paralysis is documented but not represented by a new state.
- **Mireles injury:** the T:95.5 Platt fire beat follows Platt's T:65 exit and Hanlon/Mireles crossing at T:95 by reconstruction choice. See "Mireles wound timing: FBI vs Anderson" below for the resolved exit/leave-cover distinction, the remaining disagreement, and the source hierarchy applied. Police1 describes the arm/head injury but does not establish the sequence; American Handgunner's later recognition of the forehead wound does not establish when the arm was hit. The T:96 event models only the survivable left-arm wound. Mireles's forehead wound is tangential and non-penetrating, severed the left temporal artery, and left the skull intact; crash head trauma is also not separately modeled. Officer.com's “right arm” wording is a single-source error against Mireles's own account; it is not represented as a dispute.
- **Matix head/neck attribution (corrected):** `phase_1_matix_incapacitated` previously cited the FBI incident report for the claim that McNeill's return fire struck Matix in the head and neck. That statement is **absent from all four parts** of the FBI report; the only occurrence of "unconscious" in Part 1 refers to Mireles, and the FBI states only that the subjects "were wounded while in the Monte Carlo". The attribution is re-cited to Anderson's reconstruction (analytical) and to LMGFL (secondary). Anderson's own language is explicitly reconstructive: "is believed to have caused", "Dr. Anderson believes it most probably knocked Matix instantly unconscious", "Dr. Anderson speculates".
- **Mireles's raised arm (corrected):** the "raised his left arm / would have torn into his heart" passage is **not** on the American Handgunner page, which contains no occurrence of `raised`, `raise`, `muzzl`, or `reinforce`. It is from Police1, Mike Wood, "12 lessons from the FBI Miami shootout", section 2 ("The importance of gun safety"), verified verbatim. Police1 identifies the covered agent only as "a brother agent" / "his partner" and names **no** agent; earlier revisions naming Hanlon were an unsupported inference and a prior modelling assumption, not a sourced identification.
- **Other wound coverage:** Hanlon's first arm wound from unspecified rifle fire is recorded before Platt's later close attack; a second authored WOUNDED event records that Platt wounded him again. Platt's foot wounds are recorded after Mireles's shotgun beat. Orrantia's fragment injuries remain a generic WOUNDED state, with fragment anatomy explicitly unmodeled.
- **Limits:** bleed timers are persistence estimates, not medical durations. This slice adds no actor states and does not separately model McNeill's temporary paralysis, Mireles's permanent left-arm loss, Matix's paralysis before the terminal round, Platt's paralysis followed by death about a minute later, Orrantia's dashboard fragments, the tangential forehead wound/temporal-artery severing, crash head trauma, or shot-by-shot wound sequences. Platt's terminal death event does not reproduce the distinct delay after his spinal injury. Those gaps remain explicit rather than being silently mapped to another state.

### Mireles wound timing: FBI vs Anderson

**Resolved: the exit / leave-cover distinction.** An earlier revision treated two FBI
passages as conflicting. They are not: they describe two different movements. Part 3 of 4
describes the subjects **exiting** the Monte Carlo and taking cover; Part 2 of 4 describes
the later advance **from that cover** to car D, and identifies the vehicle:

> "While Matix exchanged fire with SAs Grogan and Dove, Michael Lee Platt left the cover
> of his vehicle ("B") and proceeded, unnoticed by SA Grogan's group, down the passenger
> side of SA Grogan's vehicle ("D")"

with Vehicle B defined two paragraphs earlier as `vehicle "B" (subjects' vehicle — the
stolen black Monte Carlo)`. So "exited the black Monte Carlo" is the window exit into
cover, and "left the cover of his vehicle" is leaving that cover position to advance on
car D. The FBI's own order therefore places Mireles's wound before Platt's advance from
cover, which is consistent with the implemented relative order. **No reorder is needed,
and none was made.**

**Remaining conflict: FBI vs Anderson.** With the distinction resolved, the genuine
disagreement is between the primary FBI report and Anderson's secondary forensic
reconstruction, not between LMGFL and the FBI. Three positions are quoted for the record;
the third is the live disagreement.

1. **FBI summary (Part 3 of 4)** — after both subjects exited the Monte Carlo:

   > "After the initial exchange of fire resulting in the wounding of SA's MANAUZZI and
   > MCNEILL, both subjects exited the black Monte Carlo, and took positions of cover in
   > the forward area of this vehicle and the adjoining FBI and civilian automobiles.
   > From this new vantage point, subject MATIX and PLATT were able to fire on the
   > agent's cover positions with minimal obstruction. The wounding of SA's ORRANTIA and
   > MIRELES occurred after the subjects exited the Monte Carlo."

2. **FBI narrative (Part 1 of 4)** — as he approached Vehicle E, narrated before the
   later passage describing Platt leaving cover:

   > "SAs Hanlon and Mireles had exited their vehicle and were running onto the scene. As
   > SA Mireles approached the area of Vehicle E, he was taken under fire by the riflemen,
   > suffered a severe wound to his left arm and went down."

   The "left cover" passage appears later in the same narrative:

   > "While Matix exchanged fire with SAs Grogan and Dove, Michael Lee Platt left cover of
   > his vehicle and proceeded down the passenger side of car D, leaned over the trunk of
   > it, shooting SA Hanlon, who was down, in the groin area, and shooting and killing SAs
   > Grogan and Dove."

3. **Anderson (Phase I)** — immediately after McNeill's shooting-hand wound:

   > "...then at McNeill (hitting his shooting hand), and then at Mireles (who fell to the
   > ground after being hit in his left forearm)."

   Anderson also recaps it in Phase III as "the Remington 870 shotgun he was carrying when
   > he was hit in the forearm at the beginning of the gunfight".

**Implemented position and hierarchy.** The model places the wound at T:95.5/T:96, after
Platt's T:65 exit and the T:95 crossing. This is a reconstruction decision, not a sourced
chronology. Where the FBI narrative and Anderson's reconstruction disagree, the FBI
report is primary and Anderson's chronology is a secondary forensic synthesis built from
the case record; following the primary over the secondary reconstruction is the correct
source hierarchy. Anderson's Phase I placement is therefore recorded as a disputed
analytical reconstruction and is not adopted. No timestamp was moved in this pass.

**Phase-label conflict (recorded, deliberately unresolved):** `phase_3_platt_wounds_mireles`
and `phase_3_mireles_left_arm_wounded` are labelled **Phase III**, while Anderson places
Mireles's forearm wound in **Phase I**. The Phase III labels are retained rather than
silently relabelled to Phase I, because relabelling would assert a resolution the sources
do not support. This is a known inconsistency between the implemented phase label and
Anderson's phase model; it is tracked as gap 6 in `docs/KNOWN_FIDELITY_GAPS.md`.

## Reconciled event order

The timeline uses this conservative relative order; second-level timestamps remain
modeled estimates rather than witnessed clock times:

1. Platt's opening-fire beat begins at T:0 and models Anderson's reconstructed
   13-round sequence.
2. Matix's representative shotgun discharge occurs at T:10, before Manauzzi's
   authored shotgun wound and cover route at T:15.
3. Matix receives his analytically attributed right-forearm wound at T:45.
4. McNeill fires across Manauzzi's hood at T:60; Matix's sourced head/neck
   incapacitation follows at T:61.
5. McNeill's authored hand wound from Platt's opening fire is placed at T:62;
   the neck wound and temporary paralysis are noted but not separately modeled.
6. Platt exits at T:65. Matix recovers at T:70 and starts a modeled crawl-out at
   T:75.
7. Platt fires across the street at T:80; Orrantia's generic fragment wound is
   recorded at T:81, while Risner remains unharmed.
8. Hanlon and Mireles cross at T:95. Platt's later rifle shot at Mireles is
   placed at T:95.5, and the left-arm wound is applied at T:96.
9. Hanlon's first arm wound from rifle fire of unspecified shooter is placed at
   T:100 while he reloads.
10. Platt attacks the Grogan/Dove vehicle at T:120, killing both agents and
    wounding Hanlon again; those authored outcomes follow at T:121.
11. Mireles fires the Remington 870 at T:155; Platt's documented foot wound is
    applied at T:156.
12. Matix and Platt approach/enter the Buick in the modeled order. The entry
    order remains disputed: LMGFL places Matix first; Officer.com places Platt
    first.
13. Mireles advances, draws his revolver, and fires six final rounds. The
    authored deaths of both subjects are recorded at the modeled T:300 endpoint.

## How the offsets were chosen

The **300-second** duration is a conservative representation of the Herald's
"more than five minutes" and Anderson's approximately 4.5–5.5 minute phase
total. Intermediate offsets follow the phase boundaries and event order, not
clock readings.

- The first-gunfire anchor has **high confidence** as a relative anchor.
- Intermediate second-level offsets have **low confidence**.
- The 13-round count is Anderson's reconstruction; the playable shot cadence is
  explicitly **MODELED** because neither Anderson nor the FBI provides
  individual shot timestamps.
- Disputed claims carry `disputed = true`.
- The Mini-14 opening burst is marked disputed because the FBI report and
  Anderson chronology attribute it to Platt, while the Herald reconstruction
  attributed the Mini-14 to Matix.
- Matix's forearm wound and Mireles's shotgun injury timing carry dispute
  flags because they depend on analytical shooter or injury attribution.
- Matix's T:70 recovery, T:75 crawl-out, and 0.55 movement-speed multiplier are
  explicit animation choices; no source timestamps his recovery or exit.

Historical Scenario fire beats use the resolver for geometry and hit/miss, but
the wound effect for a documented casualty is supplied by the authored timeline
event rather than a stochastic damage threshold. Player-caused damage still
uses the ordinary stochastic path, and Tactical Sandbox behavior is unchanged.
Fire-beat target pools and representative round counts are explicit modeling
choices; the timeline's sourced outcome states do not claim shot-level detail.
Mireles's roughly 15-foot final advance is encoded as an estimated MOVE_TO route
with an event-level source note; route geometry and timestamp remain
reconstruction choices rather than surveyed facts.

## Clock semantics implemented in the project

`SimulationManager` now has the following contract:

- `reset(timeline)` stops playback, clears the log, restores captured actor
  state, resets the actor and ballistic random generators, and executes
  timestamp-zero events once.
- `advance(delta)` advances simulation time and executes every event in
  `(previous_time, next_time]`, even when a large step crosses several events.
- Events with equal timestamps use an explicit stable `sequence` value, then
  source-array order as a tie-breaker.
- `pause()` freezes time; `play()` resumes; `set_speed()` scales simulated time.
- `seek_to(time)` resets and replays from zero. This reconstructs timeline-driven
  state, but does not reconstruct frame-level physics, AI, particles, or other
  non-timeline state.
- The event log records simulation time, event ID, actor, target, event type,
  result, description, source account/reference, confidence, and dispute status.

## Verification

Run:

```powershell
& "E:\Video_Games\Godot_4.7.2\Godot_v4.7.2-stable_win64_console.exe" --headless --path . res://scenes/simulation_clock_verifier.tscn
```

The verifier checks timestamp-zero execution, large-step event crossing, stable
equal-timestamp ordering, pause/resume, speed scaling, exactly-once execution,
normal-versus-fast log equality, reset restoration, seek replay, repeated replay
determinism, and historical metadata.
