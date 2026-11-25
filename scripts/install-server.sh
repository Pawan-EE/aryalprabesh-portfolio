#!/usr/bin/env bash
# Run once with sudo from this repository. Does not deploy or alter Compose/Tunnel.
set -Eeuo pipefail
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
umask 022
[[ $EUID -eq 0 ]] || { printf 'Run: sudo bash scripts/install-server.sh\n' >&2; exit 1; }
[[ $(uname -s) == Linux ]] || { printf 'This installer is for the Galaxy Book Linux server.\n' >&2; exit 1; }
id pawn2002 >/dev/null
for command in bash install visudo flock mktemp; do
  command -v "$command" >/dev/null || { printf 'Missing program: %s\n' "$command" >&2; exit 1; }
done
SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
readonly SCRIPT_DIR
for script in deploy-portfolio.sh portfolio-ssh.sh; do
  [[ -f "$SCRIPT_DIR/$script" && ! -L "$SCRIPT_DIR/$script" ]] || { printf 'Missing regular script: %s\n' "$script" >&2; exit 1; }
  bash -n "$SCRIPT_DIR/$script"
done
# Check the existing deployment before installing permissions.
bash "$SCRIPT_DIR/deploy-portfolio.sh" --check
exec 9>/run/lock/portfolio-deploy.lock
flock -w 60 9 || { printf 'A deployment is running; retry later.\n' >&2; exit 1; }
sudoers_temp=$(mktemp /etc/sudoers.d/.portfolio-deploy.XXXXXX)
trap 'rm -f -- "$sudoers_temp"' EXIT
printf '%s\n' 'pawn2002 ALL=(root) NOPASSWD: /usr/local/sbin/deploy-portfolio' > "$sudoers_temp"
chmod 0440 "$sudoers_temp"
visudo -cf "$sudoers_temp"
install -o root -g root -m 0755 "$SCRIPT_DIR/deploy-portfolio.sh" /usr/local/sbin/deploy-portfolio
install -o root -g root -m 0755 "$SCRIPT_DIR/portfolio-ssh.sh" /usr/local/sbin/portfolio-ssh
install -o root -g root -m 0440 "$sudoers_temp" /etc/sudoers.d/portfolio-deploy
printf 'Installed the restricted deployment helpers. No website files or containers were changed.\n'
printf 'Next check: sudo -n /usr/local/sbin/deploy-portfolio --check\n'
