# Contributing

Only released versions of kernel-updater should reach a stick. [README.md](README.md) says what
the tool does, and [SECURITY.md](SECURITY.md) who maintains it and what it trusts.

<!-- standard:begin workflow -->
## Workflow

Every change reaches `main` through a pull request that the maintainer reviews and merges. This
holds for the maintainer too.

1. Branch from an up-to-date `main`: `phase/<n>-<slug>` for a phase of the plan, or `fix/`,
   `feat/`, `docs/` or `chore/` plus a short slug.
2. Write commit messages and the pull request title as Conventional Commits (`feat:`, `fix:`,
   `docs:`, `chore:`, `ci:`, `test:`, `refactor:`).
3. Add a line under `## [Unreleased]` in `CHANGELOG.md`. Three kinds of pull request add none
   there:

   | Pull request | Where its change is listed |
   |---|---|
   | a release, `chore/release-X.Y.Z` | it moves the lines into the new version |
   | the fix of a draft release, `fix/release-X.Y.Z-<slug>` | its line goes into that version's section |
   | a Dependabot update | the next release pull request sums it up |

4. Run the checks in Checks below, and fix what they find.
5. Push the branch and open a pull request against `main`. Before every `gh pr create` and
   `gh pr edit`, run `.github/standard/bin/pr-text` on the title and the body. It refuses
   denylist terms and rule pack hits, and never prints them.
6. Start the next phase only after the pull request is merged.

One pull request holds one phase or one change.

The maintainer works on this repository only on a machine with the maintainer's git
configuration, never in a hosted environment such as a codespace or a cloud workspace. Guard rails
below says what that configuration does, and what any other clone of this repository needs, such
as one made from a local path.

An outside contributor's pull request is reviewed in the browser and through CI. Hooks run from
the checked-out tree with the maintainer's credentials, even during a fetch, so:

- never check out a fork's pull request branch in a clone with the hooks on;
- clone a fork only with `git clone <fork URL>` or `gh repo clone <fork> <folder> --no-upstream`,
  into a scratch folder, and never add a remote for this repository there.
<!-- standard:end workflow -->

<!-- standard:begin guard-rails -->
## Guard rails

GitHub's ruleset on `main` blocks direct pushes, force pushes and its deletion, and the merge
of a pull request whose `all-passed` or `scan` check failed.

The hooks in `.githooks/` guard every commit and push. They refuse:

- **`pre-commit`**, and `pre-merge-commit` for a merge:
  - a commit while `main` or `master` is checked out;
  - a changed copy of the standard, or a staged file above `MAX_BLOB_KB`;
  - staged content, path names, author or committer that hold a denylist term or a rule pack hit.
- **`commit-msg`:** such a term or hit in the message.
- **`pre-push`:**
  - a push to `main` or `master`;
  - every tag push except a `v*` tag under `RELEASE_KIND=legacy`;
  - a branch or tag name with a term or hit;
  - a term or hit in what the pushed commits bring in, which covers rebase, cherry-pick and `am`
    too;
  - a line that the branch adds to `CHANGELOG.md` in a form CI would refuse. A branch without its
    line still goes through, and CI asks for it;
  - under `DOC_CHECK=fail`, a `doc-check` finding that the pushed branch brings;
  - what this repository's own `ci/pre-push` refuses, where there is one.

Two sources say what is private:

- **The denylists** hold names that must never be committed. They never leave the maintainer's
  machine.
- **The rule packs** in `.githooks/rules/` hold patterns: private addresses, local host names,
  MAC addresses, home paths and e-mail addresses. Disk and VM identifiers count where the config
  turns on their packs.

A refusal names the file, the line and the kind of finding, never the value.

The maintainer's git configuration turns the hooks on and loads the denylists for every clone of
this repository's GitHub URL. In any other clone of this repository, such as one made from a
local path, the hooks are off. Turn them on once, right after cloning:

```sh
git config core.hooksPath .githooks
```

Without the maintainer's configuration they may find no denylist; then they say so and run only
the rule packs. Never use `--no-verify`.
<!-- standard:end guard-rails -->

<!-- standard:begin standard -->
## The repository standard

Some files here are copies from repo-standard, the standard that these repositories share:

- the files that `.github/standard/MANIFEST` lists;
- each block between `standard:begin` and `standard:end` markers, such as this one.

Never edit them here. A change to them takes this way:

```mermaid
flowchart LR
  A["Change merged<br>in repo-standard"] --> B["Release vX.Y.Z<br>published"]
  B --> C["Sync: a pull request<br>from chore/standard-X.Y.Z"]
  C --> D["CI checks the copies<br>against the MANIFEST"]
  D --> E["Maintainer reviews<br>and merges"]
```

1. The change is merged in repo-standard, which publishes it in a release `vX.Y.Z`.
2. The maintainer makes a branch `chore/standard-X.Y.Z` from an up-to-date `main`. A sync writes
   that release's copies and blocks into it, for one pull request.
3. CI fails when a copy or block differs from the MANIFEST, or changes on a branch other than
   `chore/standard-*`.
4. The maintainer reviews and merges the pull request.

Some changes need a branch of their own kind:

| A pull request that | comes from |
|---|---|
| switches `VISIBILITY` or `SEAL`, or moves off `RELEASE_KIND=legacy` | a `chore/standard-*` branch, since it changes blocks or copies |
| loosens a check by rule 10 in `.github/standard/README.md`, such as a switch to `RELEASE_KIND=legacy` | a `chore/privacy-*` branch, in a pull request of its own |

When a private repository goes public, it does so in this order:

1. A pull request sets `VISIBILITY=public`, and a sync writes the public block texts into it.
2. The maintainer switches the repository to public on GitHub, and turns on the security settings
   and the ruleset that those texts promise.
3. A new commit on that branch reruns its checks. A rerun from the Actions page keeps the old
   private flag.
4. That pull request merges before anything else. Until it does, `main` says private while GitHub
   says public, and both CI on `main` and the maintainer's audit fail.
<!-- standard:end standard -->

## Checks

The tests use [bats-core](https://github.com/bats-core/bats-core) 1.13.0 or later, with stub
commands. Run them from the repository root, in Git Bash or on Linux. Before a pull request:

- `bats tests/` runs the suites that need no root and no Kali. Where a tool is missing, as
  `grub-script-check`, `flock`, `mawk` or `pwsh` on Windows, its tests skip locally; in CI none may
  skip.
- ShellCheck reports nothing for any shell file: `tests/static.bats` runs it with `-x`, and skips
  while `shellcheck` is not on PATH.
- `sh .githooks/privacy-scan --tracked`, the repository standard's scan that the hooks and CI run,
  passes, with the `base` and `disk` packs the config selects; `tests/repo.bats` runs it too. It
  also refuses any term in a denylist, such as the untracked `.git/info/privacy-denylist`. The
  `base` pack lets GitHub's no-reply e-mail addresses through, and the `disk` pack refuses disk,
  partition and filesystem identifiers outside the synthetic range of [Test data](#test-data).
- `bats .github/standard/tests/` runs the standard's own suites, one file at a time in Git Bash
  on Windows.

CI's `ci` workflow, the repository standard's, runs on every pull request, every push to `main`
and once a week. It adds two stages of this repository's own:
- `ci/test` runs `bats tests/` with the standard's pinned bats and ShellCheck, and with
  `grub-common` (for `grub-script-check`), `mawk` and `gawk` installed;
- `ci/system` runs the container suite in `tests/container` on a Kali rolling image built from
  `ci/kali`, and, with the pinned bats, `tests/ntfs` and `tests/fat` as root on a synthetic stick in
  a loop file.

Both fail on any failed or skipped test. Neither can prove a boot of a real stick: after a
change to the menu or the hooks, boot the stick's Kali natively and in the VM.

### What the suites cover

- The tests point the tool at a fixture tree, a terminal file and a lock file of their own,
  through `KU_ROOT`, `KU_TTY` and `KU_LOCKFILE`. The tool takes those from the environment only
  with `KU_TEST=1`, which the tests set. So a stray `KU_ROOT` never reaches the hooks. The same
  holds for the partition-1 seams:
  - `KU_P1_DIR`, a directory that stands in for partition 1's root, so nothing is found or
    mounted;
  - `KU_P1_DISK`, a disk image whose MBR boot code and first partition's boot sector the
    baseline hashes;
  - `KU_P1_FSTYPES`, the types a read-only mount tries;
  - `KU_P1_PROBE`, the command that checks partition 1 before a read-write mount.
- `disk.bats`, `deploy.bats` and `baseline.bats` run the partition-1 code with stub `lsblk`,
  `blkid`, `findmnt`, `mount`, `stat`, `ntfs-3g.probe` and `systemd-detect-virt`. They cover:
  - the stick found as `sda` or `sdb` through a crypt mapping;
  - the identity check;
  - the mount order and options, and the probe's verdicts;
  - mounts that other users can change or that share the partition with another;
  - `p1_path` mounted, empty, missing or another stick's;
  - the deploy modes in and out of a VM and with `--dry-run`, their fallbacks and the root they
    leave for a plan's reads;
  - the safe writer's refusals, backups (a clock that went back included), failures and
    restores;
  - several files checked before the first is written;
  - the reader, the export, and the baseline with a disk image.
- `menu.bats` runs migrate's reading and writing of GRUB menus. The fixtures are stored LF, and
  the tests make the CRLF copies MultiBootUSB writes. It covers:
  - `menu.awk`'s scan of the Kali submenu, with braces in quotes and comments, options before
    titles, nested entries, CRLF and LF, none, two and a marked one;
  - the kernel parameters taken from the legacy entries and each rewrite, and those a plan
    hides;
  - `kali.cfg` rendered for `tests/fixtures/grub/migrate-before.cfg`, which must equal
    `kali.expected.cfg`;
  - the new `grub.cfg`, which must equal `migrate-after.cfg`, CRLF kept, also with far more
    after the submenu than a pipe holds;
  - the byte guard;
  - finalize's removal of the legacy entries.
- `migrate.bats` runs every stage and `--rollback` on a `KU_ROOT` tree and a partition-1 tree
  with stub tools. Its `linux-update-symlinks` chooses the links as linux-base 4.17 does. It
  covers:
  - detect's appends and refusals;
  - the system stage's preconditions, a lone bootable kernel beside another image, the order of
    its `linux-update-symlinks` calls, its edit of `kernel-img.conf` and a write of it that
    fails, the links left in `/`, grub-pc's question, results that fail its check, links kept
    on another kernel that boots and a kernel install while it asks;
  - menu and finalize written and exported, their refusals, a `grub.cfg` that changes while
    menu asks, the stick's own GRUB lists, the parameters a plan hides, the initrds `live`
    needs, `kali.cfg` written anew, the export a write makes stale, the baseline finalize leaves
    to `baseline`, and the baseline entries every write keeps for files changed outside the
    tool;
  - byte-exact rollbacks, written and exported, and their refusals: a backup that does not
    match its `MANIFEST`, a menu whose kernels are gone, and a stick that still sources
    `kali.cfg`; and the changes to `grub.cfg` a rollback drops;
  - backups named in the order of the runs, removed while unfinished and passed over without a
    `MANIFEST`;
  - the exit codes.
- `cleanup.bats` runs `cleanup` on a `KU_ROOT` tree of a migrated system with stub tools. Its
  `apt-get` answers the simulations and logs every call. It covers:
  - the checks before the plan, a migration that is not finished, apt's and dpkg's locks as
    `/proc/locks` under `KU_ROOT` shows them, the releases it keeps and a pending reboot;
  - what each purge takes, keeps and only lists: the purge of the config files removed kernels
    left, and the purge of the old kernels apt's autoremove names;
  - kernels marked manual, the one purge with its exact options, a simulation that differs from
    the plan, changes while the question waits, a purge that fails or that a signal cuts short,
    and the check after it;
  - each reason that keeps a module tree, and an owner each of `dpkg-query -S`'s four patterns
    finds alone;
  - an empty tree removed with `rmdir` and another moved into the quarantine, a kill before the
    move, trees that are only listed, and merged and separate modules directories;
  - the quarantine's `seen`, expiry and its order, `quarantine_days`, a clock that is behind and
    the entries that are only listed;
  - the dry run, the question, the records `--porcelain` prints, and the tools' environment.
- `KU_AWK`, the awk the lint tests run `lint.awk` under, is also taken only with `KU_TEST=1`,
  since `check` lints `kali.cfg` as root.
- `grub-script-check` checks the example configs and a syntax error for `lint`, the lint fixture
  runs under both `mawk` and `gawk`, and one test takes a real `flock`.
- `tests/container` holds tests that change the system they run on: they build dummy kernel
  packages with equivs whose maintainer scripts call `linux-update-symlinks` as real kernels
  do, install, hold and remove them, mount a tmpfs on `/boot`, and run `check` with stubs only
  for `uname` and `lsinitramfs`. `hooks.bats` installs kernel-updater with `install.sh` and
  drives its hooks through real `dpkg`, `apt-get` and `linux-run-hooks` runs, with dummy
  kernels whose maintainer scripts run the hooks as real ones do and an ext4 image with a
  synthetic UUID loop-mounted on `/boot`. `migrate.bats` runs migrate's system stage with the
  real `linux-update-symlinks`, then has kernel installs and removals move the links without
  the tool, rolls the stage back, and has the real `grub-script-check` take the files the menu
  stage writes. `cleanup.bats` purges dummy kernels with the real `apt-get` and `dpkg`: one
  removed with its config files left, and the old kernel apt's autoremove names once the dummies
  are marked auto, in one run, while the kernel `vmlinuz.old` points at stays when apt keeps
  another; it purges nothing while a reboot is pending, refuses a purge that would take along a
  package that depends on an old kernel's headers, removes the empty module tree a kernel
  install the `/boot` guard refused leaves, quarantines a tree once a `dkms` stub lists no
  modules for it, expires a back-dated quarantine entry, and finds a real `fcntl` lock on dpkg's
  frontend lock in `/proc/locks`. They run only with `KU_CONTAINER=1` inside a
  container, fail with it set anywhere else, and skip without it; `bats tests/` leaves the
  subdirectory out. The image of `ci/system` comes from `ci/kali/Dockerfile`, pinned by digest
  and updated by Dependabot. To run them locally:

  ```bash
  docker build --tag kernel-updater-kali ci/kali
  docker run --rm --privileged --volume "$PWD:/src:ro" kernel-updater-kali
  ```
- `tests/ntfs` holds tests that write real NTFS. They build a synthetic stick in a loop file
  with `sfdisk`: an MBR with the disk signature `5ca1ab1e`, partition 1 made with `mkntfs`
  and given the serial `5CA1AB1E00000001` with `ntfslabel`, and partition 2 with ext4, which
  they mount as `/boot` under their `KU_ROOT`. On it they find partition 1 from `/boot` and
  check its identity, mount it with `ntfs3` and with `ntfs-3g`, see `ntfs-3g.probe` keep a
  volume marked hibernated, and `ntfs3` one marked dirty, from a read-write mount, write a
  CRLF `grub.cfg` with the safe writer, see a failed rename put it back as it was and a failed
  read-back restore it, see a read-only mount send `direct` to export and a mount a
  user owns serve no writer, and
  record a baseline that catches one changed byte of a file and of the MBR boot code. Their
  `migrate.bats` runs the menu stage end to end, `/boot` on a device-mapper device over
  partition 2 as the stick's unlocked `/boot` is, lints `kali.cfg` with the stick's own GRUB
  lists, and writes `kali.cfg` and the new `grub.cfg` to NTFS, CRLF kept, then has
  `--rollback` put `grub.cfg` back byte for byte. They run only with `KU_NTFS=1`, fail with it when
  not run as root, and skip without it. CI's `ci/system` stage installs `ntfs-3g` and `dmsetup`,
  loads `ntfs3` and runs them with `sudo env "PATH=$PATH" KU_NTFS=1 bats --tap tests/ntfs`. Run them
  only on a machine you can spare, as root.
- `tests/contrib.bats` runs `contrib/initramfs/overlayroot-rw` with stub `mount`, `umount` and
  `mkdir` and a mounts file in place of `/proc/mounts`: it leaves a root that is no overlay or
  is read-write alone, remounts a read-only overlay's layers read-write while it moves only the
  top mounts, mounts `/dev` anew when it will not move, leaves the root read-only when a step
  fails, and goes on, saying so, when it cannot edit the fstab or mount `/dev` anew.
- `tests/tools.bats` runs the Windows scripts in `tools/windows`, the steps around
  `migrate --write-fat` that docs/migration.md lists, under `pwsh` with a stub `Get-Volume`:
  each refuses, changing nothing, when BOOT is not there, is there twice, is not FAT or holds
  no MultiBootUSB menu, works on a BOOT without a drive letter, and touches no letter.
- `tests/fat` holds the same kind of tests for a FAT partition 1, as MultiBootUSB makes it:
  partition 1 made FAT32 with `mkfs.vfat` and the serial `5CA1-AB1E`, and `syslinux` installed
  in `multibootusb`, which writes its boot sector. On it they find partition 1 from `/boot` and
  check its identity, mount it read-only with `vfat` as root's alone, read names stored in
  capitals, see a mount a user owns serve no plan, see every deploy mode export instead of
  writing, and see the tripwire pass a real "not cleanly unmounted" flag but catch any other
  changed byte of the boot sector. Their `migrate.bats` runs `detect` on the stick and the menu
  stage, which leaves its files in `output_dir` and partition 1 byte for byte as it was, and,
  with `--write-fat` under a stub VMware, writes the menu and rolls it back. Their
  `write.bats` sees each check before a FAT write refuse with partition 1 byte for byte as it
  was, the writer read back through a new mount, a failed rename and a failed read-back put
  back, FAT16 too, and a copy of partition 1 after every step the writer syncs, as a power loss
  would leave it, pass `fsck.vfat -n` with the old or the new `grub.cfg`, or none only between
  the move aside and the rename. They
  run only with `KU_FAT=1`, as root; `ci/system` installs `dosfstools`, `syslinux`, `mtools`
  and `dmsetup` and runs them with `sudo env "PATH=$PATH" KU_FAT=1 bats --tap tests/fat`.

## Test data

Never commit a real `grub.cfg`, `blkid` output or any identifier read from a real disk.
`.gitignore` excludes a `grub.cfg` in the repository root, and any `*.real.cfg` and `*.bak`
copies.
Examples and fixtures use made-up identifiers built from `5ca1ab1e` (`5CA1-AB1E` for FAT
serials, `5ca1ab` for LVM UUIDs), which the `disk` pack lets through, and by-id names with
`Synthetic`. A value that looks private only as a whole, as an ISO 9660 date that has the shape
of a MAC address, is built from fragments at run time. A value with no recognisable shape, such
as a disk signature, can go in the clone's untracked `.git/info/privacy-denylist`, so that the
hooks refuse it too. The config sets one exemption and no accepted finding: the ISO 9660 date of
`tests/grub-lint.bats`. Old versions of that test hold it whole, from before it was built from
fragments, and the weekly scan of the whole history reads them. It is a date, not an address.

<!-- standard:begin releasing -->
## Releasing

GitHub Actions builds each release, and only the maintainer publishes it, in the browser.

```mermaid
flowchart TD
  A["release-prepare: pull request<br>chore/release-X.Y.Z"] --> B["Maintainer reviews<br>and squash-merges it"]
  B --> C["release workflow: checks, build,<br>draft release vX.Y.Z"]
  C --> D{"Is the draft right?"}
  D -->|no| E["Fix pull request<br>fix/release-X.Y.Z-slug, rerun"]
  E --> C
  D -->|yes| F["Maintainer publishes it;<br>GitHub creates the tag"]
  F --> G["verify job checks<br>the published release"]
```

1. `.github/standard/bin/release-prepare` writes the release pull request `chore/release-X.Y.Z`:
   `VERSION`, the `VERSION_COPY` files, and the `CHANGELOG.md` section with its links. Its body
   names the dependency updates since the last release. CI checks the version, the date and the
   links.

   For a zip, tar or stack release, the dry run of the `release` workflow builds it twice and
   compares the builds. It runs on every pull request that touches the release files:
   `VERSION`, `.gitattributes`, the config, the `release` and `image` workflows, and
   `.github/standard/bin/release-*` or `ci/release-*`.
2. The maintainer reviews and squash-merges it. The push to `main` that changes `VERSION` runs
   the `release` workflow on that commit:
   - the checks of `ci`;
   - the build;
   - an attestation, in a public repository;
   - a draft release `vX.Y.Z` of that commit.
3. The maintainer checks the draft: notes, assets, target commit, image digest. For a zip, tar or
   stack release, `gh release download` puts the draft's assets into a folder `DIR`. Then
   `.github/standard/bin/release-build --compare DIR`, run at the target commit, compares them
   with a local build, file by file. Then the maintainer clicks **Publish release**, and GitHub
   creates the tag and the immutable release. The `verify` job then checks the published release,
   and the maintainer looks for it to pass.
4. To fix a draft, merge a pull request from `fix/release-X.Y.Z-<slug>`; its `CHANGELOG.md` line
   goes into `## [X.Y.Z]`. Then run the `release` workflow on `main` (Actions, release, Run
   workflow). Merge nothing else until the draft is published: CI says so on every pull request
   while a release waits.
5. Never delete a published release. Tick **Set as a pre-release** on a bad one instead, so that
   clients and updaters ignore it, and ship X.Y.Z+1. For a container image, the tick also moves
   `latest` back.

No one creates a release tag by hand, and no script or automation publishes a release, or edits
or deletes a published one.
<!-- standard:end releasing -->

## Release contract

A release `vX.Y.Z` holds:
- `kernel-updater-X.Y.Z.tar.gz`: the tree at the tag in the folder `kernel-updater-X.Y.Z/`, with
  the release manifest `kernel-updater-release.json` added. It leaves out what `.gitattributes`
  keeps out of archives: `.github/`, `.githooks/`, `ci/`, `tests/`, `CONTRIBUTING.md` and the
  editor and git settings;
- `kernel-updater-release.json` as an asset of its own, byte for byte the archive's;
- `SHA256SUMS`, with the SHA-256 of both;
- GitHub's attestation that the `release` workflow built them.

`ci/release-check` runs on every build, the dry run of each pull request included. The archive
must hold every file that `install.sh --list` names in the checkout, byte for byte, and no
other such file, with `install.sh` stored executable. `VERSION`, `share/kernel-updater/VERSION`
and the manifest must name the release's version.

A release is installed on the stick's Kali by hand, as the README's Installing says: `curl`
fetches the archive and `SHA256SUMS` from the release page, `sha256sum --check` checks the
archive, and `install.sh` from the unpacked folder installs it under `/usr/local`. No step needs
a key, a token or a login, and releases are not sealed.
