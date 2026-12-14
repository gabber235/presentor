# presentor_cli

The `presentor` command of [Presentor](https://github.com/gabber235/presentor): make a talks folder, then run, check, build and upgrade its talks.

```sh
dart pub global activate presentor_cli
presentor create ~/Talks --talk my_talk
cd ~/Talks
presentor run my_talk
```

| Command | What it does |
| --- | --- |
| `create` | Makes a talks folder: a launcher app, a first talk, skills for coding agents |
| `run`, `build` | Runs or builds the launcher, or one talk |
| `talks`, `generate` | Lists the talks and writes the generated files |
| `deck` | Renders, films, lints and probes slides headless |
| `rehearsals` | Time per step of a talk's rehearsals |
| `studio` | Shows and sets a talk's studio settings (`studio.db`) in batches, and merges them in git with conflicts kept in the file |
| `setup`, `upgrade`, `doctor` | Keeps a folder, its skills and `AGENTS.md` current, and checks it |

`presentor help` lists every option. The [Presentor guide](https://github.com/gabber235/presentor/blob/main/doc/guide.md) explains talks folders in full.
