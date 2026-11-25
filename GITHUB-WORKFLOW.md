# Updating the website through GitHub

Repository: https://github.com/Pawan-EE/aryalprabesh-portfolio

The `main` branch is the source of truth. GitHub checks that the website builds on every push and pull request.

## Edit on this computer

In PowerShell:

```powershell
cd "$HOME/Documents/aryalprabesh-portfolio"
git pull --ff-only
# Make your edits, then:
npm.cmd run build
git add src public
git commit -m "Update portfolio content"
git push
```

If you change configuration or documentation, add those specific files too. `git status` shows what will be committed. Dependencies, build output, and local environment files are ignored.

You can also make small text changes on GitHub itself. Pull those changes before editing the local copy again.

## Home server deployment

Cloudflare Tunnel continues routing your existing domain to the home server. A GitHub push currently saves the source and runs the build check; it does **not yet** update the live server.

The deployment connection needs the existing server address, checkout location, and serving process/container. Once those are identified, configure a pull-and-build deployment for this repository with a verified build before replacing the served files. Keep the previous release for rollback. Avoid running the Astro development server as the public production service.

Do not put SSH keys, GitHub tokens, Cloudflare credentials, or passwords in this repository. Private repository access on the server must use an authorized existing sign-in or a separately configured, limited deployment credential.
