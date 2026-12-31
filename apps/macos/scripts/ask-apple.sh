#!/usr/bin/env bash
# apps/macos/scripts/ask-apple.sh (envsurance)
# Runs a command that asks one of Apple's servers, and runs it again when that server gave no answer. A release asks
# three of them: the timestamp server while it signs, the notary service, and the one that holds the tickets it
# staples. Apple's tools ask once and give up after about a minute, so without this one missed answer ends a release.
# scripts/sign-release.sh, scripts/make-dmg.sh, scripts/notarize.sh and .github/workflows/release.yml source it:
#
#   again timestamp codesign --timestamp ...
#   again notary xcrun notarytool submit ...
#   again ticket xcrun stapler staple ...
#
# scripts/test_ask_apple.py tests it, and scripts/test_notarize.py tests it inside notarize.sh.
#
# Written for the bash that ships with macOS (3.2). Defines functions and runs nothing; their variables are local,
# so the scripts that source it keep their own.

# no_answer SERVER FILE: whether FILE, all that a tool printed, says that SERVER gave no answer or can't give one now.
# A refusal is an answer: a key Apple doesn't know, an agreement that waits to be accepted, an identity that isn't
# there. SERVER is timestamp, notary or ticket.
no_answer() {
  local signs
  case "$1" in
    timestamp) signs='timestamp service is not available|timestamp was expected but was not found' ;;
    notary) signs='NSURLErrorDomain|HTTPClientError|S3ErrorType|status ?[Cc]ode: (Optional\()?(408|429|5[0-9][0-9])' ;;
    # Stapling starts once Apple has accepted the file, so its ticket is there or on its way, whatever stapler says
    ticket) signs='action failed' ;;
    *) printf 'ask-apple: there is no server called %s\n' "$1" >&2; return 2 ;;
  esac
  grep -q -E -e "$signs" "$2"
}

# again SERVER COMMAND [ARGUMENTS]: runs COMMAND, and runs it again when SERVER gave no answer: 5 times in all, 15, 30,
# 60 and 120 seconds apart. Prints what the last try printed, and what the ones before it printed on stderr, so whoever
# keeps the output keeps one answer. Returns what COMMAND returned, or 75, "try again later" in sysexits.h, when the
# last try got no answer either. COMMAND has to be safe to run twice.
again() {
  local server=$1 said result pause advice
  shift
  said=$(mktemp -d "${TMPDIR:-/tmp}/ask-apple.XXXXXX") || return 1
  for pause in 15 30 60 120 0; do
    result=0
    "$@" > "$said/out" 2> "$said/err" || result=$?
    cat "$said/out" "$said/err" > "$said/all"
    if [ "$result" -eq 0 ] || ! no_answer "$server" "$said/all"; then
      cat "$said/out"
      cat "$said/err" >&2
      break
    fi
    cat "$said/all" >&2
    result=75
    if [ "$pause" -gt 0 ]; then
      printf 'ask-apple: no answer from Apple. Trying again in %s seconds.\n' "$pause" >&2
      sleep "$pause"
    fi
  done
  rm -rf "$said"
  if [ "$result" -eq 75 ]; then
    advice="Apple's server gave no answer in 5 tries. Nothing has to be corrected. Try again later: on GitHub, open"
    advice="$advice this run and press Re-run jobs, then Re-run failed jobs. What Apple knows of a problem is on"
    advice="$advice https://developer.apple.com/system-status/"
    if [ "${GITHUB_ACTIONS:-}" = true ]; then printf '::error title=Apple gave no answer::%s\n' "$advice" >&2; fi
    printf 'ask-apple: %s\n' "$advice" >&2
  fi
  return "$result"
}
