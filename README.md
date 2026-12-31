<p align="center">
<a href="https://github.com/eeploi/recipes/actions/workflows/ci.yml?query=branch%3Amain"><img src="https://github.com/eeploi/recipes/actions/workflows/ci.yml/badge.svg?branch=main" alt="CI"></a>
<a href="https://github.com/eeploi/recipes/releases/latest"><img src="https://img.shields.io/github/v/release/eeploi/recipes" alt="Latest release"></a>
<a href="LICENSE.md"><img src="https://img.shields.io/github/license/eeploi/recipes" alt="License"></a>
</p>

# eeploi recipes

The scripts [eeploi](https://eeploi.com) runs to set up a server. Every line that runs as root is here to read.

## How it works

1. A new server runs the user data built from `ubuntu-26.04/bootstrap` once, at its first boot.
2. That installs eeploi-helper.
3. The helper downloads a signed release of this repo, checks every file, and runs the steps.

Newer releases later update live servers the same way.

## Layout

- `stack/`: steps for every Ubuntu release.
- `ubuntu-26.04/`: what is different on Ubuntu 26.04.
- `first-boot/`: steps that only run at the first boot.
- `bin/`: tools and tests. Never runs on a server.

Most steps have a check next to them that only reads. Why we chose something is in [DECISIONS.md](DECISIONS.md).

## Steps

| Step | File | Does |
|---|---|---|
| 0 | `first-boot/00-lock-root.sh` | Locks root's password |
| 0 | `stack/00-values.sh` | Writes the values to `/etc/eeploi/recipes.conf` |
| 0 | `stack/00-apt-retries.sh` | apt retries a dropped connection and waits for dpkg's lock |
| 0 | `ubuntu-26.04/00-cloud-init.sh` | cloud-init waits until udev has renamed the network card (D-29) |
| 0 | `first-boot/00-apt-timers.sh` | Stops apt's daily timers for the first boot |
| 0 | `first-boot/00-image.sh` | Clean baseline: removes the users and packages the provider's image added (D-32) |
| 0 | `first-boot/00-swap.sh` | eeploi's own swap file |
| 0 | `first-boot/00-helper.sh` | Installs eeploi-helper, its signature checked |
| 1 | `ubuntu-26.04/01-packages.sh` | nginx, PHP, Node.js, Redis and the database from their own sources, Composer pinned |
| 2 | `stack/02-deploy-user.sh` | The deploy user, with eeploi's key only, and PHP-FPM's settings |
| 3 | `stack/03-sudo.sh` | The deploy user's one sudo rule: eeploi-helper |
| 4 | `stack/04-ssh.sh` | SSH on its own port, keys only, no root login |
| 4 | `first-boot/04-admin-user.sh` | The owner's admin user, when there is one (D-31) |
| 5 | `stack/05-firewall.sh` | UFW: SSH, and HTTPS from Cloudflare only |
| 6 | `stack/06-fail2ban.sh` | fail2ban for SSH, and the recidive jail |
| 6 | `stack/06-fail2ban-trusted.sh` | eeploi's own addresses, never banned |
| 7 | `stack/07-updates.sh` | Automatic updates: Ubuntu's security ones and those of each source step 1 adds; kernel and network settings |
| 7 | `first-boot/07-upgrade.sh` | Every update Ubuntu offers, once |
| 8 | `stack/08-real-ip.sh` | Real visitor IPs from Cloudflare |
| 8 | `stack/08-nginx.sh` | eeploi's own nginx config and log rotation (D-35) |
| 9 | `stack/09-logs.sh` | journald keeps at most 500 MB |
| 10 | `stack/10-stop-order.sh` | At a shutdown, running work finishes first and the site stops last (D-36, D-37) |
| 10 | `stack/10-restart.sh` | nginx and the database start again after a failure (D-38) |
| 10 | `stack/10-start.sh` | Starts the services |
| 11 | `first-boot/11-report.sh` | Sends the host keys and the server's IPv6 to eeploi |

## Markers

Each step has one marker in `markers`:

- `first-boot`: only at the first boot.
- `always`: also on live servers, when a new release rolls out.
- `window`: on live servers only after "update now".

Optional flags: `security`, `needs-restart`, `needs-reboot`.

## Releases

1. In a pull request, rename `## Unreleased` in CHANGELOG.md to the new version.
2. In the same pull request, add a new, empty `## Unreleased` above it.
3. After the merge, run `bin/release` in your own terminal (`--check` only checks).

It releases main's head: it checks CI, signs (minisign asks for the key password) and publishes. Publishing makes the tag and can't be undone. A run that stops early leaves at most a draft: `gh release delete vVERSION -R eeploi/recipes`, then run again.

## Contributing

Thank you for considering a contribution. The [contribution guide](.github/CONTRIBUTING.md) says how.

## Security Vulnerabilities

Please report a security problem privately, as the [security policy](.github/SECURITY.md) describes, never in a public issue.

## License

eeploi recipes is open-sourced software licensed under the [MIT license](LICENSE.md).
