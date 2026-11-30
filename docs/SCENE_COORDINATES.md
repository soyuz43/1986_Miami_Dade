# Crash Scene Coordinate Reference

This document describes the current graybox layout in `scenes/main.tscn`. It is a practical
reference for reviewing positions and later adding tactical line-of-sight tests. It is **not** a
survey or a transcription of FBI Exhibit A.

## Coordinate frame and scale

| Axis/value | Meaning |
|---|---|
| `+X` / `-X` | East / west |
| `-Z` / `+Z` | North / south |
| `+Y` / `-Y` | Up / below the ground plane |
| `X = 0` | Road centerline |
| `Y = 0` | Nominal ground plane for vehicle positions |
| `(0, 0, 0)` | Arbitrary point on the road centerline; it is not a surveyed landmark |
| `1 world unit` | Treated as approximately `1 m` for blockout dimensions only; scale is unverified |

Southwest 82nd Avenue runs along the `Z` axis. The road segment is a staging surface centered
near `Z = -60`; its 300-unit length is for the animation approach and is not a claim about the
measured length of the historical site. Vehicle and prop coordinates are local scene positions.

## Current graybox dimensions

These values are design estimates used to make the written spatial relationships visible. They
are editable and should not be cited as historical measurements.

| Feature | Current value | Source in project | Confidence |
|---|---|---|---|
| Road | 11 m wide; 300 m staging length; centerline `X = 0` | `CrashGeometry.ROAD_WIDTH`, `ROAD_LENGTH`, `ROAD_CENTER_X` | Low; illustrative dimensions |
| Sidewalks | 3.2 m wide; 0.16 m thick | `CrashGeometry.SIDEWALK_WIDTH`, `crash_blockout.gd` | Low; illustrative dimensions |
| Vehicle body | 1.90 m wide × 4.90 m long | `CrashGeometry.VEHICLE_WIDTH`, `VEHICLE_LENGTH` | Approximate vehicle scale |
| Parking apron | Center `(14.0, 0.02, -15.25)`; size `12 × 0.04 × 18.5 m` | `CrashGeometry.APRON_CENTRE`, `APRON_SIZE` | Low; estimated placement and dimensions |
| Driveway | Center `(6.75, 0.03, -7.5)`; size `2.5 × 0.06 × 7 m` | `CrashGeometry.DRIVEWAY_POSITION`, `DRIVEWAY_SIZE` | Low; estimated placement and dimensions |
| Front yard | 16 m deep × 30 m along the road | `CrashGeometry.FRONT_YARD_DEPTH`, `FRONT_YARD_LENGTH` | Low; estimated dimensions |
| Tree trunk | Center `(9.6, 0, -24.85)`; radius `0.30 m` | `CrashGeometry.TREE_POSITION`, `TREE_TRUNK_RADIUS` | Tree reported; exact placement and size estimated |
| Substation wall | Center `(-9.725, 1.1, -10)`; size `0.45 × 2.2 × 14 m` | `CrashGeometry.WALL_POSITION`, `WALL_SIZE` | Wall on west side reported; exact segment and size estimated |

## Current final-position estimates

The following are scene coordinates, not source measurements. The sources support the broad
relationships (the subject car faces north, stops near a tree and parked car, and is contacted by
Manauzzi's vehicle); exact placement is modeled.

| Object | Center `(X, Y, Z)` | Facing / relationship |
|---|---|---|
| Subject Monte Carlo | `(9.6, 0, -22.1)` | Northbound; near tree and parked Cutlass |
| Manauzzi vehicle | `(7.65, 0, -22.1)` | In contact alongside subject vehicle |
| Parked Cutlass | `(11.55, 0, -25)` | Beside the subject vehicle and tree |
| Hanlon/Mireles vehicle | `(-8.55, 0, -11)` | At the west-side wall |
| Grogan/Dove vehicle | `(-4.8, 0, -15)` | Behind/south of the subject vehicle in the selected layout |

See `docs/RESEARCH_crash.md` for the account differences and `docs/RESEARCH_spawns.md` for
participant opening positions and their source confidence.

## Uncertainty register

- **Relative relationships:** reasonably supported by FBI-1, FBI-2, and/or MH-1 as summarized in
  `docs/RESEARCH_crash.md`.
- **Subject-yard side:** the current blockout chooses the east side (`+X`). This is an inference
  from the reported west-side wall and the agents' reported street crossing; the narrative does
  not explicitly name the property's cardinal side. Keep this placement adjustable.
- **Absolute coordinates and dimensions:** estimates throughout. Exhibit A and aerial photographs
  were not transcribed into this project.
- **Tree, wall, driveway, yard, road width, and sidewalk dimensions:** visual blockout choices, not
  measured values.
- **Vehicle and actor movement paths:** deterministic presentation choices informed by written
  accounts; animation times are not measured historical times.

Before treating the scene as spatially validated, transcribe the relevant source diagrams and
photographs, record their scale/orientation and uncertainty, then update `CrashGeometry` and this
table together.

Timeline `MOVE_TO` events may include intermediate waypoints. These deterministic paths make the
graybox movement legible; the sources support the described movements and broad destinations, not
the exact route geometry. Waypoints are illustrative estimates paced by each actor's configured
movement speed. They are not collision-validated or surveyed tracks.

In the tactical branch, non-player participants follow only these movement events; the selected
character remains player-controlled, and timeline combat/state events are not replayed as NPC AI.
