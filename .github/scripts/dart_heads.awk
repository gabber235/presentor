# Reads the top of Dart files, where the directives stand, as Dart reads them:
# with comments, raw strings, strings of several lines and a directive of several
# lines or several on one. Prints for each file
#
#   import <file> <uri>   for every file it imports, exports or takes in as a
#                         part, and every other file it takes on some platforms
#   tag <file> <tag>      for every tag of its @Tags
#   unclear <file>        when this could not read it, so its imports are not known
#
# The first thing that is no directive ends the top, so an import in a text that
# stands further down is never read as one.
#
# Usage: awk -f dart_heads.awk <Dart file>...

function unclear() { if (!vague) print "unclear", file; vague = 1; done = 1 }

# A text has ended, with any text right after it joined to it.
function use_text() {
  if (!has_text) return
  has_text = 0
  if (strange) { unclear(); return }
  if (mode == "directive") {
    if (compared) compared = 0
    else if (kind != "library") { uris++; print "import", file, text }
  }
  if (mode == "annotation" && annotation == "Tags") print "tag", file, text
}

function finish() {
  if (file != "" && !done && (mode != "" || quote != "" || comments)) unclear()
}

function start() {
  file = FILENAME
  done = vague = comments = has_text = strange = compared = uris = depth = 0
  mode = quote = kind = annotation = text = ""
}

function read(line,   found, at, one) {
  while (line != "" && !done) {
    if (comments) {
      if (!match(line, /\/\*|\*\//)) return
      comments += substr(line, RSTART, 1) == "/" ? 1 : -1
      line = substr(line, RSTART + 2)
      continue
    }
    if (quote != "") {
      if (substr(line, 1, length(quote)) == quote) {
        line = substr(line, length(quote) + 1); quote = ""; has_text = 1
        continue
      }
      one = substr(line, 1, 1)
      if (one == "\n" && length(quote) == 1) { unclear(); return }
      if (!raw && (one == "\\" || one == "$")) strange = 1
      at = one == "\\" && !raw ? 2 : 1
      text = text substr(line, 1, at); line = substr(line, at + 1)
      continue
    }
    if (match(line, /^[ \t\r\n]+/)) { line = substr(line, RLENGTH + 1); continue }
    if (substr(line, 1, 2) == "//") return
    if (substr(line, 1, 2) == "/*") { comments = 1; line = substr(line, 3); continue }
    if (match(line, /^r?("""|\047\047\047|"|\047)/)) {
      if (mode != "directive" && mode != "annotation") { done = 1; return }
      found = substr(line, 1, RLENGTH); raw = found ~ /^r/
      quote = raw ? substr(found, 2) : found
      if (!has_text) { text = ""; strange = 0 }
      line = substr(line, RLENGTH + 1)
      continue
    }
    use_text()
    if (done) return
    if (mode == "name") {
      if (substr(line, 1, 1) == "(") { mode = "annotation"; depth = 1; line = substr(line, 2); continue }
      if (substr(line, 1, 1) == "<") { unclear(); return }
      mode = ""
    }
    if (mode == "annotation") {
      one = substr(line, 1, 1); line = substr(line, 2)
      if (one ~ /[(\[{]/) depth++
      if (one ~ /[)\]}]/ && --depth == 0) mode = ""
      continue
    }
    if (mode == "directive") {
      if (substr(line, 1, 2) == "==") { compared = 1; line = substr(line, 3); continue }
      if (match(line, /^[A-Za-z_$][A-Za-z0-9_$]*/)) {
        if (kind == "part" && substr(line, 1, RLENGTH) == "of") kind = "library"
        line = substr(line, RLENGTH + 1)
        continue
      }
      if (substr(line, 1, 1) == ";") {
        if (kind != "library" && !uris) { unclear(); return }
        mode = ""
      }
      line = substr(line, 2)
      continue
    }
    if (match(line, /^@[ \t]*[A-Za-z_$][A-Za-z0-9_$.]*/)) {
      annotation = substr(line, 2, RLENGTH - 1); sub(/^[ \t]*/, "", annotation)
      mode = "name"; line = substr(line, RLENGTH + 1)
      continue
    }
    if (match(line, /^(import|export|part|library)/) && substr(line, RLENGTH + 1) !~ /^[A-Za-z0-9_$]/) {
      kind = substr(line, 1, RLENGTH); mode = "directive"; uris = 0; compared = 0
      line = substr(line, RLENGTH + 1)
      continue
    }
    done = 1
  }
}

FNR == 1 { finish(); start(); sub(/^\357\273\277/, ""); if (/^#!/) next }
done { next }
{ read($0 "\n") }
END { finish() }
