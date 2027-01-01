#!/bin/sh
# =============================================================================
#  FreePLM installer for Linux (Docker)
# =============================================================================
#  Installs FreePLM in Docker with one command:
#
#    curl -fsSL https://raw.githubusercontent.com/cadtoolbox/FreePLM.app/main/install.sh | sudo sh
#
#  With options:
#
#    curl -fsSL .../install.sh | sudo sh -s -- --port 8080 --admin-email you@example.com
#
#  It installs Docker if it's missing, writes docker-compose.yml and .env to
#  /opt/freeplm, creates the first administrator with a random password, starts
#  FreePLM and prints the address and sign-in. With systemd, it also sets up a
#  watcher so Settings > Updates > Update now works. Run it again to update.
#  With --report, FreePLM sends anonymous usage and error reports, and this
#  installer reports a failed install (the step and the error, no addresses).
#  Run with --help for the options.
# =============================================================================

set -eu

CONTAINER="freeplm"
# The installer's version, filled in when it's published to FreePLM.app.
INSTALLER_VERSION="00.000.114"
REPORT_URL="${FREEPLM_REPORT_URL:-https://telemetry.freeplm.app/v1/report}"
REPORT=""
STEP="options"
FAIL_MSG=""

say()  { printf '%s\n' "$*"; }
step() { printf '\n==> %s\n' "$*"; }
fail() { FAIL_MSG="$*"; printf '\nError: %s\n' "$*" >&2; exit 1; }

usage() {
    cat <<'EOF'
FreePLM installer for Linux (Docker)

Usage: install.sh [options]      (as root, e.g. with sudo)

  --port N            Port FreePLM answers on. Default: 80, or 8080 when 80 is in use.
  --https-port N      Port for HTTPS on this server, such as 443. Writes
                      docker-compose.override.yml; then turn on HTTPS and add
                      the certificate in Settings > Server.
  --dir PATH          Folder for docker-compose.yml and .env. Default: /opt/freeplm
  --channel NAME      latest (releases, default), development (pre-releases),
                      or a version such as 00.000.067 to stay on it.
  --admin-user NAME   First administrator's user name. Default: admin
  --admin-email ADDR  First administrator's email. Default: admin@localhost
  --timezone ZONE     Time zone, such as Europe/Berlin. Default: the server's.
  --database NAME     sqlite (built in, the default) or postgresql, for a new install.
  --with-postgres     PostgreSQL in a container of its own next to FreePLM, with a
                      random password: nothing else to fill in.
  --db-host HOST      Your own PostgreSQL server instead (with --database postgresql),
                      and the port (5432), database (freeplm) and user (freeplm):
  --db-port N, --db-name NAME, --db-user USER
  --db-password-file FILE
                      A file holding that user's password. Without it, you're asked.
  --image NAME        Image without the tag. Default: ghcr.io/cadtoolbox/freeplm
  --report            Send anonymous usage and error reports to help improve
                      FreePLM (off unless you add this). A failed install is
                      reported too: the step and the error, no addresses or names.
  --no-report         Don't send reports (turns them off when updating).
  -h, --help          Show this help.

Run it again in the same folder to update FreePLM to the newest image of its
channel. Your data and settings are kept.
EOF
}

# --- Helpers -----------------------------------------------------------------

# True when something on this machine already listens on TCP port $1.
port_in_use() {
    if command -v ss >/dev/null 2>&1; then
        ss -Hltn "sport = :$1" 2>/dev/null | grep -q .
    elif command -v netstat >/dev/null 2>&1; then
        netstat -ltn 2>/dev/null | awk '{print $4}' | grep -Eq "[:.]$1\$"
    else
        return 1
    fi
}

server_timezone() {
    tz=""
    if command -v timedatectl >/dev/null 2>&1; then
        tz=$(timedatectl show -p Timezone --value 2>/dev/null || true)
    fi
    if [ -z "$tz" ] && [ -f /etc/timezone ]; then
        tz=$(head -n 1 /etc/timezone)
    fi
    if [ -z "$tz" ] && [ -L /etc/localtime ]; then
        tz=$(readlink /etc/localtime | sed 's|.*/zoneinfo/||')
    fi
    printf '%s' "${tz:-UTC}"
}

# A random password FreePLM accepts: 18 random letters and digits, plus an
# uppercase letter, a lowercase letter and a digit.
random_password() {
    r=$(LC_ALL=C tr -dc 'A-Za-z0-9' </dev/urandom | head -c 18)
    printf '%sKq7' "$r"
}

server_address() {
    ip=$(hostname -I 2>/dev/null | awk '{print $1}')
    [ -n "$ip" ] || ip=$(hostname 2>/dev/null || echo localhost)
    if [ "$1" = "80" ]; then printf 'http://%s' "$ip"; else printf 'http://%s:%s' "$ip" "$1"; fi
}

# Reads one value from the .env file.
env_value() {
    sed -n "s/^$1=//p" "$DIR/.env" | tail -n 1
}

# --- Database ----------------------------------------------------------------
# FREEPLM_DATABASE in .env: empty for SQLite, "postgresql" for a server of the
# administrator's own, "postgresql-container" for the one --with-postgres adds.
# The password is only in secrets/db_password. Containers read it as different
# users, so the file is readable and its folder is root's only.

# Checks the options and fills in the defaults, before anything is changed.
check_database_options() {
    case "$DATABASE" in
        ''|sqlite|postgresql) ;;
        postgres) DATABASE=postgresql ;;
        *) fail "--database must be sqlite or postgresql." ;;
    esac
    external="$DB_HOST$DB_PORT$DB_NAME$DB_USER$DB_PASSWORD_FILE"
    if [ "$WITH_POSTGRES" = "yes" ]; then
        [ "$DATABASE" != "sqlite" ] || fail "--with-postgres and --database sqlite don't go together."
        [ -z "$external" ] || fail "--with-postgres sets up its own server: leave out the --db- options."
        DATABASE=postgresql-container
        return 0
    fi
    if [ "$DATABASE" != "postgresql" ]; then
        [ -z "$external" ] || fail "The --db- options need --database postgresql."
        DATABASE=""
        return 0
    fi
    [ -n "$DB_HOST" ] || fail "--database postgresql needs --db-host with your PostgreSQL server, or --with-postgres to set one up here."
    DB_PORT="${DB_PORT:-5432}"; DB_NAME="${DB_NAME:-freeplm}"; DB_USER="${DB_USER:-freeplm}"
    case "$DB_PORT" in *[!0-9]*) fail "--db-port needs a number, such as 5432." ;; esac
    if [ "$DB_PORT" -lt 1 ] || [ "$DB_PORT" -gt 65535 ]; then fail "--db-port must be between 1 and 65535."; fi
    case "$DB_HOST" in
        localhost|127.*|::1) fail "FreePLM runs in a container, where $DB_HOST is the container itself. Give this server's name or IP address in --db-host." ;;
    esac
    # They go in .env and in a connection string.
    for value in "$DB_HOST" "$DB_NAME" "$DB_USER"; do
        case "$value" in
            *[!A-Za-z0-9._:@-]*) fail "\"$value\" can't be used: only letters, digits and . _ : @ - in --db-host, --db-name and --db-user." ;;
        esac
    done
    if [ -n "$DB_PASSWORD_FILE" ] && [ ! -s "$DB_PASSWORD_FILE" ]; then
        fail "--db-password-file: $DB_PASSWORD_FILE doesn't exist or is empty."
    fi
    # The installer changes to its own folder before it reads the file.
    case "$DB_PASSWORD_FILE" in ''|/*) ;; *) DB_PASSWORD_FILE="$PWD/$DB_PASSWORD_FILE" ;; esac
}

write_db_password() {
    mkdir -p "$DIR/secrets"
    chmod 700 "$DIR/secrets"
    printf '%s' "$1" >"$DIR/secrets/db_password"
    chmod 644 "$DIR/secrets/db_password"
}

# The password of the administrator's own server: from the file, or asked for on the
# terminal (the script itself may be coming in on standard input).
read_db_password() {
    if [ -n "$DB_PASSWORD_FILE" ]; then
        db_password=$(cat "$DB_PASSWORD_FILE")
    else
        ( : </dev/tty ) 2>/dev/null || fail "Give the database password in a file with --db-password-file."
        printf 'Password of the PostgreSQL user %s on %s: ' "$DB_USER" "$DB_HOST" >/dev/tty
        stty -echo </dev/tty
        IFS= read -r db_password </dev/tty || true
        stty echo </dev/tty
        printf '\n' >/dev/tty
    fi
    [ -n "$db_password" ] || fail "The database password is empty."
    write_db_password "$db_password"
}

# Compose's name for this folder's project, which its volumes' names start with.
compose_project() {
    basename "$DIR" | tr '[:upper:]' '[:lower:]' | sed -e 's/[^a-z0-9_-]//g' -e 's/^[_-]*//'
}

# --with-postgres: the password is made once. A volume left by an earlier install still
# has the earlier one, so without that file a new password would never work.
make_db_password() {
    [ ! -s "$DIR/secrets/db_password" ] || return 0
    volume="$(compose_project)_freeplm-db"
    if docker volume inspect "$volume" >/dev/null 2>&1; then
        fail "The Docker volume $volume holds a database from an earlier install, and its password ($DIR/secrets/db_password) is missing. Put that file back, or, if you don't need that data, remove the volume (docker volume rm $volume)."
    fi
    write_db_password "$(random_password)"
}

# Asks FreePLM itself whether it can use the server, before anything is installed.
check_db_connection() {
    image="${IMAGE:-ghcr.io/cadtoolbox/freeplm}:${CHANNEL:-latest}"
    if [ "${FREEPLM_SKIP_PULL:-}" != "1" ]; then
        STEP="pull-image"
        docker pull "$image"
    fi
    STEP="database"
    step "Checking the connection to PostgreSQL on $DB_HOST"
    code=0
    answer=$(timeout 120 docker run --rm --pull never -v "$DIR/secrets/db_password:/run/secrets/freeplm_db_password:ro" \
        -e FreePLM__Database__Provider=PostgreSql \
        -e "ConnectionStrings__DefaultConnection=$(db_connection)" \
        -e FreePLM__Database__PasswordFile=/run/secrets/freeplm_db_password \
        "$image" --check-database 2>&1) || code=$?
    [ "$code" != "124" ] || fail "This version of FreePLM ($image) didn't answer the database check. It may be too old for PostgreSQL."
    # The driver looks for a Kerberos library, which the image doesn't have or need.
    answer=$(printf '%s\n' "$answer" | grep -v libgssapi_krb5 || true)
    if [ "$code" != "0" ]; then
        rm -f "$DIR/secrets/db_password"
        fail "$answer Nothing was installed. Correct it and run this again."
    fi
    say "$answer"
}

# No Kerberos encryption: the image has no library for it, and looking for it logs an error.
db_connection() {
    printf 'Host=%s;Port=%s;Database=%s;Username=%s;GSS Encryption Mode=Disable' "$DB_HOST" "$DB_PORT" "$DB_NAME" "$DB_USER"
}

# --- Failure report (only with --report) -------------------------------------

# Takes out what could identify the server or a person (email and IP addresses,
# home folders, the generated password), shortens it and makes it safe in JSON.
scrub() {
    out=$(printf '%s' "$1" | tr '\n\r\t' '   ' | tr -d '\000-\037' |
        sed -e 's/[A-Za-z0-9._%+-]*@[A-Za-z0-9.-]*/<email>/g' \
            -e 's/[0-9]\{1,3\}\.[0-9]\{1,3\}\.[0-9]\{1,3\}\.[0-9]\{1,3\}/<ip>/g' \
            -e 's|/home/[^/ ]*|/home/<user>|g')
    if [ -n "${PASSWORD:-}" ]; then
        out=$(printf '%s' "$out" | sed "s/$PASSWORD/<password>/g")
    fi
    # The PostgreSQL server's name, database and user, except FreePLM's own default names.
    db_values="${DB_HOST:-} ${DB_NAME:-} ${DB_USER:-}"
    if [ -f "$DIR/.env" ]; then
        db_values="$db_values $(env_value FREEPLM_DB_CONNECTION | sed -e 's/;GSS.*//' -e 's/[A-Za-z]*=//g' -e 's/;/ /g')"
    fi
    for value in $db_values; do
        case "$value" in
            freeplm|postgres) ;;
            *[!0-9]*) out=$(printf '%s' "$out" | sed "s/$(printf '%s' "$value" | sed 's/\./\\./g')/<database>/g") ;;
        esac
    done
    printf '%s' "$out" | head -c 1500 | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g'
}

os_name() {
    case "$(uname -m)" in
        x86_64|amd64)  printf 'linux-amd64' ;;
        aarch64|arm64) printf 'linux-arm64' ;;
        *)             printf 'linux-other' ;;
    esac
}

# Sends one report; gives up after 10 seconds and never stops the installer.
send_report() {
    if command -v curl >/dev/null 2>&1; then
        curl -fsS --max-time 10 -H 'Content-Type: application/json' --data "$1" "$REPORT_URL" >/dev/null 2>&1
    elif command -v wget >/dev/null 2>&1; then
        wget -q -T 10 -O /dev/null --header='Content-Type: application/json' --post-data="$1" "$REPORT_URL" >/dev/null 2>&1
    else
        return 1
    fi
}

# Runs when the installer exits. With --report, a failure is reported under a
# random site ID made for this one report.
on_exit() {
    code=$?
    [ "$code" -ne 0 ] || return 0
    [ "$REPORT" = "yes" ] || return 0
    # Wrong options, not root or an unsupported system: nothing to report.
    [ "$STEP" != "options" ] || return 0
    id=$(cat /proc/sys/kernel/random/uuid 2>/dev/null) || return 0
    json=$(printf '{"v":1,"kind":"install-failed","siteId":"%s","version":"%s","installKind":"Docker","os":"%s","sentUtc":"%s","source":"install.sh","step":"%s","exitCode":%s,"message":"%s"}' \
        "$id" "$INSTALLER_VERSION" "$(os_name)" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$STEP" "$code" "$(scrub "${FAIL_MSG:-exit code $code}")")
    if send_report "$json"; then
        printf 'Sent an anonymous report of this failure (step: %s). Thank you.\n' "$STEP" >&2
    fi
    return 0
}

install_docker() {
    step "Installing Docker (from get.docker.com)"
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL https://get.docker.com -o /tmp/get-docker.sh
    elif command -v wget >/dev/null 2>&1; then
        wget -qO /tmp/get-docker.sh https://get.docker.com
    else
        fail "curl or wget is needed to install Docker. Install one, or install Docker yourself, and run this again."
    fi
    sh /tmp/get-docker.sh
    rm -f /tmp/get-docker.sh
}

write_compose_file() {
    # Keep in step with docker-compose.yml in the FreePLM repository.
    cat >"$DIR/docker-compose.yml" <<'EOF'
# FreePLM with Docker, written by install.sh. Settings are in .env.
# Updating: run install.sh again, or: docker compose pull && docker compose up -d
# All data (database, files, keys, logs) is in the freeplm-data volume. Back it up.
services:
  freeplm:
    image: ${FREEPLM_IMAGE:-ghcr.io/cadtoolbox/freeplm}:${FREEPLM_TAG:-latest}
    container_name: freeplm
    restart: always
    stop_grace_period: 45s
    ports:
      - "${FREEPLM_HTTP_PORT:-8080}:8080"
    volumes:
      - freeplm-data:/data
    environment:
      TZ: ${TZ:-UTC}
      # The first administrator, used only while the site has no users (then ignored).
      FreePLM__Setup__AdminUserName: ${FREEPLM_ADMIN_USERNAME:-}
      FreePLM__Setup__AdminEmail: ${FREEPLM_ADMIN_EMAIL:-}
      FreePLM__Setup__AdminPassword: ${FREEPLM_ADMIN_PASSWORD:-}
      # Settings > Updates > Update now: true when the update watcher below is set up.
      FreePLM__Updates__DockerUpdater: ${FREEPLM_UPDATER:-false}
      # Where FreePLM looks for updates; empty means FreePLM.app.
      FreePLM__Updates__FeedUrl: ${FREEPLM_UPDATE_FEED:-}
      # Anonymous usage and error reports: true or false; empty lets an administrator
      # decide in Settings > Diagnostics.
      FreePLM__Telemetry__Enabled: ${FREEPLM_TELEMETRY:-}
      FreePLM__Telemetry__Endpoint: ${FREEPLM_REPORT_URL:-}
      # Built-in HTTPS (Settings > Server). FreePLM listens on 8443 inside the container; the port
      # on this server is in docker-compose.override.yml (install.sh --https-port writes it).
      FreePLM__Https__PublicPort: ${FREEPLM_HTTPS_PORT:-}
      # A certificate on the volume, such as /data/certs/fullchain.pem and privkey.pem (or upload one).
      FreePLM__Https__CertificatePath: ${FREEPLM_HTTPS_CERT:-}
      FreePLM__Https__KeyPath: ${FREEPLM_HTTPS_KEY:-}
      # Behind a reverse proxy that handles HTTPS: true, and the proxy's addresses or ranges.
      FreePLM__Proxy__Enabled: ${FREEPLM_PROXY:-}
      FreePLM__Proxy__KnownProxies: ${FREEPLM_PROXY_TRUST:-}
EOF
    database=$(env_value FREEPLM_DATABASE)
    if [ -n "$database" ]; then
        cat >>"$DIR/docker-compose.yml" <<'EOF'
      # The database: PostgreSQL. Its password is in secrets/db_password.
      FreePLM__Database__Provider: PostgreSql
      ConnectionStrings__DefaultConnection: ${FREEPLM_DB_CONNECTION}
      FreePLM__Database__PasswordFile: /run/secrets/freeplm_db_password
    secrets:
      - freeplm_db_password
EOF
    fi
    if [ "$database" = "postgresql-container" ]; then
        cat >>"$DIR/docker-compose.yml" <<'EOF'
    depends_on:
      postgres:
        condition: service_healthy
EOF
    fi
    cat >>"$DIR/docker-compose.yml" <<'EOF'
    healthcheck:
      test: ["CMD", "dotnet", "FreePLM.Web.dll", "--healthcheck"]
      interval: 30s
      timeout: 10s
      start_period: 90s
      retries: 3

EOF
    if [ "$database" = "postgresql-container" ]; then
        # Keep in step with docker-compose.postgres.yml in the FreePLM repository.
        cat >>"$DIR/docker-compose.yml" <<'EOF'
  postgres:
    # Stay on 17: a newer main version can't open the files of an older one (see the admin help).
    image: postgres:17
    container_name: freeplm-postgres
    restart: always
    stop_grace_period: 60s
    volumes:
      - freeplm-db:/var/lib/postgresql/data
    environment:
      POSTGRES_DB: freeplm
      POSTGRES_USER: freeplm
      POSTGRES_PASSWORD_FILE: /run/secrets/freeplm_db_password
    secrets:
      - freeplm_db_password
    healthcheck:
      test: ["CMD", "pg_isready", "-h", "127.0.0.1", "-U", "freeplm", "-d", "freeplm"]
      interval: 5s
      timeout: 5s
      start_period: 60s
      retries: 10

EOF
    fi
    {
        say "volumes:"
        say "  freeplm-data:"
        [ "$database" != "postgresql-container" ] || say "  freeplm-db:"
        if [ -n "$database" ]; then
            say ""
            say "secrets:"
            say "  freeplm_db_password:"
            say "    file: ./secrets/db_password"
        fi
    } >>"$DIR/docker-compose.yml"
}

# HTTPS: the port on this server goes in docker-compose.override.yml, which Compose reads with
# docker-compose.yml. A file without the marker is the administrator's own and is never changed.
OVERRIDE_MARK="# Written by install.sh --https-port."
write_https_override() {
    [ -n "$HTTPS_PORT" ] || return 0
    if [ -f "$DIR/docker-compose.override.yml" ] && ! grep -qF "$OVERRIDE_MARK" "$DIR/docker-compose.override.yml"; then
        fail "$DIR/docker-compose.override.yml exists and wasn't written by this installer. Add the HTTPS port there yourself (\"$HTTPS_PORT:8443\" under ports) and set FREEPLM_HTTPS_PORT=$HTTPS_PORT in .env."
    fi
    cat >"$DIR/docker-compose.override.yml" <<EOF
$OVERRIDE_MARK
# FreePLM's HTTPS port on this server (it listens on 8443 inside the container).
# Turn on HTTPS and add the certificate in Settings > Server.
services:
  freeplm:
    ports:
      - "$HTTPS_PORT:8443"
EOF
    set_env_value FREEPLM_HTTPS_PORT "$HTTPS_PORT"
}

# Waits until FreePLM answers its health check inside the container.
wait_until_healthy() {
    i=0
    while [ $i -lt 90 ]; do
        if docker exec "$CONTAINER" dotnet FreePLM.Web.dll --healthcheck >/dev/null 2>&1; then
            return 0
        fi
        if [ "$(docker inspect -f '{{.State.Running}}' "$CONTAINER" 2>/dev/null || echo false)" != "true" ] && [ $i -gt 5 ]; then
            break
        fi
        i=$((i + 1))
        sleep 2
    done
    say ""
    say "FreePLM didn't start. The last lines of its log:"
    docker logs --tail 40 "$CONTAINER" 2>&1 || true
    STEP="health"
    printf '\nError: %s\n' "See above, then run this again. Full log: docker logs $CONTAINER" >&2
    # For the failure report (with --report): the last lines of the log, scrubbed.
    FAIL_MSG="FreePLM didn't start: $(docker logs --tail 8 "$CONTAINER" 2>&1 || true)"
    exit 1
}

# Sets one value in the .env file (replacing it), keeping the file private.
set_env_value() {
    sed -i "/^$1=/d" "$DIR/.env"
    say "$1=$2" >>"$DIR/.env"
    chmod 600 "$DIR/.env"
}

# --- Update watcher ----------------------------------------------------------
# Settings > Updates > Update now writes update/request (the image tag) in the
# data volume. A systemd path unit on this server sees it and runs update.sh,
# which pulls the image and recreates the container. The container never gets
# the Docker socket: it can only ask for the newest release or pre-release.

# True when systemd runs this server (not in a container or WSL without it).
have_systemd() {
    command -v systemctl >/dev/null 2>&1 && [ -d /run/systemd/system ]
}

# The folder on this server that holds the container's /data volume.
data_mountpoint() {
    docker inspect -f '{{range .Mounts}}{{if eq .Destination "/data"}}{{.Source}}{{end}}{{end}}' "$CONTAINER" 2>/dev/null
}

# Writes update.sh and the systemd units, and starts watching. Fails (returns 1)
# when the volume can't be found.
install_updater() {
    data=$(data_mountpoint)
    if [ -z "$data" ] || [ ! -d "$data" ]; then
        return 1
    fi
    mkdir -p "$data/update"
    # The app runs as user 1654 in the container (the .NET image's app user).
    chown 1654:1654 "$data/update"
    chmod 755 "$data/update"

    {
        say "#!/bin/sh"
        say "# Written by install.sh: updates FreePLM when Settings > Updates > Update now"
        say "# asks for it (run by freeplm-update.service). Log: $DIR/update.log"
        say "DIR='$DIR'"
        say "DATA='$data'"
        say "CONTAINER='$CONTAINER'"
        say "INSTALLER_VERSION='$INSTALLER_VERSION'"
        cat <<'EOF'
set -u
REQUEST="$DATA/update/request"
LOG="$DIR/update.log"

# When FreePLM can't start after an update it can't report that itself, so this
# does when reports are on (FREEPLM_TELEMETRY=true in .env): the step only, under
# a random ID. A failed download leaves the old version running, which reports it.
report_failure() {
    [ "$(sed -n 's/^FREEPLM_TELEMETRY=//p' "$DIR/.env" | tail -n 1)" = "true" ] || return 0
    url=$(sed -n 's/^FREEPLM_REPORT_URL=//p' "$DIR/.env" | tail -n 1)
    id=$(cat /proc/sys/kernel/random/uuid 2>/dev/null) || return 0
    case "$(uname -m)" in x86_64|amd64) os=linux-amd64 ;; aarch64|arm64) os=linux-arm64 ;; *) os=linux-other ;; esac
    json=$(printf '{"v":1,"kind":"update-failed","siteId":"%s","version":"%s","installKind":"DockerWithUpdater","os":"%s","sentUtc":"%s","step":"%s","message":"%s"}' \
        "$id" "$INSTALLER_VERSION" "$os" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$1" "$2")
    curl -fsS --max-time 10 -H 'Content-Type: application/json' --data "$json" \
        "${url:-https://telemetry.freeplm.app/v1/report}" >/dev/null 2>&1 && log "Sent an anonymous failure report."
    return 0
}

# The status line FreePLM shows: state|time|message. Written to a new file and
# renamed, never through a path the container could have replaced.
status() {
    tmp=$(mktemp "$DATA/update/.status.XXXXXX") || return 0
    printf '%s|%s|%s\n' "$1" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$2" >"$tmp"
    chmod 644 "$tmp"
    mv -f "$tmp" "$DATA/update/status"
}
log() { printf '%s %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$*" >>"$LOG"; }

[ -f "$REQUEST" ] || exit 0
TAG=$(head -c 64 "$REQUEST" | tr -cd 'A-Za-z0-9._-')
rm -f "$REQUEST"
case "$TAG" in
    latest|development) ;;
    *) status "failed" "Unknown update channel."; log "Refused the request: unknown tag."; exit 1 ;;
esac

cd "$DIR" || { status "failed" "The FreePLM folder $DIR is missing."; exit 1; }
log "Updating to the newest image tagged $TAG."
status "running" "Downloading the new image ($TAG)."
OLD_TAG=$(sed -n 's/^FREEPLM_TAG=//p' .env | tail -n 1)
sed -i "s/^FREEPLM_TAG=.*/FREEPLM_TAG=$TAG/" .env
grep -q '^FREEPLM_TAG=' .env || printf 'FREEPLM_TAG=%s\n' "$TAG" >>.env
chmod 600 .env

if [ "${FREEPLM_SKIP_PULL:-}" != "1" ]; then
    # Only FreePLM: PostgreSQL's own updates come with running install.sh again.
    if ! docker compose pull freeplm >>"$LOG" 2>&1; then
        sed -i "s/^FREEPLM_TAG=.*/FREEPLM_TAG=$OLD_TAG/" .env
        status "failed" "Downloading the new image failed, so FreePLM kept the version it had. See $LOG on the server."
        log "docker compose pull failed."
        exit 1
    fi
fi

status "running" "Restarting FreePLM with the new version."
if ! docker compose up -d >>"$LOG" 2>&1; then
    status "failed" "Restarting FreePLM failed. See $LOG on the server."
    log "docker compose up failed."
    report_failure "docker-restart" "docker compose up failed after the update to $TAG."
    exit 1
fi

i=0
while [ $i -lt 90 ]; do
    if docker exec "$CONTAINER" dotnet FreePLM.Web.dll --healthcheck >/dev/null 2>&1; then
        status "done" "The new version is running."
        log "Done."
        exit 0
    fi
    i=$((i + 1))
    sleep 2
done
status "failed" "FreePLM didn't start after the update. Run docker logs $CONTAINER on the server; the database backup is in the backups folder."
log "FreePLM didn't become healthy."
report_failure "docker-health" "FreePLM didn't become healthy after the update to $TAG."
exit 1
EOF
    } >"$DIR/update.sh"
    chmod 700 "$DIR/update.sh"

    {
        say "[Unit]"
        say "Description=FreePLM update (asked for in Settings > Updates)"
        say "After=docker.service"
        say "Requires=docker.service"
        say ""
        say "[Service]"
        say "Type=oneshot"
        say "ExecStart=/bin/sh $DIR/update.sh"
        say "TimeoutStartSec=30min"
        [ "${FREEPLM_SKIP_PULL:-}" != "1" ] || say "Environment=FREEPLM_SKIP_PULL=1"
    } >/etc/systemd/system/freeplm-update.service

    {
        say "[Unit]"
        say "Description=Watch for FreePLM update requests"
        say ""
        say "[Path]"
        say "PathExists=$data/update/request"
        say "Unit=freeplm-update.service"
        say ""
        say "[Install]"
        say "WantedBy=multi-user.target"
    } >/etc/systemd/system/freeplm-update.path

    systemctl daemon-reload
    systemctl enable freeplm-update.path >/dev/null 2>&1
    systemctl restart freeplm-update.path
}

# Sets up the update watcher where systemd runs this server; otherwise Update now
# shows the commands to run instead. Recreates the container when the setting changes.
setup_updater() {
    if have_systemd && install_updater; then
        want=true
        say "Update watcher: on (Settings > Updates > Update now works)."
    else
        want=false
        say "Update watcher: off (this server has no systemd). Update by running this installer again."
    fi
    if [ "$(env_value FREEPLM_UPDATER)" != "$want" ]; then
        set_env_value FREEPLM_UPDATER "$want"
        docker compose up -d >/dev/null
        wait_until_healthy
    fi
}

# --- Main --------------------------------------------------------------------

main() {
    PORT=""
    HTTPS_PORT=""
    DIR="/opt/freeplm"
    CHANNEL=""
    ADMIN_USER="admin"
    ADMIN_EMAIL="admin@localhost"
    TIMEZONE=""
    IMAGE=""
    DATABASE=""
    WITH_POSTGRES=""
    DB_HOST=""
    DB_PORT=""
    DB_NAME=""
    DB_USER=""
    DB_PASSWORD_FILE=""
    case "${FREEPLM_REPORT:-}" in
        1|true|yes)  REPORT="yes" ;;
        0|false|no)  REPORT="no" ;;
    esac
    trap on_exit EXIT

    while [ $# -gt 0 ]; do
        case "$1" in
            --port|--https-port|--dir|--channel|--admin-user|--admin-email|--timezone|--image|\
            --database|--db-host|--db-port|--db-name|--db-user|--db-password-file)
                if [ $# -lt 2 ] || [ -z "$2" ]; then fail "$1 needs a value."; fi ;;
        esac
        case "$1" in
            --port)        PORT="${2:-}"; shift 2 ;;
            --https-port)  HTTPS_PORT="${2:-}"; shift 2 ;;
            --dir)         DIR="${2:-}"; shift 2 ;;
            --channel)     CHANNEL="${2:-}"; shift 2 ;;
            --admin-user)  ADMIN_USER="${2:-}"; shift 2 ;;
            --admin-email) ADMIN_EMAIL="${2:-}"; shift 2 ;;
            --timezone)    TIMEZONE="${2:-}"; shift 2 ;;
            --image)       IMAGE="${2:-}"; shift 2 ;;
            --database)    DATABASE="${2:-}"; shift 2 ;;
            --with-postgres) WITH_POSTGRES="yes"; shift ;;
            --db-host)     DB_HOST="${2:-}"; shift 2 ;;
            --db-port)     DB_PORT="${2:-}"; shift 2 ;;
            --db-name)     DB_NAME="${2:-}"; shift 2 ;;
            --db-user)     DB_USER="${2:-}"; shift 2 ;;
            --db-password-file) DB_PASSWORD_FILE="${2:-}"; shift 2 ;;
            --report)      REPORT="yes"; shift ;;
            --no-report)   REPORT="no"; shift ;;
            -h|--help)     usage; exit 0 ;;
            *)             usage; fail "Unknown option: $1" ;;
        esac
    done

    [ "$(uname -s)" = "Linux" ] || fail "This installer is for Linux. On Windows, use FreePLM-Setup.exe."
    [ "$(id -u)" = "0" ] || fail "Run it as root, for example: curl -fsSL <address of install.sh> | sudo sh"
    case "$(uname -m)" in
        x86_64|amd64|aarch64|arm64) ;;
        *) fail "FreePLM's image is for 64-bit Intel/AMD and ARM processors, not $(uname -m)." ;;
    esac
    if [ -n "$PORT" ]; then
        case "$PORT" in
            ''|*[!0-9]*) fail "--port needs a number, such as 8080." ;;
        esac
        if [ "$PORT" -lt 1 ] || [ "$PORT" -gt 65535 ]; then
            fail "--port must be between 1 and 65535."
        fi
    fi
    if [ -n "$HTTPS_PORT" ]; then
        case "$HTTPS_PORT" in
            ''|*[!0-9]*) fail "--https-port needs a number, such as 443." ;;
        esac
        if [ "$HTTPS_PORT" -lt 1 ] || [ "$HTTPS_PORT" -gt 65535 ]; then
            fail "--https-port must be between 1 and 65535."
        fi
        [ "$HTTPS_PORT" != "$PORT" ] || fail "--https-port must differ from --port."
    fi
    if [ "${#ADMIN_USER}" -lt 3 ] || [ "${#ADMIN_USER}" -gt 50 ]; then
        fail "--admin-user must be 3 to 50 characters."
    fi
    case "$ADMIN_EMAIL" in
        *@*) ;;
        *) fail "--admin-email must be an email address." ;;
    esac
    check_database_options

    # Docker
    if ! command -v docker >/dev/null 2>&1; then
        STEP="docker-install"
        install_docker
    fi
    STEP="docker-start"
    if command -v systemctl >/dev/null 2>&1; then
        # Start Docker now and at every boot, so FreePLM comes back after a restart.
        systemctl enable --now docker >/dev/null 2>&1 || true
    fi
    docker info >/dev/null 2>&1 || fail "Docker is installed but not running. Start it (systemctl start docker) and run this again."
    docker compose version >/dev/null 2>&1 || fail "Docker Compose is missing. Install the docker-compose-plugin package and run this again."

    mkdir -p "$DIR"
    cd "$DIR" || fail "Can't open $DIR."

    # Update: FreePLM was installed here before.
    if [ -f "$DIR/.env" ] && [ -f "$DIR/docker-compose.yml" ]; then
        step "Updating FreePLM in $DIR"
        STEP="update"
        if [ "$DATABASE" != "$(env_value FREEPLM_DATABASE)" ] && [ -n "$DATABASE" ]; then
            say "The database stays as it is: the database options are only for a new install."
        fi
        # Reports: --report or --no-report changes the setting; otherwise it's kept.
        case "$REPORT" in
            yes) set_env_value FREEPLM_TELEMETRY true ;;
            no)  set_env_value FREEPLM_TELEMETRY false ;;
            *)   [ "$(env_value FREEPLM_TELEMETRY)" != "true" ] || REPORT="yes" ;;
        esac
        [ -z "${FREEPLM_REPORT_URL:-}" ] || set_env_value FREEPLM_REPORT_URL "$FREEPLM_REPORT_URL"
        if [ -n "$CHANNEL" ]; then
            sed -i "s/^FREEPLM_TAG=.*/FREEPLM_TAG=$CHANNEL/" "$DIR/.env"
        fi
        if [ -n "$IMAGE" ]; then
            sed -i '/^FREEPLM_IMAGE=/d' "$DIR/.env"
            say "FREEPLM_IMAGE=$IMAGE" >>"$DIR/.env"
        fi
        write_compose_file
        if [ -n "$HTTPS_PORT" ] && [ "$HTTPS_PORT" != "$(env_value FREEPLM_HTTPS_PORT)" ] && port_in_use "$HTTPS_PORT"; then
            fail "Port $HTTPS_PORT is in use. Choose another with --https-port."
        fi
        write_https_override
        # Turn on Update now in the same restart; setup_updater turns it off again if the watcher can't be set up.
        if have_systemd && [ -z "$(env_value FREEPLM_UPDATER)" ]; then
            set_env_value FREEPLM_UPDATER true
        fi
        if [ "${FREEPLM_SKIP_PULL:-}" != "1" ]; then
            STEP="pull-image"
            docker compose pull
        fi
        STEP="start"
        docker compose up -d
        step "Waiting for FreePLM to start"
        wait_until_healthy
        STEP="updater"
        setup_updater
        PORT=$(env_value FREEPLM_HTTP_PORT)
        say ""
        say "FreePLM is updated and running ($(env_value FREEPLM_TAG)): $(server_address "${PORT:-8080}")"
        [ -z "$HTTPS_PORT" ] || say "HTTPS port $HTTPS_PORT is ready: turn on HTTPS and add the certificate in Settings > Server."
        exit 0
    fi

    STEP="checks"
    if docker ps -a --format '{{.Names}}' | grep -qx "$CONTAINER"; then
        fail "A container named $CONTAINER already exists, not installed from $DIR. Use --dir with its folder, or remove it first (docker rm -f $CONTAINER)."
    fi

    # Port: 80 if it's free, otherwise 8080.
    if [ -z "$PORT" ]; then
        if ! port_in_use 80; then
            PORT=80
        elif ! port_in_use 8080; then
            PORT=8080
            say "Port 80 is in use, so FreePLM will answer on port 8080."
        else
            fail "Ports 80 and 8080 are both in use. Choose one with --port."
        fi
    elif port_in_use "$PORT"; then
        fail "Port $PORT is in use. Choose another with --port."
    fi
    if [ -n "$HTTPS_PORT" ] && port_in_use "$HTTPS_PORT"; then
        fail "Port $HTTPS_PORT is in use. Choose another with --https-port."
    fi

    if [ "$DATABASE" = "postgresql-container" ]; then
        if docker ps -a --format '{{.Names}}' | grep -qx "freeplm-postgres"; then
            fail "A container named freeplm-postgres already exists. Remove it first (docker rm -f freeplm-postgres)."
        fi
        make_db_password
    elif [ "$DATABASE" = "postgresql" ]; then
        read_db_password
        check_db_connection
    fi

    [ -n "$TIMEZONE" ] || TIMEZONE=$(server_timezone)
    PASSWORD=$(random_password)

    step "Installing FreePLM in $DIR"
    STEP="settings"
    umask 077
    {
        say "# FreePLM settings, written by install.sh."
        say "FREEPLM_TAG=${CHANNEL:-latest}"
        say "FREEPLM_HTTP_PORT=$PORT"
        say "TZ=$TIMEZONE"
        [ -z "$IMAGE" ] || say "FREEPLM_IMAGE=$IMAGE"
        if [ -n "$DATABASE" ]; then
            say "# The database (its password is in secrets/db_password). Changing these doesn't move any data."
            say "FREEPLM_DATABASE=$DATABASE"
            [ "$DATABASE" = "postgresql" ] || { DB_HOST=postgres; DB_PORT=5432; DB_NAME=freeplm; DB_USER=freeplm; }
            say "FREEPLM_DB_CONNECTION=$(db_connection)"
        fi
        if have_systemd; then say "FREEPLM_UPDATER=true"; else say "FREEPLM_UPDATER=false"; fi
        say "# The first administrator, used once while the site has no users."
        say "FREEPLM_ADMIN_USERNAME=$ADMIN_USER"
        say "FREEPLM_ADMIN_EMAIL=$ADMIN_EMAIL"
        say "FREEPLM_ADMIN_PASSWORD=$PASSWORD"
        say "# Anonymous usage and error reports: true, false, or empty to decide in Settings > Diagnostics."
        case "$REPORT" in
            yes) say "FREEPLM_TELEMETRY=true" ;;
            no)  say "FREEPLM_TELEMETRY=false" ;;
            *)   say "FREEPLM_TELEMETRY=" ;;
        esac
        [ -z "${FREEPLM_REPORT_URL:-}" ] || say "FREEPLM_REPORT_URL=$FREEPLM_REPORT_URL"
    } >"$DIR/.env"
    umask 022
    # The umask isn't enough where the folder has default ACLs (they override it): set the mode.
    chmod 600 "$DIR/.env"
    write_compose_file
    write_https_override

    STEP="pull-image"
    if [ "${FREEPLM_SKIP_PULL:-}" = "1" ]; then
        docker compose up -d --pull never
    else
        docker compose up -d --pull missing
    fi

    STEP="start"
    step "Waiting for FreePLM to start (the first start takes a minute)"
    wait_until_healthy
    STEP="updater"
    setup_updater

    # The password is only needed for the first start: take it out of .env.
    if docker logs "$CONTAINER" 2>&1 | grep -q "Created the first administrator"; then
        sed -i "s/^FREEPLM_ADMIN_PASSWORD=.*/FREEPLM_ADMIN_PASSWORD=/" "$DIR/.env"
        chmod 600 "$DIR/.env"
        ADMIN_CREATED=1
    else
        ADMIN_CREATED=0
    fi

    say ""
    say "============================================================"
    say " FreePLM is running: $(server_address "$PORT")"
    if [ "$ADMIN_CREATED" = "1" ]; then
        say ""
        say " Sign in as:  $ADMIN_USER"
        say " Password:    $PASSWORD"
        say ""
        say " This password is shown only now. Change it after signing in:"
        say " Settings > Accounts, edit $ADMIN_USER, New Password."
    else
        say ""
        say " Open the address above to create the administrator."
    fi
    say "============================================================"
    say ""
    say " Settings:  $DIR/.env"
    say " Update:    Settings > Updates in FreePLM, or run this installer again"
    say " Logs:      docker logs $CONTAINER"
    [ -z "$HTTPS_PORT" ] || say " HTTPS:     port $HTTPS_PORT; turn it on and add the certificate in Settings > Server"
    case "$DATABASE" in
        postgresql-container)
            say " Database:  PostgreSQL, in the freeplm-db Docker volume"
            say "            (password: $DIR/secrets/db_password)"
            say " Data:      the freeplm-data Docker volume (back up both: see Data and backups in the help)" ;;
        postgresql)
            say " Database:  PostgreSQL on $DB_HOST, database $DB_NAME (back it up)"
            say " Data:      the freeplm-data Docker volume (back it up)" ;;
        *)
            say " Data:      the freeplm-data Docker volume (back it up)" ;;
    esac
    if [ "$REPORT" = "yes" ]; then
        say " Reports:   on, anonymous (see Settings > Diagnostics). Thank you."
    else
        say " Reports:   off. To help improve FreePLM, turn on anonymous reports in"
        say "            Settings > Diagnostics."
    fi
}

main "$@"
