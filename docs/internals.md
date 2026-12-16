# How kernel-updater works inside

This page is for a reader who wants to know how the tool reaches the stick and the system, and why
it is safe. To use the tool, start with the [README](../README.md) and the guides it links.

- [Partition 1](#partition-1): how the tool finds the stick's partition 1, reads it, and writes
  it safely, or exports the files instead.
- [The hooks](#the-hooks): what the kernel hooks and apt-guard refuse, and when.
- [The installer](#the-installer): what `install.sh` installs, updates and removes.

## Partition 1

The tool finds and reaches the stick's partition 1. This is the FAT or NTFS partition labelled
BOOT that holds MultiBootUSB. The tool reaches it so that `migrate` can write its menu there
safely. Only `migrate` writes it.

```mermaid
flowchart TD
  A["migrate has files to write"] --> B{"FAT partition 1?"}
  B -->|yes| C{"--write-fat, under VMware,<br>and every FAT check holds?"}
  C -->|yes| W["The safe writer writes them"]
  C -->|"no --write-fat"| X["Export to output_dir"]
  C -->|"a check fails"| R["Refused, nothing written"]
  B -->|no, NTFS| D{"deploy mode"}
  D -->|export| X
  D -->|"auto or direct, in a VM"| X
  D -->|"auto or direct, natively"| E{"A root it may write?"}
  D -->|path| F{"Does p1_path serve?"}
  E -->|yes| W
  E -->|no| X
  F -->|yes| W
  F -->|no| X
  X --> P{"A root only root can<br>change to read from?"}
  P -->|yes| V["The files go to output_dir"]
  P -->|no| U["Asks you to unmount it<br>in the desktop; nothing changes"]
```

1. A FAT partition 1 is written only with `--write-fat`, under VMware, when every check of
   [Writing FAT](#writing-fat) holds. Without the flag its files are exported; with it, a failed
   check refuses the run.
2. On NTFS, `deploy = export` always exports.
3. In a VM, `auto` and `direct` export, since Windows may have partition 1 mounted on the host.
4. Natively, `auto` and `direct` write when they get a root they may write; else they export.
5. `path` writes through the share at `p1_path` while it serves; else it exports.
6. An export, like a write, reads partition 1 only from a root only root can change. While a
   desktop has partition 1 mounted for its user, there is none, and the run asks you to unmount
   it there. A FAT write refuses then, since nothing may have partition 1 mounted.

[Deploying](#deploying) gives the full rules.

### Finding it

The tool never trusts a `/dev/sdX` or `/dev/disk/by-id` name. Those names change with the port,
and in a VM. The tool finds partition 1 in three steps:

1. It starts from the filesystem mounted at `/boot`.
2. It walks up with `lsblk -s` through the LUKS mapping to the one disk under it. It refuses when
   there is none, or several. `blkid -p` reads what `lsblk` leaves empty without udev.
3. It takes that disk's partition 1.

### Telling it apart

The disk's PTUUID must be `disk_ptuuid`. Partition 1 must be FAT (`vfat`) or NTFS with the serial
`p1_fs_uuid`. A VM that has the whole stick attached, as through a raw-disk VMDK, shows the same
identifiers. So both checks hold natively and in such a VM. Messages say which part differs.

### Reaching it

A reader, as `check` and `baseline` are, only hashes and lints what it reads. Readers follow no
symlink on partition 1, which Windows or a user who owns a mount of it could have made. A file
that is or passes one counts as missing to the tripwire and as differing to the `deployed` item.
Its GRUB version counts as unknown, and `kali-cfg` fails.

A reader takes the first of these that serves:

1. `p1_path`, while it serves. It serves while it is a mount point that holds
   `multibootusb/grub/grub.cfg`. When partition 1 can be read, that must also be the same
   `grub.cfg` as partition 1's. So neither the empty mount point of a share that is not mounted,
   as on a native boot, nor another stick's share passes for partition 1.
2. A mount of partition 1 that is there.
3. Else a read-only mount of partition 1 on a private directory in `/run`, with
   `nosuid,nodev,noexec`. FAT mounts with `vfat` and `uid=0,gid=0,umask=077`, as FAT keeps no
   owners. NTFS tries `ntfs3`, then `ntfs-3g`, which gets `norecover`. A read-only mount writes
   nothing with any of them.

### Writing FAT

FAT has no journal. In the VM, Windows may have the volume mounted on the host at the same time,
which would corrupt it. So a FAT partition 1 is written only with `migrate --write-fat`. The run
refuses (3) and writes nothing unless all of these hold:

- `deploy` is `auto` or `direct`.
- Nothing has partition 1 mounted.
- `systemd-detect-virt` names `vmware`.
- The running kernel's command line, without `BOOT_IMAGE=`, ends a `linux` line of the stick's
  `grub.cfg` or `kali.cfg`, and none of `/boot/grub/grub.cfg`. So the menu it writes is the one
  that booted it.
- The volume was left clean. Its boot sector is not marked dirty. The FAT's entry 1 keeps the
  clean-shutdown bit, which Windows clears while it uses the volume. It also keeps the bit for no
  disk errors. This covers FAT32 and FAT16; FAT12 is refused.

The plan is read through a read-only mount of its own. VMware locks and dismounts BOOT in Windows
while the VM runs. When BOOT was taken offline in Windows beforehand, VMware cannot, and Windows
then refuses the VM's writes. Before the first write, the run:

- asks whether Windows no longer has BOOT, a y/N question that `--yes` does not answer;
- checks the volume once more;
- mounts it read-write with `vfat` and `flush`, in the same place.

The [safe writer](#the-safe-writer) then syncs the filesystem after each step: the backup, the
temporary file, the move aside, the rename and the removal of the old file. It reads each file
back through a new read-only mount, so that the read comes from the stick and not from what
`vfat` kept. Then it mounts the volume read-write again. A read-back that differs puts the old
file back.

A power loss between the move aside and the rename leaves no `grub.cfg`. That gap lasts a few
milliseconds. A power loss at every other moment leaves the old or the new one. It also leaves a
volume that `chkdsk` finds in order, but for the dirty mark and the count of free clusters, which
it recounts.

### Writing NTFS

On NTFS a writer goes the same way as a reader, with these limits:

- It takes `p1_path` only with `deploy = path`.
- It takes a mount that is there only while that mount is read-write.
- It takes either one only while no user but root can change their files, as with a share mounted
  with `uid=0,gid=0,dmode=0700,fmode=0600`. This rules out the mount a desktop makes for its user,
  since such a user could swap a file for a symlink while root writes.
- A mount of partition 1, or the share at `p1_path`, serves a writer only while it is mounted
  nowhere else, as mounts of one filesystem share their files. VirtualBox's automount of the share
  is such a second mount.
- The writer gives up a mount of its own that another one joined meanwhile, or whose root shows
  another owner than root.

A read-write mount of its own is never forced. It never removes the hibernation file and never
clears the log Windows left. `ntfs3` replays that log on any read-write mount and has no option
to refuse.

So the writer waits until `ntfs-3g.probe --readwrite` finds partition 1 not hibernated, not kept
in Windows' cache for Fast Startup, and not unclean. Then it takes `ntfs3` alone. `ntfs3` refuses
a volume marked dirty, as Windows marks one it wants to check. `ntfs-3g` would mount that one
read-write all the same.

The writer checks that the mount is read-write. A read-write mount that root made itself took the
volume as it was, so the writer takes it as it is. A dry run mounts read-only and does not probe.

### Deploying

Without `--write-fat`, every mode exports a FAT partition 1's files. `auto` says so as info;
`direct` and `path` warn.

In a VM, Windows may have partition 1 mounted on the host. So the guest never writes partition 1
itself but for `--write-fat`. There, `deploy = auto` and `direct` export, and only `path` writes,
through the host's share. Natively, `auto` and `direct` write directly.

`auto`, natively, and `direct` fall back to an export, saying why, when they get no root they may
write. This happens, for example:

- when their own read-write mount finds partition 1 hibernated, unclean or marked dirty;
- when the kernel has no `ntfs3`.

`path` falls back when `p1_path` does not serve. `export` always exports. A `p1_path` that serves
is written as it is.

What a plan reads from partition 1 to build the new files comes only from a root no user but root
can change. It comes from `p1_path` only while the share is mounted nowhere else; otherwise it
reads partition 1 itself. This holds for an export too. While a desktop has partition 1 mounted
for its user, there is no such root. The tool then asks you to unmount it there and run again.

### The safe writer

The safe writer replaces one file at a time. For each file it takes these steps, in order:

1. It checks the file. It exits 75 when the file changed since the plan read it, or exists where
   the plan found none, as a run that plans anew can then succeed. It refuses with exit 3 when a
   symlink lies on its way, or a user other than root could change a directory on its path.
2. It copies the file to `NAME.ku-<UTC stamp>.bak` beside it. It keeps that backup and the newest
   others, `backups_keep` in all. So a clock that went back never costs the backup a restore
   needs.
3. It writes the new bytes, CRLF line endings and all, to a synced temporary file. It puts that in
   the file's place without ever renaming over it. The file moves aside to a free name,
   `.NAME.ku-<UTC stamp>.old`, and the temporary file moves into the name then free. The reason:
   `ntfs3` unlinks a file that a rename replaces before it renames, so an error after that loses
   the file.
4. It syncs the filesystem and reads the file back from the stick, past the pages the write left
   in memory.
5. It removes the file it moved aside.

`ntfs3` answers a file small enough for NTFS to keep inside its MFT record, some hundreds of
bytes, from memory all the same. For such a file the read-back checks the write but not the
stick. The writer follows no symlink, and removes its temporary file on every path.

When a step fails or the run is cut short:

- When the temporary file cannot be written or put in place, it exits 4, with the file unchanged
  or moved back.
- When the read-back fails, it puts the old file back and exits 4, saying whether that worked.
- A run cut short between moving the file aside and renaming the new one into place moves it back
  as it exits.
- A run cut short later, before the read-back ended, leaves the new file in place. It says that
  the old one waits beside it under its aside name.
- When moving it back fails, the message names the backup to copy by hand. The old file waits
  beside it under its aside name.

Given several files, it runs the checks of every file before it writes the first. So a check that
fails, with 75 or 3 as above, stops it before anything is written. A backup name taken within the
same second shows only when its file's turn comes. A later failure, a file that changed meanwhile
included, exits 4 and names the files it wrote.

`migrate` reads what it builds on with `ku_deploy_read`, which follows no symlink either. A
symlink on partition 1 could lead root to a file such as the LUKS key. `migrate` records in the
tripwire's baseline just the files it wrote, with `ku_baseline_update`.

### The export

The export writes the files to `output_dir`, with `SHA256SUMS` and `DEPLOY.txt`. `output_dir`
must have mode 0700 and be owned by root; otherwise the export is refused with 78.

`DEPLOY.txt` says to copy the files to `BOOT:\multibootusb\grub\` from Windows, and to run
`sudo /usr/local/bin/kernel-updater check`. The `deployed` item of that check then compares the
stick with the export.

The export first removes the files of the earlier export that the new one lacks. So none is left
for Windows to copy, and `output_dir` holds the latest export only.

## The hooks

`install.sh` installs four kernel hooks and apt-guard. `linux-run-hooks` runs the kernel hooks
from the maintainer scripts of a kernel package. The hooks are armed while `boot_fs_uuid` is set.
Until then they run the same checks but only warn. So the tool never blocks apt on a system it was
not set up for.

A configuration file they cannot use stops them with 78 all the same, as it stops every command
that reads it. Such a file is, for example, one with a bad line or value, or one root does not
own. While armed:

| Hook | Runs | Refuses |
|---|---|---|
| `/etc/kernel/preinst.d/00-kernel-updater` | Before a kernel package is unpacked | The install while `/boot` is not mounted or another filesystem is. A new kernel ends not installed. An upgrade or reinstall leaves the installed one as it was |
| `/etc/kernel/prerm.d/00-kernel-updater` | Before a kernel package is removed | The removal in the same case. The package stays installed |
| `/etc/kernel/postinst.d/00-kernel-updater` | When a kernel package is configured, before linux-base copies the kernel to `/boot` and initramfs-tools builds its initrd there | The configure in the same case. The package stays half-configured |
| `/etc/kernel/postinst.d/kernel-updater` | After initramfs-tools has built the initrd | A kernel whose `/boot/vmlinuz-VERSION` is missing or empty. A kernel whose initrd is missing, unreadable, or lacks its modules, `cryptsetup`, the cryptroot configuration or the key files of the `/etc/crypttab` entries that the initramfs unlocks, as the `initrd` item of `check` counts them. With `link_in_boot = yes`, a kernel whose links in `/boot` are absolute or dangle. The package stays half-configured, and the hook exits 2. With `verify_action = warn` the hook only warns |
| apt-guard, run through `/etc/apt/apt.conf.d/50kernel-updater` | Before dpkg, with the actions APT is about to take | An apt run that installs, removes or configures certain packages while `/boot` is not the filesystem `boot_fs_uuid` names. These are a versioned `linux-image`, `linux-binary`, `linux-modules` or `linux-base` package, but not their `-dbg` and `-dbgsym` packages, and `linux-base`, `initramfs-tools`, `initramfs-tools-core` or `initramfs-tools-bin`. Also an apt run that unpacks or configures `grub-pc` while `grub-pc/install_devices` names a device, or while `debconf-show` cannot read grub-pc's answers. A refused run changes nothing |

apt-guard covers the split kernel packages. Their `linux-binary` part can be unpacked before the
`linux-image` preinst runs the hooks. apt-guard also covers runs that only remove kernels.

- `cryptsetup`, `dkms` and the other GRUB packages pass.
- Any run without the packages above passes at once.
- While `apt-guard` is missing or not executable, the APT configuration lets every run through.

The kernel hooks back apt-guard up for `dpkg -i` and `dpkg --configure -a`. They let everything
through while `/usr/local/bin/kernel-updater` is missing. They run only from a `linux-image`
package's scripts. So a `dpkg -i` of a `linux-binary` package alone runs no guard: for Kali's
kernels from 6.19 to 7.1, that package holds `/boot/vmlinuz-VERSION`. Install kernels with apt.

A kernel's own postinst moves the links before any hook runs. So a configure refused while
`/boot` is not mounted can still leave links under the mount point; `check` reports them as
`boot-shadowed`. A configure refused while another filesystem is mounted there moves the links on
that filesystem.

A refusal says why and what to do, and exits 3 for a guard hook or apt-guard. The
[README](../README.md#what-can-go-wrong) lists what to do. The hooks take no lock and need no
terminal.

## The installer

`install.sh` copies the tool from its own folder to:

- `/usr/local/lib/kernel-updater`, `/usr/local/share/kernel-updater` and
  `/usr/local/bin/kernel-updater`;
- the kernel hooks to `/etc/kernel/{preinst,prerm,postinst}.d`;
- last, apt-guard's configuration to `/etc/apt/apt.conf.d/50kernel-updater`.

It lists every file with its SHA-256 in `/var/lib/kernel-updater/install.manifest`. On an update
it:

- replaces what changed, and removes the files the new release no longer has;
- puts back a file whose owner or mode changed;
- warns about each folder the files go in that a user other than root can change.

Before it changes a file, the manifest lists both its old and its new contents. So a run cut short
can be run again, or undone with `--uninstall`.

| Option | Does |
|---|---|
| `--dry-run`, `-n` | Prints what would change |
| `--list`, `-l` | Prints each file it installs with its target and mode, without root |
| `--uninstall` | Removes every file the manifest lists, the APT configuration first |

`--uninstall` leaves alone `/etc/kernel-updater.conf`, `migrate`'s backups in
`/var/backups/kernel-updater`, and what `/var/lib/kernel-updater` holds besides the manifest. That
is the baseline and `cleanup`'s quarantine, whose module trees stay whole.

| Exit | When |
|---|---|
| 3 | Before changing anything, a file in its way was not installed by it or has changed since. Move that file away and run it again |
| 3 | A line of the manifest is damaged; nothing is changed |
| 66 | Its folder lacks a file |
| 75 | Another run holds the tool's lock |
| 77 | Not run as root |
