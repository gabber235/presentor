# presentor_cli

The `presentor` command of [Presentor](https://github.com/gabber235/presentor): make a talks folder, then run, check, build and upgrade its talks.

[Install the CLI](https://github.com/gabber235/presentor/blob/main/SETUP.md#2-install-the-command), then start a talk.

```sh
presentor create ~/Talks --talk my_talk
cd ~/Talks
presentor run my_talk
```

| Command | What it does |
| --- | --- |
| `add` | Add a talk to the current folder |
| `create` | Create the launcher, first talk and agent skills |
| `run`, `build` | Runs or builds the launcher, or one talk |
| `talks`, `generate` | Lists the talks and writes the generated files |
| `deck` | Renders, films, lints and probes slides headless |
| `rehearsals` | Time per step of a talk's rehearsals |
| `studio` | Inspect timings, trim clips and resolve conflicts in `studio.db` |
| `sounds` | Manage the shared sound library and its credits |
| `setup`, `upgrade`, `doctor` | Keeps a folder, its skills and `AGENTS.md` current, and checks it |

Use `presentor --version` and `presentor help`. Run `presentor deck check my_talk` to inspect a deck. The [Presentor guide](https://github.com/gabber235/presentor/blob/main/doc/guide.md) explains talks folders in full.
