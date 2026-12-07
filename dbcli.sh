#!/usr/bin/env bash
# Usage:
#   dbcli                         # show usage and prerequisites
#   dbcli list                    # list configured databases
#   dbcli active|sessions         # show active proxy sessions
#   dbcli sandbox-europe-gobroker # open pgcli in iTerm (read-only)
#   dbcli sandbox-uk-gobroker rw  # open pgcli as the read-write user
#   dbcli connect <db> [ro|rw]    # start the tunnel in the requested mode
#   dbcli env sandbox               # list Teleport DBs for an environment
#   dbcli roles prod us             # Teleport roles for a stage (staging|sandbox|prod) and env (us|eu|uk)
#   dbcli config                    # open db-fwd config.yaml
#
# Prerequisite: run `dbcli connect <db> [ro|rw]` so the tunnel is up.

set -euo pipefail

CONFIG="${DBFWD_CONFIG:-$HOME/Library/Application Support/db-fwd/config.yaml}"
STATE="${DBFWD_STATE:-$(dirname "$CONFIG")/state.json}"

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
  printf '  %s%-26s%s %s%s%s\n' "$GREEN" "$1" "$RESET" "$DIM" "$2" "$RESET"
}

# print_role_row <color> <label> <read-only role> <read-write role>; empty color = role colors.
print_role_row() {
  if [[ -n "$1" ]]; then
    printf '  %s%-16s %-34s %s%s\n' "$1" "$2" "$3" "$4" "$RESET"
  else
    printf '  %-16s %s%-34s%s %s%s%s\n' "$2" "$MAGENTA" "$3" "$RESET" "$MAGENTA" "$4" "$RESET"
  fi
}

print_request_cmd() {
  printf '  tsh request create \\\n'
  printf '    --roles=%s \\\n' "$1"
  printf '    --reason="%s"\n' "$(request_reason)"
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
  print_cmd "dbcli roles [stage] [env]" "Roles for staging|sandbox|prod and us|eu|uk"
  print_cmd "dbcli active" "Active proxy sessions"
  print_cmd "dbcli sessions" "Alias for active"
  print_cmd "dbcli config" "Open db-fwd config.yaml"
  print_cmd "dbcli connect <db> [ro|rw]" "Start the tunnel in the requested mode"
  print_cmd "dbcli <database> [ro|rw]" "Open pgcli in iTerm (default: ro)"

  print_section "▸" "PREREQUISITES"
  printf '  %s•%s Logged into Teleport with an active session\n' "$YELLOW" "$RESET"
  printf '  %s•%s Staging read-only: no extra role required\n' "$YELLOW" "$RESET"
  printf '  %s•%s Everything else: request the role below first\n' "$YELLOW" "$RESET"

  print_section "▸" "TELEPORT LOGIN"
  printf '  %stsh login --proxy=teleport.tradetalk.us:443 --auth=google%s\n' "$BLUE" "$RESET"

  print_section "▸" "ROLES BY ENVIRONMENT"
  print_roles_table

  cat <<EOF

  ${BOLD}Check the expected role${RESET}
  ${BLUE}dbcli roles <stage> <env>${RESET}           ${DIM}# e.g. dbcli roles prod us${RESET}
  ${BLUE}dbcli list${RESET}                          ${DIM}# ROLE each database needs${RESET}
  ${BLUE}dbcli env <env>${RESET}                     ${DIM}# ALLOWED USERS you can use now${RESET}
  ${BLUE}tsh status${RESET}                          ${DIM}# roles in your session (*-request-* only let you request)${RESET}

  ${BOLD}Request a role${RESET}
${BLUE}$(print_request_cmd '<role>')${RESET}
  ${BLUE}tsh request ls${RESET}                      ${DIM}# find the request ID${RESET}
  ${BLUE}tsh login --request-id=<request-id>${RESET} ${DIM}# if not auto-approved${RESET}

  ${BOLD}Drop the request${RESET}
  ${BLUE}tsh request drop <request-id>${RESET}       ${DIM}# drop one${RESET}
  ${BLUE}tsh request drop${RESET}                    ${DIM}# drop all${RESET}
EOF

  print_section "▸" "CONNECT"
  printf '  %s%s%s dbcli connect <database-name>       %s# read-only%s\n' "$BOLD" "$GREEN" "$RESET" "$DIM" "$RESET"
  printf '  %s%s%s dbcli connect <database-name> rw    %s# read-write%s\n' "$BOLD" "$GREEN" "$RESET" "$DIM" "$RESET"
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
  printf '  %sDrop the access request too: see ROLES BY ENVIRONMENT above.%s\n' "$DIM" "$RESET"
  printf '\n'
}

list_databases() {
  echo "Configured databases:"
  echo

  if ! command -v db-fwd >/dev/null 2>&1; then
    echo "  (db-fwd not found)"
    return 1
  fi

  local profiles profile line db target user mode role found=0
  profiles=$(db-fwd profile list 2>/dev/null | awk 'NR>1 {print $1}')

  if [[ -z "$profiles" ]]; then
    echo "  (none found)"
    return 0
  fi

  printf "  %-28s %-4s %-18s %-32s %s\n" "DATABASE" "MODE" "TARGET" "ROLE" "PROFILE"

  while IFS= read -r profile; do
    [[ -z "$profile" ]] && continue
    while IFS= read -r line; do
      [[ "$line" != "- "* ]] && continue
      db=$(echo "$line" | sed -E 's/^- ([^ ]+).*/\1/')
      target=$(echo "$line" | sed -n 's/.*target_db=\([^ ]*\).*/\1/p')
      user=$(echo "$line" | sed -n 's/.*user=\([^ ]*\).*/\1/p')
      mode=ro
      [[ "$profile" == *-rw ]] && mode=rw
      role=$(role_for_database "$db" "$mode" "$user")
      printf "  %-28s %-4s %-18s %-32s %s\n" "$db" "$mode" "${target:--}" "$role" "$profile"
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

parse_mode() {
  case "${1:-ro}" in
    ro|read|readonly) echo "ro" ;;
    rw|write|readwrite) echo "rw" ;;
    *)
      echo "Unknown mode '$1'. Use ro or rw." >&2
      return 1
      ;;
  esac
}

# Prints "<profile>\t<user>". Read-write connections live in profiles named <name>-rw.
profile_for() {
  local db="$1" mode="$2" profile line user

  while IFS= read -r profile; do
    [[ -z "$profile" ]] && continue
    if [[ "$mode" == "rw" ]]; then
      [[ "$profile" != *-rw ]] && continue
    else
      [[ "$profile" == *-rw ]] && continue
    fi
    line=$(db-fwd profile show "$profile" 2>/dev/null | grep -m1 -- "^- $db ") || continue
    user=$(echo "$line" | sed -n 's/.*user=\([^ ]*\).*/\1/p')
    [[ -z "$user" ]] && continue
    printf '%s\t%s\n' "$profile" "$user"
    return 0
  done < <(db-fwd profile list 2>/dev/null | awk 'NR>1 {print $1}')

  echo "No $mode profile found for '$db'." >&2
  if [[ "$mode" == "rw" ]]; then
    echo "  Add a profile named <name>-rw with the read-write user: dbcli config" >&2
  fi
  return 1
}

normalize_stage() {
  case "${1:-}" in
    staging|stage|stg) echo "staging" ;;
    sandbox|sbx) echo "sandbox" ;;
    prod|production|live) echo "prod" ;;
    *) return 1 ;;
  esac
}

normalize_env() {
  case "${1:-}" in
    us|usa) echo "us" ;;
    eu|europe) echo "eu" ;;
    uk|gb) echo "uk" ;;
    *) return 1 ;;
  esac
}

# Prints "<read-only role> <read-write role>". UK sandbox and prod are team-scoped;
# UK staging uses the shared staging roles like EU and US.
roles_for() {
  local stage="$1" env="$2" prefix
  case "$stage:$env" in
    staging:*) prefix=staging-databases ;;
    sandbox:uk|prod:uk) prefix=team-uk-databases ;;
    sandbox:*) prefix=sandbox-databases ;;
    prod:*) prefix=prod-databases ;;
  esac
  echo "$prefix-readonly $prefix-readwrite"
}

# Teleport role that grants a database. The stage comes from the DB user when possible,
# because US sandbox data lives on prod-pg-* instances.
role_for_database() {
  local db="$1" mode="$2" user="${3:-}" stage env=us roles

  case "$user" in
    *staging*) stage=staging ;;
    *sandbox*) stage=sandbox ;;
    *prod*) stage=prod ;;
    *)
      case "$db" in
        staging-*) stage=staging ;;
        sandbox-*|prod-pg-sandbox*|prod-pg-ledgie-mixed) stage=sandbox ;;
        *) stage=prod ;;
      esac
      ;;
  esac

  case "$db" in
    *-uk-*) env=uk ;;
    *-europe-*) env=eu ;;
  esac

  roles=$(roles_for "$stage" "$env")
  if [[ "$mode" == "rw" ]]; then
    echo "${roles#* }"
  else
    echo "${roles%% *}"
  fi
}

print_roles_table() {
  print_role_row "$DIM" "STAGING" "READ-ONLY" "READ-WRITE"
  print_role_row "" "EU, UK, US" "staging-databases-readonly" "staging-databases-readwrite"
  printf '\n'
  print_role_row "$DIM" "SANDBOX" "READ-ONLY" "READ-WRITE"
  print_role_row "" "EU, US" "sandbox-databases-readonly" "sandbox-databases-readwrite"
  print_role_row "" "UK" "team-uk-databases-readonly" "team-uk-databases-readwrite"
  printf '\n'
  print_role_row "$DIM" "PRODUCTION" "READ-ONLY" "READ-WRITE"
  print_role_row "" "EU, US" "prod-databases-readonly" "prod-databases-readwrite"
  print_role_row "" "UK" "team-uk-databases-readonly" "team-uk-databases-readwrite"
  printf '  %sUK roles are short-lived: 30 min read-only, 15 min read-write.%s\n' "$DIM" "$RESET"
}

show_roles() {
  setup_colors

  if [[ -z "${1:-}" ]]; then
    print_section "▸" "ROLES BY ENVIRONMENT"
    print_roles_table
    printf '\n  %sdbcli roles <staging|sandbox|prod> <us|eu|uk>%s\n\n' "$DIM" "$RESET"
    return 0
  fi

  local stage env roles ro rw envs
  if ! stage=$(normalize_stage "$1"); then
    echo "Unknown stage '$1'. Use staging, sandbox or prod." >&2
    exit 1
  fi

  envs="us eu uk"
  if [[ -n "${2:-}" ]]; then
    if ! envs=$(normalize_env "$2"); then
      echo "Unknown env '$2'. Use us, eu or uk." >&2
      exit 1
    fi
  fi

  print_section "▸" "ROLES ($stage)"
  print_role_row "$DIM" "ENV" "READ-ONLY" "READ-WRITE"
  for env in $envs; do
    roles=$(roles_for "$stage" "$env")
    ro=${roles%% *}
    rw=${roles#* }
    print_role_row "" "$(tr '[:lower:]' '[:upper:]' <<<"$env")" "$ro" "$rw"
  done

  if [[ -n "${2:-}" ]]; then
    printf '\n  %sRequest read-only:%s\n' "$BOLD" "$RESET"
    printf '%s%s%s\n' "$BLUE" "$(print_request_cmd "$ro")" "$RESET"
    printf '\n  %sRequest read-write:%s\n' "$BOLD" "$RESET"
    printf '%s%s%s\n' "$BLUE" "$(print_request_cmd "$rw")" "$RESET"
  fi
  printf '\n'
}

# Jira reason the auto-approver accepts. Set DBCLI_JIRA=NMW-1115 to skip the placeholder.
request_reason() {
  echo "https://alpaca.atlassian.net/browse/${DBCLI_JIRA:-<JIRA>}"
}

check_teleport_access() {
  local db="$1" user="$2" mode="$3" json allowed role

  command -v tsh >/dev/null 2>&1 || return 0
  command -v jq >/dev/null 2>&1 || return 0
  json=$(tsh db ls --format=json 2>/dev/null) || return 0
  [[ -z "$json" ]] && return 0

  allowed=$(jq -r --arg db "$db" '.[] | select(.metadata.name == $db) | (.users.allowed // [])[]' <<<"$json")
  if grep -qxF -- "$user" <<<"$allowed"; then
    return 0
  fi

  local other=rw other_resolved other_user
  [[ "$mode" == "rw" ]] && other=ro
  if other_resolved=$(profile_for "$db" "$other" 2>/dev/null); then
    other_user=${other_resolved##*$'\t'}
    if grep -qxF -- "$other_user" <<<"$allowed"; then
      echo "Teleport does not allow '$user' ($mode) on $db, but your session allows $other ('$other_user')." >&2
      echo "  dbcli connect $db $other" >&2
      echo "  dbcli $db $other   # if the $other tunnel is already up" >&2
      return 1
    fi
  fi

  role=$(role_for_database "$db" "$mode" "$user")
  echo "Teleport does not allow '$user' on $db right now." >&2
  echo "Request the role, wait for the approval, then retry:" >&2
  print_request_cmd "$role" >&2
  return 1
}

connect_tunnel() {
  local db="${1:-}" mode resolved profile user tmp

  if [[ -z "$db" ]]; then
    echo "Usage: dbcli connect <database> [ro|rw]" >&2
    exit 1
  fi

  mode=$(parse_mode "${2:-ro}") || exit 1
  resolved=$(profile_for "$db" "$mode") || exit 1
  profile=${resolved%%$'\t'*}
  user=${resolved##*$'\t'}

  check_teleport_access "$db" "$user" "$mode" || exit 1

  echo "Connecting $db as $user (profile: $profile)"

  sudo db-fwd stop --db "$db" >/dev/null 2>&1 || true

  # db-fwd reuses the recent selection over the profile, so clear it before connecting.
  if [[ -f "$STATE" ]]; then
    tmp=$(mktemp "${TMPDIR:-/tmp}/dbcli-state.XXXXXX")
    if jq --arg profile "$profile" --arg db "$db" '
          .last_profile = $profile
          | .recent_selections = [(.recent_selections // [])[] | select(.database != $db)]
        ' "$STATE" >"$tmp"; then
      mv "$tmp" "$STATE"
    else
      rm -f "$tmp"
      echo "Failed to update $STATE" >&2
      exit 1
    fi
  fi

  sudo db-fwd connect "$db"

  db-fwd connection-info --db "$db" --user "$user"
}

open_pgcli() {
  local DB="$1"
  local MODE URL RESOLVED USER_NAME

  MODE=$(parse_mode "${2:-ro}") || exit 1
  RESOLVED=$(profile_for "$DB" "$MODE") || exit 1
  USER_NAME=${RESOLVED##*$'\t'}

  if ! URL=$(db-fwd connection-info --db "$DB" --user "$USER_NAME" --id postgres-url 2>/dev/null); then
    echo "No active $MODE session for '$DB'. Start the tunnel first:" >&2
    echo "  dbcli connect $DB $MODE" >&2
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
  roles|role)
    show_roles "${2:-}" "${3:-}"
    ;;
  active|sessions)
    list_active_sessions
    ;;
  config|edit)
    open_config
    ;;
  connect)
    connect_tunnel "${2:-}" "${3:-ro}"
    ;;
  *)
    open_pgcli "$1" "${2:-ro}"
    ;;
esac
