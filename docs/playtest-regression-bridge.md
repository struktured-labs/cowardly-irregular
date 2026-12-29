# Playtest to GUT regression bridge

Convert a cowir-player run into a small fixture and a 16-line GUT test:

```sh
python3 tools/playtest_to_gut.py /path/to/run --list
python3 tools/playtest_to_gut.py /path/to/run --adapter dungeon --name ice_slide
tools/run_tests.sh playtest_ice_slide_regression
python3 tools/playtest_to_gut_selftest.py
```

Use a sandbox under `res://tmp/` for save replays. The helper requires an empty slot 91.
Run Godot with the usual sandbox and resource limits. The input can be a run directory,
`run.json`, current `telemetry/events.jsonl`, legacy `telemetry.jsonl`, or a structured
finding JSON. Use `--trace` to name a separate telemetry file, and repeat `--case` to
select individual cases shown by `--list`. Several runs can feed one generated test.
Existing output is not overwritten unless `--force` is given.

## Supported replays

- `dungeon`: replays recorded ice slides in DragonCave dungeons through real input.
  A slide that changes floors must arrive at the destination floor's authored entrance,
  even if the recording captured a different position.
- `save`: reconstructs a recorded dungeon checkpoint, writes and reads a real save,
  and checks the map, floor, position, puzzle switches, gold, and party.

`--list` also reports findings and anomalies such as crashes, stuck movement, watchdogs,
and failed reloads. Free-text findings are not automatically turned into tests.

## Adding an explicit replay

Attach a `replay` object (or a list) to a finding in `run.json` `bugs`, or put it in a
standalone JSON file with an `id`. The object uses the same format as a case in
`test/fixtures/playtest/`:

```json
{
  "id": "example-finding",
  "replay": {
    "adapter": "dungeon",
    "start": {"map": "ice_dragon_cave", "floor": 3, "tile": [13, 9], "switches": {}},
    "steps": [
      {"action": "ui_right", "expect": {"floor": 3, "tile": [17, 9], "can_move": true}}
    ]
  }
}
```

Only allowlisted fields are copied into fixtures; local paths, commands, and raw saves
are omitted. Add another adapter to the converter and
`test/unit/helpers/playtest_trace_helper.gd` to support a new gameplay flow.
