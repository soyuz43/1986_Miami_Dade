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
```

For PR verification, capture verifier output under the tracked `verification/` directory,
for example `... | Tee-Object -FilePath verification/<name>.log`. Keep ad hoc local
scratch runs in the gitignored `logs/` directory.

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
- Tee every verifier run to a file. PR verification logs belong in tracked `verification/`;
  local scratch logs belong in gitignored `logs/`.
- Report by citing the log path, or paste verbatim from the captured file.
- If excerpting, label it as an excerpt and cite the full log path.
- If a log line cannot be reproduced from a captured file, do not include it.
