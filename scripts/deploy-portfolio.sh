#!/usr/bin/env bash
# Installed as a root-owned helper; do not execute privileged code from the checkout.
set -Eeuo pipefail
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
unset DOCKER_HOST DOCKER_CONTEXT DOCKER_CONFIG DOCKER_TLS_VERIFY DOCKER_CERT_PATH \
  COMPOSE_FILE COMPOSE_PROJECT_NAME COMPOSE_PROFILES COMPOSE_ENV_FILES
export HOME=/root
cd /
umask 022

readonly DEPLOY_USER=pawn2002
readonly BASE=/srv/websites/aryalprabesh.com
readonly SOURCE="$BASE/source"
readonly LIVE="$BASE/public"
readonly COMPOSE=/srv/docker/stacks/portfolio-website/compose.yaml
readonly STATE=/var/lib/portfolio-deploy
readonly EXPECTED_REMOTE=git@github.com:Pawan-EE/aryalprabesh-portfolio.git
BUILD_DIR='' STAGE='' PREVIOUS='' BUILD_CONTAINER='' SUCCEEDED=0

die() { printf 'Deployment stopped: %s\n' "$*" >&2; exit 1; }
as_user() {
  runuser -u "$DEPLOY_USER" -- env -i HOME="$DEPLOY_HOME" USER="$DEPLOY_USER" \
    LOGNAME="$DEPLOY_USER" PATH="$PATH" "$@"
}
repo() { as_user git -c core.hooksPath=/dev/null -C "$SOURCE" "$@"; }
recreate_website() {
  timeout --signal=TERM --kill-after=15s 120s \
    docker --host unix:///var/run/docker.sock compose --env-file /dev/null \
    --project-name portfolio-website -f "$COMPOSE" \
    up -d --no-deps --force-recreate --pull never website
}
preflight() {
  local compose_path
  [[ $EUID -eq 0 ]] || die 'Run this helper through sudo.'
  for command in docker git runuser getent realpath flock timeout curl tar find cp mv install stat; do
    command -v "$command" >/dev/null || die "Missing program: $command"
  done
  DEPLOY_HOME=$(getent passwd "$DEPLOY_USER" | cut -d: -f6)
  [[ -n "$DEPLOY_HOME" && -d "$DEPLOY_HOME" ]] || die 'Deployment user/home is missing.'
  for directory in "$BASE" "$SOURCE" "$LIVE"; do
    [[ -d "$directory" && ! -L "$directory" ]] || die "Expected a real directory: $directory"
    [[ $(realpath -e "$directory") == "$directory" ]] || die "Unexpected path indirection: $directory"
  done
  [[ -f "$COMPOSE" && ! -L "$COMPOSE" ]] || die 'The existing Compose file is missing or a symlink.'
  [[ $(realpath -e "$COMPOSE") == "$COMPOSE" ]] || die 'The Compose path contains a symlink.'
  # This file is interpreted by root. The deployment account must not be able to
  # change it or replace any ancestor directory with a different stack.
  compose_path=$COMPOSE
  while :; do
    if [[ $(stat -c %u "$compose_path") == "$(id -u "$DEPLOY_USER")" ]] || as_user test -w "$compose_path"; then
      die "Unsafe Compose permissions: $DEPLOY_USER owns or can write $compose_path. Have the server administrator secure the stack ownership/permissions, then rerun --check."
    fi
    [[ $compose_path == / ]] && break
    compose_path=$(dirname -- "$compose_path")
  done
  [[ $(repo remote get-url origin) == "$EXPECTED_REMOTE" ]] || die 'The source origin does not match the portfolio repository.'
  docker --host unix:///var/run/docker.sock compose --env-file /dev/null \
    --project-name portfolio-website -f "$COMPOSE" config --quiet
  [[ $(docker --host unix:///var/run/docker.sock inspect -f '{{.Config.Image}}' portfolio-website) == nginx:stable-alpine ]] \
    || die 'Unexpected website image; inspect the deployment before proceeding.'
  [[ $(docker --host unix:///var/run/docker.sock inspect -f '{{index .Config.Labels "com.docker.compose.project"}}' portfolio-website) == portfolio-website ]] \
    || die 'Unexpected Compose project.'
  [[ $(docker --host unix:///var/run/docker.sock inspect -f '{{index .Config.Labels "com.docker.compose.service"}}' portfolio-website) == website ]] \
    || die 'Unexpected Compose service.'
  [[ $(docker --host unix:///var/run/docker.sock inspect -f '{{range .Mounts}}{{if eq .Destination "/usr/share/nginx/html"}}{{.Source}}|{{.RW}}{{end}}{{end}}' portfolio-website) == "$LIVE|false" ]] \
    || die 'The website bind mount no longer matches the inspected configuration.'
  [[ $(docker --host unix:///var/run/docker.sock inspect -f '{{range (index .HostConfig.PortBindings "80/tcp")}}{{.HostPort}}{{end}}' portfolio-website) == 8080 ]] \
    || die 'The website no longer uses host port 8080.'
}
# Invoked indirectly by the EXIT trap.
# shellcheck disable=SC2329
cleanup() {
  local status=$? failed
  trap - EXIT INT TERM HUP
  set +e
  if [[ $SUCCEEDED -eq 0 && -n "$PREVIOUS" && -d "$PREVIOUS" ]]; then
    printf 'Restoring the previous website.\n' >&2
    failed="$BASE/.portfolio-failed-$(date -u +%Y%m%dT%H%M%SZ)-$$"
    if [[ -e "$LIVE" || -L "$LIVE" ]]; then
      mv -T -- "$LIVE" "$failed" || { printf 'ROLLBACK NEEDS ATTENTION: cannot move %s\n' "$LIVE" >&2; status=1; }
    fi
    if [[ ! -e "$LIVE" && ! -L "$LIVE" ]]; then
      if mv -T -- "$PREVIOUS" "$LIVE" && recreate_website; then
        printf 'Previous website restored.\n' >&2
      else
        printf 'ROLLBACK NEEDS ATTENTION: previous files are at %s or %s\n' "$PREVIOUS" "$LIVE" >&2
      fi
    fi
    [[ $status -ne 0 ]] || status=1
  fi
  [[ -z "$BUILD_CONTAINER" ]] || docker --host unix:///var/run/docker.sock rm -f "$BUILD_CONTAINER" >/dev/null 2>&1
  # Only remove temporary directories generated by this invocation.
  if [[ -n "$BUILD_DIR" && "$BUILD_DIR" == "$STATE"/build.* && -d "$BUILD_DIR" && ! -L "$BUILD_DIR" ]]; then
    rm -rf --one-file-system -- "$BUILD_DIR"
  fi
  if [[ -n "$STAGE" && "$STAGE" == "$BASE"/.portfolio-next.* && -d "$STAGE" && ! -L "$STAGE" ]]; then
    rm -rf --one-file-system -- "$STAGE"
  fi
  exit "$status"
}

[[ $# -eq 1 ]] || die 'Usage: deploy-portfolio <40-character commit SHA> | --check'
[[ $1 == --check || $1 =~ ^[0-9a-f]{40}$ ]] || die 'Invalid commit SHA.'
preflight
if [[ $1 == --check ]]; then
  printf 'Preflight passed: existing website paths, container, port, and build tools are available.\n'
  exit 0
fi
readonly COMMIT=$1
exec 9>/run/lock/portfolio-deploy.lock
flock -w 60 9 || die 'Another deployment is still running.'
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP

[[ $(repo symbolic-ref --short HEAD) == main ]] || die 'The server checkout must be on main.'
[[ -z $(repo status --porcelain) ]] || die 'The server checkout has local changes; preserve them before deploying.'
repo fetch --no-tags origin main
[[ $(repo rev-parse refs/remotes/origin/main) == "$COMMIT" ]] \
  || die 'This run is no longer the latest main commit. Deploy the latest successful main build.'
repo merge --ff-only refs/remotes/origin/main
[[ $(repo rev-parse HEAD) == "$COMMIT" ]] || die 'The server checkout is ahead of or different from origin/main.'

install -d -o root -g root -m 0755 "$STATE"
BUILD_DIR=$(mktemp -d "$STATE/build.XXXXXX")
chmod 0711 "$BUILD_DIR"
install -d -o "$DEPLOY_USER" -g "$(id -gn "$DEPLOY_USER")" -m 0755 "$BUILD_DIR/source"
repo archive --format=tar "$COMMIT" | as_user tar -xf - -C "$BUILD_DIR/source"
BUILD_CONTAINER="portfolio-build-${COMMIT:0:12}-$$"
timeout --signal=TERM --kill-after=30s 15m docker --host unix:///var/run/docker.sock run --rm \
  --name "$BUILD_CONTAINER" \
  --user "$(id -u "$DEPLOY_USER"):$(id -g "$DEPLOY_USER")" \
  --cap-drop=ALL --security-opt=no-new-privileges \
  --env HOME=/tmp \
  --mount "type=bind,source=$BUILD_DIR/source,target=/app" \
  --workdir /app node:24-alpine sh -c 'npm ci && npm run build'
BUILD_CONTAINER=''
readonly DIST="$BUILD_DIR/source/dist"
[[ -d "$DIST" && ! -L "$DIST" && -s "$DIST/index.html" ]] || die 'The build did not produce a homepage.'
[[ -z $(find "$DIST" ! -type d ! -type f -print -quit) ]] || die 'Build output contains a symlink or special file.'

STAGE=$(mktemp -d "$BASE/.portfolio-next.XXXXXX")
for asset in images documents _astro; do
  if [[ -e "$LIVE/$asset" || -L "$LIVE/$asset" ]]; then
    [[ -d "$LIVE/$asset" && ! -L "$LIVE/$asset" ]] || die "Unexpected live asset path: $asset"
    [[ -z $(find "$LIVE/$asset" ! -type d ! -type f -print -quit) ]] || die "Live asset directory contains a symlink or special file: $asset"
    cp -a -- "$LIVE/$asset" "$STAGE/$asset"
  fi
done
cp -a -- "$DIST/." "$STAGE/"
printf '%s\n' "$COMMIT" > "$STAGE/deployment-version.txt"
chown -R root:root "$STAGE"
find "$STAGE" -type d -exec chmod 0755 {} +
find "$STAGE" -type f -exec chmod 0644 {} +

# Recheck after the build so a newer push cannot be replaced by an older release.
repo fetch --no-tags origin main
[[ $(repo rev-parse refs/remotes/origin/main) == "$COMMIT" ]] || die 'A newer main commit arrived during the build; production was not changed.'
PREVIOUS="$BASE/.portfolio-previous-$(date -u +%Y%m%dT%H%M%SZ)-${COMMIT:0:12}-$$"
mv -T -- "$LIVE" "$PREVIOUS"
mv -T -- "$STAGE" "$LIVE"
STAGE=''
recreate_website

for _ in {1..15}; do
  if curl --fail --silent --show-error --connect-timeout 2 --max-time 5 \
       http://127.0.0.1:8080/ >/dev/null \
    && [[ $(curl --fail --silent --show-error --connect-timeout 2 --max-time 5 \
       http://127.0.0.1:8080/deployment-version.txt) == "$COMMIT" ]]; then
    SUCCEEDED=1
    printf 'Deployed %s. Previous release retained at %s\n' "$COMMIT" "$PREVIOUS"
    exit 0
  fi
  sleep 2
done
die 'The new website failed its local HTTP check.'
