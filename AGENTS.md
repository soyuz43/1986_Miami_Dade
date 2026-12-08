# Project Engineering Instructions

## Godot Version

- Use Godot 4.7.2 only. Do not open or test this project with Godot 4.1.3 or any other engine version.
- Editor executable: `E:\Video_Games\Godot_4.7.2\Godot_v4.7.2-stable_win64.exe`
- Console executable: `E:\Video_Games\Godot_4.7.2\Godot_v4.7.2-stable_win64_console.exe`
- Project root: `C:\Users\thisi\workspace\personal\Godot_Projects\Miami_1986_Sim\new-game-project`
- Run the project from the project root with `E:\Video_Games\Godot_4.7.2\Godot_v4.7.2-stable_win64.exe --path .`.

## Verification

Use the console executable for automated checks. Run all applicable headless verifiers before finalizing changes:

There are **17 required verifiers**. Every one of them must exit 0 before a change
is finalized. They are listed below and in the per-verifier sections that follow.

```powershell
$godot = 'E:\Video_Games\Godot_4.7.2\Godot_v4.7.2-stable_win64_console.exe'
& $godot --headless --path . res://scenes/title_menu_verifier.tscn
& $godot --headless --path . --script res://scripts/crash/crash_verifier.gd
& $godot --headless --path . res://scenes/historical_spawn_verifier.tscn
& $godot --headless --path . res://scenes/simulation_clock_verifier.tscn
& $godot --headless --path . res://scenes/historical_timeline_verifier.tscn
& $godot --headless --path . res://scenes/tactical_mission_verifier.tscn
& $godot --headless --path . res://scenes/debrief_screen_verifier.tscn
& $godot --headless --path . --script res://scripts/core/citation_verifier.gd
& $godot --headless --path . res://scenes/manauzzi_impact_checks.tscn
& $godot --headless --path . res://scenes/glazing_band_checks.tscn
& $godot --headless --path . res://scenes/authored_manauzzi_wound_checks.tscn
& $godot --headless --path . res://scenes/manauzzi_vertical_slice_verifier.tscn
```

The seated egress verifier is also required. It asserts that the pinned driver
door is refused, that Matix egresses through occupancy-validated steps without
clipping and reaches `ESCAPE_POSITION`, that Platt's authored flow is unchanged,
that walking out of a seat remains impossible, and that removing the egress
transition makes Matix unable to escape. It builds the real crash blockout and
spawn layout, so it MUST run as its own process for the same reason as the
authored Manauzzi wound verifier. It is a scene, not a script:

```powershell
& $godot --headless --path . res://scenes/seated_egress_verifier.tscn
```

The projectile ballistics verifier is also required. It asserts the time-of-flight
exterior ballistics slice: that flight takes positive time and is consistent with
muzzle velocity, that gravity drop stays within per-class CQB bounds, that drag
reduces delivered damage monotonically with range, that barrier loss dominates
open-air loss at the same short range, that two identical shots are byte-identical,
that firing 200 shots does not grow the scene tree, and that an expired round is a
miss while a zero-damage hit is still a hit. It is a scene, not a script:

```powershell
& $godot --headless --path . res://scenes/projectile_ballistics_verifier.tscn
```

The animation layer verifier is also required. It asserts the NO-SIMULATION-EFFECT
proof (the seeded idle scenario run with the animation layer enabled and disabled must
produce byte-identical actor states, health, beat log and outcome), that two seeded runs
are byte-identical, that removing any one layer leaves every other layer's contribution
unchanged, that every posture transition is non-instantaneous, that feet contact the
ground within 0.035 m, that `motor_degradation` drives visible asymmetry without
touching simulation values, that the death fall responds to impulse direction, and that
Mireles's documented back-crawl is reachable from the crawl movement style. It is a
scene, not a script, and it needs its own process because it builds and frees real
character visuals:

```powershell
& $godot --headless --path . res://scenes/animation_layer_verifier.tscn
```

The citation verifier is a required guard, not an optional extra. It asserts that every
citation added or corrected in a pass was actually retrieved, and that the quoted passage
appears in the retrieved text. It fails if its evidence store under `verification/citations/`
is missing, which is intended: the retrieved sources are local and gitignored, so they must be
re-retrieved before the claims can be checked. It is a script, not a scene.

The first-person presence verifier is also required. It asserts the NO-SIMULATION-EFFECT
proof (the seeded idle scenario run with first-person presence enabled and disabled must
produce byte-identical actor states, health, beat log and outcome), that two seeded runs
are byte-identical, that the selected actor's third-person body is hidden in first person
while its collision capsule survives and third-person replay restores the body, that the
viewmodel's collision mask and layer are 0 and it never blocks a ray, that the visual
recoil kick is recoverable, clamped and scaled per weapon class, that firing with recoil
enabled produces the same shot ray and impact as with recoil disabled, and that Manauzzi
presents as explicitly empty-handed with unchanged fire-denied feedback. It is a scene,
not a script, and it needs its own process because it builds and frees the real crash
blockout:

```powershell
& $godot --headless --path . res://scenes/first_person_presence_verifier.tscn
```

The Manauzzi impact verifier is also required. It asserts that the cover-impact feedback
slice stays presentation-only, that its distance gates behave, that its material cue
selection matches what the scene actually emits, and that the checks themselves can
fail. It is a scene, not a script.

The glazing band verifier is also required. It asserts that the vehicle's per-shape
barrier metadata resolves per struck shape, that birdshot penetrates the glazing band
and is blocked by the steel band, that the Manauzzi shot's post-barrier damage is
non-zero, barrier-reduced and non-lethal, and that its own assertions can fail. It is a
scene, not a script.

The authored Manauzzi wound verifier is also required. It asserts that Manauzzi's
documented WOUNDED state is supplied by the authored timeline record rather than by a
damage threshold. It is a scene, not a script. It MUST run as its own process: freed
crash scenes contaminate later tests in the same process, so it cannot be folded into a
multi-scene verifier. See gap 9 in `docs/KNOWN_FIDELITY_GAPS.md`.

The playback rate verifier is also required. It asserts that 1x is the only default
playback rate: that the director's `DEFAULT_TIMELINE_SPEED` is 1.0, that a director
started the way production starts it (with the rate argument omitted) carries 1.0, that
the historical replay's `playback_speed` default and reset are 1.0, and that historical
elapsed equals real elapsed within a stated tolerance over a driven run. It also asserts
player/world parity -- that over one real interval an NPC on the director clock covers
ground at its authored walking speed -- that the derived run timeout exceeds the
timeline endpoint, that a normal idle run finalizes at the endpoint strictly before the
timeout, and that a divergent post-record run still terminates within the derived bound.
Every property carries a NON-VACUITY control that re-runs the same assertion with 6x
restored and requires it to fail. It is a scene, not a script, and it needs its own
process because it builds and frees real actors and a real tactical showcase:

```powershell
& $godot --headless --path . res://scenes/playback_rate_verifier.tscn
```

The Manauzzi vertical slice verifier is also required. It asserts that the slice is
playable end to end: that Manauzzi selected through `TacticalShowcase.start()` begins
unarmed with firing denied and no weapon pickup, that the documented authored wound is
applied at its documented time from the authored timeline record, that a
collision-validated route driven through `FirstPersonController.move_actor` reaches the
west-wall cover zone and finalizes `SUCCEEDED`, that the debrief receives the report and
compares the player's outcome against the sourced survival, that no Platt-flow label is
presented for this role, that the duck prompt is presentation only and never forces
input, that another role's seeded idle payload is untouched, and that two identical
driven runs are byte-identical. Every behavioural guard carries a NON-VACUITY control
that removes the thing being guarded and requires the same predicate to fail. It is a
scene, not a script, and it needs its own process because it builds and frees the real
crash blockout and spawn layout, and because it measures the authored wound on an
uncontaminated physics space:

```powershell
& $godot --headless --path . res://scenes/manauzzi_vertical_slice_verifier.tscn
```

For verification, capture output under the gitignored `verification/` directory,
for example `... | Tee-Object -FilePath verification/<name>.log`. Keep ad hoc local
scratch runs in the gitignored `logs/` directory. Do not add verification logs to commits.

## Applying Patches

Use `apply_patch` for repository edits. In this Windows PowerShell environment, the `apply_patch.bat` shim can corrupt multiline patch arguments. Invoke the underlying patch runner directly:

```powershell
$runner = 'C:\Users\thisi\.local\opt\codex-minustenshi\windows-x86_64-61e5-7681999d2\bin\codex.exe'
$patch = @'
*** Begin Patch
*** Update File: path/to/file.gd
@@
-old line
+new line
*** End Patch
'@
& $runner --codex-run-as-apply-patch $patch
```

- Keep patch text UTF-8 and pass it as one argument.
- Do not pipe the patch through PowerShell; the runner expects the patch as a command-line argument.
- Do not use `applypatch` or `apply-patch`.
- Review `git diff` and run `git diff --check` after patching.

## Verifier output handling
- Never hand-transcribe, reconstruct, or paraphrase terminal output in a report.
- Tee every verifier run to a file under gitignored `verification/`; do not commit those logs.
  Ad hoc local scratch logs belong in gitignored `logs/`.
- Report by citing the log path, or paste verbatim from the captured file.
- If excerpting, label it as an excerpt and cite the full log path.
- If a log line cannot be reproduced from a captured file, do not include it.

## Verifier output handling

**The exit code is authoritative.** A verifier passes if and only if its process exits 0.
Log text is corroboration, not the verdict. If the exit code and the log text disagree, stop
and investigate — do not silently pick one.

**Run each verifier as its own invocation.** Never chain them into one aggregate command. A
single nonzero from a chain cannot be attributed to a specific verifier, and a malformed chain
can produce a nonzero that no verifier generated.

**Refresh the global class cache after adding a `class_name` script.** A new
`class_name` is not visible to `--headless` runs until Godot regenerates
`.godot/global_script_class_cache.cfg`, so a verifier that references the new type fails
with `Parse Error: Could not find type "X" in the current scope`. Run this first:

```powershell
& $godot --headless --path . --import
```

**A parse error HANGS rather than exits.** When a script fails to parse, Godot never loads
it, so the scene's `_ready`/`call_deferred("_run")` never runs and `get_tree().quit()` is
never called. The process sits idle until your timeout instead of failing fast, and it can
leave `Godot_v4.7.2-stable_win64*` processes behind. Do not read a hang as "slow" or as a
pass. If a verifier times out, read its log for `SCRIPT ERROR` / `Parse Error` before
anything else, and kill the strays:

```powershell
Get-Process -Name 'Godot*' -ErrorAction SilentlyContinue | Stop-Process -Force
```

**Capture both streams and the exit code.** Godot writes `print()` to stdout, and `printerr()`,
parse errors, and engine errors to stderr. Redirecting or teeing without `2>&1` silently
discards every failure message.

Git Bash (MINGW64) — preferred; no pipeline, so `$?` is Godot's exit code:

```bash
godot="E:/Video_Games/Godot_4.7.2/Godot_v4.7.2-stable_win64_console.exe"
mkdir -p verification
"$godot" --headless --path . res://scenes/<name>_verifier.tscn > verification/<name>.log 2>&1
echo "<name> EXIT=$?"
```

The crash verifier is a script, not a scene:

```bash
"$godot" --headless --path . --script res://scripts/crash/crash_verifier.gd > verification/crash.log 2>&1
echo "crash EXIT=$?"
```

The citation verifier is also a script, and is required:

```bash
"$godot" --headless --path . --script res://scripts/core/citation_verifier.gd > verification/citation.log 2>&1
echo "citation EXIT=$?"
```

The Manauzzi impact verifier is a scene, and is required:

```bash
"$godot" --headless --path . res://scenes/manauzzi_impact_checks.tscn > verification/manauzzi_impact.log 2>&1
echo "manauzzi_impact EXIT=$?"
```

The glazing band verifier is a scene, and is required:

```bash
"$godot" --headless --path . res://scenes/glazing_band_checks.tscn > verification/glazing_band_checks.log 2>&1
echo "glazing_band_checks EXIT=$?"
```

The authored Manauzzi wound verifier is a scene, and is required. Run it as its own
process; it must not share a process with any other scene-based verifier:

```bash
"$godot" --headless --path . res://scenes/authored_manauzzi_wound_checks.tscn > verification/authored_manauzzi_wound_checks.log 2>&1
echo "authored_manauzzi_wound_checks EXIT=$?"
```

The projectile ballistics verifier is required, and is a scene:

```bash
"$godot" --headless --path . res://scenes/projectile_ballistics_verifier.tscn > verification/projectile_ballistics.log 2>&1
echo "projectile_ballistics EXIT=$?"
```

The animation layer verifier is required, and is a scene. It needs its own process
because it builds and frees real character visuals:

```bash
"$godot" --headless --path . res://scenes/animation_layer_verifier.tscn > verification/animation_layer.log 2>&1
echo "animation_layer EXIT=$?"
```

The first-person presence verifier is required, and is a scene. It needs its own process
because it builds and frees the real crash blockout:

```bash
"$godot" --headless --path . res://scenes/first_person_presence_verifier.tscn > verification/first_person_presence.log 2>&1
echo "first_person_presence EXIT=$?"
```

The playback rate verifier is required, and is a scene. It needs its own process
because it builds and frees real actors and a real tactical showcase:

```bash
"$godot" --headless --path . res://scenes/playback_rate_verifier.tscn > verification/playback_rate.log 2>&1
echo "playback_rate EXIT=$?"
```

The Manauzzi vertical slice verifier is required, and is a scene. It needs its own
process because it builds and frees the real crash blockout and spawn layout:

```bash
"$godot" --headless --path . res://scenes/manauzzi_vertical_slice_verifier.tscn > verification/manauzzi_vertical_slice.log 2>&1
echo "manauzzi_vertical_slice EXIT=$?"
```

If you need live output, use a pipe and read `PIPESTATUS`, not `$?` — after a pipeline `$?` is
`tee`'s status, not Godot's:

```bash
"$godot" --headless --path . res://scenes/<name>_verifier.tscn 2>&1 | tee verification/<name>.log
echo "<name> EXIT=${PIPESTATUS[0]}"
```

PowerShell — `$LASTEXITCODE` survives a pipe to `Tee-Object`, because cmdlets do not set it:

```powershell
New-Item -ItemType Directory -Force verification | Out-Null
$godot = 'E:\Video_Games\Godot_4.7.2\Godot_v4.7.2-stable_win64_console.exe'
& $godot --headless --path . res://scenes/<name>_verifier.tscn 2>&1 |
  Tee-Object -FilePath verification/<name>.log
"<name> EXIT=$LASTEXITCODE"
```

Match the shell you are actually in. `$var = ...` and `& $exe` are PowerShell; Bash uses
`var=...` and `"$exe"`. Mixing them yields syntax errors, not test results.

**Every verifier must print an explicit PASS marker on success.** Silence is not evidence of
success. A verifier that prints only on failure makes an empty log ambiguous.

**A log containing only the engine banner is a failed capture or a missing PASS marker.**
Investigate it. Never record it as a pass.

**Provenance.** Never hand-transcribe, reconstruct, or paraphrase terminal output. Report by
citing the log path, or paste verbatim from the captured file. If excerpting, label it as an
excerpt and cite the full path. If a line cannot be reproduced from a captured file, do not
include it.

**Location.** `verification/` is gitignored; keep verifier logs local and do not commit them.
Ad hoc local scratch runs belong in gitignored `logs/`.
