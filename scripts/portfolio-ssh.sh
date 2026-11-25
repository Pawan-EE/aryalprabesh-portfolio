#!/usr/bin/env bash
# Forced command for the GitHub Actions SSH key. No interactive shell or other commands.
set -Eeuo pipefail
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
if [[ ${SSH_ORIGINAL_COMMAND:-} =~ ^deploy\ ([0-9a-f]{40})$ ]]; then
  exec sudo -n /usr/local/sbin/deploy-portfolio "${BASH_REMATCH[1]}"
fi
printf 'This key accepts only: deploy <40-character commit SHA>\n' >&2
exit 1
