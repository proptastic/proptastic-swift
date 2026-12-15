# TLC's stand-in for a counter spec's steps, run on the config, then the module, proptastic wrote:
# Increment adds 1 while the count is under the config's constant, Reset sets it to 0, it starts
# at 0, and each invariant holds while the count is at most the constant. It answers a job that
# judges steps, `<Spec>Traced`, as TLC would, and one that says what a step allowed, `<Spec>Step`.
FNR == 1 { file++ }
file == 1 && match($0, /= [0-9]+/) { most = substr($0, RSTART + 2, RLENGTH - 2) + 0 }
file == 2 { lines[++count] = $0 }
END {
  if (lines[1] ~ /Traced ----$/) traced(); else allowed()
  print "Model checking completed. No error has been found."
}

# The number after `|-> ` or `= ` at the end of `line`.
function number(line) {
  match(line, /-?[0-9]+\]?,?$/)
  return substr(line, RSTART, RLENGTH) + 0
}

# The name in the first `"Name"` of `line`.
function quoted(line) {
  match(line, /"[A-Za-z]+"/)
  return substr(line, RSTART + 1, RLENGTH - 2)
}

# Whether `action` may step from `before`, and whether it reaches `after`.
function enabled(action, before) { return action == "Reset" || (action == "Increment" && before < most) }
function reaches(action, before, after) {
  return enabled(action, before) && after == (action == "Reset" ? 0 : before + 1)
}

function traced(  at, states, lasts, rest, place, parts, verdict) {
  for (at = 1; at <= count; at++) {
    if (lines[at] ~ /^  \[[a-z]+ \|-> /) states[++states[0]] = number(lines[at])
    if (lines[at] ~ /^TracedLasts == /) {
      rest = lines[at]
      while (match(rest, /"[A-Za-z]+"/)) {
        lasts[++lasts[0]] = substr(rest, RSTART + 1, RLENGTH - 2)
        rest = substr(rest, RSTART + RLENGTH)
      }
    }
    if (lines[at] ~ /^TracedSteps == /) {
      rest = lines[at]
      while (match(rest, /<<[0-9]+, [0-9]+, [0-9]+>>/)) {
        split(substr(rest, RSTART + 2, RLENGTH - 4), parts, ", ")
        rest = substr(rest, RSTART + RLENGTH)
        place++
        if (parts[2] == 0) verdict = states[parts[1]] == 0 ? "taken" : "not"
        else if (reaches(lasts[parts[2]], states[parts[1]], states[parts[3]])) verdict = "taken"
        else if (!enabled(lasts[parts[2]], states[parts[1]]) && states[parts[1]] == states[parts[3]]) verdict = "unchanged"
        else verdict = "not"
        if (verdict != "taken") printf "<<\"proptastic\", %d, \"%s\">>\n", place, verdict
      }
    }
  }
}

function allowed(  at, before, did, name, action) {
  for (at = 1; at <= count; at++) {
    if (lines[at] ~ /traced = "before" \/\\ last = /) {
      before = number(lines[at + 1])
      match(lines[at + 1], /[a-z]+ =/)
      name = substr(lines[at + 1], RSTART, RLENGTH - 2)
    }
    if (lines[at] ~ /traced = "did"/) did = number(lines[at + 1])
    if (lines[at] ~ /traced' = "allowed"/) action = quoted(substr(lines[at], index(lines[at], "last'")))
  }
  if (enabled(action, before))
    printf "<<\"proptastic allowed\", [%s |-> %d]>>\n", name, (action == "Reset" ? 0 : before + 1)
  for (at = 1; at <= count; at++)
    if (lines[at] ~ /PrintT\(<<"[A-Za-z]+", /) printf "<<\"%s\", %s>>\n", quoted(lines[at]), (did <= most ? "TRUE" : "FALSE")
}
