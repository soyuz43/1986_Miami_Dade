# Project Engineering Instructions

## Godot Version

- Use Godot 4.7.2 only. Do not open or test this project with Godot 4.1.3 or any other engine version.
- Editor executable: `E:\Video_Games\Godot_4.7.2\Godot_v4.7.2-stable_win64.exe`
- Console executable: `E:\Video_Games\Godot_4.7.2\Godot_v4.7.2-stable_win64_console.exe`
- Project root: `C:\Users\thisi\workspace\personal\Godot_Projects\Miami_1986_Sim\new-game-project`
- Run the project from the project root with `E:\Video_Games\Godot_4.7.2\Godot_v4.7.2-stable_win64.exe --path .`.

## Verification

Use the console executable for automated checks. Run all applicable headless verifiers before finalizing changes:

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
```

The citation verifier is a required guard, not an optional extra. It asserts that every
citation added or corrected in a pass was actually retrieved, and that the quoted passage
appears in the retrieved text. It fails if its evidence store under `verification/citations/`
is missing, which is intended: the retrieved sources are local and gitignored, so they must be
re-retrieved before the claims can be checked. It is a script, not a scene.

The Manauzzi impact verifier is also required. It asserts that the cover-impact feedback
slice stays presentation-only, that its distance gates behave, that its material cue
selection matches what the scene actually emits, and that the checks themselves can
fail. It is a scene, not a script.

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
