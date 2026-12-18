# cleanup in detail

This page says exactly what `kernel-updater cleanup` checks, keeps, purges and moves. To use it,
see [runbook.md](runbook.md#routine-use); for what to do when it refuses, see
[runbook.md](runbook.md#when-cleanup-refuses).

- [What it purges, in short](#what-it-purges-in-short)
- [Before the plan](#before-the-plan): what must be true before it may run.
- [What it keeps](#what-it-keeps) and [what it purges](#what-it-purges).
- [The purge](#the-purge), and what a failed purge exits with.
- [Module trees](#module-trees), [the quarantine](#the-quarantine) and [expiry](#expiry).
- [The plan](#the-plan), and [a step that stops partway](#a-step-that-stops-partway).

## What it purges, in short

```text
kernel-updater cleanup [--no-rc] [--no-autoremove] [--no-modules] [-n] [-y] [--porcelain]
```

`cleanup` purges what old kernels leave behind, in one `apt-get purge` run after one question.
It purges:

- the config files of kernel packages that were removed but not purged;
- the old kernels apt's autoremove names.

Then it removes or moves aside the module trees no package owns, and deletes the quarantined
trees that expired. Purged packages cannot be rolled back, so read the plan with `-n` first.

It refuses until `migrate --stage finalize` is done. Until then the legacy entries, and a
rollback of the menu stage, boot kernels by their versions.

- `--no-rc` leaves the config files of removed kernels alone.
- `--no-autoremove` leaves the old kernels apt's autoremove names alone.
- `--no-modules` leaves the module trees and the quarantine alone.
- `-n` prints the plan and changes nothing, not even a quarantine entry's `seen`.
- `-y` answers the question.

## Before the plan

Besides root and the tool's lock, which the README's [Use it](../README.md#use-it) asks of every
command that changes the system, it first checks that it may run:

- `boot_fs_uuid` and `boot_luks_uuid` must be set (3 otherwise, naming
  `migrate --stage detect`).
- `/boot` must be mounted with a LUKS header that can be read (66). It must be the filesystem
  and container they name (78).
- `apt-get`, `apt-mark` and `dpkg-query` must be installed (3). A `dpkg-query` that fails before
  anything changed refuses with 3 too.
- Neither apt nor dpkg may hold its lock (75). The message names the process by its PID and
  command. It finds the process in `/proc/locks`, since apt and dpkg lock with `fcntl`, which
  `flock` cannot test.
- `/etc/kernel-img.conf` must have linux-base keep the links in `/boot`, relative and reaching
  the kernels' files (3, naming `migrate --stage system`).
- Check's `kernels` item must pass (3). So no kernel package is stuck between states, and the
  running kernel is installed.
- No interrupted dpkg run may wait for `dpkg --configure -a` (3).
- Check's `kali-menu` item must be `ok`. cleanup checks it before the question and again after
  it. It reads partition 1 read-only, and only where no user but root can change the files. It
  exits:
  - 3 while the item is not `ok`, naming an export that waits to be copied;
  - 3 also while an export, for example from a rollback in a VM, waits to bring back entries
    that boot kernels by version;
  - 66 when partition 1 cannot be found or read in that way, for example while a desktop has
    it mounted for its user;
  - 78 on another stick, or on one the configuration does not name.

## What it keeps

It keeps the running kernel's release, and the releases the four links in `/boot` point at. No
package named for them is purged, and no module tree of theirs is touched, whatever apt says.

Of what apt's autoremove names, it also keeps a package that shares its version with an installed
package of those releases. The headers the kernels of one ABI share are an example.

While a reboot is pending, as check's `reboot-pending` item warns, for example after a kernel
install, it purges nothing and says to reboot first. The module trees and the quarantine are
still looked after.

## What it purges

From the kernel packages removed with their config files left (`rc` in `dpkg -l`), it purges the
images, binaries, modules, bases and headers of releases it does not keep. It skips:

- held ones;
- those of kept releases;
- those whose release is still installed through another package, for example when
  `linux-image-V-unsigned` replaced `linux-image-V`.

Debug builds, and the headers and build tools an ABI's kernels share, are only listed.

From what apt's autoremove names, as its simulation of `apt-get autoremove --purge` shows, it purges
the versioned kernel packages of releases it does not keep, shared headers and build tools included.
It skips held ones, and ones dpkg does not list as installed. Debug builds and anything else,
metapackages included, are only listed. apt never names an old kernel marked manual; the runbook's
[Old kernels marked manual](runbook.md#old-kernels-marked-manual) says what to do.

## The purge

**Only the planned set.** cleanup first simulates the purge with the same options. It goes on only
if apt would remove exactly the planned packages, and install or configure nothing. Otherwise it
refuses with 3 and names what apt would also remove, or would not. Examples are a metapackage, or a DKMS package that
depends on an old kernel's headers.

After the question it plans and simulates again. It also checks anew the locks, dpkg's status,
apt's auto marks and the links. When any of them changed, for example because apt ran meanwhile,
it exits 75 and changes nothing.

The purge runs as `apt-get -y -q -o DPkg::Lock::Timeout=0 -o APT::Get::AutomaticRemove=false
-o APT::Get::AutomaticRemove::Kernels=false purge PACKAGE...`, with apt's output on stderr.

- The tools cleanup runs inherit no `DPKG_ROOT`, `DPKG_ADMINDIR`, `DPKG_FORCE`, `APT_CONFIG`,
  `DPKG_FRONTEND_LOCKED` or `SOURCE_DATE_EPOCH`.
- It runs no `apt-get autoremove`, force option, `dkms remove`, `update-initramfs` or
  `update-grub` of its own.
- The purged packages' own scripts run as in any apt run.

**A purge that fails** exits:

- 4 once dpkg began to change its database, naming `dpkg --configure -a` and
  `sudo /usr/local/bin/kernel-updater check`;
- 75 while apt or dpkg holds its lock;
- 3 otherwise, for example when apt-guard refused it.

A purge that a signal cuts short, as Ctrl-C or a closed terminal does, exits 128+N. It then
says "the purge was cut short after dpkg began to change its database: run 'dpkg --configure
-a', then 'sudo /usr/local/bin/kernel-updater check'", or that nothing was purged.

After the purge, check's `boot-links` and `kernels` items must pass. Otherwise it exits 4 and
leaves the module trees alone.

## Module trees

This covers a tree in `/usr/lib/modules`, and in `/lib/modules` when `/usr` is not merged, that
belongs to no installed kernel. Such a tree stays while any of these holds, and the plan says why:

- `dpkg-query -S` finds a package that owns it or files in it, under either path;
- dpkg lists a package named for its release in any state but not installed;
- its release is kept;
- `/boot` holds a file of that release;
- the tree holds `.fresh-install`;
- `dkms status` lists modules for it. The plan then names the `dkms remove` command.

Any other tree is removed with `rmdir` when it is empty, and otherwise moved into the quarantine.
When this run purges a release's packages, that release's module tree waits for the next run.

Right before it removes or moves a tree, cleanup checks the locks and each reason again. When one
holds by then, it leaves the tree, with a warning, and the run exits 0.

## The quarantine

A tree moves to `/var/lib/kernel-updater/quarantine/RELEASE.STAMP/tree` in one rename with
`mv --no-copy -T`. `STAMP` is the UTC time as `YYYYmmddTHHMMSSZ`.

Beside the tree lies an `origin` file, written first. It names the path the tree came from, the
release, the stamp, why it moved, the SHA-256 of dpkg's status file and the tool's version.

The quarantine and each entry are directories of root's with mode 0700. When a symlink leads to
the quarantine, or it is not such a directory, every tree is only listed and the whole quarantine
is skipped (`skip`, "expire nothing").

A tree is also only listed, so that no tree is ever copied, when any of these holds:

- it lies on another filesystem than the quarantine;
- `mv` is older than coreutils 9.2, the first with `--no-copy`;
- a user other than root can change the directory that holds the quarantine.

To restore a tree, see [runbook.md](runbook.md#restore-or-delete-a-quarantined-tree).

## Expiry

The first run that finds an entry and goes ahead writes its own time into a `seen` file there.
Going ahead means after a yes, or with nothing to ask about. A dry run or a declined run writes
none.

A run deletes an entry, after the question, once more than `quarantine_days` whole days, 30 by
default, have passed since the newer of the entry's stamp and its `seen`. It deletes, in this
order and skipping a part it lacks:

1. the tree, with `rm -r --one-file-system`;
2. `origin` and `seen`;
3. the entry, with `rmdir`.

So no entry expires in the run that made it, or in the first run that finds it. None expires
while the clock reads earlier than any entry was made or seen, and the run warns about that.
The plan shows each entry's age.

An entry of another name, kind, owner or filesystem, or one that holds anything else, is only
listed (`list`). `quarantine_days = 0` keeps every entry. Expiry is the only step that deletes a
module tree.

## The plan

The plan goes to stderr before the question, whatever the verbosity. It shows the releases kept,
then each package, module tree and quarantine entry with what happens to it and why, then `sync`.
[runbook.md, What the plan says](runbook.md#what-the-plan-says) explains each line.

With `--porcelain` its records also go to stdout as `STEP<TAB>ACTION<TAB>OBJECT<TAB>DETAIL` lines:

- `STEP` is `protect`, `rc`, `autoremove`, `modules` or `expire`;
- `ACTION` is `keep`, `purge`, `list`, `skip`, `rmdir`, `quarantine` or `delete`.

The records go to stdout only once the run ends with 0. So a run that fails, is declined or is cut
short leaves stdout empty.

## A step that stops partway

A step that stops partway, as when a module tree or quarantine entry cannot be removed, moved or
deleted, exits 4 and says what is done and what is left. A re-check that keeps a planned quarantine
entry only warns, and the run exits 0.

`sync` runs before the last line, which says what the run did. It also runs on any other exit once
the run began to change the system. Messages and records name packages, releases and paths.
