# presentor_studio

The studio data of a [Presentor](https://github.com/gabber235/presentor) talk: `talks/<talk>/studio.db`, a plain SQLite file committed to git that holds the timings set in the studio (stage holds, beat lengths and mark times, by key). The launcher and the `presentor studio` commands of [presentor_cli](https://pub.dev/packages/presentor_cli) both read and write it through `StudioStore`, which notices writes from outside, including a file replaced by a git branch switch.

It needs SQLite through `dart:ffi`, so it runs on desktop and in the command line, not on the web. A talk's built app and its web build play the studio timings from the Dart file `presentor generate` writes, without a database.
