<p align="center">
<a href="https://github.com/eeploi/recipes/actions/workflows/ci.yml?query=branch%3Amain"><img src="https://github.com/eeploi/recipes/actions/workflows/ci.yml/badge.svg?branch=main" alt="CI"></a>
<a href="https://github.com/eeploi/recipes/releases/latest"><img src="https://img.shields.io/github/v/release/eeploi/recipes" alt="Latest release"></a>
<a href="LICENSE.md"><img src="https://img.shields.io/github/license/eeploi/recipes" alt="License"></a>
</p>

# eeploi recipes

## About

What [eeploi](https://eeploi.com) runs on a server it sets up, one bash file per step. You can read every line that runs as root right here.

A new server runs a small script once, as root, at its first boot (cloud-init user data): the user data, made from the files in `ubuntu-26.04/bootstrap` with eeploi's values. It installs eeploi-helper, which downloads a signed release of this repo, checks every file against the signed manifest and runs the steps. Later, the helper runs a newer release's `always` steps the same way (`recipe-run`).

## Layout

| Folder | Holds |
|---|---|
| `stack/` | The steps every Ubuntu release shares: apt retries, the deploy user, sudo, SSH, the firewall, fail2ban, updates, nginx, logs, the stop order, restart after a crash, start; and their probes |
| `ubuntu-26.04/` | What differs per Ubuntu release: the user data (`bootstrap`), the list of steps (`steps`), the list of probes (`probes`), cloud-init's start after AppArmor (`00-cloud-init.sh`), the packages (`01-packages.sh`), with each project's own source for nginx, PHP, Node.js, Redis and the database, and their probes |
| `first-boot/` | Only at a first boot: the first boot's values, the report of a failed step and the step reports, the root password lock, the clean baseline (what the provider's image added), the swap file, the helper download and the call to it, the owner's admin user, the first updates and the report of the host keys and addresses |
| `bin/` | Not part of a server's script: the rule for an OS folder, the layout check, the render of the steps that shellcheck reads, the run of each `always` step twice (CI), the test that each check is read-only (CI), the test of the report to eeploi (CI), the test of step 1's apt update retry (CI), the tests of the probes and of the helper's server report (CI), the test of the admin user (CI), the release command and its build, the test of the release command against a fake GitHub (CI), the test of step 10's stop order (CI), and the test of the render's values for a real server (CI) |

`ubuntu-26.04/` is an OS folder: a top-level folder named `ID-VERSION_ID`, as eeploi-helper reads them from the server's os-release, with a list of steps (`steps`). Every script in `bin/` takes that rule from `bin/os-folders.sh`, and CI tests each OS folder in the image of its one entry in `ci.yml`, so a second OS folder needs no script change. A script that works on one OS folder takes the only one there is, or the one `RECIPES_OS` names.

## Decisions

[DECISIONS.md](DECISIONS.md) records what was chosen on purpose, and the risks and limits accepted with it, each as `D-n`. A line that a decision shapes says so in a comment (`# D-3: …`). Audits read it first: a finding against an entry is reported as "challenges D-n".

## Steps

Two lists, each in the order its files run:

- **`ubuntu-26.04/bootstrap`: the user data.** eeploi renders it, an empty line between each file, filling in only the first boot's values as one base64 string and the helper's download (Values). It holds only what must run before eeploi-helper can run the release, the one call to it (`first-boot/run.sh`) and the report of the host keys after it. It writes the first boot's values to `/etc/eeploi/first-boot.conf`, which `first-boot/start.sh` reads, and deletes it after the call.
- **`ubuntu-26.04/steps`: the release.** At a first boot eeploi-helper runs every step (`eeploi-helper first-boot VERSION PROVIDER`), each as a script of its own: `stack/start.sh`, `stack/values.sh`, `first-boot/start.sh`, then the step under `set -euo pipefail`. On a live server it runs only the `always` steps, without `first-boot/start.sh` (`recipe-run VERSION PROVIDER`). Either way it fills in only `{user}`, `{port}`, `{php}`, `{version}` and `{name}`.

Each step sets `STEP` to its number and name, so a failure reports the step it failed in.

Each step but step 11 also belongs to one of six groups, in this order: `helper` (step 0), `packages` (step 1), `users` (steps 2 and 3), `ssh-firewall` (SSH, the admin user, steps 5 and 6), `updates` (step 7) and `web-server` (steps 8 to 10). `first-boot/start.sh` lists the group of each step by its `STEP`. At a first boot, each group's first step sends its name to eeploi as it starts (`helper` as soon as the user data has read the values), once (`POST` to the report URL with `/steps/<group>` appended, no body). It gets one try, over IPv4, in the background, for 5 seconds at most, and the first boot never waits for it (D-34). The failure report and step 11's report go over IPv4 too.

| Step | File | Does |
|---|---|---|
| 0 | `first-boot/00-lock-root.sh` | User data, first. Locks root's password and records that it did (`/etc/eeploi/root-locked`) |
| 0 | `stack/00-values.sh` | User data. Writes the values to `/etc/eeploi/recipes.conf` (Values): `DEPLOY_USER`, `SSH_PORT`, `PHP` and `PROVIDER` (from the first boot's values, by the helper's name rule, checked before anything is written) |
| 0 | `stack/00-apt-retries.sh` | User data, and again in the release. apt tries a dropped connection five more times; an install or upgrade waits up to five minutes for dpkg's lock |
| 0 | `ubuntu-26.04/00-cloud-init.sh` | cloud-init-local starts after AppArmor (`/etc/systemd/system/cloud-init-local.service.d/10-after-apparmor.conf`), so it doesn't race the rename of the network card at boot; a workaround for canonical/cloud-init#7210 (D-29) |
| 0 | `first-boot/00-apt-timers.sh` | User data. Stops apt's daily timers for the rest of the first boot and waits up to five minutes for a daily job already running, as `apt-get update` doesn't wait for apt's lock; they stay enabled, and the reboot after the first boot starts them again |
| 0 | `first-boot/00-image.sh` | Clean baseline: deletes every user the image made (a regular UID, but the deploy user and the owner's admin user; only before the helper's first good run of a release, `/var/lib/eeploi/recipes/state`, and without the record), with its group, and its home when that is `/home/<name>`, and cloud-init's sudo rule for them (`/etc/sudoers.d/90-cloud-init-users`), and records their names (`/etc/eeploi/image-users`); purges `droplet-agent`, `droplet-agent-keyring` and `modemmanager` when installed and each goes alone (a purge that would take another package, or install one, leaves it); purges the server metapackages `ubuntu-server` and `ubuntu-server-minimal`, each when it goes alone, once every other package it depends on or recommends (for a virtual name, each installed package that provides it) is marked as installed by hand (with none found, it stays), then `udisks2`, `multipath-tools`, apport with its handler in one purge, its unit stopped first (so core dumps go back to the kernel's own pattern), `snapd` with the image's snaps, `fwupd` with `fwupd-signed` in one purge (`jq`, which only fwupd may hold, marked as installed by hand first), `networkd-dispatcher`, `packagekit` with `software-properties-common` in one purge, `landscape-common` and `lxd-installer`, each when it goes alone; then what those purges leave to autoremove (`apt-get -s autoremove` before and after), all in one purge when together they go alone, otherwise each when it goes alone, with a line per package, and droplet-agent's apt source and pin; tells cloud-init not to log key fingerprints (`/etc/cloud/cloud.cfg.d/90-eeploi.cfg`), which fails on a deleted default user; turns off and deletes swap files in fstab but eeploi's; deletes sysctl files in `/etc/sysctl.d` no package owns, locked ones too, but eeploi's. cloud-init, the network config, the provider's apt mirror, every other package a metapackage held (chrony among them), jq, rsyslog, ubuntu-pro-client and what the image itself left to autoremove stay (D-32) |
| 0 | `first-boot/00-swap.sh` | eeploi's own swap file, `/eeploi-swap`: 2 GB or a tenth of the root disk, whichever is less, read from the disk; on at once and in fstab, before the packages install. `vm.swappiness` 10 (`/etc/sysctl.d/60-eeploi-swap.conf`). A swap file already on stays as it is |
| 0 | `first-boot/00-helper.sh` | User data. Downloads eeploi-helper and checks its signature and SHA-256 (`{helper_download}`, eeploi renders it), installs it (root's, 0755), with `/etc/eeploi/helper.conf` naming the deploy user and the marker that allows `firewall-close-22` (`/etc/eeploi/new-server`) |
| 1 | `ubuntu-26.04/01-packages.sh` | Stops at once for MySQL on a CPU other than amd64, which MySQL's own source doesn't build for. Removes the Launchpad PPA, which has no builds for 26.04. The server's own tools from Ubuntu (curl, git, ufw, fail2ban, unattended-upgrades and the like, Supervisor). Each project's own source, a fixed source read with its signing key only, the key pinned: nginx from nginx.org (stable, 1.30, held there by an apt pin; key 8540A6F18833A80E9C1653A42FD21310B49F6B46), PHP from packages.sury.org/php (Ondřej Surý; key 15058500A0235D97F5D10063B188E2B695BD4743), Node.js from NodeSource (its `node_24.x` channel; key 6F71F525282841EEDAF851B42F59B5F99B1BE0B4), Redis from packages.redis.io (8, held there by an apt pin; key 7D18B3118601AE8E7164060C1DAFBC586C45B649), and only the database `DATABASE` names: MariaDB from mariadb.org (12.3; key 177F4010FE56CA3336300305F1656F24C74CD1D8), MySQL from repo.mysql.com (`mysql-9.7-lts`, listening on 127.0.0.1 only; key BCA43417C3B485DD128EC6D4B7B3B788A8D3785C) or PostgreSQL from apt.postgresql.org (`postgresql-18`; key B97B0AFCAA1A47F044F244A07FCC7D46ACCC4CF8); a database source already there is written again too. Every key and source is in place before apt reads them. When `apt-get update` fails with a sync error, as while a source syncs its mirrors, it tries again every 60 seconds for ten minutes, then stops with "A package source is updating; try again later.", and any other error stops it at once, with apt's first error. Then nginx, PHP (with its gmp, soap and bz2 extensions), Node.js (with the npm it brings, its update notice off in npm's global config `/usr/etc/npmrc`, which a Node.js update keeps; an older release's npm in `/usr/local` goes), Redis, Supervisor and the database without recommended packages; Composer, a pinned release (2.11.3) from getcomposer.org, checked against its pinned SHA-256 before it is installed: another Composer in its place is replaced, and a download that fails or doesn't match stops the step and leaves the one there as it was; root's, 0755 |
| 2 | `stack/02-deploy-user.sh` | The deploy user, with eeploi's key only (`DEPLOY_KEY`), only from eeploi's addresses (`from=` with `TRUSTED_IPS`) and `restrict`; cron and at for root and that user only; PHP-FPM's stock `[www]` pool closed (on demand, two workers, a socket only root may open), no `X-Powered-By` header, no session upload progress, uploads up to 16 MB (`post_max_size` and `upload_max_filesize` 16M); a server built earlier keeps PHP's own limits |
| 3 | `stack/03-sudo.sh` | The deploy user's one sudo rule: eeploi-helper |
| 4 | `stack/04-ssh.sh` | SSH on its own port, keys only, no root login, logins only for the groups of the deploy user, `sudo` and `eeploi-ssh` (made here, and its check needs it empty: for site users' keys later; the deploy user's group holds no one else); stops before any change when `sudo` has a member other than the admin user (at a first boot step 0 has deleted the image's users), three tries, no forwarding but local (`ssh -L`, TCP and Unix sockets), Diffie-Hellman groups of 3072 bits and up (in `/etc/ssh/eeploi-moduli`), no NIST curves or SHA-1 offered, host keys ed25519 and RSA |
| 4 | `first-boot/04-admin-user.sh` | The owner's admin user, when the user data has one (`ADMIN_USER`, `ADMIN_KEY`, `ADMIN_HASH`): a home and bash, in `sudo` (which asks for its password), the password from a SHA-512 or yescrypt hash, and the one public key (ed25519, ECDSA P-256 or RSA of 3072 bits and up) without options. First it stops when `sudo` has a member or is a user's main group, also without values (step 0 has deleted the image's users). All three values are checked before anything is written (the name 3 to 12 lowercase letters, not one the helper reserves, nor `nginx`, the user nginx.org's package makes in step 1: the list in the step is the helper's `RESERVED_USERS` and `RESERVED_GROUPS` and `nginx`, and the server job in CI fails when they differ); none is no admin user. The home is 750. Records the name in `/etc/eeploi/admin-user` and verifies the user once; no check, as the user is the owner's after the first boot (D-31) |
| 5 | `stack/05-firewall.sh` | UFW: SSH, and HTTPS from Cloudflare only (`RANGES`) |
| 6 | `stack/06-fail2ban.sh` | fail2ban for SSH: bans of 1 hour that double with each new ban within a day (capped at a week), and the recidive jail (five bans in a day: every port, a week); taken at once by a running fail2ban; the old jail stays when fail2ban refuses the new one |
| 6 | `stack/06-fail2ban-trusted.sh` | eeploi's own addresses, one each and at least one, never banned by any jail (`TRUSTED_IPS`, `/etc/fail2ban/jail.d/eeploi-trusted.conf`); the old file stays when fail2ban refuses the new one |
| 7 | `stack/07-updates.sh` | Security updates only, Ubuntu's and Ubuntu Pro's (Ubuntu's own list of origins cleared), and every update of each project's own source step 1 added, services restarted after one, a package update keeps the config files eeploi changed, the SCTP, RDS and TIPC kernel modules blocked, no ICMP redirects taken or sent, no IPv6 temporary addresses, BBR (`tcp_bbr` loaded at boot, `/etc/modules-load.d/60-eeploi-bbr.conf`), martians logged (`/etc/sysctl.d/60-eeploi-network.conf`, and in UFW's own `/etc/ufw/sysctl.conf`, which UFW applies at boot after it), no dump of a setuid program and a reboot 10 s after a kernel panic (`/etc/sysctl.d/60-eeploi-kernel.conf`; where apport's unit stays, as on a `generic` server, it is stopped and masked), no restart by Ctrl+Alt+Del (`ctrl-alt-del.target` masked, `CtrlAltDelBurstAction=none` in `/etc/systemd/system.conf.d/60-eeploi-ctrl-alt-del.conf`), two leftover login notices removed: cloud-init's `93-cve-cloud-init` where root's password is locked (`/etc/eeploi/root-locked`), and Vultr's cloud-init box when it is all of `/etc/motd` |
| 7 | `first-boot/07-upgrade.sh` | Installs every update Ubuntu offers this server now, once, new packages they need included and none removed; a failed update fails the first boot; records it in `/etc/eeploi/updated`; stops apt's timers again, as an apt update starts them; removes cloud-init's CVE-2026-122155 login notice its update may write where step 0 locked root's password (`/etc/eeploi/root-locked`), as step 7 above does. No reboot: that comes after the first boot |
| 8 | `stack/08-real-ip.sh` | Real visitor IPs: nginx takes `CF-Connecting-IP` from Cloudflare's ranges (`RANGES`, `/etc/nginx/conf.d/cloudflare.conf`) |
| 8 | `stack/08-nginx.sh` | eeploi's own `/etc/nginx/nginx.conf`: workers as `www-data`, `conf.d` and `sites-enabled` read (`sites-available` and `sites-enabled` made), no nginx version in headers and error pages (`server_tokens off`); room for large FastCGI headers, request bodies up to 16 MB for every site (`client_max_body_size 16m` in `http {}`, `/etc/nginx/conf.d/eeploi-uploads.conf`), no default site (nginx.org's `conf.d/default.conf`, Ubuntu's `sites-enabled/default`), a catch-all that refuses the TLS handshake for unknown hosts; taken at once by a running nginx; the old config comes back when nginx refuses the new one or doesn't reload. eeploi's own rotation of nginx's logs, a site's too (`/etc/logrotate.d/nginx`, D-35): daily, 14 kept, compressed but the newest, a new log `www-data:adm` 0640, then nginx opens its logs again |
| 9 | `stack/09-logs.sh` | journald keeps at most 500 MB (`/etc/systemd/journald.conf.d/60-eeploi.conf`, journald restarted when it changes); an older release's log rotation for a folder nothing writes to (`/etc/logrotate.d/eeploi`) goes |
| 10 | `stack/10-stop-order.sh` | At a shutdown, running work finishes first and the site stops last, the reverse of the boot order (D-37): cron stops first, so no new task starts; `eeploi-cron-wait.service` (`/etc/systemd/system/eeploi-cron-wait.service`, enabled and started, after Supervisor and each database's unit) waits up to 5 minutes for the tasks cron left running (what is left in cron's control group), while Supervisor and the site still run; then Supervisor, its programs up to 5 minutes (`TimeoutStopSec=300`); then nginx and each PHP-FPM installed (a drop-in each, `/etc/systemd/system/<unit>.d/eeploi.conf`: `Before=supervisor.service eeploi-cron-wait.service` and `After=` each database's unit); then each site's Redis and the database. At boot the other way round, cron last. An idle server waits for nothing. Supervisor's drop-in (`/etc/systemd/system/supervisor.service.d/eeploi.conf`, D-36): at its stop timeout, or as soon as supervisord has exited, the kill reaches every process left in the unit, not supervisord alone (`KillMode=mixed`), so a reboot doesn't wait 90 s more for a program that outlived it; and Supervisor starts after the database's unit and stops before it (`After=postgresql.service mysql.service mariadb.service`; one not installed is ignored) |
| 10 | `stack/10-restart.sh` | When nginx or the database fails (its main process dies, or the OOM killer kills one of its processes and systemd stops the unit), systemd starts it again 5 s later (`Restart=on-failure`, `RestartSec=5s`): a drop-in `eeploi-restart.conf` for each of `nginx.service`, `postgresql@.service` (each cluster), `mysql.service` and `mariadb.service` installed under its own name |
| 10 | `stack/10-start.sh` | Starts the services, checks SSH listens on IPv4 |
| 11 | `first-boot/11-report.sh` | User data, after the release. Sends the host keys and the server's public IPv6, if any, to eeploi over IPv4, every 30 seconds until eeploi takes or refuses them; nothing with `REPORT_URL` `none` |

`stack/start.sh`, `ubuntu-26.04/start.sh` (the user data's root and Ubuntu check), `first-boot/start.sh`, `stack/values.sh`, `first-boot/values.sh` and `first-boot/run.sh` are no steps: they set the shell options, the reports to eeploi and the values, and call the helper. Nor is `stack/fingerprint.sh` (Fingerprint), which is not part of a server's script, nor are the probes ([PROBES.md](PROBES.md)).

## Markers

`markers` gives each step one marker, which says when it may run:

| Marker | Runs |
|---|---|
| `first-boot` | Only when a server is installed. Every step in `first-boot/` has it |
| `always` | On a live server too, in a rollout to every server. The helper fills only `{user}`, `{port}`, `{php}`, `{version}` and `{name}` in it |
| `window` | On a live server only with a manual "update now" |

A third column may hold flags, comma separated, set by the pull request that changes the step: `security` (the change is a security fix), `needs-restart` (a service must restart for it), `needs-reboot` (it takes effect after a reboot). No flags, no column.

The markers are not part of a server's script, so a new server gets the same script with or without them.

## Checks

Each step `NN-name.sh` has a `NN-name.check.sh` next to it: a read-only check that the step left the server as it should. A check reads the same values (`DEPLOY_USER`, `SSH_PORT`, `PHP`) and writes nothing. In `bin/render.sh --checks` each check runs in its own subshell under `set -e`, so any line that fails fails it, and prints `ok` or `failed` with its file. At a first boot the helper runs every check after the steps, and a check that fails fails the first boot.

The lock-root check needs root's password locked. Once step 0 has locked it (`/etc/eeploi/root-locked`, root's), a password the owner set later (the provider's Reset root password) passes too, with the note "root has a password (set after the first boot); root can't log in over SSH". No password never passes.

## Probes

A probe, one per piece of software, prints the settings in effect, for a report. [PROBES.md](PROBES.md) has the format, the probes and their lines, and their limits.

## CI

Two jobs run for each OS folder, on every pull request and every push to `main`, in the image of its entry in `ci.yml`. `check` passes when every OS folder's check passed.
Each test case is a comment in `.github/workflows/ci.yml`, next to the step that runs it.

- **`check (OS)`**: the files, the release build and each step on its own.
  Every `.sh` passes `bash -n`, and shellcheck passes on the scripts `bin/render.sh` makes from the steps (they are fragments): the whole first boot, the user data and each step as the helper runs it; on the checks and on `bin/`.
  The layout holds: `bin/check-layout.sh` says what it checks, step 1 and its check pinning the same Composer and sources (each key's SHA-256, address and component), and step 7 and its check allowing the same origins, one for each source, among it.
  Every `minisign -V` takes only a prehashed signature.
  The first boot's report to eeploi works against a fake eeploi, and step 11 sends it over IPv4, with the server's IPv6 and without one. Step reports and the failure report go over IPv4 too. With `REPORT_URL` `none`, no report is tried: no curl runs, no group is marked sent, and a failure still deletes the values file.
  The first boot's values are written root's and 0600, read as given and never as bash, refused when the file or a value is wrong, and a failure is reported once a server. `REPORT_URL` takes `none` and no other word.
  `bin/render.sh`'s values for a real server's test change only their own values in the user data, and the helper's download in place of `{helper_download}`; a value the server would refuse is refused. That download, of the helper release CI pins, checks its signature and SHA-256 and leaves the helper in place; another SHA-256 stops it.
  A release builds from a tag, matches its manifest, and refuses what the helper would refuse; `generic`'s manifest has every step but the clean baseline.
  One more, made-up OS folder, with no script changed and no `RECIPES_OS`, passes the layout once CI has its entry, and its release has a manifest per provider for each OS folder.
  `--verify` takes only a release that is unchanged and signed, prehashed, with the right key.
  The key in `minisign.pub` is `RECIPES_PUBKEY` in the helper release CI pins (`HELPER_TAG`), and the provider name rule in `bin/` is the one `recipe-run` checks there.
  The values `bin/release` reads from the commit (`bin/release-values.sh`) read from this tree: one `HELPER_TAG` line, one `HELPER_PUBKEY` line and the providers.
  In a fresh container of the OS, each `always` step runs twice as the helper runs it, leaves `/etc` the same on the second run, fails no unit (none left failed, nor restarting after a failure), and passes its check.
  The stop order (D-36, D-37): step 10's check fails without each line of each file it writes. In one stop of cron, the wait, Supervisor and nginx, as a shutdown does it, with the limits cut for the test: a task cron started holds the stop until it ends, while Supervisor runs and nginx answers; a program that ignores SIGTERM is killed at Supervisor's limit, while nginx still answers, and outlives Ubuntu's own unit; nginx stops after Supervisor; a task longer than the wait's limit holds it that long only. Supervisor starts with none of the database units there.
  nginx's main process, killed, runs again, and stays down with Ubuntu's own unit; the restart drop-in goes to each database unit installed under its own name, none to an alias, and to every cluster of PostgreSQL's template. journald restarts for a changed drop-in only, and then says its 500 MB cap (D-38).
  Each check is read-only, and where `ci.yml` tests it, fails without what its step writes.
  Step 0 refuses a provider the helper refuses and writes nothing.
  The clean baseline, run twice, removes an image's users, cloud-init's sudo rule, droplet-agent's apt source, swap files in fstab and sysctl files no package owns, and deletes no user made after it. With stand-ins for the server metapackages and the packages they hold, it purges the metapackages, udisks2, multipath-tools, apport, snapd, fwupd with fwupd-signed, networkd-dispatcher, packagekit with software-properties-common (in one purge), landscape-common and lxd-installer with what they leave to autoremove, those in one purge, and keeps every other package a metapackage held, and jq, marked as installed by hand; the check fails with snapd, fwupd, fwupd-signed, networkd-dispatcher, packagekit (alone or with software-properties-common), landscape-common or lxd-installer back. A purge that would install another package keeps the package, apport and its handler go in one purge with nothing installed, and a metapackage with nothing found to keep stays.
  The fingerprint prints only known facts.
  In a fresh container of the OS without the software, each probe prints nothing but the apt and kernel ones, and no error.
- **`server (OS, DATABASE)`**: a whole server, built from the user data as eeploi renders it, passes the helper's own `recipe-run`, once for each database (`mariadb-server`, `mysql-server`, `postgresql`), each with PHP 8.5 from packages.sury.org, nginx, Node.js and Redis from their own sources.
  The first boot runs every step of the release, each as a script of its own, then every check, and reports the host keys once, with no failure; its values file is gone after it. PostgreSQL's first boot has `REPORT_URL` `none`: it ends the same, and nothing tries to report.
  The helper is the release CI pins, with only its recipes key and its release address changed for a test key and a local server.
  `recipe-run` on a release built in CI ends `result ok` twice, the second time with every step the same, and fails when a check fails.
  After the first boot's updates no update waits, and their check fails without the record they leave (`/etc/eeploi/updated`).
  Root's password: a password set passes with a note when step 0 locked root first (`/etc/eeploi/root-locked`) and fails without that; no password fails both; locked passes both, without a note.
  npm, as the deploy user runs it, is the one Node.js brings and prints no warning and no update notice, also after a Node.js update; it reads an `npm:` alias in `overrides`. The check fails with the notice on and with an older release's npm in `/usr/local`.
  Composer, as the deploy user runs it, is the release step 1 pins. Step 1's Composer with a wrong SHA-256 stops with its message and leaves the Composer there as it was, no temp file; the check fails on another Composer, owner or mode; the step puts the pinned one in place of another one and of none, makes it root's and 0755 again, and leaves it the same on a second run.
  The settings SSH runs with, after every drop-in, are step 4's.
  nginx refuses the TLS handshake for an unknown host.
  Step 8's rotation of nginx's logs takes a site's as the helper names them: after a rotation every nginx process writes to the new logs, which are `www-data`'s and `adm`'s, 0640, the next rotation compresses the one before, and 14 are kept. Step 8's check fails with 52 kept, a line less, another owner or another mode, and the step puts it right (D-35).
  The deploy user logs in with OpenSSH's client and a key, as eeploi does, and gets the ed25519 host key.
  A user the image brings in `sudo` is deleted by the clean baseline before step 4.
  The admin user: a bad name, key or hash, or only some of the three, stops its step with nothing written; good values make it, and it logs in with its key and gets `sudo` with its password. Only the deploy user's group, `sudo` and `eeploi-ssh` log in. The fingerprint doesn't count the admin user as an image's user.
  ssh-audit reports on SSH's crypto, a report only.
  Each probe, run twice as the helper runs it, leaves `/etc` the same, prints only `<key> <value>` lines and the lines expected, and never a secret planted in the config files, a banned IP or eeploi's own addresses.
  The helper's `server-report` and `server-usage`, run twice each through sudo as the deploy user with those secrets still planted, exit 0 with JSON. The report says eeploi set the server up, runs every check `recipe-run` kept and each passes, runs every kept probe (`ok` or `not-installed`, no line refused); the usage has its disks, memory and swap. Neither shows a secret, and `/etc` stays the same. `server-report --json` gets the usage error (exit 64) and prints nothing on stdout. After it, no planted secret is left in `/etc`. The JSON report goes to the job summary.
  Each source's pinned key is the one apt checks it with, and step 1's check fails on another key, source or pin, on a package from another source, and on MySQL listening elsewhere. Step 1 run again, without `DATABASE` and with keys that are not the ones it pins, writes them again and passes its check. unattended-upgrades takes the updates of each source, and only the database's own source is there.
  The database logs in as the helper does (root over the socket for MariaDB and MySQL, `postgres` by peer) and runs its source's major; MySQL listens on 127.0.0.1 only.
  The stop order, shown in `systemctl list-dependencies --after` and `--before` for cron, the wait, Supervisor, nginx and PHP-FPM (step 10's check holds each pair): Supervisor, nginx and PHP-FPM start after the unit that runs the database (PostgreSQL's cluster through `postgresql.service`), so they stop before it (D-36, D-37). A boot's start of `multi-user.target` has no ordering cycle (`systemd-analyze verify`), and the test finds the one a test drop-in makes.
  The image's ubuntu-server, udisks2, multipath-tools, apport, fwupd with fwupd-signed, networkd-dispatcher, packagekit with software-properties-common, landscape-common and lxd-installer are gone after the first boot, and fwupd-refresh.timer, packagekit's apt hook, landscape's login notice and lxd-installer's socket with them, apport with its handler in one purge and packagekit with software-properties-common in one, nothing installed in their place, jq (held by fwupd alone) stays, marked as installed by hand, chrony stays and runs, the other packages ubuntu-server held, rsyslog and ubuntu-pro-client stay, none removed in between, what they left to autoremove went in one purge, apt has nothing more to autoremove than before, and core dumps no longer pipe to apport (D-32). The database's main process, killed, runs again and logs in; PHP-FPM's own unit has `Restart=on-failure` (D-38).
  nginx's temp folders are `www-data`'s, the workers' user.
  Last, Lynis audits the MariaDB server: its hardening index, warnings and suggestions go to the job summary and the report is kept, a report only, never a failure.

A CI change updates the comments in `ci.yml`. This section changes only when what a job guarantees changes.

## Values

The user data holds no value as shell code. eeploi fills in only two things:

- `{values}`: the whole `/etc/eeploi/first-boot.conf`, as one base64 string in single quotes, which `first-boot/values.sh` decodes into the file (root's, 0600) before anything reads it.
- `{helper_download}`, alone on its line: the lines that download eeploi-helper and check it, which eeploi renders itself.

`first-boot.conf` holds one `KEY=value` a line:
- `REPORT_URL`, `RECIPES_VERSION`, `PROVIDER`, `DEPLOY_USER`, `SSH_PORT`, `PHP`;
- `DEPLOY_KEY`, `TRUSTED_IPS`, `RANGES`, `DATABASE`;
- `ADMIN_USER`, `ADMIN_KEY`, `ADMIN_HASH` (all three empty: no admin user).

`REPORT_URL` is a web address, or `none`, written on purpose: the first boot then reports nothing, no failure, no step group and no host keys (D-33). A server for a test is read over SSH instead.

`first-boot/start.sh` reads the file line by line and never sources it. Its rules, one line per key (the key and the pattern its whole value must match):
- every key is required, each once;
- no other line;
- no CR or NUL anywhere;
- the deploy user is not root.

A new value is one line in the file and one rule. A file that breaks a rule stops the first boot before the report URL is read, so no report goes out. The file is deleted then, after the release has run, or at the first failure.

In the release, the helper fills in only `{user}`, `{port}`, `{php}`, `{version}` and `{name}`.

Step 0 writes the values a later run of the steps needs to `/etc/eeploi/recipes.conf`, root's, 0644. One `KEY=value` per line, each key once, `#` comments, nothing else. It is read, never sourced:

```
DEPLOY_USER=deploy
SSH_PORT=10022
PHP=8.4
PROVIDER=hetzner
```

Its check: `/etc/eeploi` is root's and 0755; the user (not root) and the port (22 or 10000 to 32767) are the ones the server runs with; `PHP` only has to be a version, since the default PHP may change later.

`bin/render.sh` renders the user data with example values, for CI and for a look. Each of these sets one:
- `RENDER_PHP`: the PHP version (`8.5`).
- `RENDER_DATABASE`: the database, as `first-boot.conf` names it, or empty for none (`mariadb-server`).
- `RENDER_REPORT_URL`: the report URL, or `none` for no report (`https://eeploi.example/report`).
- `RENDER_TRUSTED_IPS`: eeploi's addresses (two documentation addresses).
- `RENDER_ADMIN=none`: no admin user (`owner`, with a throwaway key and the hash of `password`).

For a real server's test, these set the rest, each checked with the rule the server uses. Without them, and without `RENDER_REPORT_URL=none`, the output is as before.
- `RENDER_RECIPES_VERSION`: the release the helper runs (`99.0.0`).
- `RENDER_PROVIDER`: the provider, one of `providers` (`example`).
- `RENDER_HELPER_VERSION` and `RENDER_HELPER_SHA256`, both or neither: the helper's download, as eeploi renders it: the release from GitHub, its prehashed signature checked against the helper's key (`HELPER_PUBKEY` in `ci.yml`), then the SHA-256 given (without them, an empty line).
- `RENDER_ADMIN_KEY`: the admin user's public key line.
- `RENDER_ADMIN_HASH`: the admin user's password, as a SHA-512 or yescrypt crypt hash (`openssl passwd -6`), as step 4 takes it.

For a real server's test, render `--bootstrap` at the release's tag (0.20.0 or later), with the release, the provider, the helper with its SHA-256, the tester's key, the hash of a password made for the run, `RENDER_REPORT_URL=none` and the tester's address (`RENDER_TRUSTED_IPS`). Then log in as `owner` on port 10022 and read the result: `cloud-init status`, cloud-init's log and the helper's recipes state (`/var/lib/eeploi/recipes/state`). A report URL that nothing answers would keep step 11 trying for 30 minutes after the first boot started, then fail the first boot there.

## Releases

`bin/release`, with no values, is the one release command. Run it in your own terminal: minisign asks for the key password. It releases `main`'s head: there is no tag before, publishing makes it (D-21). It reads its values from that commit, never from arguments (D-26, `bin/release-values.sh`):

- **Version:** the top version heading in [CHANGELOG.md](CHANGELOG.md), `## VERSION` right after `## Unreleased`, with lines under it (CI checks that on every pull request too). `## Unreleased` must be there, first, and empty: a line under it is a change not yet in a version.
- **Helper:** `HELPER_TAG` in `.github/workflows/ci.yml` (`v1.2.0` is `1.2.0`), the helper release CI tested. The one line must read `  HELPER_TAG: vN.N.N`, nothing else.
- **Providers:** the lines of `providers`, one name each, by the helper's rule, then optionally `without` and the steps of the release that provider leaves out (`generic`: a server eeploi didn't create, without step 0's clean baseline); `#` lines and empty ones skipped. At least one, none twice.

Any of these it can't read stops it before anything else, and so does any argument but `--check`. To release, write the version's changes under `## Unreleased`, then rename that heading to `## VERSION` and put an empty `## Unreleased` above it, in a pull request. The date is the GitHub release's, never in the file.

It first shows an overview: the previous version (the highest `v*` tag on GitHub), the new one, the commit and branch, the key id of `minisign.pub`, the eeploi-helper release it needs (`HELPER_TAG`) and the providers. Then it runs the checks, one line each, and stops at the first that fails, with `✗` and one line why: nothing is built, signed or uploaded.

- **main:** on `main`, nothing uncommitted, the same as GitHub's `main`, and every local `v*` tag the same as GitHub's (the build reads them for the manifest's versions).
- **Version:** no tag `vVERSION`, no release and no draft of it yet, and `VERSION` higher than every `v*` tag, compared as numbers: releases only go up. A draft left by a run that stopped stops here, with how to check and delete it.
- **CHANGELOG:** `## VERSION` right after an empty `## Unreleased`, with lines under it.
- **Helper:** release `vMIN_HELPER` of eeploi-helper is published, its `eeploi-helper` verifies against `HELPER_PUBKEY` in CI's workflow (prehashed only) and says that version.
- **CI:** CI's own run stands for the tests and shellcheck, nothing runs here. The latest `ci.yml` run of the push to `main` is on exactly this commit and passed, and its jobs `check` and, for each OS folder of the commit, `server (OS, mariadb-server)`, `server (OS, mysql-server)` and `server (OS, postgresql)` (`CI_SERVER_DATABASES` in `bin/release`) are each there once and passed. A job missing or renamed stops it: nothing found never counts as passed.
- **Key, GitHub, folder:** the key's public key (`.pub` next to the secret key, `~/.minisign/eeploi-recipes.key` or `RECIPES_KEY`) is `minisign.pub`, immutable releases are on, and `dist/VERSION/` is free.
- **Changes:** the commits since the previous release and how many files that go into a release changed (`stack/`, `first-boot/`, the OS folders then and now, `markers`, `providers`). Up to ten, their subjects, the pull request first (`#80 …`); more, the count and the `git log` command to see them. Never a diff. Text from a commit or from GitHub is printed as printable ASCII only.

`bin/release --check` stops there: nothing built, signed or published. Without it, it asks `Sign VERSION? [y/N]`, its only question, and on `y`:

1. **Build:** `bin/build-release.sh` (below), from the checked commit: the same bytes as from a tag on it. It lists the files built.
2. **Sign and verify:** every manifest with the recipes key in one minisign call, so the password is asked once, prehashed (`-H`), never `-l`; then `bin/build-release.sh --verify` against `minisign.pub`.
3. **Draft:** checks again that the folder, GitHub's `main` and its tags didn't move and no tag or release of the version appeared, then creates the GitHub release as a draft on the checked commit, with the package, the manifests and their `.minisig` files. A draft has no tag yet and can be deleted. It reads the draft back (a draft on the checked commit, the right title, only those files), downloads them, compares them byte for byte with the files built and signed, and verifies them again (`RECIPES_DIR`).
4. **Publish:** checks that the tag is still not on GitHub, then publishes the draft. That makes the tag on the checked commit (lightweight, made by GitHub) and the release immutable: this can't be undone. A publish error says whether the release is still a draft, published, or unknown. Then it checks the release again: published, immutable, the right title and only those files, downloaded and checked as the draft, and the tag on the checked commit.

Last, `RELEASED eeploi-recipes VERSION` and the SHA-256 of each file. A run that stops before publishing leaves at most a draft, with no tag, and says so: check it, delete it (`gh release delete vVERSION -R eeploi/recipes`) and run again. Until it is gone, the checks stop on it. A run that stops before publishing also removes `dist/VERSION/`, so the next run finds it free. A run that stops after publishing has released the version, and says so.

`bin/build-release.sh VERSION MIN_HELPER PROVIDER...` (it keeps its values: `bin/release` passes them) builds a release from its tag `vVERSION`, not from the working copy, in `dist/VERSION/`. `RECIPES_COMMIT` builds it from that commit instead, before the tag exists, as `bin/release` does; a tag `vVERSION` on another commit is refused, and the files are the same, byte for byte, as from a tag on that commit. It makes one package with every file a server runs (`recipes-VERSION.tar.gz`) and a manifest per provider and OS folder (`recipes-VERSION-PROVIDER-OS.manifest`, such as `recipes-0.18.0-hetzner-ubuntu-26.04.manifest`), without the steps the provider leaves out in `providers`. It refuses a file that is not a plain file, such as a link, a path the helper refuses (each part must match `[A-Za-z0-9_][A-Za-z0-9._-]*`, so none starts with `-` or `.`), and a NUL in a list of steps or in `markers`, which bash would drop unseen. It signs nothing. The signature covers the whole manifest, and the manifest has the SHA-256 of every file.

`bin/build-release.sh --verify VERSION MIN_HELPER PROVIDER...`, with the same values, builds the release again from its tag (or `RECIPES_COMMIT`) and changes nothing. `dist/VERSION/` must hold exactly the files built, with the same bytes, and a `.minisig` per manifest that verifies the manifest built against `minisign.pub`, the recipes public key (its key id is in its first line). Only prehashed signatures (algorithm `ED`, minisign's default) count: a legacy one (`minisign -l`, `Ed`) is refused, as the helper refuses it. A manifest signed with another key, a stale signature or a changed file fails here, before upload. `RECIPES_DIR` sets another folder to verify than `dist/VERSION/`, with `--verify` only. The key in `minisign.pub` must be the same as `RECIPES_PUBKEY` in eeploi-helper.

A manifest is plain text, one fact per line:

```
format 1
release 0.4.0
target example ubuntu-26.04
min-helper 0.5.0
step <sha256> <marker> <introduced> <changed> <flags|-> <path>
file <sha256> <path>
```

`min-helper` is the eeploi-helper release needed to run it. The `step` lines are in run order, with the marker and flags from `markers`, the release the step came in and the first release since which it is the same. The `file` lines are the other files a run reads: `start.sh`, `values.sh`, `first-boot/start.sh`, the checks (also those of the user data's steps), the probes (in the order of `probes`) and `fingerprint.sh`.

## Fingerprint

`stack/fingerprint.sh`, run as root, reads what the provider's image brought and prints it, one fact per line; a key may repeat. It writes nothing.

```
fingerprint 1
kernel 6.17.0-8-generic
swap 0
cloud-init-datasource nocloud
default-user none
apt-mirror http://archive.ubuntu.com/ubuntu
agent qemu-guest-agent
```

`swap` is in kB. `default-user` is each user with a login and a regular UID, apart from the deploy user and the owner's admin user (`/etc/eeploi/admin-user`), or `none`. `agent` is a known provider agent, installed as a package or a snap.

## Pinned copy

eeploi pins the commit and the SHA-256 of the files in `first-boot/`, `stack/` and the OS folders, taken as:

```bash
find first-boot stack $(bash -c '. bin/os-folders.sh && os_folders') -type f | LC_ALL=C sort | xargs sha256sum | sha256sum
```

Each server eeploi builds records that commit and SHA-256.

## Contributing

Thank you for considering a contribution. The [contribution guide](.github/CONTRIBUTING.md) says how.

## Security Vulnerabilities

Please report a security problem privately, as the [security policy](.github/SECURITY.md) describes, never in a public issue.

## License

eeploi recipes is open-sourced software licensed under the [MIT license](LICENSE.md).
