# Final Beat Zero-Hit: Geometry Occlusion

## Finding

The uncalibrated historical run records six final rounds and zero landed. The
direct geometry probe records Platt and Matix at the same position inside the
modeled Buick, then reports both targets blocked by `grogan_dove_car` at all
three tested aim heights. This is direct evidence of vehicle-geometry
occlusion in the graybox setup; it is not evidence that dispersion caused the
zero-hit result.

The saved `scratch_measure` probe source is absent, so its internal
implementation cannot be independently reconstructed. Its transcript records
the current-anchor aim fractions, target ids, hit/blocked flags, blocker, and
impact point. The separate cone sweep was run on top of the calibrated setup
(which also changes placement and vehicle-shell exclusions), so it is not a
dispersion-only control. These are recovered logs; no probe or sweep was run
while writing this note.

## Verbatim log evidence

From `logs/scratch_trace.log:36`:

```text
TRACE: BEAT phase_4_final_rounds | MODELED FIRE | Edmundo Mireles Jr. Fired 6 modeled round(s); 0 landed. Modeled representation of Mireles's documented six final revolver rounds; hit outcomes remain simulated.
```

From `logs/scratch_measure.log:16-27`:

```text
MEAS: mireles pos=(-6.19, 0.0, -17.5) eye=1.62 hp=100.0
MEAS: platt pos=(-4.8, 0.0, -15.0) bodyh=0.86 posture=0
MEAS: matix pos=(-4.8, 0.0, -15.0) bodyh=0.86 posture=0
MEAS: buick pos=(-4.8, 0.0, -15.0) rot=3.1416
MEAS: buick shape LowerBodyCollision box=(1.9, 0.72, 4.9) pos=(0.0, 0.46, 0.0)
MEAS: buick shape CabinCollision box=(1.653, 0.62, 1.96) pos=(0.0, 1.28, 0.0)
MEAS: [current anchor] aim=0.30 target=michael_platt hit=false blocked=true reason=[Blocked by grogan_dove_car.] impact=(-5.373554, 0.82, -16.03157)
MEAS: [current anchor] aim=0.30 target=william_matix hit=false blocked=true reason=[Blocked by grogan_dove_car.] impact=(-5.373554, 0.82, -16.03157)
MEAS: [current anchor] aim=0.50 target=michael_platt hit=false blocked=true reason=[Blocked by grogan_dove_car.] impact=(-5.255546, 0.82, -15.81933)
MEAS: [current anchor] aim=0.50 target=william_matix hit=false blocked=true reason=[Blocked by grogan_dove_car.] impact=(-5.255546, 0.82, -15.81933)
MEAS: [current anchor] aim=0.62 target=michael_platt hit=false blocked=true reason=[Blocked by grogan_dove_car.] impact=(-5.166813, 0.82, -15.65973)
MEAS: [current anchor] aim=0.62 target=william_matix hit=false blocked=true reason=[Blocked by grogan_dove_car.] impact=(-5.166813, 0.82, -15.65973)
```

The later calibrated run records six landed, while the prior cone probe records
six landed from 1.5 through 8 degrees and five at 12 degrees. These secondary
results show the calibrated scene can resolve hits across those tested cones;
they do not isolate dispersion from the simultaneous geometry changes.

From `logs/scratch_run.log:48`:

```text
RUN: BEAT phase_4_final_rounds | MODELED FIRE | Edmundo Mireles Jr. Fired 6 modeled round(s); 6 landed. Modeled representation of Mireles's documented six final revolver rounds; hit outcomes remain simulated.
```

From `logs/scratch_cone.log:24`, `logs/scratch_cone.log:127`, and `logs/scratch_cone.log:146`:

```text
CONE: cone=1.5 -> platt=DEAD hp=0 matix=DEAD hp=0 landed=6 objective=SUCCEEDED
CONE: cone=8.0 -> platt=DEAD hp=30 matix=DEAD hp=30 landed=6 objective=SUCCEEDED
CONE: cone=12.0 -> platt=DEAD hp=30 matix=DEAD hp=30 landed=5 objective=SUCCEEDED
```
