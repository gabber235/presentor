#!/usr/bin/env bash
# Prints the folder of every package of the workspace that draws 3D, itself or
# through packages it depends on, one on a line. Its tests need Flutter GPU, which
# also draws what is flat a little differently. TalksFolder.hasSpace gives the same
# answer for a talk.
set -euo pipefail

sed -n '/^workspace:/,/^[^ ]/p' pubspec.yaml | sed -nE 's/^  - ([^ ]+)$/\1/p' | while read -r dir; do
  name=$(sed -nE 's/^name: *([a-z0-9_]+).*/\1/p' "$dir/pubspec.yaml")
  echo "package $name $dir"
  sed -n '/^dependencies:/,/^[^ #]/p' "$dir/pubspec.yaml" | sed -nE "s/^  ([a-z0-9_]+):.*/needs $name \1/p"
done | awk '
  $1 == "package" { dir_of[$2] = $3; next }
  { users[$3] = users[$3] " " $2 }
  END {
    queue[++last] = "presentor_3d"; draws["presentor_3d"] = 1
    for (first = 1; first <= last; first++) {
      count = split(users[queue[first]], names, " ")
      for (i = 1; i <= count; i++) if (!(names[i] in draws)) { draws[names[i]] = 1; queue[++last] = names[i] }
    }
    for (name in draws) if (name in dir_of) print dir_of[name]
  }
' | sort
