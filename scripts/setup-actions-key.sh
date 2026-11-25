#!/usr/bin/env bash
# Run as pawn2002, without sudo, after install-server.sh.
set -euo pipefail

[[ $(id -un) == pawn2002 ]] || { echo 'Run this as pawn2002, without sudo.' >&2; exit 1; }
[[ -x /usr/local/sbin/portfolio-ssh ]] || { echo 'Install the server helpers first.' >&2; exit 1; }
umask 077
mkdir -p "$HOME/.ssh"
chmod 700 "$HOME/.ssh"
key="$HOME/.ssh/portfolio_actions"

if [[ ! -e "$key" && ! -e "$key.pub" ]]; then
  ssh-keygen -q -t ed25519 -N '' -C github-actions-portfolio -f "$key"
fi
[[ -f "$key" && -f "$key.pub" ]] || { echo 'Incomplete key pair; inspect ~/.ssh/portfolio_actions files.' >&2; exit 1; }
chmod 600 "$key"
public_key="$(ssh-keygen -y -P '' -f "$key")"
[[ "$public_key" == ssh-ed25519\ * ]] || { echo 'Expected an Ed25519 deployment key.' >&2; exit 1; }
key_blob="$(awk '{print $2}' <<< "$public_key")"
authorized="$HOME/.ssh/authorized_keys"
touch "$authorized"
chmod 600 "$authorized"
entry="restrict,command=\"/usr/local/sbin/portfolio-ssh\" $public_key"
if grep -Fq -- "$key_blob" "$authorized"; then
  existing="$(grep -F -- "$key_blob" "$authorized")"
  [[ "$existing" == "$entry" ]] || { echo 'This key already has a different authorized_keys entry. Review it before continuing.' >&2; exit 1; }
else
  printf '\n%s\n' "$entry" >> "$authorized"
fi

echo 'Restricted GitHub Actions SSH key is ready.'
echo 'Private key for the DEPLOY_SSH_KEY secret: ~/.ssh/portfolio_actions'
echo 'Copy the private key directly to GitHub secrets, never into chat or the repository.'
echo 'Public server host key for the DEPLOY_KNOWN_HOSTS secret:'
awk '$1 == "ssh-ed25519" {print "100.122.47.15 " $1 " " $2}' /etc/ssh/ssh_host_ed25519_key.pub
