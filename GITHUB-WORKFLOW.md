# Updating the portfolio through GitHub

Repository: https://github.com/Pawan-EE/aryalprabesh-portfolio

Edit locally, commit, and push to `main`. GitHub builds the website, joins the private
Tailscale network, and requests deployment of that exact commit on the Galaxy Book.
Automatic deployment remains disabled until the repository variable
`DEPLOY_ENABLED` is set to `true` after the setup below.

## Existing hosting preserved

| Item | Existing value |
| --- | --- |
| Server | `pawn2002@100.122.47.15` |
| Source checkout | `/srv/websites/aryalprabesh.com/source` |
| Served directory | `/srv/websites/aryalprabesh.com/public` |
| Compose file | `/srv/docker/stacks/portfolio-website/compose.yaml` |
| Compose project / service | `portfolio-website` / `website` |
| Container / image | `portfolio-website` / `nginx:stable-alpine` |
| Port mapping | `8080:80` |
| Existing volume | `public` mounted read-only at `/usr/share/nginx/html` |

The Cloudflare Tunnel and Compose file are unchanged. This is a static Nginx site;
a new Dockerfile is unnecessary. A temporary Node 24 Docker container builds Astro,
then only the existing `website` service is recreated to pick up the new directory.
Recreation can cause a brief interruption; this is not a zero-downtime deployment.

## 1. Install the server helpers

The server checkout already uses the read-only GitHub deploy key
`~/.ssh/portfolio_github`, with GitHub's published host key pinned separately.
Keep that key separate from the GitHub Actions login key created below.

On the server, as `pawn2002`:

```bash
cd /srv/websites/aryalprabesh.com/source
git pull --ff-only
sudo bash scripts/install-server.sh
bash scripts/setup-actions-key.sh
```

The installer creates root-owned helpers outside the checkout and a sudoers rule
allowing only the validated deployment helper to run without a password. It does
not add the user to the Docker group, change the tunnel, or deploy the site. The
SSH key is restricted to the command `deploy <40-character commit SHA>`; interactive
shells and forwarding are disabled for that key. Existing SSH login keys remain.

If the installer reports a missing command, install that prerequisite first and
rerun it. The server needs Bash, Git, Docker with Compose, curl, tar, flock, timeout,
runuser, sudo and visudo. Node/npm are supplied by Docker.

The preflight also requires the Compose file and its parent directories to be
non-writable by `pawn2002`, because Compose runs with root privileges. If this
check fails, inspect the reported ownership/permissions before changing them;
the installer does not change your stack's permissions automatically.

## 2. Set up Tailscale access

In the Tailscale admin console, merge these additions into the existing policy;
do not replace your other access rules:

```json
{
  "tagOwners": {
    "tag:portfolio-deploy": ["autogroup:admin"]
  },
  "grants": [
    {
      "src": ["tag:portfolio-deploy"],
      "dst": ["100.122.47.15"],
      "ip": ["tcp:22"]
    }
  ]
}
```

If `tagOwners` or `grants` already exists, add the individual entry to it rather
than duplicating the top-level key. Existing broader rules still apply; this grant
adds SSH access but does not remove any existing permissions.

Create a Tailscale OAuth client with **Auth Keys: Write** permission, authorized for
`tag:portfolio-deploy`. Store its client ID and secret as described below. Keep the
Galaxy Book's existing identity and tags unchanged. The workflow uses ordinary
OpenSSH over the Tailscale network; enabling Tailscale SSH is not required.

References: [Tailscale GitHub Action](https://tailscale.com/docs/integrations/github/github-action?tab=oauth+client),
[OAuth clients](https://tailscale.com/docs/features/oauth-clients),
[grants syntax](https://tailscale.com/docs/reference/syntax/grants).

## 3. Add four GitHub repository secrets

Open [Settings > Secrets and variables > Actions](https://github.com/Pawan-EE/aryalprabesh-portfolio/settings/secrets/actions)
and select **New repository secret** for each row:

| Secret name | Value |
| --- | --- |
| `TS_OAUTH_CLIENT_ID` | Client ID of the Tailscale OAuth client above |
| `TS_OAUTH_SECRET` | Its OAuth client secret |
| `DEPLOY_SSH_KEY` | Complete private key from `~/.ssh/portfolio_actions` on the server |
| `DEPLOY_KNOWN_HOSTS` | The `100.122.47.15 ssh-ed25519 ...` line printed by the key setup script |

Display the private key in your own terminal with:

```bash
cat ~/.ssh/portfolio_actions
```

Copy the complete text, including the `BEGIN OPENSSH PRIVATE KEY` and
`END OPENSSH PRIVATE KEY` lines, directly into the `DEPLOY_SSH_KEY` secret. Do not
paste it into chat, source files, issues or logs. The server-to-GitHub key
`portfolio_github` is not the key to put in this secret.

To display the public host-key value again:

```bash
awk '$1 == "ssh-ed25519" {print "100.122.47.15 " $1 " " $2}' /etc/ssh/ssh_host_ed25519_key.pub
```

Do not disable SSH host verification. If the server is reinstalled and its host key
changes, verify the new key through your trusted server login before updating this
secret.

## 4. Enable and test deployment

1. Finish the server installation, secrets and Tailscale policy above.
2. In GitHub **Settings > Secrets and variables > Actions > Variables**, add the
   repository variable `DEPLOY_ENABLED` with the value `true` (lowercase).
3. Open **Actions > Build and deploy website > Run workflow**, choose `main`, and run.
4. Check both the build and deployment job logs, then open https://aryalprabesh.com.
5. Verify the expected commit at https://aryalprabesh.com/deployment-version.txt.

Every later push to `main` triggers the same process. Pull requests only build.
The deploy job has no checkout of pull-request code and does not expose deployment
credentials to the build job. It never prints secret contents. The private key is
written to a temporary file on the runner and removed when the SSH step exits.

## How publication and rollback work

The server serializes deployments, fetches `main`, rejects stale requests, and
builds the exact requested commit in an isolated snapshot. A dirty or diverged
source checkout stops deployment instead of discarding local changes. Builds run
as `pawn2002` inside a Node container without access to the Docker socket or SSH keys.

Build failures leave the live site untouched. A successful build is staged before
publication. Existing `images/`, `documents/`, and `_astro/` files are carried
forward, with newly built files taking precedence. The first two directories contain
live-only assets that have not yet been imported into GitHub; do not delete them.
Keeping older hashed `_astro` files also helps visitors with cached pages.
This preservation means deleting one of these legacy assets from Git alone will
not remove its carried-forward server copy; review those removals deliberately.

The script retains the old served directory, switches the new one into place, and
recreates only the `website` service. A restart alone is insufficient because the
existing bind mount still refers to the old directory. It verifies the local
homepage and exact SHA at `deployment-version.txt`. A failed publication or health
check attempts to restore the previous directory and recreate the service again;
the workflow reports failure. A Docker daemon/host failure can also prevent rollback,
so consult the printed recovery paths if automatic recovery fails.

Prior releases are retained for recovery; review disk usage periodically. Do not
remove the currently served directory or the most recent recovery copy. There is
no automatic rollback across a power loss during publication.

For a normal rollback after a successful deployment, revert the unwanted commit
locally or on GitHub and push the new revert commit to `main`. The server accepts
only the current `main` commit to prevent a delayed workflow from rolling back a
newer deployment unexpectedly.

## Editing locally

```powershell
cd "$HOME/Documents/aryalprabesh-portfolio"
git pull --ff-only
# Edit your pages, styles, or public assets.
npm.cmd run build
git add src public
git commit -m "Update portfolio"
git push
```

Add changed configuration/documentation files explicitly when needed. Do not commit
credentials, `node_modules`, `.astro`, or `dist`. To pause automatic deployment,
set `DEPLOY_ENABLED` to `false`; build checks continue.

Changes to privileged server scripts in GitHub do not silently replace their
installed copies. To apply a reviewed script update, pull the repository and rerun
`sudo bash scripts/install-server.sh` on the server.
