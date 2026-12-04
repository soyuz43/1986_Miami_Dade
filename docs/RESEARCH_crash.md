# Milestone 1 Research Brief — The April 11, 1986 Vehicle Crash

**Scope:** This brief documents only the vehicle-stop and crash sequence that opens the simulation.
It does not cover the gunfight itself (that is Milestone 3's subject).

**Purpose:** Milestone 1 builds a graybox animation of the crash. This brief supplies the
event sequence, the vehicle roles, and the disputed points, so the animation can be labeled
honestly rather than presented as a settled reconstruction.

---

## Sources Consulted

| ID | Source | Type | Notes |
|----|--------|------|-------|
| **FBI-1** | FBI, *Shooting Incident, 4/11/86 Miami, FL*, Report of Inspector, June 5, 1986. BUFile 62-121996. (FBI Vault, Part 1 of 4) | Primary — official investigative report | Narrative of the shooting incident and radio traffic transcript |
| **FBI-2** | FBI, *William Russell Matix, et al.*, Part 08 (case synopsis with Exhibits) | Primary — official case file | Detailed vehicle-stop narrative and Exhibit A reference (final vehicle positions) |
| **MH-1** | *The Miami Herald*, April 20, 1986, The FBI Shoot-Out: A Reconstruction | Secondary — contemporaneous news reconstruction | Detailed physical description of the pursuit and collisions; explicitly labeled a reconstruction |
| **MH-2** | *The Miami Herald*, April 12, 1986, Worst shootings in Miami, Florida | Secondary — same-day news report | Places gunfire at about 9:35 a.m. and says the gunfight lasted more than five minutes |

**Note on source hierarchy:** FBI-1 and FBI-2 are official investigative findings. MH-1 is a
newspaper reconstruction assembled from FBI agents, eyewitnesses, and a tape of agent radio
conversations obtained by the Herald. MH-1 adds physical detail that FBI-1 omits (specific
trees, posts, fences, vehicle colors), but it is not an official determination.

MH-2 is the April 12 same-day news report. It is a separate editorial version and is used for
the reported gunfight start near 9:35 a.m. and duration of more than five minutes. The 9:19
a.m. car-stop time belongs to the April 20 reconstruction, MH-1.

**Not consulted:** Exhibit A (the official diagram of final vehicle positions) and the aerial
photographs are referenced in FBI-1/FBI-2 but are images within the released PDF pages. They
were not transcribed for this brief. Any spatial reconstruction in the simulation is therefore
an *estimate derived from written description*, not a transcription of the official diagram.

---

## The Vehicle Roles

| Vehicle | Occupants | Description | Source |
|---------|-----------|-------------|--------|
| **Suspect vehicle** | Michael Lee Platt (front passenger), William R. Matix (driver) | 1982 Chevrolet Monte Carlo, black two-door, FL tag NTJ-891. Stolen March 12, 1986. | CORROBORATED subject seats (external Sources A-C in `docs/RESEARCH_provenance_addendum.md`); FBI-1/FBI-2 vehicle and ballistic details; MH-1 physical detail |
| **FBI Car C** | SA Benjamin Grogan (driver), SA Jerry Dove (passenger) | Buick Century, described by MH-1 as lemon-yellow with a brown roof. Initiated the felony car stop. | FBI-1 (roles confirmed), MH-1 (color) |
| **FBI Car A** | SA John F. Hanlon Jr. (driver), SA Edmundo Mireles Jr. (passenger) | Chrysler, described by MH-1 as gold, 1983 model. | FBI-1 (roles confirmed), MH-1 (make/color) |
| **FBI Car B** | SA Richard A. Manauzzi (driver) | Buick, described by MH-1 as gray. Performed the decisive ram. | FBI-1 (role confirmed), MH-1 (color) |
| **FBI Car D** | SSA Gordon McNeill (driver) | Position: came into the area after the crash, per FBI-1. | FBI-1 |
| **FBI Car E** | SA Ronald Risner (driver), SA Gilbert Orrantia (passenger) | Arrived after the crash; staged on the west side of 82nd Avenue. | FBI-1, FBI-2 |

**Disputed vehicle labeling:** FBI-1 uses letter designations that shift between passages
(e.g. one passage calls McNeill's car "Vehicle D" while another calls Grogan and Dove's car
"Vehicle D"). FBI-2 refers to "Exhibit A" for final positions. The letter labels are **not
used in this brief or the simulation** to avoid propagating an internal inconsistency.
Vehicles are referred to by occupant names instead.

**Note on the Mini-14:** FBI-1 concludes the Mini-14 rifle was carried by Platt. MH-1 reports
that agents at the scene identified the Mini-14 carrier as Matix, and explicitly notes the
identification remained in doubt. The FBI ballistics (FBI-1) is the stronger evidence and is
what the simulation should follow, but this is a **known disputed point**.

---

## The Sequence

### Phase 1 — Surveillance (before the crash)
- ~8:45 a.m. — 14 SAs in 11 automobiles begin area surveillance along South Dixie Highway
  (U.S. 1), roughly 130th to 183rd Street, covering five banks. (FBI-2)
- ~9:26 a.m. — Grogan radios that he is behind a black Monte Carlo, tag NTJ-891, northbound
  on South Dixie Highway. (FBI-2, FBI-1)
- ~9:30 a.m. — Grogan/Dove are joined by three additional FBI units. All units are now in a
  residential neighborhood, several blocks off the commercial strip. (FBI-2)
- The subjects, aware of the surveillance, drive erratically, apparently attempting to set up
  a break-out escape. McNeill observes them loading weapons and transmits this. (FBI-2)
- MH-1 places the felony car stop at **9:19 a.m.**, and says the gunfight began at **9:20 a.m.**
  MH-1 also places the subjects' turn onto SW 117th Street before the stop. (MH-1)
- FBI-2 places the stop at **~9:32 a.m.** near the intersection of Southwest 122nd Street.
  (FBI-1 also cites "approximately 9:32 a.m.") (FBI-1, FBI-2)

> **Uncertainty — timing.** The FBI files and the Herald reconstruction disagree by roughly
> 13 minutes on the moment of the car stop (≈9:32 vs ≈9:19). The source times are
> DISPUTED; the simulation should
> not assert a wall-clock time. It should label the sequence by **relative** phase
> (approach → stop → ram → impact → settle) and, where a time is shown, mark it as
> account-dependent.

### Phase 2 — The felony car stop
1. Grogan orders the stop: *"Felony car stop, take them, felony car stop, let's do it."*
   He engages lights and siren. (FBI-2; MH-1 quotes the same wording)
2. The pursuit is traveling **south** on 82nd Avenue, in the 122nd block. (FBI-2)
3. The suspect vehicle swerves right, brakes, and leaves the pavement. (FBI-2)
4. **Manauzzi** (Car B, coming from behind) observes the passenger preparing to fire on the
   overtaking FBI vehicles and **rammed the Monte Carlo** to incapacitate the occupants. (FBI-2)
5. **Hanlon** (Car A) swung his unit abreast of the suspect vehicle and **rammed it** to stop it.
   (FBI-2)
6. Resulting repeated ram/counter-ram causes the loss of control of the FBI vehicle, and its
   collision with a **retaining wall on the west side of 82nd Avenue**. (FBI-2)

### Phase 3 — The U-turn
7. The subjects attempt to evade by negotiating a **high-speed U-turn**, heading back north on
   82nd Avenue. (FBI-2)
8. Manauzzi, momentarily stopped by the earlier impact, observes the suspect vehicle returning
   in his direction and **rammed it a second time**, terminating the vehicle stop effort. (FBI-2)

### Phase 4 — Impact and final position
9. **FBI-1's account of the final position:** The suspect's vehicle came to rest **facing northbound
   in the parking area of a front yard at 12201 Southwest 82nd Avenue**. It was **wedged between a
   parked civilian vehicle, an FBI vehicle and a tree**, and **flanked by two FBI vehicles**.
   FBI-1 also states that the suspect's vehicle was "pinned between MM-66, a tree and a parked
   automobile **in a yard in front of the residence 12201, 12203 Southwest 82nd Avenue**."
   Two FBI vehicles were parked unoccupied in that residence.
10. **FBI-2's account:** Subject's vehicle came to rest **between the tree and the parked
    automobile directly in front of the subjects**, with **Vehicle C (Manauzzi)** behind it.
    **Vehicle E (McNeill)** turned into the area; **Vehicle D (Grogan/Dove)** made a U-turn and
    parked to the rear of the subject's vehicle. (FBI-2)
11. **MH-1's account:** As the Monte Carlo rocketed north up the street, **Manauzzi rammed it hard
    on the driver's side. The two cars careened up and over the sidewalk and slammed into a
    20-year-old bottlebrush tree. They had traveled maybe 30 yards, locked together.** Matix
    could not open his door because it was wedged against a **shiny black Cutlass parked in the
    driveway**, belonging to resident Cory Sukert. (MH-1)
12. **Additional MH-1 detail:** Platt swerved the Monte Carlo right, **bashing Hanlon's gold
    Chrysler on the left front quarter panel and driver's door**. Both cars rebounded and spun out
    of control. The Chrysler **knocked down a three-foot post, took out a spindly melaleuca tree,
    and slammed into the wall of a Florida Power & Light substation**. The Monte Carlo **went up
    onto the grass in the same direction and uprooted another melaleuca**. Platt yanked the wheel
    into a sharp left turn to complete the U-turn and **hit another thick three-foot post**, which
    split the radiator; green radiator fluid spewed out. The Monte Carlo stopped. Platt tried to
    restart it. Grogan made a U-turn ~30 yards down the road; Manauzzi did the same in the
    driveway of **HOW** (a residence, referred to by its occupants' initials). (MH-1)
13. **Impact damage:** FBI-1 notes that the subjects' vehicle **impacted once again into the
    driver's side**, pinning it between the parked car, tree and Manauzzi's vehicle. FBI-1 also
    records that **laboratory paint examinations show FBI vehicles also impacted with each other**
    during the attempted stop. (FBI-1)

### Phase 5 — The gunfight begins (context only; not built in Milestone 1)

> **Replay implementation decision.** The subject seats are **CORROBORATED** by external Sources A-C, but are not SOURCED from a locally transcribed FBI seat passage. Platt fires the Mini-14 across Matix through the driver-side window (**CORROBORATED**); his exit through the passenger-side window is **CORROBORATED** by the single secondary account in Source D. The LMGFL eyewitness reporting and Officer.com account do not specify his exit side. The selected traversal—from that window directly onto the adjacent Cutlass roof, then across its hood—is **MODELED**. The old driver-side exit remains a **MODELED** alternative, not a competing sourced account. At T:180 this replay authors Matix entering the Buick before Platt; the order is **MODELED** and **DISPUTED** by Sources A and B. Interior detailing, exact body motion, second-level timing, and movement waypoints are reconstruction choices, not witnessed measurements.
- FBI-1: "As the vehicles came to a halt, SA Manauzzi's vehicle was directly alongside the
  subjects' vehicle. SA Manauzzi was immediately taken under fire." The subjects fired from
  within the vehicle before agents could fully exit. (FBI-1, FBI-2)
- Anderson's forensic chronology reconstructs Platt firing 13 Mini-14 rounds from the
  vehicle toward Manauzzi, McNeill's approaching car, McNeill, and Mireles before leaving.
  This is a secondary shot-level reconstruction, not the FBI's casing count. The tactical
  branch models the opening sequence before the disputed window exit.
- Manauzzi's revolver, resting beside him on the seat, was knocked to the floor during the
  crash. He exited unarmed and took cover behind a wall on the west side of 82nd Avenue. (FBI-1)
- Hanlon's revolver likewise went to the floor during the impact; he fought with a five-shot
  snub-nosed revolver from an ankle holster. (FBI-1)
- Hanlon and Mireles exited their vehicle (which had struck the wall) and crossed the street
  to assist. (FBI-1)
- MH-1's actual wording is: **“Matix could not open his door because it was wedged against a shiny black Cutlass parked in the driveway, belonging to resident Cory Sukert.”** The quoted phrase “his door” does not identify it as the driver's door. LMGFL's Mireles account says Platt was behind “the driver's side door, which was pinned in.” In this blockout, the subject driver edge is `9.6 - 1.90 / 2 = 8.65`, adjacent to Manauzzi's east edge `7.65 + 1.90 / 2 = 8.60`; the subject passenger edge is `9.6 + 1.90 / 2 = 10.55`, adjacent to the Cutlass west edge `11.55 - 1.90 / 2 = 10.60`. The coordinate-based inference therefore places the pinned driver door beside Manauzzi, while the Cutlass adjoins the passenger side; this inference is not part of MH-1's quotation.

---

## Where the Sources Disagree

| Point | FBI-1 / FBI-2 | Miami Herald (MH-1) | Status |
|-------|----------------|----------------------|--------|
| **Time of car stop** | ≈9:32 a.m. | ≈9:19 a.m. | **DISPUTED.** ~13-minute gap between official account and newspaper account. |
| **What stops the subject car** | Manauzzi rammed first, Hanlon rammed, then Manauzzi rammed again after the U-turn | Hanlon pulled alongside, Platt swerved into Hanlon, then Manauzzi rammed the driver's side | **Partially compatible.** Both accounts have Manauzzi's second ram as decisive and both have Hanlon involved, but they differ on the initiating contact. FBI-2 places Manauzzi's first ram *before* Hanlon's. |
| **Identity of the tree struck** | "a tree" | 20-year-old bottlebrush tree | MH-1 is more specific. Consistent. |
| **Where the Monte Carlo came to rest** | "in the parking area of a front yard" / "in a yard in front of the residence 12201, 12203 SW 82nd Avenue" | over the sidewalk, locked together with Manauzzi's car, against the Cutlass in the driveway | Broadly compatible: a residential front yard/driveway with a parked civilian car and a tree. **Exact geometry differs.** |
| **Manauzzi's vehicle at rest** | FBI-2: behind the subject vehicle; FBI-1: "directly alongside" | "locked together" against the tree | Compatible. |
| **Hanlon/Mireles vehicle impact** | "came to rest against a wall on the west side of 82nd Avenue" | "slammed into the wall of a Florida Power & Light substation" | Compatible; MH-1 identifies the wall's owner. |
| **Mini-14 carrier** | Platt (FBI-1, FBI-2) | Agents at the scene identified Matix; MH-1 notes the ID was in doubt | **DISPUTED.** Follow the FBI ballistics, retain both accounts. |
| **Total rounds fired** | FBI-1: "approximately 145" in the summary, "minimum of 131 and as many as 140-145" in the narrative, ~131 identifiable. FBI-2: "approximately 143" | not addressed | FBI-1 itself is internally inconsistent. Out of scope for Milestone 1. |
| **Grogan/Dove vehicle position at rest** | FBI-2: parked to the rear of the subject vehicle, after making a U-turn | Photo caption: put in behind Manauzzi's car | Compatible. |

---

## What This Means for the Simulation

### Spatial model
- Coordinate system: **X = east, Z = south** (Godot's default: -Z is north/forward, +Z is south).
  The road runs north-south along 82nd Avenue, so the road is a strip along the **Z axis**.
  The subject vehicle travels **southbound** at the stop, then performs a **U-turn** to northbound.
- The subject car ends **facing northbound** (FBI-1 is explicit on this), wedged in a residential
  front-yard/driveway at 12201 Southwest 82nd Avenue, against a **tree** and a **parked
  civilian car**, with **Manauzzi's FBI car** in contact and **two other FBI cars flanking**.
- The narrative does not explicitly state which cardinal side contains that front yard. The
  current blockout places it east of the avenue; this is an editable inference from the reported
  west-side wall and Hanlon/Mireles crossing the street, not a confirmed site measurement.
- The Hanlon/Mireles FBI car comes to rest against a **wall on the west side** of 82nd Avenue,
  slightly south of the subject vehicle.
- Grogan/Dove's car is **behind (south of)** the subject vehicle after a U-turn.
- Risner/Orrantia's car arrives and stages on the west side, north-west of the scene.

These are the **only** spatial facts with reasonable support. Exact distances, driveway depth,
and the front yard's cardinal side remain estimates or inferences. The working coordinates,
nominal units, and layout dimensions are listed in `docs/SCENE_COORDINATES.md`.

### Animation structure (Milestone 1)
Deterministic, keyframed, no physics. The playback uses the **MH-1 ordering** for the initial
contacts; it is an account-dependent variant, not a claim that the historical order is settled.
The times below are animation times, not source-reported elapsed times:
1. **Approach (0.0–2.6 s)** — four vehicles travel south on 82nd Avenue (MH-1 gives ~35 mph).
2. **Car stop ordered (2.6–4.2 s)** — Grogan orders the stop; the subject car swerves right
   and leaves the pavement.
3. **Initial collision (4.2–4.8 s)** — the subject car clips Hanlon's unit as it moves alongside
   (MH-1). The FBI-2 narrative instead places a Manauzzi ram before Hanlon's contact.
4. **U-turn (4.8–7.6 s)** — the subject car turns to head northbound.
5. **Second ram (7.6–8.8 s)** — Manauzzi rams the northbound subject car (FBI-1, FBI-2, MH-1).
6. **Impact (8.8–12.2 s)** — the pair cross the sidewalk into the yard and the vehicles reach
   their final arrangement; Hanlon's unit slides to the wall.
7. **Settled (12.2 s onward)** — vehicles hold their final positions.

### Labeling requirements
- The HUD must state that the scene is a **blockout reconstruction** and that spatial layout is
  **estimated from written sources**, not from the official Exhibit A diagram.
- The time shown must be marked **account-dependent** or omitted.
- The simulation must not present the disputed Mini-14 attribution as settled (not directly
  relevant to Milestone 1, but the same labeling discipline applies).
- The camera is a **visualization choice**. There was no camera in the actual event.

### Explicitly not modeled in Milestone 1
Radiator fluid, post/bollard impacts, tree species, vehicle paint, glass breakage, injuries,
the gunfight, and the 143-145 round count. These belong to later milestones.
