#!/usr/bin/env bash
# Usage:
#   dbcli                         # show usage and prerequisites
#   dbcli list                    # list configured databases
#   dbcli active|sessions         # show active proxy sessions
#   dbcli sandbox-europe-gobroker # open pgcli in iTerm
#   dbcli env sandbox               # list Teleport DBs for an environment
#   dbcli config                    # open db-fwd config.yaml
#
# Prerequisite: run `sudo db-fwd connect <db>` so the tunnel is up.

set -euo pipefail

CONFIG="${DBFWD_CONFIG:-$HOME/Library/Application Support/db-fwd/config.yaml}"

setup_colors() {
  if [[ -t 1 ]]; then
    BOLD=$'\033[1m'
    DIM=$'\033[2m'
    CYAN=$'\033[36m'
    GREEN=$'\033[32m'
    YELLOW=$'\033[33m'
    MAGENTA=$'\033[35m'
    BLUE=$'\033[34m'
    RESET=$'\033[0m'
  else
    BOLD= DIM= CYAN= GREEN= YELLOW= MAGENTA= BLUE= RESET=
  fi
}

print_section() {
  printf '\n%s%s %s%s\n' "$BOLD$CYAN" "$1" "$2" "$RESET"
}

print_cmd() {
  printf '  %s%-22s%s %s%s%s\n' "$GREEN" "$1" "$RESET" "$DIM" "$2" "$RESET"
}

show_usage() {
  setup_colors

  printf '\n%s%s╔══════════════════════════════════════════════════════════════╗%s\n' "$BOLD$CYAN" "$RESET"
  printf '%s%s║%s  %-59s%s%s║%s\n' "$BOLD$CYAN" "$RESET" "$BOLD" "dbcli" "$RESET" "$BOLD$CYAN" "$RESET"
  printf '%s%s║%s  %-59s%s%s║%s\n' "$BOLD$CYAN" "$RESET" "$DIM" "Connect to Teleport databases via pgcli" "$RESET" "$BOLD$CYAN" "$RESET"
  printf '%s%s╚══════════════════════════════════════════════════════════════╝%s\n' "$BOLD$CYAN" "$RESET"

  print_section "▸" "COMMANDS"
  print_cmd "dbcli" "Show this help"
  print_cmd "dbcli list" "Configured databases (db-fwd profiles)"
  print_cmd "dbcli env <env>" "Teleport DBs for an environment"
  print_cmd "dbcli active" "Active proxy sessions"
  print_cmd "dbcli sessions" "Alias for active"
  print_cmd "dbcli config" "Open db-fwd config.yaml"
  print_cmd "dbcli <database>" "Open pgcli in iTerm"

  print_section "▸" "PREREQUISITES"
  printf '  %s•%s Logged into Teleport with an active session\n' "$YELLOW" "$RESET"
  printf '  %s•%s Staging: no extra role required\n' "$YELLOW" "$RESET"
  printf '  %s•%s Sandbox: requires %ssandbox-databases-readonly%s role\n' "$YELLOW" "$RESET" "$MAGENTA" "$RESET"

  print_section "▸" "CONNECT"
  printf '  %s%s%s sudo db-fwd connect <database-name>\n' "$BOLD" "$GREEN" "$RESET"
  printf '  %s%s%s sudo db-fwd connect              %s# pick interactively%s\n' "$BOLD" "$GREEN" "$RESET" "$DIM" "$RESET"

  print_section "▸" "SWITCH DATABASE (same Teleport host)"
  printf '  %sSome Cloud SQL instances expose more than one Postgres database on one proxy.%s\n' "$DIM" "$RESET"
  printf '  %sstaging-europe-gobroker / sandbox-europe-gobroker: default is gobroker.%s\n' "$DIM" "$RESET"
  printf '  In pgcli, stay on the same session and run:\n'
  printf '  %s%s%s \\c gomari\n' "$BOLD" "$GREEN" "$RESET"
  printf '  %s%s%s \\c gobroker\n' "$BOLD" "$GREEN" "$RESET"

  print_section "▸" "DISCONNECT"
  printf '  %s%s%s db-fwd stop --db <database-name>   %s# stop one%s\n' "$BOLD" "$GREEN" "$RESET" "$DIM" "$RESET"
  printf '  %s%s%s db-fwd stop --all                  %s# stop all%s\n' "$BOLD" "$GREEN" "$RESET" "$DIM" "$RESET"

  print_section "▸" "TELEPORT LOGIN"
  printf '  %stsh login --proxy=teleport.tradetalk.us:443 --auth=google%s\n' "$BLUE" "$RESET"

  print_section "▸" "REQUEST ROLE (sandbox / prod)"
  cat <<EOF
  ${BLUE}tsh request create \\
    --roles sandbox-databases-readonly \\
    --reason "Why you need access"${RESET}

  ${DIM}# If auto-approved, tsh refreshes your session automatically.
  # Otherwise, after approval:${RESET}
  ${BLUE}tsh request ls
  tsh login --request-id=<request-id>${RESET}
EOF
  printf '\n'
}

list_databases() {
  echo "Configured databases:"
  echo

  if ! command -v db-fwd >/dev/null 2>&1; then
    echo "  (db-fwd not found)"
    return 1
  fi

  local profiles profile line db target found=0
  profiles=$(db-fwd profile list 2>/dev/null | awk 'NR>1 {print $1}')

  if [[ -z "$profiles" ]]; then
    echo "  (none found)"
    return 0
  fi

  while IFS= read -r profile; do
    [[ -z "$profile" ]] && continue
    while IFS= read -r line; do
      [[ "$line" != "- "* ]] && continue
      db=$(echo "$line" | sed -E 's/^- ([^ ]+).*/\1/')
      target=$(echo "$line" | sed -n 's/.*target_db=\([^ ]*\).*/\1/p')
      printf "  %-32s  profile: %-16s" "$db" "$profile"
      [[ -n "$target" ]] && printf "  target: %s" "$target"
      echo
      found=1
    done < <(db-fwd profile show "$profile" 2>/dev/null | tail -n +2)
  done <<< "$profiles"

  if [[ "$found" -eq 0 ]]; then
    echo "  (none found)"
  fi
}

list_env_databases() {
  local env="${1#env=}"

  if [[ -z "$env" ]]; then
    echo "Usage: dbcli env <environment>" >&2
    echo "  Examples: dbcli env sandbox" >&2
    echo "            dbcli env staging" >&2
    echo "            dbcli env prod" >&2
    exit 1
  fi

  if ! command -v tsh >/dev/null 2>&1; then
    echo "tsh not found" >&2
    return 1
  fi

  echo "Teleport databases (env=$env):"
  echo

  local json
  if ! json=$(tsh db ls --format=json "env=$env" 2>/dev/null); then
    echo "  Failed to list databases. Are you logged in?" >&2
    echo "  tsh login --proxy=teleport.tradetalk.us:443 --auth=google" >&2
    return 1
  fi

  if command -v jq >/dev/null 2>&1; then
    local count
    count=$(echo "$json" | jq 'length')
    if [[ "$count" -eq 0 ]]; then
      echo "  (none found)"
      return 0
    fi

    printf "  %-35s  %-10s  %-8s  %s\n" "NAME" "REGION" "MARKET" "ALLOWED USERS"
    echo "$json" | jq -r '
      .[] |
      [
        .metadata.name,
        (.metadata.labels.region // "-"),
        (.metadata.labels.market // "-"),
        ((.users.allowed // []) | join(", "))
      ] | @tsv
    ' | while IFS=$'\t' read -r name region market users; do
      printf "  %-35s  %-10s  %-8s  %s\n" "$name" "$region" "$market" "$users"
    done
  else
    tsh db ls "env=$env"
  fi
}

list_active_sessions() {
  echo "Active sessions:"
  echo

  if ! command -v db-fwd >/dev/null 2>&1; then
    echo "  (db-fwd not found)"
    return 1
  fi

  if ! db-fwd status 2>/dev/null; then
    echo "  (no active sessions)"
  fi
}

open_config() {
  if [[ ! -f "$CONFIG" ]]; then
    echo "Config not found: $CONFIG" >&2
    exit 1
  fi

  echo "Opening: $CONFIG"
  open -t "$CONFIG"
}

open_pgcli() {
  local DB="$1"
  local URL

  if ! URL=$(db-fwd connection-info --db "$DB" --id postgres-url 2>/dev/null); then
    echo "No active session for '$DB'. Start the tunnel first:" >&2
    echo "  sudo db-fwd connect $DB" >&2
    exit 1
  fi

  # Use the URL-encoded postgres URL so @ in IAM usernames is not misparsed.
  PGCLI_CMD="pgcli -w \"$URL\""

  echo "Opening: $PGCLI_CMD"

  osascript - "$DB" "$PGCLI_CMD" <<'APPLESCRIPT'
on run argv
  set dbName to item 1 of argv
  set pgcliCmd to item 2 of argv
  tell application "iTerm"
    activate
    set w to (create window with default profile)
    tell current session of w
      write text pgcliCmd
    end tell
  end tell
end run
APPLESCRIPT
}

case "${1:-}" in
  ""|help|-h|--help)
    show_usage
    ;;
  list|ls|-l|--list)
    list_databases
    ;;
  env)
    list_env_databases "${2:-}"
    ;;
  active|sessions)
    list_active_sessions
    ;;
  config|edit)
    open_config
    ;;
  *)
    open_pgcli "$1"
    ;;
esac
