# Commands and settings

This page describes each command of kernel-updater in full, and every key of its configuration.
The [README](../README.md#use-it) has the global options, the exit codes and the order to use the
commands in; [internals.md](internals.md#partition-1) says how partition 1 is reached.

- [lint](#lint): checks GRUB configs.
- [check](#check): reports whether the system and the stick keep the Kali entries bootable.
- [baseline](#baseline): records the stick's boot code for check's tripwire.
- [migrate](#migrate): the one-time switch to the link-based menu.
- [cleanup.md](cleanup.md): `cleanup`, which purges what old kernels left, has a page of its own.
- [Configuration](#configuration): the keys of `/etc/kernel-updater.conf`, and how to arm the
  hooks by hand.

## lint

```text
kernel-updater lint [--floor VERSION] [--grub-dir DIR] [--strict] [--porcelain] FILE...
```

`lint` checks GRUB configs for errors GRUB reports only at boot. It finds:

- syntax errors;
- unknown commands and modules;
- malformed or misused LUKS and filesystem UUIDs;
- kernel parameters that do nothing;
- drives named as `(hdN,...)`;
- encrypted entries between MultiBootUSB's `#start` and `#end` markers.

Findings name the kind of identifier. `grub-script-check`, when installed, adds a syntax check.
`lint` exits 2 on an error, or on a warning with `--strict`, and 66 when it cannot read a file.

- `--floor VERSION` is the oldest GRUB the files must run on: 2.02, 2.06, 2.12 or 2.14. It is
  `grub_floor` by default. Below 2.12, LUKS UUIDs written with dashes are errors, because older
  GRUB never matches them. In a `search` hint (`--hint`, `-h`), which GRUB skips when it cannot
  match it, they are warnings.
- `--grub-dir DIR` takes the command and module names from a stick's own `command.lst` and
  `moddep.lst`.
- `--strict` fails on warnings too.
- `--porcelain` prints tab-separated fields.

## check

```text
kernel-updater check [--strict] [--no-partition] [--porcelain]
```

`check` must run as root, and exits 77 otherwise. It changes nothing. To look under the `/boot`
mount point, it bind-mounts `/` read-only on a private directory in `/run`, never in `TMPDIR`. It
removes that mount before it exits, also when `check` is interrupted. When the mount is busy, it
removes it lazily.

Each item is `ok`, `warn`, `fail` or `skip`. An item skips when it does not apply, such as the
`/boot` items while `/boot` is not mounted. `boot-links`, `stale-root-links` and
`reboot-pending` apply only while `/etc/kernel-img.conf` sets `link_in_boot = yes`.

The last seven items look at the stick's partition 1. `check` reads it as a reader does in
[internals.md, Partition 1](internals.md#partition-1), and removes a mount of its own before it
exits, also when interrupted.

The six items after `p1-identity` skip, saying why, when partition 1:

- cannot be found from `/boot`;
- is another than the configuration names;
- or cannot be read.

Another partition 1 is never read. `--no-partition` skips all seven and leaves partition 1 alone.

| Item | Checks |
|---|---|
| `boot-mounted` | `/boot` is a mount point of its own. Fails when it is not |
| `boot-identity` | The filesystem at `/boot` and its LUKS container are the ones `boot_fs_uuid` and `boot_luks_uuid` name. Fails on another one, or when `cryptsetup` cannot read the container. Warns while `boot_fs_uuid` is not set |
| `boot-shadowed` | Nothing hides under the `/boot` mount point, such as a kernel installed while `/boot` was not mounted. Warns with the number of entries. Fails when the bind mount it looks through cannot be removed |
| `kernel-img` | `/etc/kernel-img.conf` has linux-base keep the links in `/boot` (`link_in_boot = yes`). Warns while it does not, or while `do_symlinks` is off |
| `boot-links` | `vmlinuz`, `vmlinuz.old`, `initrd.img` and `initrd.img.old` in `/boot` are relative links that reach non-empty files in `/boot`. Fails otherwise |
| `stale-root-links` | No `vmlinuz*` or `initrd.img*` entries are left in `/`, where no kernel install updates them. Warns about them |
| `kernels` | No kernel package is stuck between states. Fails otherwise, naming `dpkg --configure -a` as the remedy. The running kernel is installed. Fails otherwise. Kernels removed with their config files left warn. A version counts as removed only when all its packages are. Held ones are counted |
| `reboot-pending` | The running kernel is the one `/boot/vmlinuz` points at. Warns otherwise |
| `initrd` | The initrd of each installed kernel exists, and `lsinitramfs` reads it. It holds the kernel's modules, `cryptsetup` and the cryptroot configuration. It also holds key files when an `/etc/crypttab` entry that the initramfs unlocks names one: a volume under `/` or under a swap partition, which may be the resume device, or an entry marked `initramfs`. When `lsblk` cannot tell what lies under them, every entry with a key file counts. Fails otherwise. Warns when an initrd with key files is readable by group or others |
| `boot-luks` | `/boot` is in a LUKS container the GRUB of `grub_floor` unlocks. That is LUKS1 for 2.02, and LUKS1 or LUKS2 from 2.06 on, with PBKDF2 keyslots. From 2.14 on, Argon2 keyslots too. Fails otherwise, and when `cryptsetup` is not installed |
| `boot-ext` | The ext filesystem at `/boot` has no incompatible feature the GRUB of `grub_floor` refuses. 2.02 reads `filetype`, `extent`, `flex_bg`, `meta_bg` and `64bit`, and ignores `needs_recovery` and `mmp`. 2.06 also reads `encrypt`. 2.12 also ignores `metadata_csum_seed` and `large_dir`. Fails on any other, such as `inline_data` or `casefold` |
| `fstab-crypttab` | `/etc/fstab` and `/etc/crypttab` name devices by `UUID=` or another name that stays. Warns on kernel names such as `/dev/sdX`, and on `/dev/disk/by-path` and `/dev/disk/by-id` names. Those change with the port or in a VM |
| `grub-pc` | The debconf answer `grub-pc/install_devices` is empty, so a grub-pc upgrade cannot write GRUB over the stick's boot loader. Fails while it names a device. Warns when `debconf-show` cannot read grub-pc's answers. Skips while debconf holds no such answer |
| `p1-identity` | Partition 1, found from `/boot`, is the FAT or NTFS filesystem `p1_fs_uuid` names, on the disk `disk_ptuuid` names. Fails when it is another, naming the disk or partition 1 but no value. Also fails when only one of the keys is set and names another. With both keys set, also fails when partition 1 cannot be found. Otherwise skips while either key is not set |
| `grub-version` | The stick's GRUB is at least as new as `grub_floor`. Otherwise lint and check would trust features it lacks. `multibootusb/grub/i386-pc/normal.mod` holds its version. Fails when it is older. Warns when its version is unknown. Names the higher floor a newer GRUB allows |
| `tripwire` | The stick's boot code, as [baseline](#baseline) lists it, matches the baseline `kernel-updater baseline` recorded. Fails naming what changed, is new or is missing. Warns while no baseline is stored |
| `deployed` | The files exported to `output_dir` match those on partition 1, as its `SHA256SUMS` lists them. Fails naming each one that differs or is missing. Also fails when its `SHA256SUMS` is damaged. Skips while nothing was exported. Copy the export only when you have not yet. Copied again after the stick changed, it would undo that change |
| `kali-cfg` | `multibootusb/grub/kali.cfg` passes `lint` with the stick's own command and module lists. The menu stage of `migrate` writes this file. Fails on errors, and when it or a directory on its way is a symlink. Warns on warnings. Skips while the file does not exist |
| `kali-menu` | `grub.cfg` holds the block `migrate` writes, which sources `kali.cfg`, and `kali.cfg` exists. Skips while neither is there, as before the migration. Warns while the legacy Kali entries remain, until `migrate --stage finalize`. Fails when only one of the block and `kali.cfg` is there. One case is after a rollback of the menu stage, until `kali.cfg` is deleted or the stage runs again. Also fails when `grub.cfg` or a directory on its way is a symlink |
| `boot-menu` | Which menu booted the running kernel, and which hypervisor runs this system, as `systemd-detect-virt` names it (`none` on bare metal). It counts the `linux` lines that end with the kernel's command line, as GRUB passed it without `BOOT_IMAGE=`. It counts them in the stick's `grub.cfg` and `kali.cfg` and in this system's `/boot/grub/grub.cfg`, whatever blanks and line endings they have. Only reports, so it is `ok`. Skips when `/proc/cmdline` holds nothing beside `BOOT_IMAGE=`, or when a file of the stick's menu cannot be read or is a symlink. `migrate --write-fat` writes a FAT partition 1 only when this item says that the stick's menu booted it |

Results go to stdout as aligned `STATUS ITEM DETAIL` lines, or with `--porcelain` as
`ITEM<TAB>STATUS<TAB>DETAIL`. A summary goes to stderr. Details name kinds and counts. `check`
exits:

- 0 when no item fails, and with `--strict` none warns;
- 2 when one fails or, with `--strict`, warns;
- 64 on a usage error, 77 when not run as root and 78 on a bad configuration.

## baseline

```text
kernel-updater baseline [--show] [--yes] [--dry-run] [--porcelain]
```

`baseline` records the SHA-256 of the stick's boot code in `/var/lib/kernel-updater/baseline`.
The directory has mode 0700 and the file mode 0600. The file is written through a temporary file
and a rename. The boot code is:

- every file on partition 1 that `share/kernel-updater/baseline.list` names, such as the boot
  menus, GRUB's core image and modules and syslinux's files;
- the MBR boot code: bytes 0 to 439 of the disk, `mbr:boot-code`;
- partition 1's boot sector: its first 512 bytes, where syslinux keeps its own code,
  `p1:boot-sector`.

In a FAT boot sector the flags byte counts as 0. Linux and Windows mark it on every mount, and an
unplug without an eject leaves the mark. The mark says nothing about the boot code.

On FAT the globs of `baseline.list` match names in any case, because an old FAT tool may store
them in capitals. Files that do not exist are not recorded. check's `tripwire` then fails when any
of them changes. So record the baseline anew after you change the stick on purpose.

It runs as root (77 otherwise) and takes the tool's lock (75). It finds partition 1 from `/boot`.
It refuses with 78, before it reads anything, while `disk_ptuuid` or `p1_fs_uuid` is not set or
names another stick. It exits 66 when partition 1 cannot be found or read, or holds none of the
files `baseline.list` names.

It reads partition 1 read-only. It prints how the boot code differs from the stored baseline:
`same` with a count, then each `changed`, `new` and `missing` entry. When no baseline is stored,
it prints `baseline none`. Then it asks before it records the new one:

- `--yes` answers for you;
- a declined or unanswered question exits 10;
- `--dry-run` records nothing.

When nothing changed since the stored baseline, it says so and asks nothing.

`--show` changes nothing, takes no lock and exits 0. It prints:

- whether the disk and partition 1 match the configuration: `match`, `mismatch` or
  `not configured`, never a value, or `not found` when partition 1 cannot be found from `/boot`;
- the version of the stick's GRUB, or `unknown`;
- the comparison with the stored baseline, or `baseline` with `none`, `damaged` or
  `not compared` when there is nothing to compare.

A partition 1 that mismatches is not read at all. `--porcelain` prints the lines as
`KEY<TAB>VALUE`.

## migrate

```text
kernel-updater migrate [--stage STAGE] [--deploy MODE] [--output-dir DIR] [--write-fat] [-n] [-y]
kernel-updater migrate --rollback [STAMP] [--write-fat] [-n] [-y]
```

`migrate` makes the one-time switch to the link-based menu that the
[README](../README.md#how-it-works) describes. [migration.md](migration.md) walks through it, with
the tests to make between the stages.

It runs as root (77) under the tool's lock (75), a dry run too. Each stage:

- prints its plan on stderr and asks once (10 when declined; `--yes` answers);
- changes nothing with `-n`;
- says so and exits 0 when its result is in place already.

A stage whose predecessor is not done exits 3, naming the stage to run first. `detect`, and
`all`, which runs it, take no `-c` (64). The reason: `detect` writes `/etc/kernel-updater.conf`,
which the hooks read.

Messages name kinds and counts. The root device shows as `root=<root_device>`. A kernel parameter
that may name a device, a UUID, a label or a key file shows as `NAME=<value>`.

### The stages

| Stage | Does |
|---|---|
| `detect` | Fills `/etc/kernel-updater.conf` with the identity of `/boot` and the stick |
| `system` | Has linux-base keep the links in `/boot`, and points them at the newest and the previous kernel |
| `menu` | Writes `kali.cfg` and a `grub.cfg` that sources it, keeping the old entries as legacy entries |
| `finalize` | Removes the legacy entries from `grub.cfg` |
| `all` | The default: `detect`, `system` and `menu` in turn |

**`detect`** appends to `/etc/kernel-updater.conf`, under a comment line, what it lacks of
`boot_fs_uuid`, `boot_luks_uuid`, `disk_ptuuid`, `p1_fs_uuid` and `root_device`.

- It reads them from the mount of `/boot`, its LUKS container, the stick found from `/boot` and
  the running kernel's command line.
- It also appends `grub_floor`, read from the stick's GRUB, when the file sets none.
- It needs `/boot` mounted with a LUKS header that can be read, and a partition 1 that can be
  found (66).
- A key the file sets to another value exits 78, naming the key.
- The file is written through a temporary file renamed over it. It keeps every other line.
- Setting `boot_fs_uuid` arms the hooks.

**`system`** needs `detect` done, with the five keys it fills set (3 otherwise). It needs `/boot`
mounted with a LUKS header that can be read (66), and the `/boot` and LUKS container the
configuration names (78). It refuses (3) when:

- check's `boot-luks`, `boot-ext` or `kernels` item fails;
- `/etc/kernel-img.conf` is a symlink;
- no installed kernel would boot, that is, has a non-empty `vmlinuz` and an initrd that passes
  the postinst check;
- only one would, while `/boot` holds another kernel's image, from which `linux-update-symlinks`
  would take the `.old` links;
- one of the four link names in `/boot` is no symlink.

Then it:

- backs up `/etc/kernel-img.conf` and the links in `/`;
- sets `do_symlinks = yes` and `link_in_boot = yes`, keeping every other line;
- has `linux-update-symlinks` point the links in `/boot` at the newest kernel, and the `.old`
  ones at the previous one, or at the running kernel when it is an older one;
- moves the old links out of `/` into the backup;
- asks, in a question of its own, whether to empty grub-pc's install devices.

Links already on the newest kernel and on another one that would boot stay as they are. It exits
4 unless the four links come out relative, reach their files and point at those two kernels, and
`kernel-img.conf` has linux-base keep them in `/boot`.

The kernels or the links may change while its question waits, for example when apt installs a
kernel meanwhile. Then it exits 75 before changing anything, since its plan no longer holds. It
also exits 75 while apt or dpkg holds its lock, naming the process by its PID and command. It
checks that before the plan and again after the question, and exits 3 when it cannot tell. Run it
again once apt is done.

**`menu`** needs `system` done, with the five keys `detect` fills set, and `grub-script-check`
(3 otherwise). It needs `/boot` as `system` does, and a partition 1 it may reach (66).

- It finds the one top-level submenu of `grub.cfg` whose quoted title holds Kali. It exits 3
  when there is none or several, when the one lies between MultiBootUSB's `#start` and `#end`
  markers, or when it shares a line with other commands.
- It takes each variant's kernel parameters from the submenu's entries. It drops `root=`,
  `cryptdevice=`, `BOOT_IMAGE=` and `initrd=`. It turns `noswap` into `systemd.swap=0`, and
  overlayroot's `resurce=` into `recurse=`.
- It refuses `live` and `forensic`, which boot through overlayroot, while the initrd
  `/boot/initrd.img` points at lacks it. It also refuses them while the one
  `/boot/initrd.img.old` points at lacks it and `previous_variants` holds them.
- It renders `multibootusb/grub/kali.cfg` from `share/kernel-updater/kali.cfg.in`. It replaces
  the submenu in `grub.cfg` with a block that sources `kali.cfg`, and the submenu follows as
  "... (legacy entries)". Every byte outside the submenu must come through (3 otherwise).
- Both files must pass `grub-script-check`. `kali.cfg` must pass `lint` with the stick's own
  command and module lists, or GRUB 2.02's when those cannot be read.
- Then it backs up both, writes `kali.cfg` before `grub.cfg` with the safe writer, and updates
  their baseline entries. Or it exports both.

A file that differed from a stored baseline before the write keeps its old entry. That way
check's tripwire keeps reporting a change made outside the tool, for example from Windows, until
`kernel-updater baseline` records it. The plan and a warning name such a file.

Run again while the legacy entries remain, `menu` leaves `grub.cfg` as it is. It then writes
`kali.cfg` alone anew from them when it is missing or differs, for example after `menu_variants`
changed, with a backup of its own.

**`finalize`** needs `menu` done. It removes the legacy submenu from `grub.cfg` and nothing else.
It does so after a question that asks for the boot tests first, and writes `grub.cfg` or exports
it.

- After a write it sets `grub.cfg`'s entry in the stored baseline, unless `grub.cfg` differed
  from it before. A warning then names the files that still differ from the baseline.
  `kernel-updater baseline` shows those and records them once checked.
- It records the whole baseline only when none is stored.

A rollback that writes `grub.cfg` or `kali.cfg` treats their entries as `menu` does.

**`all`** runs `detect`, `system` and `menu` in turn. A dry run stops after the first stage that
would change something, because the later plans build on it. `finalize` never runs with them.

### Writing partition 1

`--write-fat` lets this run write a FAT partition 1. Every run without it exports instead. With
it, the run writes only as [internals.md, Writing FAT](internals.md#writing-fat) says, and only
when all of these hold:

- `deploy` is `auto` or `direct`;
- nothing has partition 1 mounted;
- it runs under VMware;
- the stick's menu booted the running kernel;
- the volume was left clean;
- you answer `y` to its question whether Windows no longer has BOOT. `--yes` does not answer
  this question.

Otherwise it refuses (3), or exits 10 on any other answer, and writes nothing. On NTFS it
changes nothing and says so.
[migration.md](migration.md#writing-a-fat-partition-1-from-the-vm) lists what to do in Windows
before and after.

`--deploy` and `--output-dir` stand in for `deploy` and `output_dir` for one run. An export that
`--output-dir` takes elsewhere than the configured `output_dir` gets a warning. The reason:
check's `deployed` item and later runs read only the configured one.

A write of `menu`, `finalize` or a rollback to partition 1 removes a stale export. That is an
export in `output_dir` that lists other contents for the files the write wrote. Copied
afterwards, that export would undo the write.

### Backups

Each run of `system`, `menu` and `finalize` keeps what it changes in
`/var/backups/kernel-updater/STAMP` (mode 0700), with a `MANIFEST` of SHA-256 sums. It syncs
the backup to disk before it changes anything.

- `STAMP` is the UTC time of the run. When the clock reads no later than the newest backup
  there, `STAMP` is one second after that backup instead. This happens, for example, with two
  runs in one second, or with a native boot that takes Windows' local time for UTC. So the
  names keep the order the runs happened in.
- A backup that cannot be written whole is removed again, or renamed to `STAMP.failed`.
- The same happens to a backup that a kill or crash left without a `MANIFEST`, once
  `--rollback` comes across it.

A write that fails exits 4, and the message says what that left. It is one of these:

- nothing changed;
- the previous state put back;
- a backup to copy back, or a file to remove by hand;
- the files written before it;
- an `output_dir` that holds no complete export, so the export must run again.

### Rollback

`--rollback [STAMP]` undoes the newest run not rolled back yet. When `STAMP` is given, it must name
that run, since stages undo in the reverse order they ran. It exits 66 when it finds no backup to
roll back, or none that `STAMP` names. It exits 3 when `STAMP` names a run rolled back already, or
another run than the newest. The rollback:

- refuses (3) a backup that does not match its `MANIFEST` or holds anything else;
- puts back `/etc/kernel-img.conf` and the links moved out of `/` for `system`;
- puts back `grub.cfg` for `menu` and `finalize`;
- puts back `kali.cfg` for a run of `menu` that wrote it alone;
- then renames the directory to `STAMP.rolled-back`.

These stay: the links in `/boot`, grub-pc's answer as `system` left it, and `kali.cfg` after a
`menu` run.

When `grub.cfg` changed after the run wrote it, for example when MultiBootUSB added an ISO, the
plan and the question say that the rollback drops those changes.

In export mode a rollback exports the file even when the stick holds it already. That way
`output_dir` stops holding the stage's own export.

The rollback of `menu` refuses (3) once `/boot` holds none of the kernels the old Kali entries
boot. The rollback of a `system` run refuses (3) in one case, when both hold:

- the `kernel-img.conf` it puts back would stop linux-base from keeping the links in `/boot`;
- partition 1's `grub.cfg` still sources `kali.cfg`.

This is the case, for example, before Windows copied the `grub.cfg` that a
rollback of `menu` exported.

## Configuration

`/etc/kernel-updater.conf` holds `key = value` lines. A line that starts with `#` is a comment.

- The file is parsed, never sourced.
- A key the tool does not know is ignored with a warning.
- A bad line or value, and a key set twice, exit 78.
- When the tool runs as root, the file must be owned by root and not writable by group or others.

`examples/kernel-updater.conf` lists the keys. Every key is optional; a command that needs one
says so in its section.

| Key | Meaning |
|---|---|
| `grub_floor` | Oldest GRUB the stick must run on: 2.02 (the default), 2.06, 2.12 or 2.14. See [check](#check) and [`lint --floor`](#lint) |
| `boot_fs_uuid` | UUID of the ext filesystem mounted at `/boot`, as `findmnt -n -o UUID /boot` prints it. Setting it arms the [hooks](internals.md#the-hooks); [check](#check) compares `/boot` with it |
| `boot_luks_uuid` | UUID of the LUKS container that holds `/boot`, as `cryptsetup luksUUID` prints it. See [check](#check) |
| `verify_action` | What the postinst hook does with a new kernel that may not boot: `fail` (the default) stops its configure, `warn` only warns. See [the hooks](internals.md#the-hooks) |
| `disk_ptuuid` | The stick's disk, as the PTUUID `lsblk -o NAME,LABEL,PTUUID,UUID` prints for it. That is 8 hex digits, the disk signature of an MBR disk, or a UUID for a GPT disk. It is kept lower case. With `p1_fs_uuid` it tells the stick apart; see [internals.md](internals.md#partition-1), [check](#check) and [baseline](#baseline) |
| `p1_fs_uuid` | The serial of the stick's partition 1, labelled BOOT, as the same command prints its UUID. For FAT that is two groups of 4 hex digits, such as `5CA1-AB1E`; for NTFS it is 16 hex digits. It is kept upper case |
| `deploy` | How the files `migrate` writes reach partition 1: `auto` (the default), `direct`, `export` or `path`. See [internals.md, Deploying](internals.md#deploying) |
| `p1_path` | An absolute path where partition 1's root is mounted already, such as a VirtualBox shared folder. See [internals.md](internals.md#partition-1) |
| `output_dir` | Where an export goes, an absolute path: `/root/kernel-updater/out` by default. It must be a directory of root's, closed to group and others (mode 0700). See [internals.md, The export](internals.md#the-export) |
| `backups_keep` | How many dated backups of each file the safe writer keeps beside it: 1 to 99, 5 by default |
| `root_device` | What the entries of `kali.cfg` pass the kernel as `root=`: an absolute device path, such as `/dev/mapper/kali--vg-root`, or `UUID=` and a UUID. `migrate --stage detect` sets it from the running kernel's command line |
| `menu_variants` | The entries `kali.cfg` gets, comma-separated, in order. `default` comes first and must be there, then any of `failsafe`, `live` and `forensic`. The default is `default,failsafe`. `live` and `forensic` boot through overlayroot; [migrate](#the-stages)'s menu stage says when it refuses them. Where the overlay comes up read-only and the login fails, `contrib/initramfs/overlayroot-rw` mounts it read-write ([migration.md](migration.md#live-and-forensic-mode)) |
| `previous_variants` | The variants that also get an entry for the previous kernel, which boots `/vmlinuz.old` and `/initrd.img.old`. It is a comma-separated part of `menu_variants`. The default is `default,failsafe`. Unless this key is set, a variant of that default which `menu_variants` lacks is left out |
| `quarantine_days` | Whole days a module tree stays in `cleanup`'s quarantine: 0 to 999, without a leading zero, and 30 by default; 0 keeps every tree until you delete it. See [cleanup.md](cleanup.md#the-quarantine) |

The UUIDs of `/boot` are written in the 8-4-4-4-12 hex form, in either case, and are kept lower
case. Paths lose their trailing slashes. Lists of variants lose the blanks around their commas.

### Arm the hooks by hand

`migrate --stage detect` arms the hooks. To arm them yourself, mount `/boot`, copy the example
config from the unpacked release, and set `boot_fs_uuid` in it to the UUID that `findmnt` prints.
`v` is the release's version, as in the README's install commands:

```bash
sudo install -m 0644 "kernel-updater-$v/examples/kernel-updater.conf" /etc/kernel-updater.conf
findmnt -n -o UUID /boot
```

Then `sudo /usr/local/bin/kernel-updater check` should report `boot-identity` as `ok`.

To have `check` make sure that partition 1 is the stick's, set `disk_ptuuid` and `p1_fs_uuid`.
They are the PTUUID of the stick and the UUID of its partition labelled BOOT. Then record the
baseline of its boot code:

```bash
sudo lsblk -o NAME,LABEL,PTUUID,UUID
sudo /usr/local/bin/kernel-updater baseline
```
