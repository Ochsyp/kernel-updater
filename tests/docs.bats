#!/usr/bin/env bats
# -------------------------------------------------------
# kernel-updater's command docs against the commands' own usage
#
# Reads docs/commands.md and what each command prints for --help, as both are: each
# `kernel-updater ...` line of a command's text block must equal its usage line, continuation
# lines joined and spaces collapsed, for lint, check, baseline and migrate with --rollback; and
# the exit codes the sections of lint and check name must be those their usage names. On a
# difference the test fails and prints both sides.
# -------------------------------------------------------

load helpers

DOC="$REPO_DIR/docs/commands.md"

# Print the lines of the section "## NAME" of docs/commands.md, up to the next "## " heading.
doc_section() {
    local line on=0
    while IFS= read -r line; do
        if [[ $line == '## '* ]]; then
            [[ $line == "## $1" ]] && on=1 || on=0
            continue
        fi
        (( on )) && printf '%s\n' "$line"
    done < "$DOC"
}

# Print each `kernel-updater NAME ...` line of the text blocks in the section of NAME, with its
# spaces collapsed.
doc_synopses() {
    local line block=0
    while IFS= read -r line; do
        if [[ $line == '```'* ]]; then
            [[ $line == '```text' ]] && block=1 || block=0
            continue
        fi
        (( block )) && [[ $line == "kernel-updater $1"* ]] && squeeze "$line"
    done < <(doc_section "$1")
}

# Print the synopses at the top of USAGE, the text a command prints for --help, one per line:
# "Usage: " taken off, each line that starts with spaces and no `kernel-updater` joined to the
# one before, and spaces collapsed. Stops at the first empty line.
usage_synopses() {
    local line synopsis=""
    while IFS= read -r line; do
        [[ -n $line ]] || break
        line=${line#Usage:}
        if [[ $line =~ ^\ *kernel-updater\  ]]; then
            [[ -z $synopsis ]] || squeeze "$synopsis"
            synopsis=$line
        else
            synopsis+=" $line"
        fi
    done <<< "$1"
    [[ -z $synopsis ]] || squeeze "$synopsis"
}

# Print TEXT with each run of spaces made one and the ends trimmed.
squeeze() {
    local -a words
    read -r -a words <<< "$1"
    printf '%s\n' "${words[*]}"
}

# Print, sorted and one per line, the exit codes other than 0 that the sentences of TEXT name:
# each number of one to three digits after the word "exit" or "exits" in its sentence, versions
# such as 2.02 left out.
exit_codes() {
    local text sentence
    text=$(tr '\n' ' ' <<< "$1")
    while IFS= read -r sentence; do
        [[ $sentence =~ (^|[^a-z])[Ee]xits?([^a-z].*)$ ]] || continue
        sed -E 's/[0-9]+\.[0-9]+//g' <<< "${BASH_REMATCH[2]}" | grep -oE '\b[0-9]{1,3}\b' || true
    done <<< "${text//. /.$'\n'}" | grep -vx 0 | sort -nu
}

# Print the paragraph of USAGE that holds "Exits", up to the next empty line.
usage_exits() {
    local line on=0
    while IFS= read -r line; do
        [[ $line == *Exits* ]] && on=1
        if (( on )); then
            [[ -n $line ]] || break
            printf '%s\n' "$line"
        fi
    done <<< "$1"
}

# Fail, printing both sides under LABEL, unless DOC_SIDE equals USAGE_SIDE.
same() {
    local label=$1 doc_side=$2 usage_side=$3
    [[ $doc_side == "$usage_side" ]] && return 0
    printf '%s differ\n  docs/commands.md:\n    %s\n  usage:\n    %s\n' "$label" \
        "${doc_side//$'\n'/$'\n'    }" "${usage_side//$'\n'/$'\n'    }" >&2
    return 1
}

@test "Each command line in docs/commands.md is the command's own usage line" {
    local cmd failed=0 usage
    for cmd in lint check baseline migrate; do
        run_ku "$cmd" --help
        [ "$status" -eq 0 ]
        usage=$(usage_synopses "$output")
        [ -n "$usage" ]
        same "The command lines of $cmd" "$(doc_synopses "$cmd")" "$usage" || failed=1
    done
    (( failed == 0 ))
}

@test "The exit codes docs/commands.md names for lint and check are those of their usage" {
    local cmd failed=0 usage
    for cmd in lint check; do
        run_ku "$cmd" --help
        [ "$status" -eq 0 ]
        usage=$(exit_codes "$(usage_exits "$output")")
        [ -n "$usage" ]
        same "The exit codes of $cmd" "$(exit_codes "$(doc_section "$cmd")")" "$usage" ||
            failed=1
    done
    (( failed == 0 ))
}
