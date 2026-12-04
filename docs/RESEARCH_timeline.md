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

Source:
`https://vault.fbi.gov/FBI%20Miami%20Shooting%204-11-86%20/Miami%20Shooting%204-11-86%20Part%2001/view`

`https://archive.org/stream/MiamiShootingIncident/shooting1a_djvu.txt`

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
timeline seconds. At the director's default 6x playback, this appears as
0.48-0.96 seconds between shots, a 2.83-second pause, and a total volley lasting
10.68 seconds. Those offsets are deterministic animation choices, not
historical timestamps. The broader Phase I remains approximately one minute,
with Platt's exit beginning at T:65 to represent the estimated several-second
transition after it. The playable reconstruction has Matix recover at T:70 and
begin a slower crawl-out at T:75, ten timeline seconds after Platt's exit starts.
That delay and 0.55 movement-speed multiplier are modeled, not sourced; at the
director's default 6x playback, the crawl-out begins about 1.67 seconds later.

Source:
`https://holtz.org/Library/Social%20Science/History/Atomic%20Age/FBI%20Miami%201986%20shootout.htm`

## Reconciled event order

The simulation timeline uses this conservative order:

1. First gunfire from the stopped subject vehicle.
2. Manauzzi is wounded while exiting and seeks cover.
3. Matix fires the Model 3000 shotgun toward Grogan and Dove.
4. Matix receives a right-forearm wound during that exchange.
5. McNeill fires across Manauzzi's hood and is credited with striking Matix in
   the head and neck.
6. Platt exits through the passenger-side window (**CORROBORATED** by one secondary account; Sources A and B do not specify a side), then follows the **MODELED** route onto the Cutlass roof and across its hood. The former driver-side route is retained only as a **MODELED** alternative.
7. Matix regains consciousness at T:70 and begins a slow, **MODELED** crawl-out at T:75, ten timeline seconds after Platt's exit begins. The driver-side exit route is **DISPUTED**; the exact timing and speed are not established by the sources. He takes no further modeled combat actions before the later Buick approach.
8. Platt fires toward Risner and Orrantia across the street.
9. Hanlon and Mireles cross toward the fight.
10. Platt attacks Grogan and Dove's vehicle from the passenger side, killing
   Grogan and Dove and wounding Hanlon.
11. Mireles fires the Remington 870 toward the suspects; Anderson credits the
    first blast with Platt's foot wounds.
12. **MODELED authored order:** Matix makes his only later movement, approaching Grogan and Dove's Buick at T:180 before Platt joins him. Entry order is **DISPUTED**: LMGFL describes Matix already in the FBI car before Platt joins him; Officer.com says Platt entered first and Matix joined him.
13. Mireles rises, draws his revolver, advances roughly 15 feet, and fires six
    rounds.
14. Both suspects are killed and the gunfight ends.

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

The timeline encodes seventeen executable events and keeps three annotations.
Executables carry only sourced actions: MOVE_TO placements, WEAPON_TRANSITION
arming, and STATE_CHANGE wounds with an explicit bleed_timer estimate. The
opening-fire anchor, Platt's attack on the Grogan/Dove vehicle, and Mireles's
final rounds stay annotations because they assert outcomes (hits, wounds,
deaths) the current ballistic model would fabricate: it draws random hit
locations from an unsourced distribution, so simulated weapon fire would not
honestly represent the record. FIRE_WEAPON events must be added only after
shot outcomes, actors, positions, and source rules are modeled more carefully.
Mireles' roughly 15-foot final advance is encoded as an estimated MOVE_TO
route with an event-level source note; the route geometry and timestamp remain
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
