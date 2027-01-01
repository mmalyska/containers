#!/usr/bin/env bash
set -eo pipefail

# Module SQL is applied by dbimport itself, like the core updates: each file once, recorded by name and
# hash in the `updates` table of its database (state MODULE), and again only when its content changes.
# Module files are written to be applied once (a plain CREATE TABLE, INSERT, ADD PRIMARY KEY), so they
# must not be re-run on every import.
#
# Databases imported before this script used dbimport had every module file re-applied on each run and
# have no MODULE rows. For them the run below does what the old script did one last time (dbimport
# without modules, then every module file with --force) and records each file with an empty hash.
# dbimport re-hashes those rows on the next run without applying them (Updates.AllowRehash), and from
# then on applies only new or changed module files. A new database takes the same path on its first run.

MODULES_DIR=/azerothcore/modules
# The modules copied into the image by the Dockerfile.
MODULES=(mod-ah-bot mod-solocraft mod-transmog)

IFS=';' read -r whost wport wuser wpass wdb <<< "${AC_WORLD_DATABASE_INFO}"
IFS=';' read -r ahost aport auser apass adb <<< "${AC_LOGIN_DATABASE_INFO}"
IFS=';' read -r chost cport cuser cpass cdb <<< "${AC_CHARACTER_DATABASE_INFO}"

# Module SQL directories of one database, in the order dbimport finds them: modules/<module>/data/sql/<dir>
# where <dir> contains the database's name (auth, world or characters).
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

# run_sql <host> <port> <user> <pass> <db> [mysql args...]: output without column names, and without the
# client's warning about a password on the command line.
run_sql() {
  local host="$1" port="$2" user="$3" pass="$4" db="$5"
  shift 5
  mysql -h"$host" -P"$port" -u"$user" -p"$pass" --batch --skip-column-names "$@" "$db" \
    2> >(grep -v "mysql: \[Warning\]" >&2)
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

# The old behaviour, once: apply every module file with --force, then record it for dbimport.
apply_and_record() {
  local kind="$1" host="$2" port="$3" user="$4" pass="$5" db="$6" f name
  while IFS= read -r f; do
    echo "  >> $(basename "$f")"
    run_sql "$host" "$port" "$user" "$pass" "$db" --force < "$f" 2>&1 \
      | grep -Ev "^$" || true
  done < <(module_sql_files "$kind")

  while IFS= read -r f; do
    name=$(basename "$f")
    run_sql "$host" "$port" "$user" "$pass" "$db" -e \
      "INSERT IGNORE INTO \`updates\` (\`name\`, \`hash\`, \`state\`, \`speed\`) VALUES ('${name//\'/\'\'}', '', 'MODULE', 0)"
  done < <(module_sql_files "$kind")
}

tracked=true
is_tracked auth "$ahost" "$aport" "$auser" "$apass" "$adb" || tracked=false
is_tracked world "$whost" "$wport" "$wuser" "$wpass" "$wdb" || tracked=false
is_tracked characters "$chost" "$cport" "$cuser" "$cpass" "$cdb" || tracked=false

if $tracked; then
  echo "==> Running AzerothCore database import (with module SQL: ${MODULES[*]})..."
  AC_UPDATES_ALLOWED_MODULES=$(IFS=,; echo "${MODULES[*]}") \
  AC_UPDATES_ALLOW_REHASH=1 \
    /azerothcore/env/dist/bin/dbimport
  exit 0
fi

echo "==> Running AzerothCore database import..."
/azerothcore/env/dist/bin/dbimport

echo "==> Module SQL is not tracked by dbimport yet: applying it once and recording it..."
is_tracked auth "$ahost" "$aport" "$auser" "$apass" "$adb" \
  || apply_and_record auth "$ahost" "$aport" "$auser" "$apass" "$adb"
is_tracked world "$whost" "$wport" "$wuser" "$wpass" "$wdb" \
  || apply_and_record world "$whost" "$wport" "$wuser" "$wpass" "$wdb"
is_tracked characters "$chost" "$cport" "$cuser" "$cpass" "$cdb" \
  || apply_and_record characters "$chost" "$cport" "$cuser" "$cpass" "$cdb"

echo "==> Module SQL import complete!"
