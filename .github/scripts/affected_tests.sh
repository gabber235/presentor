#!/usr/bin/env bash
# Prints the test files a change can affect, one path on a line.
#
# A test is affected when it, its flutter_test_config.dart or a file it imports,
# directly or through others, changed. What nothing imports counts for its whole
# package: an asset, a pubspec, a build hook or a deleted file affects every test
# that uses anything of that package, and a program (bin/, tool/) the tests of its
# package. Tests that start programs use the command line, and the tests of the
# command line also read files all over the repository. A change to what every test
# runs on (the lockfile, the Flutter version, CI) affects them all.
#
# This is for checks during work. A pull request that is ready, and main, run
# every test.
#
# Usage: affected_tests.sh <file with the changed paths, one on a line>
set -euo pipefail

changed=${1:?file with the changed paths}

packages() {
  {
    echo .
    sed -n '/^workspace:/,/^[^ ]/p' pubspec.yaml | sed -nE 's/^  - ([^ ]+)$/\1/p'
    sed -n '/^dependency_overrides:/,/^[^ ]/p' pubspec.yaml | sed -nE 's/^    path: ([^ ]+)$/\1/p'
  } | while read -r dir; do
    echo "$(sed -nE 's/^name: *([a-z0-9_]+).*/\1/p' "$dir/pubspec.yaml") $dir"
  done
}
files=$(git ls-files --cached --others --exclude-standard -- '*.dart' | while read -r file; do
  if [[ -f $file ]]; then echo "$file"; fi
done)
# Only from the top of a file: what follows can hold an import in a text.
imports() {
  xargs awk '
    FNR == 1 { top = 1 }
    /^[A-Za-z_]/ && !/^(import|export|part|library)[ ;]/ { top = 0 }
    top && /^(import|export|part) +["\047]|^ +if \([a-z._]+\) +["\047]/ {
      match($0, /["\047][^"\047]+["\047]/); print FILENAME, substr($0, RSTART + 1, RLENGTH - 2)
    }
  ' <<<"$files"
}
programs() { grep -E '(^|/)test/' <<<"$files" | xargs grep -lE "Process\.(run|runSync|start)\(" || true; }

{
  packages | sed 's/^/package /'
  while read -r file; do echo "file $file"; done <<<"$files"
  imports | sed 's/^/import /'
  programs | sed 's/^/program /'
  sed 's/^/changed /' "$changed"
} | awk '
  function folder(path,   best, at) {
    best = "."
    for (at in name_of) {
      if (at != "." && index(path, at "/") == 1 && (best == "." || length(at) > length(best))) best = at
    }
    return best
  }
  function parent(path) { return path ~ /\// ? substr(path, 1, match(path, /\/[^\/]*$/) - 1) : "." }
  function tidy(path,   parts, kept, count, at, size, out) {
    count = split(path, parts, "/"); size = 0
    for (at = 1; at <= count; at++) {
      if (parts[at] == "." || parts[at] == "") continue
      if (parts[at] == "..") { size--; continue }
      kept[++size] = parts[at]
    }
    out = kept[1]
    for (at = 2; at <= size; at++) out = out "/" kept[at]
    return out
  }
  function target(from, uri,   rest, name, dir) {
    if (uri ~ /^dart:/) return ""
    if (uri !~ /^package:/) return tidy(parent(from) "/" uri)
    rest = substr(uri, 9); name = substr(rest, 1, index(rest, "/") - 1)
    if (!(name in dir_of)) return ""
    dir = dir_of[name]
    return (dir == "." ? "" : dir "/") "lib/" substr(rest, index(rest, "/") + 1)
  }
  # Everything that leads to a changed file is affected, so the walk goes from
  # the changed files to what imports them.
  function touch(node) { if (!(node in hit)) { hit[node] = 1; queue[++last] = node } }
  function uses(from, to) { users[to] = users[to] "\n" from }
  { rest = substr($0, index($0, " ") + 1) }
  $1 == "package" { dir_of[$2] = $3; name_of[$3] = $2; if ($2 == "presentor_cli") command = $3; next }
  $1 == "file" {
    file = rest; known[file] = 1; home = folder(file)
    uses(file, "package " home)
    if (file ~ /(^|\/)test\/.*_test\.dart$/) {
      tests[file] = 1; uses(file, "tests " home)
      for (up = parent(file); up != "." && up != home; up = parent(up)) uses(file, up "/flutter_test_config.dart")
    }
    if (file ~ /(^|\/)(bin|tool)\//) uses("tests " home, file)
    if (file ~ /(^|\/)hook\//) uses("package " home, file)
    next
  }
  $1 == "import" { to = target($2, $3); if (to != "") uses($2, to); next }
  $1 == "program" { uses(rest, command "/bin/presentor.dart"); next }
  $1 != "changed" || rest == "" { next }
  rest ~ /^(pubspec\.(yaml|lock)|\.flutter-version|analysis_options\.yaml|devenv\.[a-z]+)$|^\.github\// { all = 1; next }
  rest in known { touch(rest); next }
  {
    if (command != "") touch("tests " command)
    home = folder(rest); inside = home == "." ? rest : substr(rest, length(home) + 2)
    if (inside ~ /\.md$|^doc\/|^\.claude\/|^tool\/|^[A-Z_]+$|^release-please/) next
    touch((inside ~ /^test\// ? "tests " : "package ") home)
  }
  END {
    for (first = 1; first <= last; first++) {
      count = split(users[queue[first]], next_ones, "\n")
      for (i = 1; i <= count; i++) if (next_ones[i] != "") touch(next_ones[i])
    }
    for (file in tests) if (all || (file in hit)) print file
  }
' | sort
