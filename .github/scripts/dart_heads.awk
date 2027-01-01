# Reads the top of Dart files, where the directives stand, as Dart reads them:
# with comments, raw strings, strings of several lines, escapes, annotations with
# types and a directive of several lines or several on one. Prints for each file
#
#   import <file> <uri>   for every file it imports, exports or takes in as a
#                         part, and every other file it takes on some platforms
#   tag <file> <tag>      for every tag of its @Tags
#   unclear <file>        when this could not read it, so its imports are not known
#
# The first thing that is no directive ends the top, so an import in a text that
# stands further down is never read as one. The command line reads a sketch the
# same way (packages/presentor_cli/lib/src/dart_directives.dart), and a test
# compares both with Dart itself.
#
# Usage: awk -f dart_heads.awk <Dart file>...

function unclear() { if (!vague) print "unclear", file; vague = 1; done = 1 }

# A text has ended, with any text right after it joined to it.
function use_text() {
  if (!has_text) return
  has_text = 0
  if (mode == "directive") {
    if (compared) { compared = 0; return }
    if (kind == "library") return
    if (strange) { unclear(); return }
    uris++; print "import", file, text
  }
  if (mode == "group" && annotation ~ /(^|\.)Tags$/) {
    if (strange) { unclear(); return }
    print "tag", file, text
  }
}

function finish() {
  if (file != "" && !done && (mode != "" || quote != "" || comments)) unclear()
}

function start() {
  file = FILENAME
  done = vague = comments = has_text = strange = compared = uris = 0
  mode = quote = kind = annotation = text = open = ""
}

# The number that <digits>, of a base of sixteen, stand for, or -1.
function number(digits,   at, one, sum) {
  if (digits == "") return -1
  for (at = 1; at <= length(digits); at++) {
    one = index("0123456789abcdef", tolower(substr(digits, at, 1)))
    if (!one) return -1
    sum = sum * 16 + one - 1
  }
  return sum
}

# Adds to the text what the escape at the start of <line> stands for, and gives
# its length. What is no plain character makes the text strange.
function escape(line,   one, size, code) {
  one = substr(line, 2, 1); size = 2
  if (one == "x") { size = 4; code = number(substr(line, 3, 2)) }
  else if (one == "u" && substr(line, 3, 1) == "{") {
    size = index(line, "}"); code = size ? number(substr(line, 4, size - 4)) : -1
    if (!size) size = 3
  }
  else if (one == "u") { size = 6; code = number(substr(line, 3, 4)) }
  else if (one ~ /[nrfbtv\n]/) code = -1
  else { text = text one; return size }
  if (code < 32 || code > 126) strange = 1
  else text = text sprintf("%c", code)
  return size
}

# Between types an angle bracket opens and closes; anywhere else it compares.
function bracket(one,   last) {
  last = substr(open, length(open))
  if (one ~ /[<>]/ && open != "" && last != ">") return
  if (one == "(") open = open ")"
  else if (one == "[") open = open "]"
  else if (one == "{") open = open "}"
  else if (one == "<") open = open ">"
  else if (one ~ /[])}>]/) {
    if (one != last) { unclear(); return }
    open = substr(open, 1, length(open) - 1)
    if (open == "") mode = one == ">" ? "named" : ""
  }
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
      one = substr(line, 1, 1); at = 1
      if (one == "\n" && length(quote) == 1) { unclear(); return }
      if (one == "\n") strange = 1
      if (!raw && substr(line, 1, 2) == "${") { unclear(); return }
      if (!raw && one == "$") strange = 1
      if (!raw && one == "\\") at = escape(line)
      else text = text one
      line = substr(line, at + 1)
      continue
    }
    if (match(line, /^[ \t\r\n]+/)) { line = substr(line, RLENGTH + 1); continue }
    if (substr(line, 1, 2) == "//") return
    if (substr(line, 1, 2) == "/*") { comments = 1; line = substr(line, 3); continue }
    if (match(line, /^r?("""|\047\047\047|"|\047)/)) {
      if (mode != "directive" && mode != "group") { unclear(); return }
      found = substr(line, 1, RLENGTH); raw = found ~ /^r/
      quote = raw ? substr(found, 2) : found
      if (!has_text) { text = ""; strange = 0 }
      line = substr(line, RLENGTH + 1)
      if (length(quote) == 3) sub(/^[ \t\r]*\n/, "", line)
      continue
    }
    use_text()
    if (done) return
    one = substr(line, 1, 1)
    if (mode == "at") {
      if (!match(line, /^[A-Za-z0-9_$]+/)) { unclear(); return }
      annotation = annotation substr(line, 1, RLENGTH)
      mode = "named"; line = substr(line, RLENGTH + 1)
      continue
    }
    if (mode == "named") {
      mode = ""
      if (one == ".") { annotation = annotation "."; mode = "at"; line = substr(line, 2); continue }
      if (one ~ /[(<]/) mode = "group"
    }
    if (mode == "group") { bracket(one); line = substr(line, 2); continue }
    if (mode == "directive") {
      if (compared) { unclear(); return }
      if (substr(line, 1, 2) == "==") { compared = 1; line = substr(line, 3); continue }
      if (match(line, /^[A-Za-z0-9_$]+/)) {
        if (kind == "part" && substr(line, 1, RLENGTH) == "of") kind = "library"
        line = substr(line, RLENGTH + 1)
        continue
      }
      if (one == ";") {
        if (kind != "library" && !uris) { unclear(); return }
        mode = ""
      }
      else if (one !~ /[,.()]/) { unclear(); return }
      line = substr(line, 2)
      continue
    }
    if (one == "@") { mode = "at"; annotation = ""; line = substr(line, 2); continue }
    if (match(line, /^(import|export|part|library)/) && substr(line, RLENGTH + 1) !~ /^[A-Za-z0-9_$]/) {
      kind = substr(line, 1, RLENGTH); mode = "directive"; uris = 0; compared = 0
      line = substr(line, RLENGTH + 1)
      continue
    }
    if (one !~ /[A-Za-z0-9_$(]/) { unclear(); return }
    done = 1
  }
}

FNR == 1 { finish(); start(); sub(/^\357\273\277/, ""); if (/^#!/) next }
done { next }
{ read($0 "\n") }
END { finish() }
