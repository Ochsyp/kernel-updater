# Changelog

All notable changes to this project are listed here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[Semantic Versioning](https://semver.org/spec/v2.0.0.html).
Each version is the GitHub release `vX.Y.Z`.

## [Unreleased]

### Added

- A test that each command line in `docs/commands.md` is the command's own usage line, and that
  the exit codes it names for `lint` and `check` are those their usage names.

## [1.1.2] - 2026-12-19

Sturdier steps from a Linux PC. Install it over 1.1.1 the same way; nothing is to be migrated,
and in Kali only the version changes. What you may notice:

- The Linux scripts check the stick's files as the stick holds them, and say so when a write did
  not reach it.
- `stick-copy-menu.sh` and `stick-restore-menu.sh` stop with their usage when given an argument.
- The guides say that a Linux PC does the hand steps on BOOT only when it is FAT.

### Fixed

- The Linux scripts compare the stick's files past the PC's cache, and flush BOOT once more
  before they report success. A run after a failed write no longer reports success from the
  cache.
- A stick this Linux runs from is refused also when its root is mounted more than once. An
  `lsblk` older than util-linux 2.37 keeps the check by one mount per device.
- `stick-copy-menu.sh` and `stick-restore-menu.sh` take no argument: given one, as `--help`, they
  print their usage and exit 64, as `stick-copy-export.sh` does.
- Ctrl-C while `stick-copy-menu.sh` makes its copy leaves no `.partial` folder, and no `.stick`
  note without its copy.
- A `grub.cfg` that cannot be read once the copies were checked stops the script, instead of
  printing an empty sum and then success.
- A signal at the very start of the clean-up no longer skips the unmount.
- On an NTFS BOOT, `stick-copy-export.sh` also names running the stage again in Kali booted
  natively, and `stick-restore-menu.sh` names step E.
- The two steps done by hand on partition 1, setting GRUB's default entry and deleting an unused
  `kali.cfg`, say that a Linux PC does them only on a FAT BOOT.
- `docs/commands.md` gives `lint`'s `--grub-dir` as an option to repeat, and all its exit codes:
  64 on a usage error and 78 on a bad configuration too.

## [1.1.1] - 2026-12-18

Safer steps from a Linux PC. Install it over 1.1.0 the same way; nothing is to be migrated, and
the configuration, the baseline and the backups stay as they are. What you may notice:

- The Linux scripts that write ask before they mount BOOT, write only a FAT BOOT, refuse a link
  at or under `multibootusb/grub`, and wait until the stick holds each file.
- Messages about an export say to copy it to the stick, and `DEPLOY.txt` names the Linux script
  for a FAT BOOT only.

### Changed

- `stick-copy-export.sh` and `stick-restore-menu.sh` write only a FAT BOOT and refuse an NTFS one
  in a plain sentence; `stick-copy-menu.sh` still reads both.
- The two scripts that write ask first, and mount BOOT only after the `yes`.
- `DEPLOY.txt` names the Linux script for a FAT BOOT only, and the tool's messages about an export
  say to copy it to the stick, not to copy it from Windows.
- The guides say each thing about the steps on a Linux PC once, and point there from elsewhere.
  So too that a command needs root and the tool's lock, and when `--write-fat` may write.

### Fixed

- The Linux scripts wait until the stick holds each file after its rename, and stop at the first
  write that fails.
- They follow no link on BOOT.
- A copy of the menu that fails leaves no folder that `stick-restore-menu.sh` could put back.
- When udisks can mount BOOT only read-only, they say why, rather than to unmount it.
- Ctrl-C while BOOT is unmounted at the end no longer leaves it mounted, and a BOOT that is gone
  at the end is not reported as left mounted.
- The copies of the menu are always in `~/.local/share/kernel-updater/stick-grub`, as the guide
  says.
- Only a mount that a running Linux needs, such as `/` or `/boot`, marks the stick as in use. The
  refusal names the mount point, not the device behind it.
- The runbook says to check that a mount by the label BOOT is this stick's.
- CONTRIBUTING names `docs/testing.md` among what the release archive leaves out, and says that
  `tests/linux-tools.bats` needs Linux.
- The 1.1.0 entry below no longer says that every Windows step has a Linux one.

## [1.1.0] - 2026-12-18

The stick's steps from a Linux PC. Install it over 1.0.2 the same way; nothing is to be migrated,
and the configuration, the baseline and the backups stay as they are. What you may notice:

- On a Linux PC, the scripts in `tools/linux` of the release copy the stick's menu, copy an export
  onto the stick and put the menu back, without root. The migration guide, The scripts on a
  Linux PC, says how.
- `DEPLOY.txt` in an export names that script beside the Windows folder.

### Added

- Three scripts in `tools/linux` do the stick's steps from a Linux PC, without root: copy the
  menu, copy an export onto the stick, and put the menu back.

### Changed

- The guides give the steps on a Linux PC beside the Windows ones for backing up, cleaning,
  copying an export and restoring the menu; the steps around `--write-fat` stay Windows only.
- `DEPLOY.txt` and the message of an export name a Linux PC beside Windows.

## [1.0.2] - 2026-12-18

Fixes and clearer guides for 1.0.1. Install it over 1.0.1 the same way; nothing is to be
migrated, and the configuration, the baseline and the backups stay as they are. What you may
notice:

- Two messages about the VM no longer tell you to start it "through the launcher".
- The README and the guides in `docs/` are shorter and say each thing once. The README adds an
  optional check of a release's attestation.
- Some guide commands changed: the Windows download unpacks only when the SHA-256 matches, and
  copying an export stops while the folder exists.

### Changed

- The privacy check lets through one ISO 9660 date in the old versions of a lint test. Its fields
  have the shape of a hardware address, which made the weekly scan of the whole history fail.
- CONTRIBUTING.md, Test data, names that one exemption.
- README, CONTRIBUTING and SECURITY say each thing once where they can. README's Testing section
  moved to CONTRIBUTING, Checks. Rows and paragraphs that retold another section point to it.
- A guard, a condition or a warning stays where the reader acts.
- Two sentences now agree with the rest: the kernel hooks run from a kernel package's maintainer
  scripts, and the guest writes partition 1 itself with `--write-fat`.
- The quarantine's days count from the first `cleanup` run that went ahead, as the rest says.
- README's indexes name a thing in one clause and link to its section. That holds for the
  overview, the commands and exit-code tables, the settings table and the list of tools.
- What only a row said moved into its section, such as the exit codes of `lint`, of the postinst
  hook and of a rollback without a backup.
- Repository standard 1.5.0: the copies and blocks of this release. The Kali image's Dependabot
  entry no longer waits 7 days, as the standard sets no cooldown.
- The scripts and tests pass ShellCheck 0.12.0, which the repository standard will pin next.
  `migrate`'s exit trap names its private directory with `${KU_MG_TMP:?}` before it empties it.
- The Windows tests copy the scripts with `cp -R`. A new test checks that `migrate --stage menu`
  leaves nothing in `/run`.
- Repository standard 2.1.0: the copies and blocks of this release.
- The README follows the standard's order, with diagrams of an update and of `migrate`. Each
  command's details moved to docs/commands.md, docs/cleanup.md and docs/internals.md.
- Repository standard 2.2.1: the copies and blocks of this release.
- The guides say each thing once. Where two places said the same, one says it and the others
  link there; a warning or a command stays where the reader acts.
- Long table cells moved below their tables, and the test suites moved to docs/testing.md.
- `DOC_CHECK` is `fail`: a pull request that adds a finding of the document check fails.
- Repository standard 2.2.2: the copies and blocks of this release.
- The README has a short layout, one line per folder.

### Fixed

- In Windows, the release is unpacked only when its SHA-256 matches. Copying an export refuses
  a folder that exists already.
- The runbook's initrd rebuild never overwrites the copy kept in `/root`, and boots only when
  check's `initrd` item is `ok`. Restoring a module tree removes nothing when the move fails.
- The runbook reboots after an update only when kernel-updater's hook printed no warning, as the
  README says. The README's diagram shows the warning with `verify_action = warn`.
- The guides say what a wrong detect key stops, list `linux-base` among the packages apt-guard
  watches, and quote log lines with their `kernel-updater:` prefix. Arming the hooks by hand
  sets `boot_fs_uuid` before the check.
- The README adds an optional check of a release's attestation with `gh attestation verify`.
- Two messages no longer tell you to start the VM "through the launcher", which no guide
  explains.
- `ci/test` now fails when either `grub-script-check` or `pwsh` is missing, not only when both
  are.

## [1.0.1] - 2026-11-29

Fixes and one Windows script for 1.0.0. Install it over 1.0.0 the same way; nothing is to be
migrated, and the configuration, the baseline and the backups stay as they are. What you may
notice:

- `migrate --write-fat` asks its last question in other words: it names Windows step B's new script.
- The Windows steps have a new script and must be taken from one release together. Their text when
  no BOOT is found is new, and a second USB volume labelled BOOT is refused also when it has no
  drive letter.
- `migrate`'s system stage exits 75 while apt or dpkg works, and `baseline` exits 66 when partition
  1 holds none of the files it watches, where both went on.
- Fewer kernel configures are stopped for a missing key file in the initrd.

### Added

- Windows step B is a script too, `stick-b-check-boot.ps1`: it says whether Windows can open BOOT,
  with exit status 0 for yes, 3 for no and 1 for no answer, such as no BOOT found.
- Tests that the dry runs of `migrate`'s system and finalize stages, and of `all` once detect is
  done, change nothing, the stick included; and that `cleanup` moves no tree into a quarantine,
  and deletes nothing there, while others own or can enter it or change the folder that holds
  it. The tests read nothing from the terminal or pipe bats was started from, so a stub without
  a body no longer waits there for ever.

### Changed

- The Windows steps A, D and E find a BOOT without a drive letter too, through its volume path, and
  none assigns or removes a letter. When no BOOT is found, they say what was looked for. A second
  USB volume labelled BOOT is refused also when it has no letter; it was ignored before. Step E
  stops when BOOT is another stick once `yes` was typed.
- `migrate --write-fat` asks whether Windows step B says `BOOT can be opened: no`, where it asked
  for a `Test-Path` on BOOT's drive. The guide's lines by hand work without a drive letter too.
- Without any change to what the tool does: `migrate` lists a backup's names once, without the
  dead name `deploy`, and `ku_run`'s comment says that its dry-run branch is a safety net.

### Fixed

- The postinst hook, `check`'s `initrd` item and `migrate`'s system stage want key files in the
  initrd only for the `/etc/crypttab` entries the initramfs unlocks: a volume under `/` or under
  a swap partition, the resume device among them, or one marked `initramfs`. A key file of a
  volume systemd unlocks later no longer stops a kernel configure. When `lsblk` cannot tell what
  lies under them, every key file counts, as before.
- `lint` ends a MultiBootUSB marker block at a bare `#end` line too, as `migrate` does, so no
  false `mbusb-marker` warning follows it.
- `migrate`'s system stage exits 75 while apt or dpkg holds its lock, before its plan and again
  after its question, as `cleanup` does, and 3 when it cannot tell.
- `baseline` exits 66, recording nothing, when partition 1 holds none of the files
  `baseline.list` names, also on a real disk, whose boot code it always reads; so does the
  baseline `finalize` records when none is stored.
- Windows step E puts back only a copy of the stick that is plugged in: step A notes the stick
  beside each copy. A copy an older step A made is taken only when no copy of this stick is there,
  with a warning.
- Windows step E writes only the files that differ from the stick's, each checked after the copy,
  instead of rewriting all of `multibootusb\grub`. A file whose SHA-256 cannot be read stops the
  Windows steps instead of passing for equal.
- The migration guide says how the release reaches Windows for its scripts: download and check
  it with `curl.exe`, `Get-FileHash` and `tar`, and what to do when PowerShell refuses a script a
  browser marked. It quotes both texts of check's `initrd` line.
- The README, the guides and `SECURITY.md` match the tool where they did not: lint's search hints,
  the items that follow `link_in_boot`, the system stage's five refusals, the skipped quarantine,
  a `dpkg -i` of a lone `linux-binary` package, the keys detect fills, the volumes kernel-updater
  writes as they are, the conditions of `--write-fat`, the readable-initrd warning and where
  apt-guard runs.

## [1.0.0] - 2026-11-28

The first release. kernel-updater replaces the owner's original script, `update_kernel.sh`.
These entries describe the tool as this release ships it, compared with that script: each
feature once.

### Added

- `bin/kernel-updater`, with its libraries in `lib/kernel-updater` and its data in
  `share/kernel-updater`, both in a checkout and under an install prefix. Commands: `check`,
  `baseline`, `migrate`, `cleanup`, `lint`, `hook`, `help` and `version`. Global options go
  before the command: `-c`/`--config`, `-n`/`--dry-run`, `-y`/`--yes`, `-v`/`--verbose`,
  `-q`/`--quiet`, `--porcelain`, `-h`/`--help` and `-V`/`--version`.
- Rails for every command that changes the system: a root check (exit 77), a single-instance lock
  (75), confirmation on the terminal or `--yes` (10 when declined), `--dry-run`, and exit traps that
  run cleanups, exit 130, 143 or 129 on INT, TERM or HUP, and 1 on an unexpected failure. An answer
  may end in a carriage return, as in a file of answers. `--yes` answers every question but the one
  `migrate --write-fat` asks. A message that says what to run next names the tool as `sudo` and the
  resolved path of the script that ran, shell-quoted, as `sudo /usr/local/bin/kernel-updater check`,
  since sudo's `secure_path` may lack `/usr/local/bin`; the hint after a usage error names the same
  path without `sudo`.
- `/etc/kernel-updater.conf`: `key = value` lines that are parsed, never sourced, checked key by
  key, refused (78) when a key repeats, a line or value is bad, or, when the tool runs as root,
  the file is not owned by root or is writable by group or others. Lines that start with `#` are
  comments; keys may hold digits after the first character; paths lose their trailing slashes;
  lists of variants lose the blanks around their commas. The keys are `grub_floor`,
  `boot_fs_uuid`, `boot_luks_uuid`, `verify_action`, `disk_ptuuid`, `p1_fs_uuid`, `deploy`,
  `p1_path`, `output_dir`, `backups_keep`, `root_device`, `menu_variants`, `previous_variants`
  and `quarantine_days`. `examples/kernel-updater.conf` describes each with every key commented
  out, `grub_floor` too, so that a copy leaves it to `migrate`'s detect stage.
- `kernel-updater lint FILE...` checks GRUB configs for errors GRUB reports only at boot: syntax
  errors through `grub-script-check` when it is installed, unknown commands and modules (GRUB 2.02's
  lists, or a stick's own with `--grub-dir`), malformed LUKS UUIDs and ones with dashes below a
  floor of 2.12, `cryptdevice=`, `noswap`, unknown `overlayroot` options, `(hdN,...)` drives,
  encrypted entries between MultiBootUSB's `#start` and `#end` markers, a bare `#start` line
  included, and a LUKS UUID passed to `search --fs-uuid`, unless `boot_fs_uuid` and `boot_luks_uuid`
  name that same UUID, as when `/boot`'s filesystem shares its container's UUID. `--floor` defaults
  to `grub_floor`. Findings name the kind of identifier, never its value; `--porcelain` prints
  tab-separated fields and `--strict` fails on warnings. It exits 78 on a bad configuration.
- `kernel-updater check [--strict] [--no-partition] [--porcelain]`, a read-only report, as root,
  of whether the system and the stick keep the Kali entries bootable, in 20 items: `boot-mounted`,
  `boot-identity`, `boot-shadowed`, `kernel-img`, `boot-links`, `stale-root-links`, `kernels`,
  `reboot-pending`, `initrd`, `boot-luks`, `boot-ext`, `fstab-crypttab`, `grub-pc`, and the seven
  partition-1 items `p1-identity`, `grub-version`, `tripwire`, `deployed`, `kali-cfg`, `kali-menu`
  and `boot-menu`, which `--no-partition` skips. Each is `ok`, `warn`, `fail` or `skip`, with a
  detail that names kinds and counts, never an identifier. It exits 2 when an item fails, or
  warns with `--strict`, 64 on a usage error, 77 when not root and 78 on a bad configuration.
  - To look under the `/boot` mount point it bind-mounts `/` read-only on a private directory in
    `/run`, never in `TMPDIR`, and removes that mount before it exits.
  - `boot-links` needs each of the four links in `/boot` to be relative and to reach a non-empty
    file in `/boot` that is no symlink itself, since GRUB follows links only on that filesystem.
  - `boot-luks` and `boot-ext` judge `/boot` by the GRUB `grub_floor` names: the LUKS versions
    and keyslot KDFs it unlocks and the ext features it reads.
  - `grub-pc` fails while `grub-pc/install_devices` names a device, warns when `debconf-show`
    cannot read grub-pc's answers, and skips while there is no such answer.
  - Partition 1 is read read-only, never one the configuration rejects, following no symlink
    on it. `grub-version` reads the stick's GRUB version from `normal.mod`; `tripwire` compares
    the stick with the stored baseline; `deployed` compares an export in `output_dir` with the
    stick and fails on one that differs, is missing or has a damaged `SHA256SUMS`; `kali-cfg`
    lints `kali.cfg` with the stick's own command and module lists; `kali-menu` says whether
    `grub.cfg` sources `kali.cfg` and the legacy entries remain; `boot-menu` names the hypervisor
    `systemd-detect-virt` reports and counts the `linux` lines that end with the running
    kernel's command line in the stick's menu and in `/boot/grub/grub.cfg`, which tells which
    menu booted it.
- Read-only probes in `lib/kernel-updater/probe.sh`: the kernel packages and the dpkg state of
  each version from one `dpkg-query` call, ordered by `linux-version` or else `sort -V`; the
  `/boot` mount, read with `blkid -p` when `findmnt` has no UUID, as in a chroot, its LUKS header
  and ext features; `/etc/kernel-img.conf` as linux-base reads it; the four links in `/boot`;
  crypttab and fstab; initrd listings; and the devices in `grub-pc/install_devices`.
- `install.sh`, which installs the tool under `/usr/local`, the kernel hooks in `/etc/kernel` and
  apt-guard's configuration in `/etc/apt/apt.conf.d/50kernel-updater`, in that order, and lists
  every file with its SHA-256 in `/var/lib/kernel-updater/install.manifest`. A newer release's
  `install.sh` updates what changed and removes what that release no longer has; `--uninstall`
  removes what the manifest lists, the APT configuration first, and `/var/lib/kernel-updater`
  only when it is empty; `--dry-run` changes nothing. The manifest lists old and new contents
  while files change, so a run cut short can be run again or undone. It refuses (3), changing
  nothing, when a file in its way was not installed by it or changed since, or a manifest line
  is damaged, and exits 66 when its folder lacks a file. A rerun also puts back a file whose
  owner or mode changed, and warns about each folder the files go in that a user other than
  root can change.
- Kernel hooks, armed while `boot_fs_uuid` is set and only warning until then: `preinst.d`,
  `prerm.d` and `postinst.d/00-kernel-updater` refuse (3) a kernel install, removal or configure
  while `/boot` is not mounted, holds another filesystem than `boot_fs_uuid` names, or `findmnt`
  cannot read the mount table. `postinst.d/kernel-updater`, after initramfs-tools, fails (2) a
  kernel whose vmlinuz is missing or empty, whose initrd is missing, unreadable, or lacks its
  modules, `cryptsetup`, the cryptroot configuration or the key files crypttab names, or, while
  linux-base keeps the links in `/boot`, whose links there are missing, absolute or dangle;
  `verify_action = warn` makes it only warn. The wrappers let everything through while
  `/usr/local/bin/kernel-updater` is missing or not executable. A configuration they cannot use
  stops them with 78, armed or not. `kernel-updater hook boot-guard|verify|apt-guard` runs them.
- apt-guard, a `DPkg::Pre-Install-Pkgs` hook with protocol version 3, armed as the kernel hooks are,
  which refuses an apt run before dpkg starts when it installs, removes or configures a versioned
  `linux-image`, `linux-binary`, `linux-modules` or `linux-base` package (but for its `-dbg` and
  `-dbgsym` packages), `linux-base`, `initramfs-tools`, `initramfs-tools-core` or
  `initramfs-tools-bin` while `/boot` is not the filesystem `boot_fs_uuid` names, or unpacks or
  configures `grub-pc` while `grub-pc/install_devices` names a device or `debconf-show` cannot read
  it. Any other run passes without starting the tool, and every run passes while apt-guard is
  missing or not executable. A refusal names the remedy for its cause.
- Partition 1, in `lib/kernel-updater/disk.sh`, FAT, as MultiBootUSB makes it, or NTFS.
  - It is found from the filesystem at `/boot`: `lsblk -s` walks up through the LUKS mapping to
    the one disk under it, refusing none or several, and takes its partition 1, never by a
    `/dev/sdX` or by-id name; `blkid -p` reads what `lsblk` leaves empty without udev. Its
    identity is checked against `disk_ptuuid` and `p1_fs_uuid`, which takes an NTFS serial or a
    FAT one such as `5CA1-AB1E`; messages name the part that differs, never a value.
  - It is reached through `p1_path`, which serves only while it is a mount point holding the
    same `multibootusb/grub/grub.cfg` as partition 1, a mount that is there, or a private mount
    in `/run` with `nosuid,nodev,noexec`: FAT with `vfat` as root's alone, NTFS read-only with
    `ntfs3` and then `ntfs-3g` with `norecover`, and read-write with `ntfs3` alone, only once
    `ntfs-3g.probe --readwrite` finds the volume neither hibernated, nor kept in Windows' cache
    for Fast Startup, nor unclean, never forced and never clearing what Windows left.
  - A writer takes a root only while no user but root can change its files and its filesystem
    is mounted nowhere else, and what a plan reads comes only from such a root, so while a
    desktop has partition 1 mounted for its user the tool asks to unmount it there. A dry run
    mounts read-only.
  - `deploy` says how files reach it: `auto` writes natively and exports in a VM, where Windows may
    have the volume mounted on the host; `direct` does the same; `export` leaves them in
    `output_dir`; `path` writes through `p1_path`, in a VM too. `auto`, natively, and `direct` fall
    back to an export when partition 1 cannot be written as they find or mount it, as when it is
    mounted read-only or shared, or hibernated, unclean or marked dirty, or a tool or `ntfs3` is
    missing, and `path` when `p1_path` does not serve, each saying why. A FAT partition 1 is
    exported unless `migrate --write-fat` writes it.
- A safe writer for partition 1, in `lib/kernel-updater/deploy.sh`. It exits 75 when a file
  changed since the plan read it, or one exists where the plan read none, a symlink included,
  before it wrote anything, and 3 when a symlink lies on its way or a user other than root could
  change a directory on its path. It keeps `NAME.ku-<UTC stamp>.bak` backups beside each file,
  `backups_keep` in all, even when the clock went back; writes a synced temporary file and puts
  it in place without renaming over the file, which `ntfs3` loses when such a rename fails, so
  the file moves aside first and back should the rename fail, also from the exit trap; reads each
  file back from the stick; and exits 4 when a step fails, saying what the stick holds then.
  Given several files it checks them all before it writes the first. On FAT it syncs the
  filesystem after each step and reads each file back through a new read-only mount. Bytes stay
  as they are, CRLF included. `ku_deploy_read` copies a file from partition 1 for a plan, with
  the SHA-256 the write then expects.
- Exports, also in `deploy.sh`: the files go to `output_dir`, a directory of root's with mode 0700
  on a path no other user can change, which is checked, and made when missing, before anything else
  changes; a dry run checks it, or the path to it, and makes nothing; then `SHA256SUMS` and a
  `DEPLOY.txt` that says how to copy them from Windows. The old `SHA256SUMS` and `DEPLOY.txt` and
  the files of the earlier export that the new one lacks go first, so a failed export leaves
  neither. A verifier compares the stick with the export for check's `deployed` item.
- `kernel-updater baseline [--show]`, which records, as root and after asking, the SHA-256 of the
  stick's boot code in `/var/lib/kernel-updater/baseline`: the files
  `share/kernel-updater/baseline.list` names, the MBR boot code and partition 1's boot sector. On
  FAT the tripwire ignores the boot sector's flags byte, which every mount changes, and
  `baseline.list`'s globs match names in any case. It refuses (78) while `disk_ptuuid` or
  `p1_fs_uuid` is not set or names another stick, exits 66 when partition 1 cannot be found or read
  or holds none of the listed files, prints how the stick differs from the stored baseline, and
  supports `--yes` and `--dry-run`. Names keep every byte, blanks at their ends too, as an NTFS file
  name may have them. `--show` takes no lock, changes nothing, and prints the identity verdicts, the
  stick's GRUB version and the comparison.
- `kernel-updater migrate [--stage detect|system|menu|finalize|all]`, the one-time switch of the
  Kali entries to the links linux-base keeps in `/boot`, after which a kernel install or removal
  changes nothing on partition 1. Each stage runs as root under the lock, prints its plan, asks
  before it changes anything (`system` asks a second question about grub-pc), changes nothing with
  `--dry-run`, does nothing when its result is in place, and exits 3 naming the stage to run first.
  `--deploy` and `--output-dir` hold for one run; `detect`, and `all`, which runs it, take no `-c`.
  - `detect` appends the identity of `/boot`, its LUKS container, the stick and the root device,
    and `grub_floor` from the stick's GRUB while the file sets none, to
    `/etc/kernel-updater.conf`, exiting 78 on a key set to another value.
  - `system` needs `/boot` mounted (66) and the one the configuration names (78), and refuses
    while check's `boot-luks`, `boot-ext` or `kernels` item fails or no kernel would boot. It sets
    `do_symlinks` and `link_in_boot` in `/etc/kernel-img.conf`, has `linux-update-symlinks` point
    the links at the newest and the previous kernel, moves the old links out of `/`, offers to
    empty grub-pc's install devices, and checks the result; it exits 75 when the kernels or links
    change while its question waits.
  - `menu` writes `multibootusb/grub/kali.cfg` from `share/kernel-updater/kali.cfg.in`, with entries
    that boot `/vmlinuz` and `/initrd.img` and, for the variants `previous_variants` names, the
    `.old` links, keeping the legacy entries' kernel parameters, mended; and replaces the Kali
    submenu of `grub.cfg` with a block that sources `kali.cfg`, the submenu following as legacy
    entries. First a byte guard checks that the new `grub.cfg` keeps every byte outside the submenu,
    `grub-script-check`, which `menu` and `finalize` need (3 otherwise), checks both files, and
    `lint` checks `kali.cfg` with the stick's own lists, or GRUB 2.02's when those cannot be read;
    `kali.cfg` is written before `grub.cfg`, or both are exported. Run again while the legacy
    entries remain, it writes `kali.cfg` alone anew when it is missing or differs. `live` and
    `forensic` need overlayroot in each initrd their entries boot. The plan shows a kernel parameter
    that may name a device, a UUID or a key file as `NAME=<value>`.
  - `finalize` removes the legacy entries.
  - A write sets the baseline entries of the files it wrote, but not that of a file that
    differed from a stored baseline before, as after a change from Windows, which the plan and a
    warning name; `finalize` records the whole baseline while none is stored. A write also
    removes an export it makes stale, in the configured `output_dir` and in the one
    `--output-dir` gave.
- Backups of every `system`, `menu` and `finalize` run in `/var/backups/kernel-updater`, named by
  the UTC time of the run, or a second after the newest backup when the clock reads no later. A
  `MANIFEST` of SHA-256 sums seals each, written as `MANIFEST.new`, synced and renamed: for an
  export once `output_dir` passed its checks, otherwise right before the stage's first change, so a
  run stopped before it changed anything leaves no backup. `migrate --rollback [STAMP]` undoes the
  newest run first, passes over a backup without a `MANIFEST`, renaming it to `STAMP.failed`,
  refuses one that does not match its `MANIFEST`, and restores `kernel-img.conf` and the links in
  `/`, `grub.cfg`, or the `kali.cfg` a second `menu` run replaced, byte for byte, or exports the
  file. It refuses to put back a `grub.cfg` whose Kali entries would boot no kernel `/boot` holds,
  and to undo a `system` run whose `kernel-img.conf` put back would stop linux-base keeping the
  links in `/boot` while partition 1's `grub.cfg` still sources `kali.cfg`.
- `migrate --write-fat`, which lets one run write a FAT partition 1 from the VM, and only with
  `deploy` `auto` or `direct`, under VMware, when the running kernel's command line ends a `linux`
  line of the stick's menu and none of `/boot/grub/grub.cfg`, the volume is FAT16 or FAT32, not
  marked dirty and its FAT keeps the clean-shutdown bit, and nothing has it mounted. It refuses (3)
  otherwise and writes nothing, and exits 66 when partition 1 does not mount. Before the first write
  it asks whether Windows no longer has BOOT, which `--yes` does not answer; any answer but `y`, or
  no terminal, exits 10. VMware locks BOOT itself while the VM runs, so it must not be taken offline
  in Windows first. The plan reads partition 1 through a read-only mount; the writes go through a
  read-write one with `flush`.
- `lib/kernel-updater/menu.awk`, which finds the Kali submenu of a GRUB config, braces counted
  outside quotes and comments only, with its entries and their kernel parameters.
- `kernel-updater cleanup [--no-rc] [--no-autoremove] [--no-modules]`, which purges, in one
  apt-get run, the config files removed kernels left and the old kernels apt's autoremove names,
  once a simulation shows apt would remove exactly those.
  - It refuses (3), in a dry run too, until the migration is finished, or while an export, even one
    with a damaged `SHA256SUMS`, waits to bring back a `grub.cfg` whose entries boot kernels by
    version; and also while `boot_fs_uuid` or `boot_luks_uuid` is unset, apt-get,
    apt-mark or dpkg-query is missing, the links are not kept in `/boot` or do not reach their
    files, check's `kernels` item fails, or a dpkg run was interrupted.
  - It never purges the running kernel or one the links in `/boot` point at, and nothing while a
    reboot into a new kernel is pending. Held packages, debug builds, metapackages, and the
    config files of a kernel still installed through another package stay, and the plan says
    why; an old kernel marked manual stays with an `apt-mark auto` hint.
  - A module tree no package owns, of no kept kernel, without `.fresh-install`, and for whose
    release neither `/boot` holds files, nor dpkg lists a package, nor dkms built modules, is
    removed when empty and otherwise moved to `/var/lib/kernel-updater/quarantine`, after a check of
    apt's and dpkg's locks right before each `rmdir` or move. A move needs GNU `mv --no-copy`
    (coreutils 9.2 or later) and a tree on the quarantine's filesystem; otherwise the tree is only
    listed. A
    quarantined tree can be moved back until it expires, `quarantine_days` (30 by default, 0 keeps
    it) after a later run that went ahead first saw it there, unless the clock reads earlier than an
    entry was moved or seen; that run writes a `seen` mark, only after the yes when it asks.
  - It exits 75 while apt or dpkg holds its lock, which it finds in `/proc/locks`, or when the
    system changed while its question waited; 3 when a check refuses while nothing changed; and 4
    once something changed. `--porcelain` prints the plan as tab-separated records once the
    run ends with 0.
- `tools/windows`: PowerShell scripts for the steps in Windows around `migrate --write-fat`.
  Step A copies the stick's menu to `%LOCALAPPDATA%\kernel-updater\stick-grub`, never to the
  Desktop; step D runs `chkdsk` read-only as administrator; step E copies the newest saved menu
  back. Each finds BOOT by its label and refuses, changing nothing, when BOOT is not there.
- `contrib/initramfs/overlayroot-rw`, an opt-in initramfs-tools script for the live and forensic
  entries. On kernels where overlayroot builds its RAM layer read-only and overlayfs refuses to
  make it writable later, their login fails on a read-only `/home`. Right after overlayroot, and
  only then, it mounts the same layers read-write, leaving the disk below read-only, and logs
  each step to `/run/overlayroot-rw.log`. It is installed with a rebuild of the initrd of the
  kernel `/boot/vmlinuz` points at, and of the previous kernel's too only when
  `previous_variants` names `live` or `forensic`.
- Documentation: the README, `docs/migration.md`, the walkthrough of the migration with the
  steps in Windows around each FAT write and the way back, and `docs/runbook.md` for routine use,
  `cleanup`'s plan and refusals, the quarantine, a kernel that fails, a rebuild of one kernel's
  initrd and an optional GRUB default entry. `examples/grub.cfg`, a synthetic MultiBootUSB config
  whose identifiers are all built from `5ca1ab1e`. `LICENSE` (MIT), `SECURITY.md` and
  `CONTRIBUTING.md`.
- The branch workflow, from repository standard 1.4.0 (`.github/standard.conf`): its git hooks
  in `.githooks` refuse commits and pushes to `main`, and a changed copy of the standard, and run
  `privacy-scan` with the `base` and `disk` packs over what a commit or a push brings in, its
  message, names and identities included. A pull request template and this changelog.
- Tests: a bats suite in `tests/` that runs without root or Kali, with stub tools, synthetic
  system trees and disk images, ShellCheck and syntax checks of every shell file, and repository
  checks; a container suite in `tests/container` with real dpkg, apt-get and linux-base runs on
  dummy kernels; `tests/ntfs` and `tests/fat`, which build a synthetic stick in a loop file and
  mount, read and write real NTFS and FAT; and `tests/tools.bats`, which runs the Windows scripts
  under `pwsh`. The standard's `ci` workflow runs them on every pull request, every push to
  `main` and once a week, through `ci/test` and, as root and in the Kali image, `ci/system`, and
  fails when a test is skipped; actions and the Kali image are pinned, and Dependabot updates the
  image. Its `secret-scan` workflow runs gitleaks with its default rules and the privacy packs.
- Releases: the standard's `release` workflow builds `kernel-updater-X.Y.Z.tar.gz`, with its
  manifest `kernel-updater-release.json` and `SHA256SUMS`, and `ci/release-check` checks that the
  archive holds every file `install.sh` installs. The README and the migration guide install a
  release on Kali with `curl`, `sha256sum --check`, `tar` and its `install.sh`. `install.sh
  --list` prints the files it installs, without root.

### Changed

- Repository standard 1.4.0: adopted, with the hooks, checks, workflows and blocks.
- Kernel updates no longer rewrite the stick's menu. The original script rewrote the versioned
  Kali entries of `grub.cfg` after each kernel update; after `migrate`, the entries boot
  `/vmlinuz` and `/initrd.img` and their `.old` counterparts, which linux-base moves on every
  kernel install, so `apt full-upgrade` alone keeps them bootable.

### Removed

- `update_kernel.sh`, the original script, with its tests. Use `kernel-updater` as
  `docs/migration.md` describes, and `docs/runbook.md` for routine use and recovery.

[Unreleased]: https://github.com/Ochsyp/kernel-updater/compare/v1.1.2...HEAD
[1.1.2]: https://github.com/Ochsyp/kernel-updater/compare/v1.1.1...v1.1.2
[1.1.1]: https://github.com/Ochsyp/kernel-updater/compare/v1.1.0...v1.1.1
[1.1.0]: https://github.com/Ochsyp/kernel-updater/compare/v1.0.2...v1.1.0
[1.0.2]: https://github.com/Ochsyp/kernel-updater/compare/v1.0.1...v1.0.2
[1.0.1]: https://github.com/Ochsyp/kernel-updater/compare/v1.0.0...v1.0.1
[1.0.0]: https://github.com/Ochsyp/kernel-updater/releases/tag/v1.0.0
