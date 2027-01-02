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
| `list` | The talks, or what is in one: its stages with their words, times and settings |
| `check` | Everything that can be wrong with the folder and its talks, looking only at what changed |
| `shoot`, `film` | Pictures or a film of a talk, without opening a window |
| `studio` | Sets a talk's studio settings (`studio.db`) in batches, and merges them in git with conflicts kept in the file |
| `generate`, `setup`, `upgrade` | Keeps a folder, its generated files, its skills and `AGENTS.md` current |

`presentor help` lists every option. The [Presentor guide](https://github.com/gabber235/presentor/blob/main/doc/guide.md) explains talks folders in full.
