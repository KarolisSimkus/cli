#!/usr/bin/env bash
# Homework 2 behaviour check (used instead of unit tests, see 2/CLAUDE.md).
# Runs the same HTTPie commands for one refactored place and prints the output
# and exit code of each command, so "before" and "after" can be compared with diff.
#
# Usage (from the repository root, venv active):
#   2/behaviour/run_checks.sh <place> > 2/behaviour/<place>_before.txt   (or _after.txt)
#   places: auth | raw_main | plugins | session | all
#
# The local ./httpie package is used (python -c with the repository root as cwd),
# with an empty temporary config dir so the user's own config cannot change results.
# stdin is /dev/null, so commands pass --ignore-stdin (otherwise the empty stdin
# would be sent as the request body).

set -u
PLACE="${1:-all}"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
export HTTPIE_CONFIG_DIR="$TMP/config"
mkdir -p "$HTTPIE_CONFIG_DIR"
export NETRC="$TMP/no_netrc"            # no .netrc unless a check sets one
export COLUMNS=100

http()   { python -c 'import sys; sys.argv[0] = "http"; from httpie.__main__ import main; sys.exit(main())' "$@"; }
httpie() { python -c 'import sys; sys.argv[0] = "httpie"; from httpie.manager.__main__ import main; sys.exit(main())' "$@"; }

check() {
  echo "=================================================================="
  echo "\$ $*" | sed -e "s|$TMP|\$TMP|g"
  echo "------------------------------------------------------------------"
  "$@" < /dev/null > "$TMP/out" 2>&1
  local code=$?
  # mask values that change on every run (memory addresses, temp dir)
  sed -e 's/0x[0-9a-f]\{6,\}/0xADDR/g' -e "s|$TMP|\$TMP|g" "$TMP/out"
  echo "[exit code: $code]"
}

auth() {
  check http --ignore-stdin --offline -a user:pass pie.dev/get
  check http --ignore-stdin --offline http://user:pass@pie.dev/get
  check http --ignore-stdin --offline http://user@pie.dev/get
  check http --ignore-stdin --offline -A bearer -a TOKEN pie.dev/get
  check http --ignore-stdin --offline -A digest -a user:pass pie.dev/get
  check http --ignore-stdin --offline -A basic pie.dev/get
  check http --ignore-stdin --offline -A nosuchtype -a user:pass pie.dev/get
  check http --offline --ignore-stdin -a user pie.dev/get
  check http --offline --ignore-stdin -a user: pie.dev/get
  check http --ignore-stdin --offline --ignore-netrc pie.dev/get
  check http --ignore-stdin --offline pie.dev/get
  printf 'machine pie.dev\nlogin netrcuser\npassword netrcpass\n' > "$TMP/netrc"
  NETRC="$TMP/netrc" check http --ignore-stdin --offline pie.dev/get
  NETRC="$TMP/netrc" check http --ignore-stdin --offline -A basic pie.dev/get
  NETRC="$TMP/netrc" check http --ignore-stdin --offline --ignore-netrc pie.dev/get
  NETRC="$TMP/netrc" check http --ignore-stdin --offline -a other:secret pie.dev/get
}

raw_main() {
  check http --debug
  check http --ignore-stdin --debug --offline pie.dev/get
  check http --ignore-stdin --offline pie.dev/post 'a[b]=1'
  check http --ignore-stdin --offline pie.dev/post 'a[b=1'
  check http --ignore-stdin --offline --no-such-option pie.dev/get
  check http --ignore-stdin --offline --version
  check http --ignore-stdin --timeout=5 http://nonexistent.invalid/
  check http --ignore-stdin --timeout=5 http://127.0.0.1:1/
  check http --ignore-stdin --offline --download --output /nonexistent/dir/file pie.dev/get
  printf '{"default_options": ["--offline", "--form"]}' > "$HTTPIE_CONFIG_DIR/config.json"
  check http --ignore-stdin pie.dev/post a=1
  check http --ignore-stdin --no-form pie.dev/post a=1
  rm -f "$HTTPIE_CONFIG_DIR/config.json"
}

plugins() {
  check httpie cli plugins list
  check httpie plugins list
  check httpie cli plugins
  check httpie cli plugins uninstall httpie-not-installed-plugin
  check httpie cli plugins install "$TMP/no-such-plugin-dir"
  check httpie cli plugins upgrade "$TMP/no-such-plugin-dir"
  check httpie cli plugins bogus-action
}

session() {
  local s="$TMP/session.json"
  check http --ignore-stdin --offline --session="$s" pie.dev/get \
      'Cookie:a=1; b=2' 'User-Agent:HTTPie/0.0' 'If-Match:x' 'Content-Type:text/plain' 'X-Foo:bar' 'X-Bytes:caf'
  echo "--- session file ---"; cat "$s"; echo
  check http --ignore-stdin --offline --session="$s" pie.dev/get 'User-Agent:Custom/1.0' 'X-Foo:baz' 'Cookie:c=3'
  echo "--- session file ---"; cat "$s"; echo
  check http --ignore-stdin --offline --session="$s" pie.dev/get 'X-Foo:' 'X-Empty;'
  echo "--- session file ---"; cat "$s"; echo
}

case "$PLACE" in
  auth|raw_main|plugins|session) "$PLACE" ;;
  all) auth; raw_main; plugins; session ;;
  *) echo "unknown place: $PLACE" >&2; exit 1 ;;
esac
