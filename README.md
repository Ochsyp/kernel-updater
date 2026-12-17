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
  Only under VMware may `migrate` write a FAT partition 1 from it.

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
| `findmnt`, `lsblk`, `blkid`, `mount`, `umount`, `dpkg-query`, `linux-version`, `cryptsetup`, `dumpe2fs`, `lsinitramfs`, `debconf-show` | util-linux, mount, dpkg, linux-base, cryptsetup, e2fsprogs, initramfs-tools, debconf | `check`, the hooks; `cleanup` too for `dpkg-query` |
| the kernel's `vfat` driver | the kernel | reading a FAT partition 1; writing it with `migrate --write-fat`, under VMware |
| the kernel's `ntfs3` driver, or `ntfs-3g` | `ntfs-3g` | reading an NTFS partition 1 |
| `ntfs3` and `ntfs-3g.probe` | the kernel; `ntfs-3g` | writing an NTFS partition 1 |
| `systemd-detect-virt` | systemd | telling whether a VM runs it, and which |
| `linux-update-symlinks`, `debconf-set-selections` | linux-base, debconf | `migrate` |
| `apt-get`, `apt-mark`, `dkms` when installed; GNU `mv` from coreutils 9.2 on | apt, dkms, coreutils | `cleanup`; `mv` for its quarantine |

## Get it

Before a first migration, do steps 1 and 2 of [docs/migration.md](docs/migration.md) in Windows.

Install a published release from the
[releases page](https://github.com/Ochsyp/kernel-updater/releases). Each release holds
`kernel-updater-X.Y.Z.tar.gz` and `SHA256SUMS`. On Kali, in a new empty folder, set `v` to the
release's version, without the leading `v`, and run:

```bash
v=1.0.1
curl -fLO "https://github.com/Ochsyp/kernel-updater/releases/download/v$v/kernel-updater-$v.tar.gz"
curl -fLO "https://github.com/Ochsyp/kernel-updater/releases/download/v$v/SHA256SUMS"
sha256sum --check --ignore-missing SHA256SUMS
```

`sha256sum` must print `kernel-updater-X.Y.Z.tar.gz: OK`; stop when it does not. Only then
unpack and install:

```bash
tar -xzf "kernel-updater-$v.tar.gz"
sudo "./kernel-updater-$v/install.sh"
```

No step needs a key, a token or a login. `install.sh` puts the tool under `/usr/local`, the
kernel hooks under `/etc/kernel` and apt-guard's configuration under `/etc/apt/apt.conf.d`.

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
  A["sudo apt update, then<br>sudo apt full-upgrade"] --> B{"apt-guard: does the run change kernel,<br>linux-base or initramfs-tools packages while<br>/boot is not the one the config names?"}
  B -->|yes| R["apt refuses the run;<br>nothing changes"]
  B -->|no| C{"preinst hook: is the<br>configured /boot mounted?"}
  C -->|no| H["The hook refuses;<br>a new kernel is not installed"]
  C -->|yes| D["dpkg unpacks the kernel. Its postinst<br>moves vmlinuz to the new kernel<br>and vmlinuz.old to the previous one"]
  D --> P{"postinst hooks: is the<br>configured /boot mounted?"}
  P -->|no| M["Half-configured: mount that /boot,<br>then dpkg --configure -a"]
  P -->|yes| E{"postinst hook: does the new<br>initrd hold what boot needs?"}
  E -->|"no, with verify_action = fail"| F["Half-configured: do not reboot;<br>fix it, as What can go wrong says"]
  E -->|"no, with verify_action = warn"| W["The hook warns, apt goes on;<br>do not reboot, fix it first"]
  E -->|yes| G["Reboot: the stick's menu boots /vmlinuz,<br>or /vmlinuz.old as the previous kernel"]
```

1. With `/boot` unlocked and mounted, you run `sudo apt update`, then `sudo apt full-upgrade`.
2. Before dpkg starts, apt-guard refuses a run that changes kernel, linux-base or initramfs-tools
   packages while `/boot` is not the filesystem `boot_fs_uuid` names. A refused run changes
   nothing.
3. Before dpkg unpacks a kernel, the preinst hook checks `/boot` again. This covers a `dpkg -i`
   of a `linux-image` package too.
4. The kernel's own postinst has linux-base move the links: `vmlinuz` and `initrd.img` to the new
   kernel, the `.old` links to the one they left. Then the postinst hooks check `/boot` again.
   When they refuse, mount the right `/boot`, then run `sudo dpkg --configure -a`.
5. The postinst hook `kernel-updater` checks the new initrd. When it lacks what the boot needs, the
   kernel stays half-configured: do not reboot, and see [What can go wrong](#what-can-go-wrong).
   With `verify_action = warn` the hook only warns.
6. On reboot the stick's menu boots `/vmlinuz`, or `/vmlinuz.old` for the previous kernel. GRUB
   still asks for the passphrase of `/boot`.

[docs/internals.md](docs/internals.md#the-hooks) says what each guard refuses.

## Use it

Three commands change the system: `baseline`, `migrate` and `cleanup`. Each runs as root under
the tool's lock, prints a plan, asks before it carries it out, and changes nothing with
`--dry-run`. Name the tool by its full path, `sudo /usr/local/bin/kernel-updater`, since sudo's
`secure_path` may lack `/usr/local/bin`.

### Migrate once

[docs/migration.md](docs/migration.md) walks through it, with the tests between the stages.
Always name a `--stage`: a bare `migrate` runs `detect`, `system` and `menu` in turn, past the
tests of steps 5 and 7.

```mermaid
flowchart TD
  A["Steps 1-3: back up the menu and leave<br>the stick clean in Windows; install in Kali"] --> B["Step 4: migrate --stage detect"]
  B --> C["Step 5: check"]
  C --> D["Step 6: migrate --stage system"]
  D --> E{"Step 7: do both pairs of links load<br>at the GRUB prompt, natively and in the VM?"}
  E -->|no| X["migrate --rollback, and stop"]
  E -->|yes| F["Step 8: migrate --stage menu"]
  F --> G{"Did it write<br>partition 1 itself?"}
  G -->|no, it exported| H["Copy the files from output_dir<br>to BOOT in Windows, then check"]
  G -->|yes| I{"Step 9: do the new entries boot,<br>natively and in the VM?"}
  H --> I
  I -->|no| Y["Boot the legacy entries, then<br>migrate --rollback; copy its export, if any"]
  I -->|yes| J["Step 10: migrate --stage finalize;<br>copy its export, if it made one"]
  J --> K["Step 11: baseline where needed, then check"]
```

- **Steps 1 to 3:** in Windows, copy `multibootusb\grub` from the BOOT volume to a safe place,
  turn Fast Startup off and eject the stick. Then install kernel-updater in Kali.
- **4:** `detect` appends what `/etc/kernel-updater.conf` lacks of the identifiers of `/boot` and
  the stick; this arms the hooks. A key set to another value stops it with exit 78.
- **5:** `check` shows no failed item except `grub-pc`, and `boot-identity`, `boot-luks` and
  `boot-ext` are `ok`. When one of those three is not, stop and settle what it names.
- **6:** `system` sets up the links in `/boot`.
- **7:** natively and in the VM, load both pairs of links at the GRUB prompt. When one fails, run
  `migrate --rollback` and stop.
- **8:** `menu` writes `kali.cfg` and the new `grub.cfg`, and keeps the old entries as "...
  (legacy entries)". Natively, on an NTFS partition 1, it writes them itself where it can.
  Otherwise it exports them: [carry them](docs/migration.md#carrying-an-export-to-windows) to
  Windows, copy them to BOOT, then run `check`. Under VMware, [`--write-fat`](docs/migration.md#writing-a-fat-partition-1-from-the-vm)
  lets the VM write a FAT partition 1 itself.
- **9:** boot each new entry, natively and in the VM. When one fails, boot the legacy entries, run
  `migrate --rollback`, and copy its export if it made one.
- **10:** `finalize` removes the legacy entries. Like step 8, it writes partition 1, with
  `--write-fat` on FAT, or exports `grub.cfg` for you to copy.
- **11:** `baseline` records what finalize or an export changed; `check` shows no failed item.

### Update kernels

Unlock and mount `/boot`, as [docs/runbook.md, Before anything](docs/runbook.md#before-anything)
shows. Then:

```bash
sudo apt update
sudo apt full-upgrade
```

When apt ends without an error, and kernel-updater's hook printed no warning, reboot into "Kali
GNU/Linux" and run `check` (below). Otherwise do not reboot; see
[What can go wrong](#what-can-go-wrong). Nothing on partition 1
changes, so there is nothing to copy.

### Clean up old kernels

Old kernels and the config files of removed ones pile up. `cleanup` purges them in one apt run,
and never the running kernel or one the links in `/boot` point at. It also moves the module trees
no package owns into a quarantine, and deletes them there after 30 days. Purged packages cannot
be rolled back, so read the plan first:

```bash
sudo /usr/local/bin/kernel-updater cleanup -n
sudo /usr/local/bin/kernel-updater cleanup
```

`cleanup` refuses until `migrate --stage finalize` is done. [docs/runbook.md](docs/runbook.md)
says what its plan means and what to do when it refuses; [docs/cleanup.md](docs/cleanup.md) says
why, and has every rule.

### Check that it works

`sudo /usr/local/bin/kernel-updater check` changes nothing. It reports each item as `ok`, `warn`,
`fail` or `skip`, one per line, and exits 2 when one fails. After the migration no item should
fail. [docs/commands.md, check](docs/commands.md#check) explains every item.

### Commands

The form is `kernel-updater [OPTIONS] COMMAND [ARGS]`. The settings are `key = value` lines in
`/etc/kernel-updater.conf`, all optional; [docs/commands.md](docs/commands.md#configuration)
explains each.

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
| 3 | Refused: a check, a guard hook or apt-guard, the writer, a `migrate` stage or `cleanup`. Nothing was changed, with one exception: when a guard hook refuses while a kernel is being configured, the links in `/boot` have already moved |
| 4 | A write failed, or a step of `cleanup` stopped partway; the message says what that left |
| 10 | Declined, or no terminal to confirm on without `--yes` |
| 64 | Usage error |
| 66 | An input cannot be found or read, such as a file, `/boot`, its LUKS header, partition 1 or a backup |
| 75 | Busy, or something changed after the plan read it; nothing was changed, so run it again once the other run is done |
| 77 | Not run as root |
| 78 | Bad configuration, or another stick than the configuration names; for `migrate` and `cleanup`, also another `/boot` or container |
| 128+N | Interrupted by signal N |

## What can go wrong

A refusal says why, and in most cases what to do.

| What you see | What to do |
|---|---|
| `sha256sum` does not print `OK` | Stop: do not unpack or install that archive |
| `install.sh` exits 3 | A file in its way was not installed by it, or changed since: move that file away and run it again. Or a line of its manifest is damaged; nothing was changed |
| Exit 78 naming `/etc/kernel-updater.conf` | A bad line or value, a key set twice, or a file root does not own. The hooks then stop apt too, armed or not. Fix what the message names |
| A guard hook or apt-guard refuses with exit 3 | See "A guard refuses a kernel change" below |
| apt-guard refuses a `grub-pc` upgrade | Its install devices must end up empty, never naming the stick: [docs/runbook.md](docs/runbook.md#when-apt-guard-refuses-a-grub-pc-upgrade) says how |
| A new kernel fails the postinst hook's check | See "A new kernel fails the check" below |
| A command exits 75 | Another run, apt or dpkg is busy, or the system changed while it asked. Run it again once that is done |
| `check`: `tripwire` fails | The stick's boot code changed. After a change you made on purpose, run `baseline` to record it |
| `check`: `deployed` fails | An export waits to be copied to the stick, or its `SHA256SUMS` is damaged. Copy an export only once: copied again after the stick changed, it would undo that change |
| `migrate` exits 4 | The message says what the failed write left. [docs/migration.md](docs/migration.md#rolling-back) says how to roll back |
| `cleanup` refuses | [docs/runbook.md, When cleanup refuses](docs/runbook.md#when-cleanup-refuses) |
| Neither Kali entry boots | [docs/runbook.md, When a new kernel fails](docs/runbook.md#when-a-new-kernel-fails) |

**A guard refuses a kernel change** while `/boot` is not mounted, or another filesystem is:

- unlock and mount `/boot`, as [docs/runbook.md](docs/runbook.md#before-anything) shows;
- or, when another filesystem is mounted there, mount the stick's `/boot` instead, or set
  `boot_fs_uuid` anew if `/boot` was made anew;
- or, in a chroot, mount `/proc`, so that `findmnt` can read the mount table.

Then run apt again, or `sudo dpkg --configure -a` for a half-configured kernel. A configure
refused while `/boot` was not mounted can still leave links under the mount point, which `check`
reports as `boot-shadowed`. One refused while another filesystem was mounted there moves the
links on that filesystem. To get past the hooks on purpose, comment out `boot_fs_uuid`, which
disarms them, or run `install.sh --uninstall`.

**A new kernel fails the check:** its package stays half-configured, and `/boot/vmlinuz` and
`/boot/initrd.img` already point at it. Do not reboot until the check passes. Fix it as
[docs/runbook.md, When a new kernel fails](docs/runbook.md#when-a-new-kernel-fails) says. If you
rebooted already and it fails, boot "Kali GNU/Linux (previous kernel)".

Install kernels with apt. Kali splits a kernel into several packages, and a `dpkg -i` of its
`linux-binary` package alone runs no guard.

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
