# Testing kernel-updater

This page is for contributors. It says what the test suites run and cover;
[CONTRIBUTING.md, Checks](https://github.com/Ochsyp/kernel-updater/blob/main/CONTRIBUTING.md#checks)
says which checks to run before a pull request.

## Test seams

The tests point the tool at files and tools of their own through these variables. The tool takes
them from the environment only with `KU_TEST=1`, which the tests set. So a stray `KU_ROOT` never
reaches the hooks. The scripts in `tools/linux` have no seam: they refuse root, so
`tests/fat/linux.bats` puts a stub `id` first on `PATH`.

| Variable | Stands in for |
|---|---|
| `KU_ROOT` | the root of the filesystem: a fixture tree |
| `KU_TTY` | the terminal the tool asks on: a file |
| `KU_LOCKFILE` | the tool's lock file |
| `KU_P1_DIR` | partition 1's root: a directory, so nothing is found or mounted |
| `KU_P1_DISK` | the stick: a disk image whose MBR boot code and first partition's boot sector the baseline hashes |
| `KU_P1_FSTYPES` | the types a read-only mount tries |
| `KU_P1_PROBE` | the command that checks partition 1 before a read-write mount |
| `KU_AWK` | the awk the lint tests run `lint.awk` under; a seam too, since `check` lints `kali.cfg` as root |

## What the suites cover

Each test's name says what it checks, as a sentence: `grep -h '@test' tests/migrate.bats` lists
those of one suite. The suites in `tests/` run with stub tools and need no root:

- `disk.bats`, `deploy.bats`, `baseline.bats`:
  - runs the partition-1 code, with stub `lsblk`, `blkid`, `findmnt`, `mount`, `stat`,
    `ntfs-3g.probe` and `systemd-detect-virt`;
  - covers:
    - finding the stick and telling it apart;
    - mounts and the probe's verdicts;
    - `p1_path`;
    - the deploy modes in and out of a VM;
    - the safe writer, its backups, failures and restores;
    - the reader, the export, and the baseline with a disk image.
- `menu.bats`:
  - runs migrate's reading and writing of GRUB menus. The fixtures are stored LF, and the tests make
    the CRLF copies MultiBootUSB writes;
  - covers:
    - `menu.awk`'s scan of the Kali submenu;
    - the kernel parameters;
    - `kali.cfg` rendered for `tests/fixtures/grub/migrate-before.cfg`, which must equal
      `kali.expected.cfg`;
    - the new `grub.cfg`, which must equal `migrate-after.cfg`, CRLF kept;
    - the byte guard;
    - finalize's removal of the legacy entries.
- `migrate.bats`:
  - runs every stage and `--rollback` on a `KU_ROOT` tree and a partition-1 tree with stub tools.
    Its `linux-update-symlinks` chooses the links as linux-base 4.17 does;
  - covers:
    - each stage's preconditions, refusals, writes and exports;
    - changes while a stage asks;
    - the baseline entries each write keeps;
    - byte-exact rollbacks and their refusals;
    - how backups are named and cleared;
    - the exit codes.
- `cleanup.bats`:
  - runs `cleanup` on a `KU_ROOT` tree of a migrated system with stub tools. Its `apt-get` answers
    the simulations and logs every call;
  - covers:
    - the checks before the plan;
    - what each purge takes, keeps and only lists;
    - the one purge with its exact options;
    - failures and signals;
    - each reason that keeps a module tree;
    - the quarantine and its expiry;
    - the plan's records.
- `grub-lint.bats`, `common.bats`:
  - runs `lint`, and the lock;
  - covers:
    - `grub-script-check` on the example configs and on a syntax error for `lint`;
    - the lint fixture under both `mawk` and `gawk`;
    - one test takes a real `flock`.
- `docs.bats`: each command line in `docs/commands.md` is the command's own usage line, and the
  exit codes the sections of `lint` and `check` name are those their usage names.
- `contrib.bats`:
  - runs `contrib/initramfs/overlayroot-rw` with stub `mount`, `umount` and `mkdir`, and a mounts
    file in place of `/proc/mounts`;
  - covers:
    - a root it leaves alone;
    - a read-only overlay remounted read-write;
    - `/dev` mounted anew;
    - a failed step that leaves the root read-only.
- `tools.bats`:
  - runs the Windows scripts in `tools/windows`, the steps around `migrate --write-fat` that
    docs/migration.md lists, under `pwsh` with a stub `Get-Volume`;
  - covers:
    - each refuses, changing nothing, when BOOT is not there, is there twice, is not FAT or holds no
      MultiBootUSB menu;
    - each works on a BOOT without a drive letter, and touches no letter.
- `linux-tools.bats`:
  - runs the Linux scripts in `tools/linux` with stub `lsblk`, `findmnt`, `udisksctl` and
    `pgrep`, and a folder that stands for BOOT;
  - covers:
    - each refusal that
      [migration.md, The scripts on a Linux PC](migration.md#the-scripts-on-a-linux-pc) names,
      those of root and of an NTFS BOOT among them;
    - an argument to a script that takes none, a usage error;
    - a root among several mounts of the stick, also from an lsblk without `MOUNTPOINTS`;
    - each mounts only a BOOT that is not mounted, the two that write only after a `yes`, and
      unmounts only what it mounted;
    - the copy of the menu, the export and the restored menu, each of the right stick;
    - a file that changed after the question;
    - a file that reads back different, and a failed flush, each of which stops the run before
      the next file;
    - a run after a failed flush, which reads the stick past the PC's cache and flushes BOOT
      before it reports success;
    - a `grub.cfg` whose sum cannot be read once the copies were checked;
    - Ctrl-C during a copy, which leaves nothing unfinished, and during the unmount;
    - a stick swapped in under the same name, during the question or during the writes.

## Suites that change the system

These three run real tools:

- `tests/container`, with `KU_CONTAINER=1` inside a container:
  - runs:
    - dummy kernel packages built with equivs, whose maintainer scripts call
      `linux-update-symlinks` and run the hooks as real kernels do;
    - a tmpfs, or an ext4 image with a synthetic UUID, on `/boot`;
    - real `dpkg`, `apt-get` and `linux-run-hooks`;
    - stubs only for `uname` and `lsinitramfs`;
  - covers:
    - `check` on real installs, holds and removals;
    - the hooks of a kernel-updater installed with `install.sh`;
    - the system stage with the real `linux-update-symlinks`, and the real `grub-script-check` on
      what the menu stage writes;
    - real purges by `cleanup`, and a real `fcntl` lock on dpkg's frontend lock.
- `tests/ntfs`, with `KU_NTFS=1`:
  - runs a synthetic stick in a loop file, made with `sfdisk`:
    - an MBR with the disk signature `5ca1ab1e`;
    - partition 1 made with `mkntfs` and given the serial `5CA1AB1E00000001` with `ntfslabel`;
    - partition 2 with ext4, mounted as `/boot` under their `KU_ROOT`;
  - covers:
    - finding and telling apart partition 1;
    - `ntfs3` and `ntfs-3g` mounts, and volumes marked hibernated or dirty;
    - the safe writer on NTFS;
    - a baseline that catches one changed byte;
    - the menu stage end to end with `/boot` on a device-mapper device, and its rollback.
- `tests/fat`, with `KU_FAT=1`:
  - runs the same kind of stick with a FAT partition 1, as MultiBootUSB makes it. It is made FAT32
    with `mkfs.vfat` and the serial `5CA1-AB1E`. `syslinux`, installed in `multibootusb`, writes
    its boot sector;
  - covers:
    - the read-only `vfat` mount;
    - every deploy mode exporting;
    - the tripwire and the "not cleanly unmounted" flag;
    - `--write-fat` under a stub VMware, each check before it, and a copy of partition 1 after every
      step the writer syncs passing `fsck.vfat -n`, FAT16 too;
    - the scripts in `tools/linux` with the real `lsblk` and `findmnt` and a `udisksctl` that
      mounts with `mount`: the copies land whole and leave the volume clean.

With its variable set, the container suite fails anywhere but in a container, and the NTFS suite
when not run as root. Without the variable, each skips, and
`bats tests/` leaves the subdirectories out. To run the container suite:

```bash
docker build --tag kernel-updater-kali ci/kali
docker run --rm --privileged --volume "$PWD:/src:ro" kernel-updater-kali
```

Run the NTFS suite only on a machine you can spare. The NTFS and FAT suites run as root:

```bash
sudo env "PATH=$PATH" KU_NTFS=1 bats --tap tests/ntfs
sudo env "PATH=$PATH" KU_FAT=1 bats --tap tests/fat
```

The image of `ci/system` comes from
`ci/kali/Dockerfile`, pinned by digest and updated by Dependabot. For the NTFS suite `ci/system`
installs `ntfs-3g` and `dmsetup` and loads `ntfs3`; for the FAT suite it installs `dosfstools`,
`syslinux`, `mtools` and `dmsetup`.
