# Historical Opening Positions

This note records the source basis for the first-person spawn slice added after the
Milestone 1 crash cinematic. It uses the SOURCED, CORROBORATED, MODELED, and DISPUTED
tiers defined in `docs/RESEARCH_provenance_addendum.md`; world coordinates remain MODELED
unless a source gives a measured location.

## Two opening phases

### Pursuit and car-stop start

The pursuit opening is the assignment of each participant to a vehicle and seat. These
assignments are already represented by `CrashRoster` and `CrashLayout`:

| Participant | Vehicle | Seat | Confidence / basis |
|---|---|---|---|
| Michael Platt | Subject Monte Carlo | Front passenger | CORROBORATED by external Sources A-C; see `docs/RESEARCH_provenance_addendum.md` |
| William Matix | Subject Monte Carlo | Driver | CORROBORATED by external Sources A-B; see `docs/RESEARCH_provenance_addendum.md` |
| Benjamin Grogan | Grogan/Dove Buick | Driver | SOURCED; FBI-1/FBI-2 |
| Jerry Dove | Grogan/Dove Buick | Front passenger | MODELED seat anchor; the local primary passages do not specify his seat |
| John Hanlon | Hanlon/Mireles Chrysler | Driver | SOURCED; FBI-1/FBI-2 |
| Edmundo Mireles | Hanlon/Mireles Chrysler | Front passenger | MODELED seat anchor; the local primary passages do not specify his seat |
| Richard Manauzzi | Manauzzi Buick | Driver | SOURCED; FBI-1/FBI-2 |
| Gordon McNeill | McNeill Buick | Driver | SOURCED; FBI-1 records McNeill arriving alone |
| Gilbert Orrantia | Risner/Orrantia Buick | Driver | SOURCED; FBI-1 records Orrantia in the driver's seat |
| Ronald Risner | Risner/Orrantia Buick | Front passenger | MODELED seat anchor; the local primary passages do not specify his seat |

### Gunfight opening

The FBI narrative describes the first exchange of fire as the vehicles stopped. The
gunfight-opening phase therefore uses the settled vehicle arrangement and documented
on-foot movements:

| Participant | Opening position | Confidence / basis |
|---|---|---|
| Michael Platt | Front passenger of the subject vehicle | CORROBORATED by external Sources A-C; exact role still distinct from locally transcribed FBI passages |
| William Matix | Driver of the subject vehicle | CORROBORATED by external Sources A-B; exact role still distinct from locally transcribed FBI passages |
| Benjamin Grogan | Driver's side of the Grogan/Dove vehicle | SOURCED; FBI-1/FBI-2. Spawn coordinate MODELED. |
| Jerry Dove | Passenger side of the Grogan/Dove vehicle | MODELED seat anchor; vehicle pairing is sourced, exact seat geometry is not |
| Richard Manauzzi | Exiting beside his vehicle, then moving toward the west-side wall after being struck | SOURCED movement; world coordinate MODELED |
| John Hanlon | Crossing from the west-side wall toward the scene with his backup revolver | SOURCED movement; world coordinate MODELED |
| Edmundo Mireles | Crossing from the west-side wall toward the scene with the Remington 870 | SOURCED movement; world coordinate MODELED |
| Gordon McNeill | On foot, firing across the hood of Manauzzi's vehicle | SOURCED action; world coordinate MODELED |
| Gilbert Orrantia | Driver's seat of the Risner/Orrantia vehicle, firing across the street | SOURCED; FBI-1/FBI-2. Spawn coordinate MODELED. |
| Ronald Risner | In the Risner/Orrantia vehicle, using it as cover | Vehicle is SOURCED; exact passenger seat anchor is MODELED |

## Estimated coordinates

The project coordinate system is `X = east`, `Z = south`, with `-Z = north`. The current
on-foot grayout estimates are:

| Participant | Position | Facing | Basis |
|---|---|---|---|
| Richard Manauzzi | `(6.35, 0, -22.1)` | West, `90°` | Beside the driver's side of Manauzzi's vehicle, moving toward the wall |
| John Hanlon | `(-6.70, 0, -11.8)` | East, `-90°` | Crossing from the west-side wall area toward the subject vehicle |
| Edmundo Mireles | `(-7.35, 0, -13.0)` | East, `-90°` | Crossing from the west-side wall area toward McNeill's vehicle |
| Gordon McNeill | `(7.20, 0, -24.90)` | East, `-90°` | Just beyond Manauzzi's vehicle hood, facing the subject vehicle |

These values are not surveyed coordinates. They are scenario-layout estimates used to make
the documented relationships legible in 3D. The HUD continues to state that the overall
layout is a blockout reconstruction rather than a photographic or exhibit-derived survey.
See `docs/SCENE_COORDINATES.md` for the origin, nominal scale, principal dimensions, and
uncertainty notes for the shared scene layout.

## Weapon records

The implementation reuses the existing `Ruger Mini-14`, `Smith & Wesson Model 459`, and
`Remington 870` resources. It adds only weapons named in the FBI narrative or the
documented 1986 equipment list:

- William Matix: Smith & Wesson Model 3000, 12-gauge shotgun.
- Richard Manauzzi: Smith & Wesson .38 Special service revolver; model not established.
- John Hanlon: Smith & Wesson Model 36 .38 Special backup revolver.
- Edmundo Mireles: Remington 870 and Smith & Wesson Model 686 backup revolver.
- Gordon McNeill: Smith & Wesson Model 19 .357 Magnum revolver.
- Gilbert Orrantia: Smith & Wesson .357 Magnum service revolver; model not established.
- Ronald Risner: Smith & Wesson Model 459 and Model 60 backup revolver.
- Michael Platt: Ruger Mini-14 and Model 586 backup revolver.

The Mini-14 attribution remains disputed. FBI ballistics identify Platt; the Miami Herald
reported that agents at the scene identified Matix. The implementation follows the FBI
attribution for the starting weapon while preserving the dispute in the source notes.

## Sources

- **FBI-1** — FBI, *Shooting Incident, 4/11/86 Miami, FL*, Report of Inspector, June 5,
  1986. BUFile 62-121996. FBI Vault, Part 1 of 4.
  <https://vault.fbi.gov/FBI%20Miami%20Shooting%204-11-86%20/Miami%20Shooting%204-11-86%20Part%2001/view>
- **FBI-2** — FBI, *William Russell Matix, et al.*, Part 08 (case synopsis and exhibits).
- **MH-1** — *The Miami Herald*, April 20, 1986, The FBI Shoot-Out: A Reconstruction.
  <https://archive.org/stream/MiamiShootingIncident/shooting1c_djvu.txt>
- **MH-2** — *The Miami Herald*, April 12, 1986, Worst shootings in Miami, Florida.
  <https://www.miamiherald.com/news/local/crime/article247748275.html>
  <https://www.fbi.gov/news/stories/fatal-firefight-in-miami>
- **OCR transcript** — Internet Archive copy of the FBI incident report.
  <https://archive.org/stream/MiamiShootingIncident/shooting1a_djvu.txt>
