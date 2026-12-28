# AGENTS.md

A macOS file search app in [Blood](https://github.com/anomalyco/blood) 0.0.25, with a small Objective-C shim. `README.md` covers what it does, the rules and the keys. Update it when behaviour changes.

## Commands

```sh
blood test          # inner loop
blood check         # before finishing, with lint
blood lint          # keep at 0 findings, advice included
./build.sh          # build/findanyfile.app
mac/icon.sh         # only after editing mac/AppIcon.icon; commit what it writes
blood run findanyfile.check.main -- [--in VOLUME] [--paths] "Name Contains report"
```

The last one runs the engine without a window. Use it to compare results and timings with `find`.

## Layout

| File | Holds |
| --- | --- |
| `main.blood` | Window loop: draws the state, carries out its acts, feeds it worker events |
| `model.blood` | App state and every decision, free of I/O |
| `view.blood` | Everything drawn, and which key does what |
| `tree.blood` | Matches as a folder tree, and the rows on show |
| `rules.blood` | Fields, operators, validation; pure |
| `match.blood` | Tests one item against the rules, cheapest first |
| `engine.blood` | Worker jobs and events |
| `walk.blood` | Parallel folder walk, the main technique |
| `scan.blood` | `searchfs(2)` catalog scan, the fallback when folders aren't cached |
| `sys.blood` | macOS calls |
| `mac.blood`, `mac/shim.m` | Trash, Finder, Quick Look, appearance |
| `check.blood` | Command-line entry for the engine |

## Rules that must hold

- Only a real match can be trashed or deleted. Folders shown only to lead to a match never can: `Tree.can_remove` decides, and every path to a removal goes through it.
- Permanent deletion always asks first. Symbolic links are removed, never followed.
- Keys typed in a text field never act on the results.
- The window thread never does slow work. Post a `Job` and handle its `Event`.
- Events carry a generation. Drop those of an older search.
- A walk stays on its volume, doesn't follow links, visits firmlinked folders once, and never downloads iCloud files.
- Never call an incomplete search complete: show skipped volumes, unreadable folders and reached limits.
- A script runs only if the user picked it and started the search. Pass paths as arguments, never through a shell.

## Conventions

- Put logic in `model`, `rules` or `tree`, where tests need no window or disk.
- New foreign functions must be listed in `ffi.symbols` in `package.blood`.
- Tests that need files make their own temporary folder. Never trash or delete anything else.
- Measure before changing worker counts or techniques, alternating runs: caching changes timings more than most code does.
- No personal paths, names or machine details in code, tests or docs. Use `/Users/me`.
