# Decisions

Choices made on purpose, and the risks and limits accepted with them, so an audit can tell a choice from a mistake.

## For reviewers and audits

- Read this file first.
- A finding against an entry here is not a bug. Report it as "challenges D-n", with an argument the entry doesn't already answer.
- A rejected audit finding becomes a new entry, so the next audit doesn't raise it again.
- Anything that could be a vulnerability, an entry here included, goes through the [security policy](.github/SECURITY.md), not a public issue.

## How entries work

- One entry per decision, numbered `D-1`, `D-2` and so on. A number is never reused or renumbered.
- **Kind** is `decision`, `accepted risk` or `known limit`.
- **Accepted**, when present, names what a decision costs.
- **Decided** gives the date and the issue or pull request in this repo.
- **Where** names the files the entry shapes, if any. The line it shapes carries a comment `# D-n: …`. `bin/check-layout.sh` fails on a `D-n` comment without an entry here, and on a file in **Where** without its comment.
- A changed decision is a new entry. The old one stays, with **Replaced by** `D-n`.
- No private details: no server names, addresses or business reasons. Only what explains the code.

## D-1: Prehashed signatures only

- **Kind:** decision
- **Decided:** 2026-11-21, #18
- **What:** a release manifest's `.minisig` must be a prehashed signature (`ED`, minisign's default). A legacy signature (`Ed`, `minisign -l`) is refused, and every `minisign -V` runs with `-H`.
- **Why:** one signature format on every server and in every check. The helper applies the same rule.
- **Where:** `bin/build-release.sh`, `.github/workflows/ci.yml`

## D-2: Releases are signed in the maintainer's own terminal

- **Kind:** decision
- **Decided:** 2026-11-21, #29
- **What:** `bin/release` signs with `minisign -S -H` in an interactive terminal, where the maintainer types the key's password. CI and scripts never sign. The recipes key is its own, apart from the helper's.
- **Why:** the secret key and its password never sit on a machine or service that runs unattended. Each release needs a person.
- **Where:** `bin/release`

## D-3: SSH keeps local forwarding

- **Kind:** decision
- **Decided:** 2026-11-21, #19 (PR #35)
- **What:** `AllowTcpForwarding local` and `AllowStreamLocalForwarding local`. Remote forwarding, agent and X11 forwarding and tunnels are off.
- **Why:** an SSH tunnel to the database (`ssh -L`) is how a database client reaches it, over TCP or a Unix socket. Nothing else needs forwarding.
- **Where:** `stack/04-ssh.sh`

## D-4: SSH algorithms removed from the defaults; user keys left alone

- **Kind:** decision
- **Decided:** 2026-11-21, #36 (PR #38)
- **What:** sshd offers no NIST curve key exchange, no SHA-1 MAC and no ECDSA host key algorithm. They are removed with the `-` form, so new defaults from Ubuntu's updates still come in. Host keys are ed25519 and RSA. The ECDSA host key file stays on disk. `PubkeyAcceptedAlgorithms` is not narrowed.
- **Why:** the removed algorithms are the ones audits flag. A fixed list would freeze today's choice. Narrowing user keys would lock out working clients for no gain on the server side.
- **Accepted:** OpenSSH clients before 6.5 can't connect.
- **Where:** `stack/04-ssh.sh`

## D-5: Ubuntu's PHP, or another one from packages.sury.org

- **Kind:** decision
- **Decided:** 2026-11-21, #32 (PR #37)
- **What:** PHP 8.5 comes from Ubuntu's archive. Another version (8.3, 8.4 on Ubuntu 26.04) comes from packages.sury.org/php, a fixed source with its signing key pinned. The Launchpad PPA goes.
- **Why:** the PPA has no builds for 26.04, and its rsa1024 key is refused by apt there. sury.org is the same maintainer's archive.
- **Where:** `ubuntu-26.04/01-packages.sh`
- **Replaced by:** D-35 (2026-12-25, #119): every PHP comes from packages.sury.org, 8.5 too.

## D-6: Security updates only, and every update of a sury.org PHP

- **Kind:** decision
- **Decided:** 2026-11-22, #22 (PR #49)
- **What:** unattended-upgrades takes Ubuntu's and Ubuntu Pro's security pockets only. A PHP from packages.sury.org gets all its updates.
- **Why:** sury.org has no security channel, and PHP's security fixes come only as point releases.
- **Where:** `stack/07-updates.sh`
- **Changed on 2026-12-25 (#119):** every project's own source step 1 adds (D-35) gets all its updates, within the major its channel, package name or pin holds, each only where its source is there. None of them has a security channel. Was: a PHP from packages.sury.org only.

## D-7: CI builds PHP 8.5 and 8.4

- **Kind:** decision
- **Decided:** 2026-11-21, PR #37
- **What:** the `server` job builds two servers: 8.5 (Ubuntu's PHP) and 8.4 (sury.org). 8.3 isn't built.
- **Why:** 8.3 and 8.4 take the same path, source and key, so 8.4 stands for both.
- **Where:** `.github/workflows/ci.yml`
- **Changed on 2026-12-25 (#119):** every PHP takes the same path (D-35), so the `server` job builds 8.5 from packages.sury.org only, standing for 8.3 and 8.4. It builds one server per database instead (`mariadb-server`, `mysql-server`, `postgresql`), so each database's source and key are tested; nginx, PHP, Node.js and Redis come from their sources in each.

## D-8: Lynis and ssh-audit report, never gate

- **Kind:** decision
- **Decided:** 2026-11-21, #26 (PR #34), PR #35
- **What:** CI runs Lynis and ssh-audit on the built server and publishes their output. Neither fails a build.
- **Why:** they find what we missed. Their suggestions become issues, not automatic failures, since some are decided against here.
- **Where:** `.github/workflows/ci.yml`

## D-9: CI pins the helper release and its key

- **Kind:** decision
- **Decided:** 2026-11-21, PR #30
- **What:** CI reads one helper release (`HELPER_TAG`) and checks it with the helper's key, pinned in the workflow, not read next to the release.
- **Why:** a test against a moving or self-vouching helper proves nothing. A new helper release is a reviewed change here.
- **Where:** `.github/workflows/ci.yml`

## D-10: Every server starts from 0.21.0 or later

- **Kind:** decision
- **Decided:** 2026-11-21, PR #35; changed on 2026-12-29, #138 (Mark; was: no migration, a failed check shows the server is behind)
- **What:** no server runs a release before 0.21.0, so the steps, their checks and CI hold nothing for one: no cleanup, no migration, no test.
- **Why:** no such server exists, and none will be used.

## D-11: Checks read the config on disk

- **Kind:** known limit
- **Decided:** 2026-11-21, PR #35
- **What:** `sshd -T` and `nginx -t` read the config files, not what the running daemon loaded. A change that isn't reloaded yet passes the check.
- **Why:** neither daemon reports its running config. The steps reload or restart after a change, and a first boot ends with step 10, which starts the services.
- **Where:** `stack/04-ssh.check.sh`, `stack/08-nginx.check.sh`

## D-12: The sury.org key expires 2028-02-04

- **Kind:** known limit
- **Decided:** 2026-11-21, PR #37
- **What:** the pinned key `15058500A0235D97F5D10063B188E2B695BD4743` expires on 2028-02-04. A renewed key needs a new pin, in a new release.
- **Why:** a pinned key is checked byte for byte, so it can't follow a renewal on its own.
- **Where:** `ubuntu-26.04/01-packages.sh`

## D-13: A reload nginx takes, then rejects

- **Kind:** known limit
- **Decided:** 2026-11-22, #5 (PR #59)
- **What:** step 8 restores its old config when `nginx -t` or the reload fails. A reload command that succeeds only means nginx got the signal. If nginx then can't apply the config (a port it can't bind, for one), the step still reports success.
- **Why:** nginx reports that only in its error log, which is a fragile thing to parse. `nginx -t` catches config errors before the reload.
- **Where:** `stack/08-nginx.sh`

## D-14: A failure halfway through step 8 restores on the next run

- **Kind:** known limit
- **Decided:** 2026-11-22, #5 (PR #59)
- **What:** step 8 restores its old config only when `nginx -t` or the reload fails. If another command fails in between (a full disk, for one), the step stops with its files half written and the copy still in `/etc/nginx/eeploi.prev`. The next run takes that copy as the old config, and the check fails while it is there.
- **Why:** a running nginx keeps its loaded config until a reload, so sites keep working meanwhile. A trap for every failure would also catch the steps that run after this one in the same script.
- **Where:** `stack/08-nginx.sh`

## D-15: The real visitor IPs are a step of their own

- **Kind:** decision
- **Decided:** 2026-11-22, #5 (PR #59)
- **What:** `cloudflare.conf` (the `set_real_ip_from` lines, `{real_ip}`) is written by `stack/08-real-ip.sh`, a `window` step. The rest of the nginx config is step 8, an `always` step.
- **Why:** eeploi fills in `{real_ip}` at the first boot. On a live server the helper fills only `{user}`, `{port}`, `{php}`, `{version}` and `{name}`, so a step that holds `{real_ip}` can't be `always`. Rejected: step 8 with a rollback but staying `window`; Cloudflare's ranges in the values file, which needs a helper change. A later option is #61: the lines from `{ranges}`.
- **Changed on 2026-12-06:** the ranges come from `RANGES` in the first boot's values (D-33), and the step writes the `set_real_ip_from` lines itself. It stays `window`: on a live server nothing gives it the ranges yet.
- **Where:** `stack/08-real-ip.sh`

## D-16: Probes, one per piece of software

- **Kind:** decision
- **Decided:** 2026-11-22, #63
- **What:** a probe (`NN-name.probe.sh`, listed in `ubuntu-*/probes`) prints the settings in effect for one piece of software, as `<key> <value>` lines. It detects its software first: not there, no lines and exit 0. It reads what the software itself reads after every drop-in (`sshd -T`, `nginx -T`, `php-fpm -tt`), not the files one by one, and prints only the keys in its own list. `--safe` names the settings whose values are safe to show. A probe takes no values from `recipes.conf` and writes nothing. Its stderr is not part of its output, and a probe that fails says so only by its exit status. npm's and Composer's versions are read from their files: a probe runs neither.
- **Why:** the same probe reads a server the steps set up and one they didn't, whoever wrote the files. The software's own reading is what it will run with. A fixed list of keys keeps secrets out; an error message could quote a config line, so it is not shown.
- **Accepted:** a setting a probe doesn't list is not shown, even where it matters; a new one is a new release.
- **Where:** `ubuntu-26.04/probes`

## D-17: Probes read the config on disk

- **Kind:** known limit
- **Decided:** 2026-11-22, #63
- **What:** as D-11 for the checks: `sshd -T`, `nginx -T`, `php-fpm -tt`, `postgres -C` and `mariadbd --print-defaults` read the config files, not what the running daemon loaded. A change not yet reloaded shows as if it were in effect.
- **Why:** none of them reports its running config without a login. The steps reload or restart after a change.
- **Where:** `stack/04-ssh.probe.sh`, `stack/08-nginx.probe.sh`, `ubuntu-26.04/01-php-fpm.probe.sh`, `ubuntu-26.04/01-postgresql.probe.sh`, `ubuntu-26.04/01-mysql.probe.sh`

## D-18: fail2ban shows counts, never addresses

- **Kind:** decision
- **Decided:** 2026-11-22, #63
- **What:** the fail2ban probe prints per jail the banned and failed counts, each as a number. The list of banned IPs is never printed, nor `ignoreip` among the safe settings.
- **Why:** a banned IP is a visitor's address: personal data, of no use in a report.
- **Where:** `stack/06-fail2ban.probe.sh`

## D-19: Redis shows where it listens, no settings

- **Kind:** known limit
- **Decided:** 2026-11-22, #63
- **What:** the Redis probe prints the addresses redis-server listens on (`ss`) and whether a `PING` without a password gets an answer. It shows none of Redis's settings.
- **Why:** Redis has no command that prints its config without connecting, and with a password set, connecting needs that password. Reading `redis.conf` would be reading the file, and the file holds the password.
- **Where:** `ubuntu-26.04/01-redis.probe.sh`

## D-20: Waiting updates as of the last package list update

- **Kind:** known limit
- **Decided:** 2026-11-22, #63
- **What:** the apt probe counts the updates waiting from the package lists on the server, by a simulated upgrade. It doesn't update the lists. The count is as old as `lists-updated` says.
- **Why:** a probe needs no network. apt updates the lists daily on its own (step 7).
- **Where:** `stack/07-apt.probe.sh`

## D-21: Release tags and releases can't be changed

- **Kind:** decision
- **Decided:** 2026-11-17
- **What:** a `v*` tag can't be moved or deleted (the ruleset "protect release tags" blocks update and deletion of `refs/tags/v*`), and releases are immutable. A fix is a new version, never a changed one. `bin/release` stops when immutable releases are off.
- **Why:** a server checks a release against its signed manifest, by version. A version that can change would make that check, and every record of which release a server ran, worth nothing.
- **Accepted:** a tag on the wrong commit, or a release published by mistake, stays. The next version replaces it. A version is released once: `bin/release` stops at its checks when the `v<version>` tag, a release or a draft of that version exists. It makes the release as a draft on the checked commit, with no tag, downloads its files again and checks them and their signatures, and only then publishes it, which makes the tag (#68). A run that stops before publishing leaves only a draft, which can be deleted, and the version stays free. A run that stops after publishing has released the version. Releases only go up: a version must be higher than every `v*` tag, compared as numbers, so there is no fix for an older line. Servers refuse an older release anyway.
- **Where:** `bin/release`

## D-22: eeploi's own addresses are a step of their own

- **Kind:** decision
- **Decided:** 2026-11-22, #46
- **What:** `eeploi-trusted.conf` (fail2ban's `ignoreip`, `{trusted_ips}`) is written by `stack/06-fail2ban-trusted.sh`, a `window` step. Step 6's jail file and its check stay as they are. The file sets `ignoreip` under `[DEFAULT]`, so every jail ignores the addresses, `recidive` too: localhost (`127.0.0.1/8 ::1`, fail2ban's own default), then the list. `%(known/ignoreip)s` doesn't work here: under `[DEFAULT]` in a `jail.d` file, fail2ban refuses it, also after another file's `ignoreip`.
- **Why:** as D-15: eeploi fills in `{trusted_ips}` at the first boot, and an `always` step holds only the values the helper fills. A file per list shows on the server which address came from whom. Rejected: the list in `recipes.conf`, which needs a helper change and a new key there.
- **Accepted:** an address in the list is never banned, by any jail, on any port.
- **Changed on 2026-12-06:** the list comes from `TRUSTED_IPS` in the first boot's values (D-33). It stays `window`.
- **Where:** `stack/06-fail2ban-trusted.sh`

## D-23: eeploi's list holds single addresses only

- **Kind:** decision
- **Decided:** 2026-11-22, #46
- **What:** each entry is one address: IPv4 bare or `/32`, IPv6 bare or `/128`, and IPv4 never written as IPv6 (`::ffff:…`). A range, a host name or anything else is refused, by the step before it writes and by its check. An empty list is refused too (changed on 2026-12-06, D-33: step 2's key line for eeploi needs at least one address; was: valid).
- **Why:** a range in an ignore list switches fail2ban off for every address in it; `0.0.0.0/0` would switch it off entirely. eeploi's own addresses are single ones.
- **Where:** `stack/06-fail2ban-trusted.sh`, `stack/06-fail2ban-trusted.check.sh`

## D-24: A changed list reaches only a new server

- **Kind:** known limit
- **Decided:** 2026-11-22, #46
- **What:** `stack/06-fail2ban-trusted.sh` is a `window` step. `recipe-run` runs only `always` steps, and the manual "update now" for `window` steps isn't built. A server keeps the list it got at its first boot. Run again with another list, the step replaces that file only.
- **Why:** a way to change the list on a live server is a later design.
- **Where:** `stack/06-fail2ban-trusted.sh`

## D-25: One list of addresses fail2ban never bans

- **Kind:** known limit
- **Decided:** 2026-11-22, #46
- **What:** fail2ban takes one `ignoreip` under `[DEFAULT]`, and a later file replaces it. A second list in a file of its own, such as the server owner's, can't add itself to eeploi's that way. How a second list gets in is open; none is built.
- **Why:** fail2ban's `%(known/ignoreip)s` doesn't reach a value set in another `jail.d` file under `[DEFAULT]`.

## D-26: A release takes its values from the commit it releases

- **Kind:** decision
- **Decided:** 2026-11-22
- **What:** `bin/release` takes no version, helper or providers. The version is the top `## VERSION` heading in `CHANGELOG.md`, under an empty `## Unreleased`; the helper it needs (`min-helper`) is `HELPER_TAG` in CI's workflow; the providers are the lines of `providers`. All three are read from the commit it releases, with strict patterns, and a value it can't read stops it. Any argument but `--check` is refused.
- **Why:** three values typed by hand are easy to get wrong, and a wrong one can't be undone (D-21). A release claims only the helper CI tested it with, and its changes are written down before it goes out.
- **Accepted:** a new version or provider needs a commit, reviewed in a pull request, before it can be released. The helper CI tests with is the helper every server needs: raising `HELPER_TAG` raises `min-helper` in the next release, also when no recipe needs the newer helper.
- **Where:** `bin/release`, `bin/release-values.sh`

## D-27: An nginx update keeps eeploi's nginx.conf

- **Kind:** known limit
- **Decided:** 2026-11-22, #72
- **What:** step 8 changes one line of Ubuntu's `/etc/nginx/nginx.conf`, a dpkg conffile: `server_tokens` becomes `off`, or the line comes in at the top of `http {}`. With `--force-confold` (step 7), an nginx update keeps that `nginx.conf` and leaves Ubuntu's new one next to it as `nginx.conf.dpkg-dist`, so a change Ubuntu makes to it is not taken. The same holds for every conffile a step changes. The nginx probe says whether `nginx.conf.dpkg-dist` is there.
- **Why:** Ubuntu's `nginx.conf` sets `server_tokens build` in `http {}`, and nginx refuses a second `server_tokens` there, so a file of eeploi's own in `conf.d` can't turn it off.
- **Where:** `stack/08-nginx.sh`, `stack/08-nginx.check.sh`, `stack/08-nginx.probe.sh`
- **Changed on 2026-12-25 (#119):** step 8 writes the whole `nginx.conf`, eeploi's own, over nginx.org's (D-35): `conf.d` and `sites-enabled` read, `server_tokens off`. nginx.org's reads `conf.d` only. An nginx update still keeps it, and leaves the package's new one as `nginx.conf.dpkg-dist`.


## D-28: A new server installs every update offered, then reboots once

- **Kind:** decision
- **Decided:** 2026-11-22, #71; phasing kept 2026-11-23
- **What:** the first boot installs every update Ubuntu offers the server now, not only security ones (`apt-get upgrade --with-new-pkgs`: the new packages they need, such as a new kernel, and none removed), after step 7 and before step 10. After that, unattended-upgrades takes security updates only (D-6). An update that fails fails the first boot. needrestart restarts nothing during it, since a libc update would have it restart the cloud-init unit that runs the first boot; the reboot restarts everything. The server then reboots once before it is ready, also without a new kernel; the reboot comes after the first boot, through the helper, so the first boot keeps one report path.
- **Why:** a provider's image is behind; a new one had 95 security updates waiting minutes after its first boot. A new server is the one moment an update and a reboot cost nothing: no sites, no visitors. A server that can't update doesn't go live. One reboot always, with no "is it needed?" logic, also proves every service comes back.
- **Accepted:** the first boot takes longer, more on an older image. apt keeps Ubuntu's phasing: an update Ubuntu rolls out in stages (never a security one) comes only once it is offered to the server, so a few can still wait after the first boot, and unattended-upgrades won't take them later.
- **Where:** `first-boot/07-upgrade.sh`

## D-29: cloud-init-local waits for udev and AppArmor, a workaround

- **Kind:** decision
- **Decided:** 2026-11-23, #85
- **What:** step 0 writes a systemd drop-in, `/etc/systemd/system/cloud-init-local.service.d/10-after-apparmor.conf` (`[Unit]`, `After=apparmor.service`), and reloads systemd. It is an `always` step, so `recipe-run` brings it to servers that already run. It is for every server, not one provider only. Seen on Hetzner (canonical/cloud-init#7210, first reported as #7142); harmless elsewhere (only an ordering). Check again for each new provider. Remove once cloud-init fixes the race (#89).
- **Why:** on Ubuntu 26.04, after a reboot, cloud-init-local failed (`FileNotFoundError` on `/sys/class/net/enp1s0/operstate`, "No valid DHCP lease configuration found in dhcpcd lease"), and cloud-config and cloud-final with it, while the network came up fine. The network card is renamed (enp1s0 to eth0) while cloud-init-local runs its DHCP. open-vm-tools 2:13.0.10-1ubuntu1.1 (Launchpad bug 2166910), already in the provider's image, removed the implicit `After=apparmor.service` on non-VMware hosts, so cloud-init-local no longer starts after AppArmor. Upstream: canonical/cloud-init#7210, open, no fix yet; #7142 is reopened as a likely duplicate. The drop-in puts that order back: tested by hand on a real server, three reboots, each without a failed cloud-init stage. A container can't reproduce the race, so CI tests only the drop-in and its check; the proof is the next real first boot. canonical/cloud-init#7210 reports that the same ordering fix helps AWS 1-vCPU instances (the network card shows up late); not tested by us.
- **Accepted:** cloud-init-local waits for AppArmor at every boot. A server without cloud-init gets the drop-in for a unit it doesn't have; its check then tests the drop-in only.
- **Changed on 2026-12-31 (#145):** the wait for AppArmor was too short on Hetzner. The card was renamed about 0.3 s after AppArmor, and cloud-init failed after every reboot. The drop-in is now `cloud-init-local.service.d/eeploi.conf`. It also has cloud-init-local want and wait for `systemd-udev-settle.service`, which waits until udev has handled every device. Tested by hand on a real server: three reboots, each clean, about 1 s slower. Upstream's fix (canonical/cloud-init#7266) waits for udev in the same way. systemd logs that `systemd-udev-settle.service` is deprecated; accepted until the fix. The step writes `/etc/eeploi/first-boot-id`, the boot it first ran in. Its check fails when `cloud-init status` reads error in any later boot. In the first boot it doesn't read it: on Vultr a module fails there on the image's user, which step 0 deleted (D-32).
- **Where:** `ubuntu-26.04/00-cloud-init.sh`, `ubuntu-26.04/00-cloud-init.check.sh`, `.github/workflows/ci.yml`

## D-30: Step 7 changes UFW's own sysctl file

- **Kind:** decision
- **Decided:** 2026-11-23
- **What:** step 7 sets `net/ipv4/conf/all/log_martians` and `net/ipv4/conf/default/log_martians` to `1` in `/etc/ufw/sysctl.conf`, a dpkg conffile, and leaves every other line of it as it is; a key that isn't there is added. `IPT_SYSCTL` in `/etc/default/ufw` stays as Ubuntu ships it. With `--force-confold` (step 7), a ufw update keeps the changed file, as with D-27.
- **Why:** found in a real reboot, not in CI, which doesn't reboot: UFW applies its own sysctl file at boot, after `systemd-sysctl` has read `/etc/sysctl.d/60-eeploi-network.conf`, and Ubuntu's file sets both keys to `0`. Before the reboot step 7 runs after step 5, so its values held; after the reboot UFW's won, and step 7's check failed. The redirect settings in that file are `0`, as eeploi's, so only `log_martians` differed. Martians stay logged, as decided with the kernel hardening (#24).
- **Accepted:** a change Ubuntu makes to `/etc/ufw/sysctl.conf` is not taken (the file's `.dpkg-dist` sits next to it). CI applies UFW's file after `systemd-sysctl` to stand in for the boot order; the proof is the next real reboot.
- **Where:** `stack/07-updates.sh`, `stack/07-updates.check.sh`, `.github/workflows/ci.yml`

## D-31: The owner's admin user has sudo and a key without options

- **Kind:** decision
- **Decided:** 2026-11-30
- **What:** at the first boot, a server can get one admin user for its owner, from three values in the user data: a name, the owner's public key and a password hash, made and hashed in the owner's browser. The user is in `sudo`, and `sudo` asks for that password. Its one key line has no options (no `restrict`). SSH lets in the `sudo` group (step 4, `AllowGroups`). eeploi never logs in as that user, and nothing after the first boot touches it, the `sudo` group or sudoers. The step writes `/etc/eeploi/admin-user` with the name and verifies the user once, as it makes it. The step has no check: after the first boot the user is the owner's, and no recurring check judges it (deleted, another key, out of `sudo` all pass). Recurring checks cover only what eeploi owns: step 4's `AllowGroups` line, the `eeploi-ssh` group, empty, the deploy user's group, holding the deploy user alone, and no SSH config left aside. The fingerprint's `default-user` skips this user, as the deploy user.
- **Why:** developers expect `sudo` on their own server, and do by hand what eeploi has no feature for (a PHP extension, a package). The owner gets root the way a cloud provider gives it: their own key, put on once. The user needs a terminal and local tunnels, and with `sudo` could remove any key option anyway; step 4's own limits apply to it. Root login over SSH stays closed.
- **Accepted:** the owner can change anything on the server as root, eeploi's own config included; a check that fails after that is the owner's change, not drift. Any member of `sudo` with a key may log in over SSH. Nothing after the first boot sees whether the admin user is still there or as it was made. The provider's metadata service may serve the user data, and with it the password hash, to any process on the server: the password's length and randomness are the only guard, so the panel makes the password itself and never lets the owner type one. Step 4 stops before it writes the SSH config, and the admin step again, also without values, when `sudo` has a member other than the admin user or is a user's main group: a first boot never finishes with a user an image brings in `sudo`.
- **Changed on 2026-12-02:** the first boot no longer stops on a user an image brings in `sudo`: step 0 (`first-boot/00-image.sh`, D-32) deletes every user the image made first, and the first boot carries on. The goal stays: no user but the owner's admin user has `sudo`. Step 4 and the admin step keep their stop as a guard; at a first boot it no longer fires, and a script run by hand (no `first-boot/` steps) still stops there. The old text above ("a first boot never finishes with a user an image brings in `sudo`") stands for that guard. Changed on 2026-12-06: there is no script run by hand any more (D-33); a server eeploi didn't create gets the `generic` release, without step 0's clean baseline, so the guard is what stops a first boot there while `sudo` has a member.
- **Where:** `first-boot/04-admin-user.sh`, `stack/04-ssh.sh`, `first-boot/00-image.sh`, `bin/check-layout.sh`

## D-32: Every server starts from the same clean baseline

- **Kind:** decision
- **Decided:** 2026-12-02
- **What:** what a provider's image adds is removed at the first boot, or set to eeploi's own values, so every server is the same whatever its provider (Hetzner, DigitalOcean, Vultr). Step 0 (`first-boot/00-image.sh`) deletes every user with a regular UID but the deploy user and the owner's admin user, with its group and its home when that is `/home/<name>`, only before the helper's first good run of a release (`/var/lib/eeploi/recipes/state`; was: before eeploi-helper is installed, changed on 2026-12-06 as the user data installs it first, D-33) and while it has no record of an earlier run, so a server eeploi set up never loses a site user; and cloud-init's sudo rule for them; purges `droplet-agent`, `droplet-agent-keyring` and `modemmanager` when installed and each goes alone (a purge that would take another package, or install one, leaves it; the install added on 2026-12-26, #130); purges the server metapackages `ubuntu-server` and `ubuntu-server-minimal`, each when installed and it goes alone, after marking every other installed package it depends on or recommends as installed by hand (for a virtual name, each installed package that provides it; with none found, the metapackage stays, #130), then `udisks2`, `multipath-tools`, `apport-core-dump-handler` and `apport` in one purge (#130: on Ubuntu 26.04 apport depends on its handler or on `systemd-coredump` and `python3-zstandard`, so the handler's purge alone would install those or take apport; `apport.service` stops first, which sets `core_pattern` back to the kernel's own, as in the one purge dpkg may remove apport before the handler's stop of the unit could run it), and `snapd` with the image's snaps, then `fwupd` and `fwupd-signed` in one purge, and `networkd-dispatcher` (both added on 2026-12-27, #132), then `software-properties-common` and `packagekit` in one purge (packagekit's alone would take software-properties-common, which depends on it), `landscape-common` and `lxd-installer` (added on 2026-12-29, #136), each when installed and it goes alone (added on 2026-12-26, #125; was: no metapackage purged, see Kept); `jq`, which only fwupd's Recommends may hold, is marked as installed by hand before fwupd's purge, so it stays (#132: a command-line tool, no daemon, and an owner's scripts may use it); then the packages those purges leave to autoremove, those new on `apt-get -s autoremove` after them, all in one purge when together they go alone (added on 2026-12-27, #134: one by one, 44 of them took 7.4 of a first boot's 15 minutes, as each purge reads apt's cache and runs dpkg's triggers again), otherwise each when it goes alone, again until a round purges nothing (added on 2026-12-18, #111: ModemManager left `usb-modeswitch` with the Tcl it runs on, and `libmbim-utils` and `libqmi-utils`, so a new server's first `apt upgrade` offered them for autoremove), and droplet-agent's apt source and pin; tells cloud-init not to log key fingerprints (`/etc/cloud/cloud.cfg.d/90-eeploi.cfg`), which fails on a deleted default user; turns off and deletes swap files in fstab, but eeploi's own (`first-boot/00-swap.sh`, decided 2026-12-05: 2 GB or a tenth of the root disk, whichever is less, `vm.swappiness` 10); deletes the sysctl files in `/etc/sysctl.d` no package owns, locked ones too, but eeploi's; what such a file of Ubuntu's cloud images sets that eeploi needs, step 7 sets itself (`60-eeploi-network.conf`: no IPv6 temporary addresses, so a server sends from the fixed address step 11 reports; and BBR, which Vultr's image sets, on every provider, and no fq qdisc: `default_qdisc` doesn't reach a network card that is already up, and the cards come up before systemd-sysctl, so it changed nothing (seen on both providers); BBR paces TCP itself since Linux 4.13; decided 2026-12-06). SSH and UFW need no step of their own: step 4's `00-eeploi.conf` sorts before a provider's drop-in (password or root login), and step 5 resets UFW. Kept: cloud-init and its provider datasource, the network config, the provider's apt mirror, and every package a server metapackage held but the ones above, cloud-init, sudo, apparmor and the standard tools among them, marked as installed by hand so no autoremove takes them; step 0 runs no plain autoremove, and what the image itself left to autoremove stays. Until 2026-12-26 snapd and every metapackage were kept too (changed on 2026-12-06, Mark: on Vultr snapd's purge took `ubuntu-server-minimal`, after which an `apt autoremove` could take base packages). Changed on 2026-12-26 (#125, Mark): the metapackages go on purpose, so snapd's reason to stay is gone; the mark as installed by hand keeps the base packages, which is what kept snapd. Kept as well, a network exception (decided 2026-12-06, Mark): Vultr's `/usr/lib/sysctl.d/90-vultr.conf`, locked by its vendor data and outside `/etc/sysctl.d`, which Vultr's network support requires; its larger TCP buffers, `arp_filter` and `accept_ra = 2` stay Vultr's only. Step 10 restarts sshd by `ssh.socket` only where the image starts it that way (Vultr's runs `ssh.service`). General rules only, no step for one provider.
- **Why:** seen in real first boots (2026-12-02): Vultr's image brings `linuxuser` in `sudo`, `lxd` and `adm`, a swap file, a locked sysctl file and snapd with extras; DigitalOcean's vendor data installs its root `droplet-agent` with its own apt source and an hourly update. A server should hold only what eeploi put there and what it needs to boot and reach the network. A leaner base install (2026-12-26, #125): on a server built by these recipes, udisksd (13 MB) and multipathd (9 MB) ran on one disk (block storage volumes at DigitalOcean, Hetzner and Vultr attach over a single path), apport sent a crashing process's memory, secrets included, to `/var/crash` (`core_pattern` piped to it), and snapd ran with nothing to do; `ubuntu-server` and `ubuntu-server-minimal` are empty metapackages, lists of Ubuntu's server tools, that held them. Two more (2026-12-27, #132, measured on such a server's DigitalOcean image): fwupd took 44 MB while it ran, which it does on demand, such as for `fwupd-refresh.timer`'s check for new firmware data, to update the hardware's firmware, which on a cloud server the provider owns; `ubuntu-server` recommends it, so step 0 had marked it as installed by hand. networkd-dispatcher (16 MB, always running) runs hook scripts as a network link goes up or down, held by chrony's Recommends alone; its only hook is chrony's `chrony-onoffline`, which marks chrony's sources online or offline. chrony's pools have no `offline` option, so they start online and chrony keeps polling without the hook; after a network outage it picks up again at its next poll instead of at once, and a cloud server's network stays up. Three more (2026-12-29, #136): apt starts packagekit's daemon after every run, through its apt hook, and software-properties-common, which `ubuntu-server` depends on and cloud-init recommends, brings `add-apt-repository`, which no step uses, as step 1 writes each source itself; landscape-common runs a Python sysinfo script at every SSH login, for the login notice; lxd-installer installs LXD's snap on first use, and snapd goes. Two stay: rsyslog, as ufw logs to it and `/var/log/syslog` is where people look, and ubuntu-pro-client, which `ubuntu-minimal` depends on. The fingerprint (`stack/fingerprint.sh`) shows the result: after the first boot, `default-user` and `agent` (`droplet-agent`) are the same on every provider, and `swap` is eeploi's own, by the disk's size.
- **Accepted:** the removal runs only at the first boot; what an image brings later (a provider's agent installed afterwards) stays until a recurring step handles it. Its check fails when the owner brings back what it removed (a deleted user's name, droplet-agent, a swap file, a sysctl file of their own), as D-31's owner's change. A sysctl value of the image's own holds until the reboot after the first boot; the step logs each file's content before it deletes it. A rebuild from a snapshot with a new instance id gets cloud-init's default user again, and the record keeps step 0 from deleting it, so step 4 stops. The removal is built from what real first boots showed of the images and tested in CI against planted stand-ins; the proof per provider is a real first boot. An owner who adds a PPA with `add-apt-repository` installs software-properties-common first. lxd-installer's purge leaves its system group `lxd`, which the admin user can't be named; landscape-common's removes its user. Without the metapackages, `do-release-upgrade` in server mode needs only `ubuntu-minimal`, which stays. A package a metapackage held is marked as installed by hand, so it stays when its last other user goes. Purging snapd removes the image's snaps (lxd-installer, which installs LXD's snap, goes too since 2026-12-29, #136; was: it stayed, and installs no snap without snapd). Agents that stay (decided 2026-12-06, Mark): Hetzner's `hc-utils` (its network setup), `qemu-guest-agent` (consistent provider snapshots and backups) and `open-vm-tools` (idle outside VMware; removing it risks taking a metapackage, as snapd's purge did). A server without cloud-init's sudo rule or any of this is left as it is. What step 0's purges leave to autoremove has no check, nor has jq's mark as installed by hand, as a package a metapackage held, an exception for this step only (decided 2026-12-18; a new line in a step still gets a check): after the first boot apt can't tell it from what the image left or from a package the owner installs; CI tests it with stand-in packages and with Ubuntu's ModemManager. A first boot cut off between the purges and that cleanup leaves those packages for good, as the run again sees them on the list before its purges.
- **Where:** `first-boot/00-image.sh`, `first-boot/00-image.check.sh`, `first-boot/00-swap.sh`, `stack/10-start.sh`, `stack/07-updates.sh`, `stack/07-updates.check.sh`, `.github/workflows/ci.yml`

## D-33: The first boot runs the signed release; the user data only starts it

- **Kind:** decision
- **Decided:** 2026-12-06
- **What:** the user data (`ubuntu-26.04/bootstrap`) holds only what must run before eeploi-helper can run the release, plus the report after it. In order: the shell options; the first boot's values, written to `/etc/eeploi/first-boot.conf` (root's, 0600); `first-boot/start.sh`, which reads them and reports a failure; the values; root's password lock; `recipes.conf`; apt's retries and timers; the helper's download, signature check and install; one call, `eeploi-helper first-boot VERSION PROVIDER`; and the report of the host keys.
  - **What the helper does:** it downloads the release, checks its signature and every file against the signed manifest, and runs every step of `ubuntu-26.04/steps` in order. Each step runs as a script of its own, with `first-boot/start.sh` in front of it.
  - **Values:** the user data holds no value as shell code. eeploi gives the whole `first-boot.conf` as one base64 string in single quotes, decoded into the file before anything reads it; only the helper's download is rendered besides. `first-boot/start.sh` reads the file line by line with one rule a key (every key required, each once, no other line, no CR or NUL), and a file that breaks one stops the first boot and is deleted. The user data and the steps read the values from there: `REPORT_URL`, `RECIPES_VERSION`, `PROVIDER`, `DEPLOY_USER`, `SSH_PORT`, `PHP`, `DEPLOY_KEY`, `TRUSTED_IPS`, `RANGES`, `DATABASE`, `ADMIN_USER`, `ADMIN_KEY`, `ADMIN_HASH`. A new value is one line in the file and one rule. The steps of the release hold no `{name}` but the helper's five. Changed on 2026-12-06 (Mark, a security fix in the same pull request; was: the values in a quoted here-document, and five of them rendered into shell code, where a newline in a value could run code as root).
  - **No report:** `REPORT_URL` is a web address, or `none`, written on purpose. With `none` the first boot reports nothing: no failure report, no step reports (D-34), no host keys; a server for a test is read over SSH instead (cloud-init's status and log, the helper's recipes state). Any other value must be a web address, and a missing one still stops the first boot. Changed on 2026-12-26 (Mark, #128; was: `REPORT_URL` a web address only, `^https?://[!-~]+$`, so a test server without a receiver retried its report for 30 minutes and then failed its first boot).
  - **After the call:** the user data deletes the file whatever the outcome; a failure before deletes it too.
  - **Failure reports:** a step that fails reports itself. The user data reports what fails outside a step. A marker in `/run` keeps it to one report a server. None with `REPORT_URL` `none`.
  - **Fixed in the files:** the npm pin and the PHP source's codename; the PHP source is part of step 1 for any PHP but Ubuntu's own. Changed on 2026-12-25 (#119, D-35): every source's codename; every source is part of step 1, the database's for the `DATABASE` named only; no npm pin.
  - **`generic`:** a release for a server eeploi didn't create, the same without step 0's clean baseline.
  - **Gone:** the script run by hand.
- **Why:** the user data had nearly reached a provider's 32 KiB limit, and grew with each step. Now its size doesn't depend on the number of steps. Changed on 2026-12-14: one list line per step in the user data, about 25 bytes (was: the user data's size doesn't depend on the number of steps; D-34). Every line that runs as root comes from a signed release, as updates already do. A first boot and an update run the same files in the same way.
- **Before the call:** the root lock (first of all), apt's retries and timers, `recipes.conf` and the helper stay in the user data.
  - The root lock: a provider may set a root password at create, and the helper's download comes first.
  - apt's retries and timers: the user data runs apt itself.
  - `recipes.conf` and the helper: the call needs them.
- **After the call:** the host keys are reported last, once the release, its checks and its state are done.
- **Accepted:**
  - A first boot needs GitHub's release downloads as well as the helper's.
  - Every check runs at the first boot, and a failed check fails it.
  - The steps read their values from a file the user data wrote, as data, checked by `first-boot/start.sh` and again by each step.
  - The report window counts from that file's time.
- **Where:** `ubuntu-26.04/bootstrap`, `first-boot/values.sh`, `first-boot/start.sh`, `first-boot/run.sh`, `first-boot/00-helper.sh`, `bin/render.sh`

## D-34: A step report never holds up the first boot

- **Kind:** decision
- **Decided:** 2026-12-14
- **What:** a first boot tells eeploi how far it got: each group of steps sends its name once, as its first step starts; `helper` as soon as the user data has read the values (`0. Values`), as root's password lock runs before that. A step report is a `POST` to the report URL with `/steps/<group>` appended, without a body. There are six groups, in this order: `helper`, `packages`, `users`, `ssh-firewall`, `updates`, `web-server`. They are the contract with eeploi. A new, renamed or renumbered step joins one of them, and the names stay. The final report has no group. The admin user (`first-boot/04-admin-user.sh`) runs between SSH and the firewall, so it is in `ssh-firewall`, and the groups run one after the other. The reports go out in that order, but their arrival isn't promised: two groups that start close together can arrive swapped, so eeploi keeps the furthest group it has seen and ignores an earlier one. `first-boot/start.sh` lists each step's group by its `STEP`, and its DEBUG trap sends the report when `STEP` changes to a group's first step. That covers the user data's steps and, since `first-boot/start.sh` runs in front of each of them, the release's too. A marker in `/run/eeploi-first-boot-steps` holds the groups sent, one a line. `bin/check-layout.sh` checks that every step but the final report has one of the six groups, and that the groups run in order.
- **Why:** between the start and the final report a first boot takes minutes, and eeploi had no sign of progress. The list lives in `first-boot/start.sh`, not in the steps, so no step changes and a live server runs no step again for it. The helper needs no change.
- **Accepted:**
  - Every report of a first boot goes over IPv4 (`curl -4`): each step report, the failure report and the final report (`report()`, which held `-4` only for the final report). So all of them come from the same address, and a receiver that checks the server's address accepts all of them. A server without IPv4 sends no report at all. Changed on 2026-12-14; was: step reports and the failure report over either IPv4 or IPv6, as curl chose.
  - Each report gets one try, in the background, for 5 seconds at most, and prints nothing. A report that fails or gets no answer is lost, and eeploi shows less progress. The failure report and the final report keep their retries.
  - The list is in the user data: one line a step, about 25 bytes (D-33, changed).
  - `/steps/<group>` goes on the end of the report URL, so a URL with `?` or `#` sends no step reports (eeploi's has neither). `none` sends no report at all (D-33).
  - The `helper` report goes out before the user data installs curl (`0. Helper`): on an image without curl it is lost.
  - A step whose `STEP` changes needs a matching line in the list. `bin/check-layout.sh` fails otherwise.
- **Where:** `first-boot/start.sh`, `bin/check-layout.sh`

## D-35: nginx and what a site's code uses come from each project's own source

- **Kind:** decision
- **Decided:** 2026-12-25, #119
- **What:** step 1 adds each project's own apt source as a fixed `.sources` file, read with that project's signing key only (`Signed-By`), the key pinned byte for byte in the step: nginx from nginx.org (stable branch, 1.30), PHP from packages.sury.org (8.5; 8.3 or 8.4 when chosen), Node.js from NodeSource (24), Redis from packages.redis.io (8), and the database `DATABASE` names, that one only: MariaDB from mariadb.org (12.3), MySQL from repo.mysql.com (9.7 LTS), PostgreSQL from apt.postgresql.org (18). One major version a release; point releases install themselves (D-6). Each is held to its major by what its source offers: the major's channel (NodeSource's `node_24.x`, MySQL's `mysql-9.7-lts`, MariaDB's `12.3`), the package name (`php8.5-*`, `postgresql-18`), or an apt pin at priority 990 where one name holds more than one major (nginx at `1.30.*`, Redis at `6:8.*`). npm is the one Node.js brings. The server's own tools (Supervisor, fail2ban, ufw, git, curl and the like) stay with Ubuntu. An update that fails with a sync error (a wrong size or hash) is tried again every 60 seconds for ten minutes, for every source; there is no fallback to Ubuntu's package. Step 8 writes the whole `nginx.conf` (D-27), and nginx.org's default site goes. Each April's new nginx stable branch is a release.
  - **nginx's logs:** step 8 writes their rotation whole, eeploi's own, like `nginx.conf` (`/etc/logrotate.d/nginx`, a conffile of the package; decided 2026-12-29, Mark, #136): every `/var/log/nginx/*.log`, a site's `eeploi-<domain>-access.log` and `-error.log` as eeploi-helper names them too; daily, 14 kept, as Ubuntu's own rotation did (nginx.org's keeps 52, too long), compressed but the newest (`delaycompress`), none rotated while empty. Then it sends `USR1` to the pid in `/run/nginx.pid`, the pid file step 8's `nginx.conf` names, and nginx opens its logs again. After a rotation a new log is `nginx:adm` 0640 (`create 0640 nginx adm`), as nginx.org's. nginx makes a site's first log root's and 0644, so `/var/log/nginx` is `root:nginx` 0710 (decided 2026-12-29): no site user enters it, and nginx's workers can still pass through to open their logs again after a rotation. Root, and so eeploi-helper, reads them. Otherwise nginx.org's values (checked on 2026-12-29 with 1.30.9). An nginx update keeps step 8's file (D-27) and leaves the package's new one next to it as `/etc/logrotate.d/nginx.dpkg-dist`, which logrotate skips.
- **Why:** the same versions on every OS a release supports, chosen by eeploi and not by an Ubuntu release, with a new major when eeploi takes it.
- **Accepted:**
  - Each key's expiry. MySQL's (`BCA43417C3B485DD128EC6D4B7B3B788A8D3785C`) expires on 2027-10-23 and sury.org's on 2028-02-04 (D-12). nginx.org's (`8540A6F18833A80E9C1653A42FD21310B49F6B46`), NodeSource's (`6F71F525282841EEDAF851B42F59B5F99B1BE0B4`), packages.redis.io's (`7D18B3118601AE8E7164060C1DAFBC586C45B649`), mariadb.org's (`177F4010FE56CA3336300305F1656F24C74CD1D8`) and apt.postgresql.org's (`B97B0AFCAA1A47F044F244A07FCC7D46ACCC4CF8`) don't expire. A renewed or rotated key needs a new pin, in a new release.
  - Each source can also give packages eeploi doesn't take from it, and apt takes the higher version, at install and in unattended-upgrades: packages.sury.org's libraries PHP uses (PCRE and GD among them), apt.postgresql.org's `libpq5`, mariadb.org's `mysql-common`. No source is pinned below Ubuntu's archive; the package names hold PHP's and PostgreSQL's major.
  - MySQL's own source builds for amd64 only: step 1 stops at once for MySQL on another CPU.
  - mariadb.org's source sends apt on to a mirror; the pinned key decides what apt takes from it.
  - MySQL's own server listens on every address: step 1 writes `/etc/mysql/mysql.conf.d/eeploi.cnf` with `bind-address` and `mysqlx-bind-address` at `127.0.0.1` before it installs MySQL.
  - A site's logs stay 14 days on the disk, outside journald's cap (D-38). A change nginx.org makes to its rotation is not taken (D-27); the nginx probe doesn't say whether one waits.
- **Where:** `ubuntu-26.04/01-packages.sh`, `ubuntu-26.04/01-packages.check.sh`, `stack/07-updates.sh`, `stack/08-nginx.sh`, `stack/08-nginx.check.sh`, `.github/workflows/ci.yml`
- **Changed on 2026-12-29 (Mark):** nginx's workers run as `nginx`, nginx.org's own user (was: `www-data`). Their logs and log folder follow. The `www-data` user stays, for PHP-FPM's stock `[www]` pool.

## D-36: Supervisor's programs stop with it, and before the database

- **Kind:** decision
- **Decided:** 2026-12-26, #122
- **What:** step 10 (`stack/10-stop-order.sh`, an `always` step; was `stack/10-supervisor.sh` before any release) writes a systemd drop-in, `/etc/systemd/system/supervisor.service.d/eeploi.conf`, and reloads systemd:
  - `[Service]` `KillMode=mixed`: a stop runs as before, `supervisorctl shutdown`, then SIGTERM to supervisord alone, which stops its programs; at systemd's stop timeout, or as soon as supervisord has exited, SIGKILL goes to every process left in the unit (systemd.kill(5)), not to supervisord alone as with Ubuntu's `KillMode=process`. `TimeoutStopSec` stays systemd's 90 s.
  - `[Unit]` `After=postgresql.service mysql.service mariadb.service`: Supervisor starts after the database's unit and, at a shutdown, stops before it. An `After=` on a unit that isn't installed is ignored, so one drop-in fits every database. PostgreSQL's cluster unit (`postgresql@18-main`) comes before `postgresql.service`, so the order reaches it; MariaDB's `mysql.service`, where it is there, is `mariadb.service`.
  - Its check needs the drop-in byte for byte, root's and 0644, `systemctl show` to say `KillMode=mixed`, and Supervisor after each of those units the server has.
- **Why:** seen in a real reboot (2026-12-26): a Supervisor program that ignored SIGTERM kept supervisord waiting until systemd killed it at 90 s; the program outlived the unit, and the last shutdown step waited another 90 s before it killed it. Nothing else on the server timed out. With `mixed` nothing outlives the unit, and a `systemctl restart supervisor` doesn't start a second copy next to a program that outlived the old one. Supervisor and the database were both ordered after the network only, so a shutdown stopped them at once, and a job still running lost its database.
- **Accepted:**
  - A program gets 90 s at `systemctl stop supervisor` and at a reboot, then SIGKILL, and loses what it was doing (was: about 180 s at a reboot, and no limit at a plain stop, after which it kept running outside Supervisor). Making a program stop in time is the program's side. A program's `stopwaitsecs` above 90 s counts only for `supervisorctl stop` and `restart`; for supervisord itself the 90 s were already the limit.
  - A process supervisord leaves behind when it exits gets SIGKILL at once, without a SIGTERM of its own: a program's child after supervisord killed the program at its `stopwaitsecs` without `killasgroup`, or a process outside the program's process group. It used to run on outside Supervisor, also after a `systemctl restart supervisor` or a crash of supervisord. A program's `stopasgroup` and `killasgroup` send Supervisor's stop signal and its kill to the program's children too; a program's config is not written here.
  - A shutdown stops the database only once Supervisor has stopped, so it can take up to the database's own stop time longer. `After=` is an order only: Supervisor still starts when the database doesn't.
  - A database under another unit name, such as one the owner installs, is not in the order.
  - A container can't reboot: CI tests the stop with a short timeout, and the order with each database's own unit; the proof of the reboot is the next real one.
- **Where:** `stack/10-stop-order.sh`, `stack/10-stop-order.check.sh`, `bin/test-stop-order.sh`, `.github/workflows/ci.yml`
- **Changed on 2026-12-26 (#124), in the same release:** `TimeoutStopSec=300` in the drop-in (D-37): a program gets 5 minutes at `systemctl stop supervisor` and at a reboot, then SIGKILL (was: systemd's 90 s), so a program's `stopwaitsecs` up to 300 s counts for supervisord itself too. The check also needs `systemctl show` to say 5 minutes. The step is the stop order's (D-37).

## D-37: At a shutdown, running work finishes first and the site stops last

- **Kind:** decision
- **Decided:** 2026-12-26, #124
- **What:** step 10 (`stack/10-stop-order.sh`, an `always` step) orders the units so a shutdown stops them in the reverse of the boot order, whatever starts it (`reboot` on the command line, the provider's console, an unattended reboot):
  1. cron, so no new task starts. Ubuntu's `cron.service` stops cron alone (`KillMode=process`): a task it started runs on in its control group.
  2. `eeploi-cron-wait.service`, a unit of eeploi's own (`/etc/systemd/system/eeploi-cron-wait.service`, enabled and started; `Type=oneshot`, `RemainAfterExit=yes`, `After=supervisor.service` and each database's unit, `Before=cron.service`): its stop waits until nothing is left in cron's control group (`/sys/fs/cgroup/system.slice/cron.service`, `populated 0`), at most 5 minutes (`TimeoutStopSec=300`). The workers and the site still run. A stop while cron runs ends at once, as cron itself would be in that group.
  3. Supervisor, its programs at most 5 minutes (`TimeoutStopSec=300` in D-36's drop-in), then SIGKILL (D-36).
  4. nginx and each PHP-FPM installed, so the site keeps serving until here: a drop-in for each (`/etc/systemd/system/nginx.service.d/eeploi.conf`, `/etc/systemd/system/php8.5-fpm.service.d/eeploi.conf` and the like), `Before=supervisor.service eeploi-cron-wait.service` and `After=postgresql.service mysql.service mariadb.service`.
  5. Each site's Redis (the helper's `eeploi-redis@` units, `Before=supervisor.service`, which the helper writes) and the database.

  At boot: the database, then nginx and PHP-FPM (and each site's Redis), then Supervisor, then cron, so the scheduler runs only once the rest is up. Every order is `After=` or `Before=`, an order only: a unit that fails or isn't installed holds up nothing. systemd orders a stop only against the stops of the units it names, and a unit that isn't running at a shutdown has none, so the wait, nginx and PHP-FPM name the database's units and the wait themselves, not only through Supervisor: with Supervisor stopped by hand, a task still keeps its database and the site. The check needs each file byte for byte, root's and 0644, the wait enabled and active, and `systemctl show` to give each order and both 5-minute limits.
- **Why:** a reboot cut off a scheduled task or a queue job that was running, and the site went down at the very start of the shutdown. A task outlived cron's stop and was killed at the last shutdown step, after Redis and the database had gone.
- **Accepted:**
  - A shutdown takes up to 10 minutes longer (5 for the tasks, then 5 for the workers), and only while something runs: an idle server waits for nothing. Both waits come before the database's stop, inside systemd's 30-minute limit for a reboot; only an extreme case reaches it.
  - A site's Redis is ordered before Supervisor only, not before the cron wait: with Supervisor stopped by hand, a shutdown stops Redis while cron's tasks still get their 5 minutes.
  - A job a visitor queues during the wait stays in the queue and runs after the boot.
  - Anything longer than 5 minutes is still cut off: a task at the last shutdown step, after the database has stopped; a worker by SIGKILL. Only a shutdown that systemd runs waits: a forced power-off or reset doesn't.
  - A site's Redis and PHP-FPM aren't ordered against each other, so they stop together at the end.
  - At boot, nginx and PHP-FPM start only once the database's start has ended, and Supervisor and cron after them: a database that takes long to start, such as after a crash, keeps every site, the workers and the scheduler down until then. The order can't be for a shutdown only.
  - A PHP-FPM installed after step 10 ran gets its drop-in at the next run of the step; until then it is not in the order, and step 10's check fails on it.
  - The wait reads cron's control group at its fixed place, as Ubuntu's `cron.service` runs it (cgroup v2, `system.slice`).
  - The wait, stopped by hand, doesn't wait at the next shutdown, until the next boot starts it again; step 10's check fails meanwhile.
  - A container can't reboot: CI tests the order in one stop transaction with the limits cut, and the order and the lack of cycles with each database's own units; the proof of the reboot is the next real one.
- **Where:** `stack/10-stop-order.sh`, `stack/10-stop-order.check.sh`, `bin/test-stop-order.sh`, `.github/workflows/ci.yml`

## D-38: Restart after a crash, reboot after a panic, no setuid dumps, a capped journal

- **Kind:** decision
- **Decided:** 2026-12-26, #125
- **What:** four settings against common server practice, each in an `always` step, so a live server gets them with `recipe-run`. The packages a server doesn't use go in step 0 (D-32): udisks2, multipath-tools, apport and snapd, and fwupd with fwupd-signed and networkd-dispatcher (added on 2026-12-27, #132), and packagekit with software-properties-common, landscape-common and lxd-installer (added on 2026-12-29, #136); jq, which only fwupd may hold, stays, chrony, which held networkd-dispatcher, stays, and so do rsyslog (ufw logs to it, in `/var/log/syslog`) and ubuntu-pro-client (`ubuntu-minimal` depends on it).
  - Step 10 (`stack/10-restart.sh`): a drop-in `eeploi-restart.conf` with `Restart=on-failure` and `RestartSec=5s` for each of `nginx.service`, `postgresql@.service` (the cluster template, so every cluster), `mysql.service` and `mariadb.service` installed under its own name (MariaDB's `mysql.service` is its alias, and gets none). When the unit fails, systemd starts it again 5 s later: when its main process dies, and when the OOM killer kills any of its processes, as systemd then stops the whole unit (its default `OOMPolicy=stop`). The units leave nginx and PostgreSQL's cluster down (`Restart=no`), and MySQL and MariaDB down after an exit with an error (`on-abort`). PHP-FPM gets no drop-in: its own unit, Ubuntu's and sury.org's alike (the same Debian packaging), already has `Restart=on-failure`, and CI checks it in sury.org's.
  - Step 7 (`stack/07-updates.sh`), `/etc/sysctl.d/60-eeploi-kernel.conf`: `kernel.panic = 10`, so the server reboots 10 s after a kernel panic instead of hanging until someone power-cycles it (`kernel.panic_on_oops` stays the kernel's); and `fs.suid_dumpable = 0`, no dump of a setuid program's memory (apport set 2). Where apport's unit is still installed, step 7 stops it (which sets `core_pattern` back to the kernel's own and `fs.suid_dumpable` to 0) and masks it, so it sets neither again at a boot (decided with Mark, 2026-12-26): on a `generic` server, whose release has no step 0 (D-33), and where step 0 kept apport.
  - Step 9 (`stack/09-logs.sh`): `SystemMaxUse=500M` in `/etc/systemd/journald.conf.d/60-eeploi.conf`, and journald restarted when the file changed (was journald's own cap, a tenth of the file system up to 4 GB).
  - The checks read the files, `/proc/sys`, `systemctl show`, and journald's settings in effect from its config files (`systemd-analyze cat-config`). Step 7's check also fails while `core_pattern` pipes to apport, so a reboot that gave it back to apport shows (#130).
- **Why:** checked on 2026-12-26 on a server built by these recipes (Ubuntu 26.04), and on one set up by another panel, which had the same gaps: a main process killed stayed down, a panic hung the server, and the journal could grow to 2.5 GB on a 25 GB disk.
- **Accepted:**
  - At 5 s apart, systemd's default start limit (5 starts in 10 s) is never reached: a main process that fails at every start, such as after a config error, is tried again every 5 s until it starts (kept, Mark, 2026-12-26).
  - A panic's message on the console is gone after the reboot.
  - On a `generic` server, an owner's own later sysctl file (such as a `99-*.conf` with `kernel.panic` or `fs.suid_dumpable`) wins after a reboot, and step 7's check then fails. A `generic` server that is a container may not be able to set `kernel.panic` at all, and reads its host's `core_pattern`: where the host pipes core dumps to apport, step 7's check fails there, and step 7 can't put it back.
  - Debian leaves `Restart=` off in PostgreSQL's cluster unit, as a restart could undo a `pg_ctlcluster stop` that bypasses systemd (as the postgres user, or with `--skip-systemctl-redirect`). A cluster stopped through systemctl (`pg_ctlcluster` as root goes through it) stays stopped.
  - Servers don't all come out the same package-wise: on every server apport doesn't run, `fs.suid_dumpable` is 0 and `core_pattern` the kernel's own, but on a `generic` server apport stays installed, masked, where a provider's image has it removed. That is generic's manifest leaving out step 0 by design (D-33).
  - The check reads journald's config on disk (D-11): a drop-in written but not yet taken by journald passes.
  - In a container nothing panics: CI tests the restart with a kill of the main process, and the panic setting by its value.
- **Where:** `stack/07-updates.sh`, `stack/07-updates.check.sh`, `stack/09-logs.sh`, `stack/09-logs.check.sh`, `stack/10-restart.sh`, `stack/10-restart.check.sh`, `.github/workflows/ci.yml`
