# kernel-updater

Keeps the Kali entries of a multiboot USB stick bootable across kernel updates. It is for a full
Kali install on a MultiBootUSB stick with an encrypted `/boot`, booted natively or as a virtual
machine from the same stick.

## The setup it serves

- **The stick** boots several systems through MultiBootUSB. Its GRUB reads
  `/multibootusb/grub/grub.cfg` from partition 1, labelled BOOT. Partition 1 is FAT32 with
  syslinux's boot sector, as MultiBootUSB makes it, or NTFS.
- **The Kali install** on the same stick has an encrypted `/boot` that GRUB unlocks, and an
  encrypted root behind it. One submenu of the stick's menu starts it.
- **The virtual machine** runs the same install straight from the stick, through the same menu.

Until `migrate` has run, the Kali entries name a kernel version, as `/vmlinuz-<version>`. When
apt removes that kernel, the entries point at files that are gone. `migrate` solves that once.

## What you need

- the stick and the Kali install above, with `/boot` in a LUKS container and an ext filesystem
  that the stick's GRUB can unlock and read. `check`'s `boot-luks` and `boot-ext` items test it;
- Windows, to back up the stick's menu and to copy an export to the stick;
- these tools in Kali; a Kali install has the ones `check` and the hooks read:

| Tool | Package | Needed by |
|---|---|---|
| Bash 4.4 or later, GNU coreutils, grep, sed, awk and `flock` | `flock` is in util-linux | every command |
| `grub-script-check` | `grub-common` | `migrate`, for the new menu; `lint` adds a syntax check with it |
| `findmnt`, `lsblk`, `blkid`; `mount`, `umount` | util-linux; `mount` | `check`, the hooks |
| `dpkg-query`; `linux-version` | dpkg; linux-base | `check`, the hooks, and `cleanup` for `dpkg-query` |
| `cryptsetup`, `dumpe2fs`, `lsinitramfs`, `debconf-show` | cryptsetup, e2fsprogs, initramfs-tools, debconf | `check`, the hooks |
| the kernel's `vfat` driver | the kernel | reading a FAT partition 1; writing it with `migrate --write-fat`, under VMware |
| the kernel's `ntfs3` driver, or `ntfs-3g` | `ntfs-3g` | reading an NTFS partition 1 |
| `ntfs3` and `ntfs-3g.probe` | the kernel; `ntfs-3g` | writing an NTFS partition 1 |
| `systemd-detect-virt` | systemd | telling whether a VM runs it, and which |
| `linux-update-symlinks`, `debconf-set-selections` | linux-base, debconf | `migrate` |
| `apt-get`, `apt-mark`, `dkms` when installed; GNU `mv` from coreutils 9.2 on | apt, dkms, coreutils | `cleanup`; `mv` for its quarantine |

## Get it

Install a published release from the
[releases page](https://github.com/Ochsyp/kernel-updater/releases). Each release holds
`kernel-updater-X.Y.Z.tar.gz` and `SHA256SUMS`. On Kali, in a new empty folder, set `v` to the
release's version and run:

```bash
v=1.0.1
curl -fLO "https://github.com/Ochsyp/kernel-updater/releases/download/v$v/kernel-updater-$v.tar.gz"
curl -fLO "https://github.com/Ochsyp/kernel-updater/releases/download/v$v/SHA256SUMS"
sha256sum --check --ignore-missing SHA256SUMS
tar -xzf "kernel-updater-$v.tar.gz"
sudo "./kernel-updater-$v/install.sh"
```

`sha256sum` must print `kernel-updater-X.Y.Z.tar.gz: OK`; stop when it does not. No step needs a
key, a token or a login. `install.sh` puts the tool under `/usr/local`, the kernel hooks under
`/etc/kernel` and apt-guard's configuration under `/etc/apt/apt.conf.d`.

- **To update,** do the same with the newer version.
- **To uninstall,** run `sudo ./kernel-updater-X.Y.Z/install.sh --uninstall`. It keeps your
  configuration, the backups, the baseline and the quarantine.
- A git checkout installs the same way with `sudo ./install.sh`, for development.

[docs/internals.md, The installer](docs/internals.md#the-installer) has its options and exit codes.

The hooks only warn until `boot_fs_uuid` is set, as `install.sh` says. Step 4 of the migration
sets it; [docs/commands.md](docs/commands.md#arm-the-hooks-by-hand) says how to set it by hand.

## How it works

Debian's own tools keep the menu stable. With `link_in_boot = yes` in `/etc/kernel-img.conf`,
every kernel install and removal updates relative links in `/boot`:

- `vmlinuz` and `initrd.img` point at the newest kernel;
- `vmlinuz.old` and `initrd.img.old` point at the previous one.

`migrate` moves the Kali entries into a file of their own, `multibootusb/grub/kali.cfg`, which
boots those links. From then on a kernel update changes nothing on the stick's partition 1:

```mermaid
flowchart TD
  A["sudo apt full-upgrade"] --> B{"apt-guard: is /boot<br>the one the config names?"}
  B -->|no| R["apt refuses the run;<br>nothing changes"]
  B -->|yes| C["dpkg unpacks the kernel;<br>the preinst hook checks /boot again"]
  C -->|"/boot is not mounted,<br>or another is"| H["The hook refuses;<br>a new kernel is not installed"]
  C --> D["The kernel's postinst moves the links:<br>vmlinuz to the new kernel, vmlinuz.old to the last"]
  D -->|"postinst hooks: /boot<br>is not mounted, or another is"| F
  D --> E{"postinst hook: does the<br>new initrd hold what boot needs?"}
  E -->|no| F["The kernel stays half-configured;<br>boot the previous kernel and fix it"]
  E -->|yes| G["Reboot: the stick's menu boots /vmlinuz,<br>or /vmlinuz.old as the previous kernel"]
```

1. You run `sudo apt full-upgrade` with `/boot` unlocked and mounted.
2. Before dpkg starts, apt-guard refuses a run that changes kernel or initramfs-tools packages
   while `/boot` is not the filesystem `boot_fs_uuid` names. A refused run changes nothing.
3. dpkg unpacks the kernel. The preinst hook checks `/boot` again, which covers a `dpkg -i` of a
   `linux-image` package too.
4. The kernel's own postinst has linux-base move the links: `vmlinuz` and `initrd.img` to the new
   kernel, the `.old` links to the one they left. Then the postinst hooks check `/boot` again.
5. The postinst hook `kernel-updater` checks the new initrd. When it lacks what the boot needs, the
   kernel stays half-configured; see [What can go wrong](#what-can-go-wrong).
6. On reboot the stick's menu boots `/vmlinuz`, or `/vmlinuz.old` for the previous kernel. GRUB
   still asks for the passphrase of `/boot`.

[docs/internals.md](docs/internals.md#the-hooks) says what each guard refuses.

## Use it

Three commands change the system: `baseline`, `migrate` and `cleanup`. Each runs as root under
the tool's lock, prints a plan, asks before it carries it out, and changes nothing with
`--dry-run`. Name the tool by its full path, `sudo /usr/local/bin/kernel-updater`, since sudo's
`secure_path` may lack `/usr/local/bin`.

### Migrate once

[docs/migration.md](docs/migration.md) walks through it, with the tests between the stages:

```mermaid
flowchart TD
  A["1-3. In Windows, back up the menu<br>and leave the stick clean; install"] --> B["4. migrate --stage detect"]
  B --> C["5. check"]
  C --> D["6. migrate --stage system"]
  D --> E{"7. Do both pairs of links load<br>at the GRUB prompt, natively and in the VM?"}
  E -->|no| X["migrate --rollback, and stop"]
  E -->|yes| F["8. migrate --stage menu"]
  F --> G{"Did it write<br>partition 1 itself?"}
  G -->|no, it exported| H["Copy the files from output_dir<br>to BOOT in Windows, then check"]
  G -->|yes| I{"9. Do the new entries boot,<br>natively and in the VM?"}
  H --> I
  I -->|no| Y["Boot the legacy entries,<br>then migrate --rollback"]
  I -->|yes| J["10. migrate --stage finalize;<br>copy its export, if it made one"]
  J --> K["11. baseline where needed, then check"]
```

- **Steps 1 to 3:** in Windows, copy `multibootusb\grub` from the BOOT volume to a safe place,
  turn Fast Startup off and eject the stick. Then install kernel-updater in Kali.
- **4:** `detect` appends what `/etc/kernel-updater.conf` lacks of the identifiers of `/boot` and
  the stick; this arms the hooks. A key set to another value stops it with exit 78.
- **5:** `check` shows no failed item except `grub-pc`.
- **6:** `system` sets up the links in `/boot`.
- **7:** load both pairs of links at the GRUB prompt. When one fails, roll back and stop.
- **8:** `menu` writes `kali.cfg` and the new `grub.cfg`, and keeps the old entries as "...
  (legacy entries)". It exports the files for you to copy from Windows, then `check`: in the VM
  with `deploy` `auto` or `direct`, on a FAT partition 1, or with `--deploy export`. In the VM,
  [`--write-fat`](docs/migration.md#writing-a-fat-partition-1-from-the-vm) writes FAT.
- **9:** boot each new entry. When one fails, boot the legacy entries and roll back.
- **10:** `finalize` removes the legacy entries; copy its export as in step 8, if it made one.
- **11:** `baseline` records what finalize or an export changed; `check` shows no failed item.

### Update kernels

With `/boot` unlocked and mounted:

```bash
sudo apt full-upgrade
```

Then reboot into "Kali GNU/Linux" and run `check` (below). Nothing on partition 1 changes, so
there is nothing to copy.

### Clean up old kernels

Old kernels and the config files of removed ones pile up. `cleanup` purges them in one apt run,
and never the running kernel or one the links in `/boot` point at. Purged packages cannot be
rolled back, so read the plan first:

```bash
sudo /usr/local/bin/kernel-updater cleanup -n
sudo /usr/local/bin/kernel-updater cleanup
```

`cleanup` refuses until `migrate --stage finalize` is done, since the legacy entries, and a
rollback of the menu stage, boot kernels by their versions. [docs/runbook.md](docs/runbook.md)
says what its plan means and what to do when it refuses; [docs/cleanup.md](docs/cleanup.md) has
every rule.

### Check that it works

`sudo /usr/local/bin/kernel-updater check` changes nothing. It reports each item as `ok`, `warn`,
`fail` or `skip`, one per line, and exits 2 when one fails. After the migration no item should
fail. [docs/commands.md, check](docs/commands.md#check) explains every item.

### Commands

```text
kernel-updater [OPTIONS] COMMAND [ARGS]
```

| Command | Does |
|---|---|
| `check` | Reports whether the system and the stick keep the Kali entries bootable |
| `baseline` | Records the SHA-256 of the stick's boot code, for check's `tripwire` item |
| `migrate` | Moves the Kali entries, once, onto the links in `/boot` |
| `cleanup` | Purges what old kernels leave behind |
| `lint FILE...` | Checks GRUB configs for errors GRUB reports only at boot |
| `hook NAME ARGS...` | Runs a hook; for the installed hook files only |
| `help`, `version` | Print the usage or the version |

Global options go before the command: `-c`/`--config FILE`, `-n`/`--dry-run`, `-y`/`--yes`,
`-v`/`--verbose`, `-q`/`--quiet`, `--porcelain`, `-h`/`--help` and `-V`/`--version`. `--yes` answers
every question except the one `migrate --write-fat` asks. `migrate`, `baseline` and `cleanup` also
take `-n` and `-y` after their name. [docs/commands.md](docs/commands.md) and
[docs/cleanup.md](docs/cleanup.md) describe each command in full.

Results go to stdout and messages to stderr. Neither names the value of an identifier: no disk
identifier, device name or key file. A message may say what to run next, with `sudo` and the path
the tool was started from.

### Exit codes

| Exit code | Meaning |
|---|---|
| 0 | Success |
| 1 | Unexpected error |
| 2 | Findings: `lint`, a `check` item or the postinst hook |
| 3 | Refused before a change: a check, a guard hook or apt-guard, the writer, a `migrate` stage or `cleanup`. A configure that a guard hook refuses comes after the kernel's postinst moved the links |
| 4 | A write failed, or a step of `cleanup` stopped partway; the message says what that left |
| 10 | Declined, or no terminal to confirm on without `--yes` |
| 64 | Usage error |
| 66 | An input cannot be found or read, such as a file, `/boot`, its LUKS header, partition 1 or a backup |
| 75 | Busy, or something changed after the plan read it; nothing was changed, so run it again once the other run is done |
| 77 | Not run as root |
| 78 | Bad configuration, or another stick than the configuration names; for `migrate` and `cleanup`, also another `/boot` or container |
| 128+N | Interrupted by signal N |

The settings are `key = value` lines in `/etc/kernel-updater.conf`, all optional;
[docs/commands.md, Configuration](docs/commands.md#configuration) explains each key.

## What can go wrong

Every refusal says why and what to do.

| What you see | What to do |
|---|---|
| `sha256sum` does not print `OK` | Stop: do not install that archive |
| `install.sh` exits 3: a file in its way was not installed by it, or changed since | Move that file away and run it again |
| A guard hook or apt-guard refuses with exit 3 | See below |
| apt-guard refuses a `grub-pc` upgrade | `grub-pc/install_devices` names a device, or `debconf-show` cannot read grub-pc's answers. `migrate --stage system` offers to empty it; `dpkg-reconfigure grub-pc` changes it |
| A new kernel fails the postinst hook's check | See below |
| A command exits 75 | Another run, apt or dpkg is busy, or the system changed while it asked. Run it again once that is done |
| `check`: `tripwire` fails | The stick's boot code changed. After a change you made on purpose, run `baseline` to record it |
| `check`: `deployed` fails | An export waits to be copied to the stick. Copy it only if you have not yet: copied again after the stick changed, it would undo that change |
| `migrate` exits 4 | The message says what the failed write left. [docs/migration.md](docs/migration.md#rolling-back) says how to roll back |
| `cleanup` refuses | [docs/runbook.md, When cleanup refuses](docs/runbook.md#when-cleanup-refuses) |
| Neither Kali entry boots | [docs/runbook.md, When a new kernel fails](docs/runbook.md#when-a-new-kernel-fails) |

**A guard refuses a kernel change** while `/boot` is not mounted, or another filesystem is:

- unlock and mount `/boot`;
- or, when another filesystem is mounted there, mount the stick's `/boot` instead, or set
  `boot_fs_uuid` anew if `/boot` was made anew;
- or, in a chroot, mount `/proc`, so that `findmnt` can read the mount table.

Then run apt again, or `dpkg --configure -a` for a half-configured kernel. A configure refused
while `/boot` was not mounted can still leave links under the mount point, which `check` reports
as `boot-shadowed`. To get past the hooks on purpose, comment out `boot_fs_uuid`, which disarms
them, or run `install.sh --uninstall`.

**A new kernel fails the check:** its package stays half-configured, and with the links in
`/boot`, `/boot/vmlinuz` and `/boot/initrd.img` already point at it. Until the check passes, boot
"Kali GNU/Linux (previous kernel)". Fix the cause the hook names, then, with the new kernel's
release as `VERSION`:

```bash
sudo update-initramfs -u -k VERSION
sudo dpkg --configure -a
```

Install kernels with apt. A `dpkg -i` of a `linux-binary` package alone runs no guard.

## Where the details are

- [docs/migration.md](docs/migration.md): the one-time migration, step by step.
- [docs/runbook.md](docs/runbook.md): routine use, `cleanup`'s plan and refusals, and recovery.
- [docs/commands.md](docs/commands.md): each command, its options and every setting.
- [docs/internals.md](docs/internals.md): partition 1, the hooks and the installer, inside.
- [CHANGELOG.md](CHANGELOG.md): what changed in each release.
- [SECURITY.md](SECURITY.md): how to report a problem, and what the tool trusts.
- [CONTRIBUTING](https://github.com/Ochsyp/kernel-updater/blob/main/CONTRIBUTING.md): how changes
  are made, how to run the tests and what they cover.

## Licence

MIT, see [LICENSE](LICENSE).
