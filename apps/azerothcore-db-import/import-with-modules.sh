#!/usr/bin/env bash
set -eo pipefail

# Module SQL is applied by dbimport itself, like the core updates: each file once, recorded by name and
# hash in the `updates` table of its database (state MODULE), and again only when its content changes.
# Module files are written to be applied once (a plain CREATE TABLE, INSERT, ADD PRIMARY KEY), so they
# must not be re-run on every import.
#
# Databases imported before this script used dbimport had every module file re-applied on each run and
# have no MODULE rows. For them this run switches over:
#   1. dbimport without modules, as before;
#   2. every module file with --force, as before. An error other than "this is already there" stops the
#      run before anything is recorded, so the next run starts the switch-over again;
#   3. once every untracked database applied cleanly, one INSERT per database of a MODULE row per file,
#      with the hash dbimport would compute for the file just applied, so a later image with a changed
#      file of the same name gets it applied, not just recorded;
#   4. dbimport with modules, which now finds every module file applied and unchanged.
# A new database takes the same path on its first run.

MODULES_DIR=/azerothcore/modules
DBIMPORT=/azerothcore/env/dist/bin/dbimport
# The modules copied into the image by the Dockerfile.
MODULES=(mod-ah-bot mod-solocraft mod-transmog)
# MySQL errors a module file gives when what it creates is already there (table, column, key, row,
# primary key). The old script re-applied every file on each run, so these are expected once more.
ALREADY_APPLIED_ERRORS='1050|1060|1061|1062|1068'

IFS=';' read -r whost wport wuser wpass wdb <<< "${AC_WORLD_DATABASE_INFO}"
IFS=';' read -r ahost aport auser apass adb <<< "${AC_LOGIN_DATABASE_INFO}"
IFS=';' read -r chost cport cuser cpass cdb <<< "${AC_CHARACTER_DATABASE_INFO}"

# Module SQL directories of one database, as dbimport finds them: modules/<module>/data/sql/<dir> where
# <dir> contains the database's name (auth, world or characters).
module_sql_dirs() {
  local kind="$1" module dir
  for module in "${MODULES[@]}"; do
    for dir in "$MODULES_DIR/$module"/data/sql/*/; do
      [ -d "$dir" ] || continue
      case "$(basename "$dir")" in
        *"$kind"*) echo "${dir%/}" ;;
      esac
    done
  done
}

module_sql_files() {
  local kind="$1" dir
  while IFS= read -r dir; do
    find "$dir" -name "*.sql" -type f | sort
  done < <(module_sql_dirs "$kind")
}

# run_sql <host> <port> <user> <pass> <db> [mysql args...]: output without column names. The client's
# warning about a password on the command line is dropped; other errors go to stderr. Returns mysql's status.
run_sql() {
  local host="$1" port="$2" user="$3" pass="$4" db="$5" rc
  shift 5
  {
    mysql -h"$host" -P"$port" -u"$user" -p"$pass" --batch --skip-column-names "$@" "$db" 2>&1 1>&3 3>&- \
      | { grep -v "mysql: \[Warning\]" || true; } >&2
    rc=${PIPESTATUS[0]}
  } 3>&1
  return "$rc"
}

# True when every module file of the database is tracked by dbimport: it has no module files, or its
# `updates` table has MODULE rows. False for a database that does not exist yet.
is_tracked() {
  local kind="$1" host="$2" port="$3" user="$4" pass="$5" db="$6" count
  [ -n "$(module_sql_files "$kind")" ] || return 0
  count=$(run_sql "$host" "$port" "$user" "$pass" "$db" \
    -e "SELECT COUNT(*) FROM \`updates\` WHERE \`state\` = 'MODULE'" 2>/dev/null) || return 1
  [ "${count:-0}" -gt 0 ]
}

# Applies one file with --force. Fails on any error other than ALREADY_APPLIED_ERRORS, and when mysql
# fails without printing an error.
apply_file() {
  local f="$1" host="$2" port="$3" user="$4" pass="$5" db="$6" out rc=0 unexpected
  echo "  >> $(basename "$f")"
  out=$(run_sql "$host" "$port" "$user" "$pass" "$db" --force < "$f" 2>&1) || rc=$?
  [ -z "$out" ] || printf '%s\n' "$out" | grep -v '^$' || true
  unexpected=$(printf '%s\n' "$out" | grep -E '^ERROR' | grep -Ev "^ERROR ($ALREADY_APPLIED_ERRORS) " || true)
  if [ -n "$unexpected" ] || { [ "$rc" -ne 0 ] && ! grep -q '^ERROR' <<< "$out"; }; then
    echo "!! $(basename "$f") failed in $db (mysql exit $rc): nothing recorded, the next run starts the switch-over again" >&2
    return 1
  fi
}

# Step 2 for one database: apply every module file.
apply_all() {
  local kind="$1" host="$2" port="$3" user="$4" pass="$5" db="$6" f
  while IFS= read -r f; do
    apply_file "$f" "$host" "$port" "$user" "$pass" "$db" || return 1
  done < <(module_sql_files "$kind")
}

# dbimport's hash of an update file: SHA1 of its bytes in upper-case hex (UpdateFetcher, ByteArrayToHexStr).
update_hash() {
  local sum
  sum=$(sha1sum "$1") || return 1
  sum=${sum%% *}
  echo "${sum^^}"
}

# Step 3 for one database: record every module file with its hash, in one INSERT, so a database has either
# all of its rows or none.
record_all() {
  local kind="$1" host="$2" port="$3" user="$4" pass="$5" db="$6" f name hash values=""
  while IFS= read -r f; do
    name=$(basename "$f")
    hash=$(update_hash "$f") || return 1
    values+="${values:+, }('${name//\'/\'\'}', '$hash', 'MODULE', 0)"
  done < <(module_sql_files "$kind")
  [ -n "$values" ] || return 0
  run_sql "$host" "$port" "$user" "$pass" "$db" -e \
    "INSERT IGNORE INTO \`updates\` (\`name\`, \`hash\`, \`state\`, \`speed\`) VALUES $values"
}

dbimport_with_modules() {
  AC_UPDATES_ALLOWED_MODULES=$(IFS=,; echo "${MODULES[*]}") \
  AC_UPDATES_ALLOW_REHASH=1 \
    "$DBIMPORT"
}

all_tracked() {
  is_tracked auth "$ahost" "$aport" "$auser" "$apass" "$adb" \
    && is_tracked world "$whost" "$wport" "$wuser" "$wpass" "$wdb" \
    && is_tracked characters "$chost" "$cport" "$cuser" "$cpass" "$cdb"
}

if all_tracked; then
  echo "==> Running AzerothCore database import (with module SQL: ${MODULES[*]})..."
  dbimport_with_modules
  exit 0
fi

echo "==> Running AzerothCore database import (without module SQL)..."
# An empty list turns module SQL off, also in a dbimport built with modules (its default is "all").
AC_UPDATES_ALLOWED_MODULES="" "$DBIMPORT"

echo "==> Module SQL is not tracked by dbimport yet: applying it once and recording it..."
# Untracked databases, as "<kind> <host> <port> <user> <pass> <db>" argument lists. Every one of them is
# applied before any is recorded, so a failure leaves all of them untracked for the next run.
untracked=()
is_tracked auth "$ahost" "$aport" "$auser" "$apass" "$adb" \
  || untracked+=("auth;$ahost;$aport;$auser;$apass;$adb")
is_tracked world "$whost" "$wport" "$wuser" "$wpass" "$wdb" \
  || untracked+=("world;$whost;$wport;$wuser;$wpass;$wdb")
is_tracked characters "$chost" "$cport" "$cuser" "$cpass" "$cdb" \
  || untracked+=("characters;$chost;$cport;$cuser;$cpass;$cdb")

for entry in "${untracked[@]}"; do
  IFS=';' read -r kind host port user pass db <<< "$entry"
  apply_all "$kind" "$host" "$port" "$user" "$pass" "$db" || exit 1
done
for entry in "${untracked[@]}"; do
  IFS=';' read -r kind host port user pass db <<< "$entry"
  record_all "$kind" "$host" "$port" "$user" "$pass" "$db" || exit 1
done

echo "==> Checking the recorded module SQL (dbimport with modules)..."
dbimport_with_modules

echo "==> Module SQL import complete!"
