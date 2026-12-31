# Changelog

All notable changes to eeploi recipes, in the style of [Keep a Changelog](https://keepachangelog.com/en/1.1.0/). Versions follow [semver](https://semver.org); while eeploi is in development they stay on 0.x: a patch release is a fix that leaves servers the same, a minor release a new or changed step. A release's date is the date of its GitHub release.

`bin/release` releases the top version below, and only while `## Unreleased` is empty.

## Unreleased

## 0.22.0

### Changed

- Step 0's cloud-init drop-in also has cloud-init-local wait for `systemd-udev-settle.service`, so udev has renamed the network card before cloud-init's DHCP (D-29). The wait for AppArmor alone was too short on Hetzner. The drop-in is now `/etc/systemd/system/cloud-init-local.service.d/eeploi.conf`.
- Step 0 writes `/etc/eeploi/first-boot-id`, the boot it first ran in. Its check needs it, and fails when `cloud-init status` reads error in a later boot.
- CI: the check fails without each line of the drop-in and with the boot ID file wrong. A faked cloud-init error fails it in a later boot, not in the first.

## 0.21.0

### Changed

- Step 8's `nginx.conf` runs nginx's workers as `nginx`, nginx.org's own user (was `www-data`, D-35). Its check needs the new line, and CI finds the workers running as `nginx`.
- Step 8 makes nginx's log folder `/var/log/nginx` root's and `nginx`'s, 0710, so no site user reads another site's log; nginx makes a site's first log root's and 0644. Its check needs the folder so.
- The clean baseline (step 0) also purges packagekit with software-properties-common in one purge, landscape-common and lxd-installer, each when installed and it goes alone, then what they leave to autoremove, as for the other packages a server doesn't use (D-32, D-38). apt started packagekit's daemon after every run, through its apt hook; software-properties-common, which depends on packagekit, brings `add-apt-repository`, which no step uses, and packagekit's purge alone would take it, so the two go together. landscape-common ran a Python sysinfo script at every SSH login, for the login notice. lxd-installer installs LXD's snap on first use, and snapd already goes. rsyslog and ubuntu-pro-client stay. Its check also fails on any of them installed that could go alone, packagekit with software-properties-common as one (`installed, and could go alone: <packages>`).
- Step 9 no longer writes `/etc/logrotate.d/eeploi`, the rotation of `/home/<deploy user>/.eeploi/*/*.log`, a path nothing writes to: Supervisor rotates the worker logs in its own folder, and the scheduler's output is discarded. Its check of the file's path and `su` line, and of `logrotate -d` taking it, goes with it. The journald cap stays.
- Step 8 writes nginx's log rotation whole, eeploi's own, like `nginx.conf` (`/etc/logrotate.d/nginx`, D-35): every log in `/var/log/nginx`, a site's too, daily, 14 kept, as Ubuntu's rotation did (nginx.org's, there since 0.19.0, keeps 52), compressed but the newest, none rotated while empty, a new log `nginx:adm` 0640, as nginx.org's, then `USR1` to `/run/nginx.pid`, so nginx opens its logs again. An nginx update keeps it (D-27). Its check needs the file byte for byte, root's and 0644.
- CI: the clean baseline's stand-ins add packagekit, software-properties-common, landscape-common and lxd-installer: step 0 purges the four, packagekit with software-properties-common in one purge, and the check fails with each back, packagekit alone or with software-properties-common. The server image has them as ubuntu-server and cloud-init bring them, and rsyslog and ubuntu-pro-client: after the first boot the four are gone, with packagekit's apt hook, landscape's login notice and lxd-installer's socket, and rsyslog and ubuntu-pro-client stay. Step 8's check fails with 52 kept, a line less, another owner or another mode, and the step puts it right. The server job tests step 8's rotation of a site's logs: every nginx process writes to the new logs after it, their owner and mode, the compression at the next rotation and 14 kept.

## 0.20.1

### Changed

- The clean baseline (step 0) purges what its purges leave to autoremove in one purge, when together they go alone, so a first boot is minutes faster: one by one, each purge read apt's cache and ran dpkg's triggers again, and 44 such packages took 7.4 of a 15-minute first boot (D-32). When they can't go together, each goes on its own when it goes alone, again until a round purges nothing, as before. The same packages go and stay, with the same lines, by the same rule; only packages that need each other, of which none went alone before, now go too, when the whole set goes in one purge; when it can't, they stay, as before. No plain autoremove, and no check, as before.
- CI: the stand-ins' leftovers, one of which went alone only in a second round, go in one purge (apt's history log), and a set that can't go together goes one by one with the same lines; on the server image, what the clean baseline leaves to autoremove goes in one purge.

## 0.20.0

### Changed

- Needs eeploi-helper 1.7.1 (`min-helper 1.7.1`), whose site Redis units stop before Supervisor, as the stop order below needs (D-37). CI tests with it (was 1.6.0).
- At a shutdown, running work finishes first and the site stops last, the reverse of the boot order (D-37, D-36). A new `always` step, `stack/10-stop-order.sh` ("10. Stop order", in the `web-server` group of the step reports, `first-boot/start.sh`), writes the unit and drop-ins below and reloads systemd. A server built earlier gets it with `recipe-run`. Ubuntu's units stopped side by side: cron left a task it started running until the last shutdown step killed it, after the database had gone; Supervisor got systemd's 90 s; nginx and PHP-FPM stopped at once.
  - cron stops first, so no new task starts. Then a new unit, `eeploi-cron-wait.service` (enabled and started, after Supervisor and each database's unit), waits up to 5 minutes for the tasks cron left running (what is left in cron's control group), while the workers and the site still run. Stopped while cron runs, it doesn't wait.
  - Supervisor stops next, its programs up to 5 minutes, then SIGKILL. Its drop-in, `/etc/systemd/system/supervisor.service.d/eeploi.conf`:
    - `KillMode=mixed`: Ubuntu's `supervisor.service` stops supervisord alone (`KillMode=process`), so when systemd's stop timeout killed supervisord, a program that ignores SIGTERM kept running, and a reboot waited another 90 s for it before the last shutdown step killed it. The stop runs as before (`supervisorctl shutdown`, SIGTERM to supervisord), and SIGKILL goes to every process left in the unit at the timeout, or as soon as supervisord has exited: a process supervisord leaves behind, such as a program's child, no longer runs on outside Supervisor.
    - `TimeoutStopSec=300` (was systemd's 90 s): a program's `stopwaitsecs` up to 300 s counts for supervisord itself too, as it does for `supervisorctl stop` and `restart`.
    - `After=postgresql.service mysql.service mariadb.service`: Supervisor and the database were both ordered after the network only, so a shutdown stopped them at once. Now Supervisor stops first, and a job that is still running keeps its database while it finishes. A unit that isn't installed is ignored, so the one drop-in fits every database.
  - nginx and each PHP-FPM installed stop after Supervisor and before the database, so the site keeps serving until the work has finished: a drop-in each (`/etc/systemd/system/nginx.service.d/eeploi.conf`, `/etc/systemd/system/php8.5-fpm.service.d/eeploi.conf` and the like), with `Before=supervisor.service eeploi-cron-wait.service` and `After=` each database's unit. Each site's Redis (the helper's) and the database stop last. The wait, nginx and PHP-FPM name the database's units and the wait themselves, so the order holds with Supervisor stopped by hand.
  - At boot the other way round: the database, then nginx and PHP-FPM, then Supervisor, then cron; a database that takes long to start keeps the sites down until it has started. A shutdown takes up to 10 minutes longer, and only while something runs.
  - Its check needs each file byte for byte, root's and 0644, the wait enabled and active, and `systemctl show` to give each order, `KillMode=mixed` and both 5-minute limits.
- CI: the always steps' container has Supervisor and cron, and `bin/test-stop-order.sh` tests step 10. Its check fails without each line of each file. In one stop of cron, the wait, Supervisor and nginx, as at a shutdown, with the limits cut for the test: a task cron started holds the stop until it ends, while Supervisor runs and nginx answers; a program that ignores SIGTERM is killed at Supervisor's limit, while nginx still answers, and outlives Ubuntu's own unit without the drop-in; nginx stops after Supervisor; a task longer than the wait's limit holds it that long only. Supervisor starts with none of the database units there. The server job has cron, shows the order in `systemctl list-dependencies --after` and `--before` with each database and PHP-FPM, and finds no ordering cycle in a boot (`systemd-analyze verify`).
- nginx and the database start again 5 s after they fail: their main process died, or the OOM killer killed one of their processes and systemd stopped the unit (D-38). A new `always` step, `stack/10-restart.sh` ("10. Restart after a crash", in the `web-server` group of the step reports), writes a drop-in `eeploi-restart.conf` with `Restart=on-failure` and `RestartSec=5s` for each of `nginx.service`, `postgresql@.service` (every cluster), `mysql.service` and `mariadb.service` installed under its own name (MariaDB's `mysql.service` alias gets none), and reloads systemd. The units had `Restart=no` (nginx, PostgreSQL) or `on-abort` (MySQL, MariaDB). Its check needs each drop-in byte for byte, root's and 0644, and `systemctl show` to give `Restart=on-failure` and 5 s, for PostgreSQL in each cluster's unit.
- Step 7 writes `/etc/sysctl.d/60-eeploi-kernel.conf`: `kernel.panic = 10`, so a kernel panic reboots the server after 10 s instead of hanging it, and `fs.suid_dumpable = 0`, no dump of a setuid program (D-38). Where apport's unit is still installed (a `generic` server, whose release has no step 0), step 7 stops and masks it, so it no longer sets `fs.suid_dumpable` to 2 and pipes core dumps to itself at each boot. Its check needs both lines and both values in effect, apport's unit, where installed, masked and not active, and `core_pattern` not piping to apport. An owner's own later sysctl file with `kernel.panic` or `fs.suid_dumpable` wins after a reboot, and the check then fails; a `generic` server that is a container may not be able to set `kernel.panic` at all, and reads its host's `core_pattern`, so the check fails there while the host pipes to apport.
- Step 9 caps journald at 500 MB (`SystemMaxUse=500M` in `/etc/systemd/journald.conf.d/60-eeploi.conf`; was a tenth of the file system, up to 4 GB) and restarts journald when the file changed (D-38). Its check needs the drop-in byte for byte, root's and 0644, and no config file read after it with another `SystemMaxUse`.
- The clean baseline (step 0) purges the server metapackages `ubuntu-server` and `ubuntu-server-minimal`, then udisks2, multipath-tools, apport and snapd with the image's snaps, each when installed and it goes alone, then what those purges leave to autoremove, as for droplet-agent and ModemManager (D-32, changed: metapackages and snapd were kept). Before a metapackage goes, every other installed package it depends on or recommends (for a virtual name, each installed package that provides it) is marked as installed by hand, so cloud-init, sudo, apparmor and the standard tools stay and no autoremove takes them. apport's unit stops, then apport and its handler go in one purge, so core dumps no longer pipe to it: on Ubuntu 26.04 apport depends on its handler or on systemd-coredump and python3-zstandard, so the handler's purge alone would install those or take apport. A purge that would install another package no longer goes alone, for every package step 0 purges (was: only one that would take another package stayed). A metapackage with nothing found to keep stays, with a line: the list is read before the mark, so a dpkg-query that fails stops the step. Its check fails on any of them installed that could go alone, by the same rule, apport with its handler (`installed, and could go alone: <packages>`; was `<package> is installed`). A server built earlier keeps them.
- The clean baseline (step 0) also purges fwupd and fwupd-signed in one purge, and networkd-dispatcher, each when installed and it goes alone, then what they leave to autoremove, as for the other packages a server doesn't use (D-32, D-38). fwupd, which updates the hardware's firmware (on a cloud server the provider's), took 44 MB while it ran, which it does on demand, such as for `fwupd-refresh.timer`'s check for new firmware data; `ubuntu-server` recommends it, so step 0 marked it as installed by hand and kept it. networkd-dispatcher (16 MB, always running) runs hook scripts as a network link goes up or down; it is held by chrony's Recommends alone, and its only hook is chrony's, which marks chrony's sources online or offline. chrony stays and keeps polling its sources without it; after a network outage it picks up again at its next poll instead of at once. jq, which only fwupd may hold, is marked as installed by hand before fwupd's purge, so it stays. Its check also fails on fwupd, fwupd-signed or networkd-dispatcher installed that could go alone, fwupd with fwupd-signed as one (`installed, and could go alone: <packages>`). A server built earlier keeps them.
- CI: the always steps' container tests the restart (nginx's main process killed runs again, and stays down with Ubuntu's own unit; stand-ins for MariaDB with its alias and for PostgreSQL's cluster template), journald's restart and cap, and step 7's new lines, with a stand-in apport unit. The clean baseline is tested with stand-ins for the metapackages and what they hold, a virtual package among them; with a package source of CI's own, a purge that would install another package keeps the package, also when run again, and apport and its handler go in one purge with nothing installed; and a metapackage with nothing to keep stays, its check failing on it. Step 7's check fails on a `core_pattern` that pipes to apport; the job sets the runner's `core_pattern` to `core` first, as it is the kernel's, not the container's. `bin/run-twice.sh` also fails on a unit left restarting after a failure, not only on one left failed. The server image has ubuntu-server, udisks2 and a running apport: after the first boot they are gone, apport with its handler in one purge (neither systemd-coredump nor python3-zstandard was installed), the other packages ubuntu-server held stay and none was removed in between, apt has nothing more to autoremove than before, core dumps don't pipe to apport, the database's main process, killed, runs again, and PHP-FPM's own unit (sury.org's) has `Restart=on-failure`, so it gets no drop-in.
- CI: the clean baseline's stand-ins add fwupd, which recommends jq, udisks2 and fwupd-signed, and networkd-dispatcher, which a package standing in for chrony recommends: step 0 purges them and fwupd's leftover, jq stays, marked as installed by hand, and the check fails with snapd, fwupd, fwupd-signed or networkd-dispatcher back. The server image has fwupd, fwupd-signed and jq as ubuntu-server's Recommends bring them, and chrony running (a container skips it; here without control of the runner's clock) with networkd-dispatcher: after the first boot fwupd, fwupd-signed and networkd-dispatcher are gone, `fwupd-refresh.timer` with them, jq stays, marked as installed by hand, chrony stays and runs, and none of them was removed in between.
- `REPORT_URL` may be `none`, written on purpose: the first boot then reports nothing, no failure report, no step reports and no host keys (D-33, changed; was: a web address only). Any other value must still be a web address, and a missing one still stops the first boot. A server for a test is read over SSH instead. `first-boot/start.sh`'s rule and its `report()` and `step_report()` change; eeploi's own report URL works as before. CI: `REPORT_URL` takes `none` and no other word; with `none`, no curl runs, no group is marked sent and a failure still deletes the values file; PostgreSQL's server job boots with `none`, ends the same, and nothing tries to report.
- `bin/render.sh` takes the values for a real server's test: `RENDER_RECIPES_VERSION`, `RENDER_PROVIDER` (one of `providers`), `RENDER_HELPER_VERSION` with `RENDER_HELPER_SHA256` (the helper's download, as eeploi renders it), `RENDER_ADMIN_KEY` and `RENDER_ADMIN_HASH`, each checked with the server's own rule, and `RENDER_REPORT_URL=none`. Without them, its output is as before. CI tests them, and the download of the helper release it pins (`bin/test-render.sh`).

## 0.19.0

### Changed

- nginx, PHP, Node.js, Redis and the database come from each project's own package source, one major version a release, the same on every OS (D-35, replaces D-5): nginx 1.30 from nginx.org, PHP from packages.sury.org for every version (8.5 too, was Ubuntu's), Node.js 24 from NodeSource (was Ubuntu's 22), Redis 8 from packages.redis.io, and only the database `DATABASE` names: MariaDB 12.3 from mariadb.org, MySQL 9.7 LTS from repo.mysql.com or PostgreSQL 18 from apt.postgresql.org. Step 1 writes each as a fixed `.sources` file read with that project's key only, the key pinned in the step. Each stays on its major: nginx and Redis by an apt pin (priority 990), Node.js, MySQL and MariaDB by their major's channel, PHP and PostgreSQL by the package name (`php8.5-*`, `postgresql-18`). The server's own tools stay Ubuntu's. Step 1's check needs each source, key, pin and package from its source at its major; a database's source or server needs both.
- Step 1 writes every key, source and pin before apt reads them, so a run on a server that has them takes a key pinned anew; a database source already there is written again too, also without `DATABASE`. It stops at once for MySQL on a CPU other than amd64: MySQL's own source builds it for amd64 only, and apt would take Ubuntu's MySQL.
- Step 1 tries the whole `apt-get update` again on a sync error (a wrong size or hash) every 60 seconds for ten minutes, for every source, then stops with "A package source is updating; try again later." (was: the sury.org source only, "The PHP source is updating; try again later."). No fallback to Ubuntu's packages.
- npm is the one Node.js brings, which reads an `npm:` alias in `overrides`; the pinned npm in `/usr/local` is gone, and with it `NPM_VERSION` and `NPM_SHA256`. Step 1 removes an older release's npm there, which came first in `PATH`, and its check fails while it is there. npm's global config (`/usr/etc/npmrc`) turns its update notice off: NodeSource's package removes `/usr/lib/node_modules/npm` on each update, a builtin config in it too. The versions probe reads the npm that runs first: an older release's in `/usr/local`, else Node.js's.
- MySQL listens on 127.0.0.1 only: step 1 writes `/etc/mysql/mysql.conf.d/eeploi.cnf` (`bind-address`, `mysqlx-bind-address`) before it installs MySQL, whose own config listens on every address.
- Step 7 lets unattended-upgrades take every update of each source step 1 added, each only where its source is there (D-6, changed). Its check needs the same list.
- Step 8 writes the whole `/etc/nginx/nginx.conf` (D-27, changed): workers as `www-data`, `conf.d` and `sites-enabled` read, `server_tokens off`; it makes `sites-available` and `sites-enabled` and removes nginx.org's default site (`conf.d/default.conf`). nginx.org's own runs as `nginx` and reads `conf.d` only. On a server with Ubuntu's nginx it writes the same file. Step 8's check needs that file byte for byte and no `conf.d/default.conf` (was: a `server_tokens off` line).
- The owner's admin user can't be named `nginx` (`first-boot/04-admin-user.sh`): nginx.org's package makes that user and group in step 1. The other new packages make only users already reserved (`mysql`, `postgres`, `redis`); NodeSource's and sury.org's make none.
- `bin/check-layout.sh`: step 1's check pins each source step 1 adds, with the SHA-256 of its key block, its address and component, and step 7 and its check allow the same origins, one for each source.
- CI builds one server per database, each with PHP 8.5 from sury.org (D-7, changed; was: 8.5 from Ubuntu and 8.4 from sury.org). `bin/release` asks for `server (OS, mariadb-server)`, `server (OS, mysql-server)` and `server (OS, postgresql)`. `bin/render.sh` takes `RENDER_DATABASE` and renders PHP 8.5 by default.

A server built earlier keeps Ubuntu's packages, and step 1's check fails there under `recipe-run` (D-10).

## 0.18.0

### Changed

- Uploads up to 16 MB, one value for nginx and PHP-FPM. Nothing set a limit before, so the stock ones held: 1 MB a request for nginx, and 2 MB a file and 8 MB a request for PHP, and a form with one phone photo got a 413. 16 MB holds a photo of about 12 MB and the rest of its form, above Livewire's 12 MB a file. A larger request still gets a 413 from nginx, before PHP reads it. Step 8 writes `client_max_body_size 16m;` to `/etc/nginx/conf.d/eeploi-uploads.conf`, in `http {}`, on a live server too; where `http {}` already sets one (`nginx.conf` or another `conf.d` file), nginx refuses a second, and step 8 fails on every run, with nginx as it was. Step 2 writes `post_max_size = 16M` and `upload_max_filesize = 16M` to `80-eeploi-server.ini`, on a new server only; `memory_limit` stays PHP's. A site's own limit is for later. Both checks need the new values: step 8's reads the file from `nginx -T`, step 2's reads both values as FPM's ini files set them. A server built earlier keeps PHP's limits, and step 2's check fails there under `recipe-run` (D-10).

## 0.17.0

### Changed

- Step 0 also purges what its own purges leave to autoremove. It notes `apt-get -s autoremove` before and after purging droplet-agent, its keyring and ModemManager, and purges each package that is new on that list, only when it goes alone, again until a round purges nothing, as one may go alone only once another is gone. Each gets a line in the output; a package whose purge would take another one is kept, with a line. ModemManager left `libmbim-utils`, `libqmi-utils`, `usb-modeswitch` and `usb-modeswitch-data`, and with them `tcl`, `tcl8.6` and `libtcl8.6`, so a new server's first `apt upgrade` offered seven packages to autoremove. No plain autoremove: what the image itself left to autoremove stays, as an autoremove could take base packages on an image where a metapackage is gone. Step 0's check is unchanged: after the first boot apt can't tell these packages from the image's own (D-32).

## 0.16.1

### Fixed

- Every report of a first boot goes over IPv4 (`curl -4`), as the final report already did: the step reports and the failure report too, so all of them come from the same address. On a server with IPv6 too, a step report or the failure report could go over IPv6, and a receiver that checks the server's address would refuse it. `-4` moved into `report()` (`first-boot/start.sh`), so the failure report and the final report share it (D-34).

## 0.16.0

### Added

- A first boot sends a step report as each group of steps starts, so eeploi can show how far it got: `POST` to the report URL with `/steps/<group>` appended, without a body. There are six groups, sent in this order, each once: `helper`, `packages`, `users`, `ssh-firewall`, `updates` and `web-server`. Each report gets one try, in the background, for 5 seconds at most, without a retry. One that fails or gets no answer is skipped, and the first boot never waits for it. The reports may arrive out of order; eeploi keeps the furthest group. A report URL with `?` or `#` sends none. The failure report and the final report keep their retries. `first-boot/start.sh` lists each step's group by its `STEP`, and its DEBUG trap sends the report. That covers the user data's steps and the release's, and no step file changes. `bin/check-layout.sh` fails when a step but the final report has no group, has a group outside the six, or when the groups don't run one after the other (the admin user is in `ssh-firewall`, as it runs after SSH). The user data holds one list line per step, about 25 bytes (D-33, changed; D-34).

## 0.15.0

### Added

- Step 1 installs PHP's gmp, soap and bz2 extensions (`php<version>-gmp`, `-soap`, `-bz2`), for Ubuntu's PHP and one from packages.sury.org alike. An app that requires one (such as `ext-gmp` for elliptic-curve crypto) failed at `composer install`. Step 1's check needs `php<version> -m` and `php-fpm<version> -m` to list all three.

### Changed

- Step 7 removes cloud-init's CVE-2026-122155 login notice (`/etc/update-motd.d/93-cve-cloud-init`), which the update of cloud-init writes on DigitalOcean and Vultr, on any server where step 0 locked root's password (`/etc/eeploi/root-locked`): at a first boot after the updates (`first-boot/07-upgrade.sh`), and on a live server (`stack/07-updates.sh`).
- Step 7 (`stack/07-updates.sh`) empties `/etc/motd` when it holds only Vultr's static box ("cloud-init may still be running"); a file with any other text stays as it is, also a `*` line under the box. Its check needs both notices gone.

## 0.14.0

### Changed

- Step 1 installs Composer as a pinned release, 2.11.3 (`COMPOSER_VERSION`), from getcomposer.org, and checks it against its pinned SHA-256 (`COMPOSER_SHA256`) before it goes to `/usr/local/bin/composer`, in place of the latest installer run with `php`. Another Composer in its place is replaced; a download that fails or doesn't match stops the step with a message and leaves the Composer there as it was. Composer is root's and 0755, also when the one there had the right bytes. Step 1's check needs that release, byte for byte, root's and 0755.
- Step 1 installs npm from the registry's tarball of the pinned release, 11.21.3 (`NPM_VERSION`), checked against its pinned SHA-256 (`NPM_SHA256`) and installed from that file without fetching anything else (`--offline`), in place of `npm install -g npm@11.21.3`. A download that fails or doesn't match stops the step with a message, before npm changes. Composer's download and check share the same function (`pinned_download`). Step 1's check needs npm's pinned version, read from its `package.json`.

## 0.13.0

### Changed

- The first boot runs from this release. The user data (`ubuntu-26.04/bootstrap`) holds only: the shell options, the first boot's values, the failure report, the values, root's password lock, `recipes.conf`, apt's retries and timers, eeploi-helper's download and install, one call (`eeploi-helper first-boot VERSION PROVIDER`) and, after it, the report of the host keys. The helper runs every step of `ubuntu-26.04/steps`, each as a script of its own with `first-boot/start.sh` in front of it, then every check. Its size no longer grows with the steps (D-33).
- Needs eeploi-helper 1.6.0 (`min-helper 1.6.0`), which has `first-boot`.
- The first boot's values are in `/etc/eeploi/first-boot.conf`, root's, 0600. The user data holds no value as shell code: eeploi gives the whole file as one base64 string (`{values}`), and only the helper's download besides. `first-boot/start.sh` reads it line by line with one rule a key: `REPORT_URL`, `RECIPES_VERSION`, `PROVIDER`, `DEPLOY_USER`, `SSH_PORT`, `PHP`, `DEPLOY_KEY`, `TRUSTED_IPS`, `RANGES`, `DATABASE`, `ADMIN_USER`, `ADMIN_KEY`, `ADMIN_HASH`. Every key is required, each once, with no other line and no CR or NUL; each range is lowercase with its prefix length. A file that breaks a rule stops the first boot, sends no report and is deleted, as at any failure and after the call. Root's password lock runs first, right after the shell options. Steps 1, 2, 4 (admin user), 5, 6 (eeploi's addresses) and 8 (real IPs) read the values in place of `{database}`, `{deploy_user}`, `{admin_*}`, `{ranges}`, `{trusted_ips}` and `{real_ip}`. `stack/start.sh` holds no value any more.
- A failure is reported once a server: by the step that fails, or by the user data for what fails outside a step (a failed check: its line). The 30-minute report window counts from the values file's time.
- Step 2 makes the deploy user, its `~/.eeploi` (0700) and eeploi's key line itself: `from=` eeploi's addresses, `restrict`, written as the user. It locks the user's password also when the user was there already. Its check needs that key line, `~/.eeploi`, and `~/.ssh` (0700) and `authorized_keys` (0600) as the user's.
- Step 6 (eeploi's addresses) refuses an empty list, and its check needs at least one address (D-23, changed).
- Step 3 writes only the deploy user's sudo rule (checked with visudo). Its check needs the file root's, 0440, holding that one rule, and the new-server marker root's, 0644. The helper, `helper.conf` and `/etc/eeploi/new-server` come from the user data (`first-boot/00-helper.sh`, was `00-helper-download.sh`).
- The PHP source is part of step 1, in the same place (was `php-source.sh`, rendered into step 1 by `{php_source}`). It runs for any PHP but Ubuntu's own 8.5. Its codename is fixed (`resolute`).
- Step 1 pins npm 11.21.3 itself (was `{npm}`). Step 10 names the helper's path itself (was `{helper_path}`).
- The clean baseline deletes the image's users only before the helper's first good run (`/var/lib/eeploi/recipes/state`). Before, it did so only while the helper wasn't installed, and the user data now installs the helper first.

### Added

- A release for `generic`: every step but the clean baseline (`first-boot/00-image.sh`). It is for a server eeploi didn't create. `providers` lists the steps a provider leaves out after `without`.

### Removed

- The script run by hand (`bin/render.sh --no-first-boot`).

## 0.12.0

### Added

- `first-boot/00-image.sh` ("0. Clean baseline"), with its check, after the stop of apt's timers: every server starts the same whatever its provider's image brought. It deletes every user the image made (a regular UID, but the deploy user and the owner's admin user; only before eeploi-helper is there) with its group and its home when that is `/home/<name>`, and cloud-init's sudo rule (`/etc/sudoers.d/90-cloud-init-users`), and records their names in `/etc/eeploi/image-users`; purges `droplet-agent`, `droplet-agent-keyring` and `modemmanager` when installed and each goes alone (a purge that would take another package leaves it), and droplet-agent's apt source and pin; tells cloud-init not to log key fingerprints (`/etc/cloud/cloud.cfg.d/90-eeploi.cfg`), which fails on a deleted default user; turns off and deletes swap files in fstab but eeploi's; deletes the sysctl files in `/etc/sysctl.d` no package owns, locked ones too, but eeploi's. snapd stays. Its check fails when a deleted user, the sudo rule, one of those packages that could go alone, droplet-agent's source or pin, a swap file in fstab or such a sysctl file is there, or cloud-init's file is not step 0's (D-32).
- `first-boot/00-swap.sh` ("0. Swap"), with its check, after the clean baseline and before the packages: eeploi's own swap file, `/eeploi-swap`, of 2 GB or a tenth of the root disk, whichever is less, read from the disk; on at once and in fstab. `vm.swappiness` 10 in `/etc/sysctl.d/60-eeploi-swap.conf`. Its check needs the file in use (`swapon --show`), root's and 0600, in fstab, and swappiness 10 in its file and in effect.
- Releases for `digitalocean` and `vultr`, next to `hetzner`: a manifest for each.

### Changed

- Needs eeploi-helper 1.5.0 (`min-helper 1.5.0`), which reads `PROVIDER`.
- Step 0 writes the provider to `/etc/eeploi/recipes.conf` as `PROVIDER=<name>`, from `{provider}` in the user data, after it checks the name by the helper's rule (a-z, 0-9 and inner -, at most 32); a bad one stops the step with nothing written. Its check needs the key, once, by that rule: the four keys `DEPLOY_USER`, `PHP`, `PROVIDER`, `SSH_PORT` (was three).
- Step 10 restarts sshd through `ssh.socket` only when that is enabled, otherwise `ssh` alone: on an image that runs `ssh.service` (Vultr's), systemd refused the socket and the first boot failed. Its check also needs `ssh.socket` active where it is enabled.
- Step 1 installs nginx, Redis, Supervisor, Node, npm, the database and PHP without recommended packages (`--no-install-recommends`): they brought a desktop terminal (alacritty), fonts, X11 tools and webpack. The first install line (fail2ban's few) is unchanged.
- Step 7: TCP's BBR congestion control on every provider (`/etc/sysctl.d/60-eeploi-network.conf`; `tcp_bbr` loaded now and at boot, `/etc/modules-load.d/60-eeploi-bbr.conf`), as Vultr's image sets. Its check needs the line, the module file and bbr in effect. No fq qdisc: `default_qdisc` doesn't reach a card already up, and BBR paces itself (D-32).
- Step 7: no IPv6 temporary addresses (`use_tempaddr = 0` for all, default and every interface in `/etc/sysctl.d/60-eeploi-network.conf`), as Ubuntu's cloud images set in a file of their own, which the clean baseline deletes: a server sends from its fixed address. Its check needs the lines and the value 0 on every interface (D-32).
- The first boot no longer stops on a user the image brings in `sudo`: step 0 deletes it first. Step 4 and the admin step keep their stop, for a script run by hand (D-31, changed).

## 0.11.0

### Changed

- Needs eeploi-helper 1.4.0 (`min-helper 1.4.0`): CI tests with it. Its `server-report` gives JSON only and refuses `--json`; `server-usage` is new. CI tests both, and keeps the report in the job summary as JSON (#95).
- Step 11 sends its report over IPv4 (`curl -4`), and adds the server's public IPv6 to it as `ipv6`, next to `host_keys`: the first global address that is not temporary, deprecated, tentative or failed, nor in `fc00::/7`. A server without one sends no `ipv6`; that is no failure. eeploi takes the IPv4 from where the report comes from (#95).

## 0.10.0

### Added

- `first-boot/04-admin-user.sh`, without a check: a new server can get one admin user for its owner, from three values in the user data (`{admin_user}`, `{admin_key}`, `{admin_hash}`): a home and bash, in `sudo`, the password from its hash, and the one public key without options. It stops first when `sudo` has a member or is a user's main group, also without values. The step checks all three before it writes anything (the name, 3 to 12 lowercase letters and not one the helper reserves; the key's type and size; a SHA-512 or yescrypt hash) and stops the first boot on a bad one; all three empty is no admin user. The home is 750. It writes `/etc/eeploi/admin-user` with the name and verifies the user once; after the first boot the user is the owner's, and no check judges it. The fingerprint's `default-user` skips it, as the deploy user (D-31, #90).

### Changed

- Step 4 lets in the groups of the deploy user, `sudo` and `eeploi-ssh` (`AllowGroups`), instead of the deploy user only (`AllowUsers`), and makes the `eeploi-ssh` group, empty. It stops before any change when the deploy user has no group of its own name, or when `sudo` has a member other than the admin user or is a user's main group, and puts the config before back when `sshd -t` refuses the new one. An old `eeploi.conf` goes only once `sshd -t` takes the new config. Its check needs that `AllowGroups` line, no `AllowUsers`, the group, empty, the deploy user's group with no other member or user, and no `00-eeploi.conf.prev` left aside (#90).

## 0.9.0

### Changed

- Step 7 also sets `log_martians` to `1` for `all` and `default` in UFW's own `/etc/ufw/sysctl.conf` (Ubuntu's file has `0`), leaving every other line of it as it is. UFW applies that file at boot after `systemd-sysctl`, so after a reboot martians were no longer logged. Its check fails when either key is missing there or has another value (D-30).

## 0.8.0

### Added

- `ubuntu-26.04/00-cloud-init.sh` and its check, an `always` step after step 0's apt retries: cloud-init-local starts after `apparmor.service` again (`/etc/systemd/system/cloud-init-local.service.d/10-after-apparmor.conf`), so it no longer races the rename of the network card during its DHCP at boot, which failed cloud-init's boot stages on Ubuntu 26.04. A workaround for canonical/cloud-init#7210, to be removed once cloud-init fixes the race (D-29, #85).

## 0.7.0

### Added

- `first-boot/00-apt-timers.sh` and its check: the first boot stops apt's daily timers before step 1 and waits up to five minutes for a daily job already running, since `apt-get update` fails at once while apt's lists lock is held; step 7 stops them again after its upgrade, as an apt update starts them; they stay enabled and start again with the reboot after the first boot (#77).
- `first-boot/07-upgrade.sh` and its check: the first boot installs every update Ubuntu offers this server now, after step 7 and before step 10, so a new server has no known update missing; a failed update fails the first boot (D-28, #71).
- The nginx probe prints `nginx-conf-dpkg-dist yes|no`: whether a newer stock `nginx.conf` waits next to the one in use (#72).

### Changed

- Step 0 (`stack/00-apt-retries.sh`) also has every apt install and upgrade wait up to five minutes for dpkg's lock (`DPkg::Lock::Timeout "300"` in `/etc/apt/apt.conf.d/80-eeploi-retries`), which apt's timers can hold at first boot; its check fails without it. `first-boot/07-upgrade.sh` takes it from there (#77).
- Step 8 turns nginx's `server_tokens` off in `/etc/nginx/nginx.conf` (Ubuntu's file sets `build`), so no nginx version or build name shows in the `Server` header or on error pages; its check fails when nginx.conf doesn't turn it off or any file nginx reads turns it on again. D-27: an nginx update keeps the changed `nginx.conf` (#72).
- CI tests with eeploi-helper 1.3.0.

## 0.6.0

### Breaking

What a renderer of the first boot must change:

- New value `{trusted_ips}`: eeploi's own addresses, space separated, each a single IPv4 or IPv6 address, in the new `window` step `stack/06-fail2ban-trusted.sh`, after step 6. An empty list is valid (#66).
- `{real_ip}` moved from `stack/08-nginx.sh` to the new `window` step `stack/08-real-ip.sh`, before step 8 (#59).
- Step 8 (`stack/08-nginx.sh`) is `always` now, was `window`: it holds no value the helper doesn't fill (#59).

### Added

- `stack/06-fail2ban-trusted.sh` and its check: eeploi's own addresses are never banned by any jail, `recidive` included (`/etc/fail2ban/jail.d/eeploi-trusted.conf`) (#66).
- `stack/08-real-ip.sh` and its check: nginx takes `CF-Connecting-IP` from Cloudflare's ranges, the same file as before, and the step runs `nginx -t` itself (#59).
- Probes, one per piece of software, that print the settings in effect, listed in `ubuntu-26.04/probes` and shipped in the release as `file` lines; see PROBES.md (#64).
- DECISIONS.md: the decisions, accepted risks and known limits, with a `# D-n` comment at the lines each one shapes (#62, #65).
- CHANGELOG.md (this file), and a `providers` file with the providers a release is built for.
- Repo docs: LICENSE.md, `.github/SECURITY.md`, a contribution guide, issue forms and a pull request template (#52, #53, #54).

### Changed

- Step 7: Ctrl+Alt+Del restarts nothing: `ctrl-alt-del.target` masked and `CtrlAltDelBurstAction=none` (#58).
- Step 8 keeps the files it changes aside until nginx takes the new config and reloads, and puts them back when it doesn't (#59).
- Step 0 records that it locked root's password (`/etc/eeploi/root-locked`). The lock-root check then passes on a root password set later, with a note; a password step 0 never locked still fails (#57).
- `bin/release.sh` takes no values: the version from this file, the helper from CI's `HELPER_TAG`, the providers from `providers`. It refuses to release without a version heading here, or with lines under `## Unreleased`.
- `bin/release.sh` releases from a draft it downloads and verifies first; publishing makes the tag, so a run that stops before that leaves the version free (#69).
- CI tests with eeploi-helper 1.2.0, its `server-report` included.

## 0.5.0 and older

See the [GitHub releases](https://github.com/eeploi/recipes/releases).
