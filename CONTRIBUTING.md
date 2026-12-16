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
- `sh .githooks/privacy-scan --tracked` passes. It is the repository standard's scan that the
  hooks and CI run, with the `base` and `disk` packs the config selects; `tests/repo.bats` runs it
  too.
  - It also refuses any term in a denylist, such as the untracked `.git/info/privacy-denylist`.
  - The `base` pack lets GitHub's no-reply e-mail addresses through.
  - The `disk` pack refuses disk, partition and filesystem identifiers outside the synthetic
    range of [Test data](#test-data).
- `bats .github/standard/tests/` runs the standard's own suites, one file at a time in Git Bash
  on Windows.

CI's `ci` workflow, the repository standard's, runs on every pull request, every push to `main`
and once a week. It adds two stages of this repository's own:

| Stage | Runs |
|---|---|
| `ci/test` | `bats tests/` with the standard's pinned bats and ShellCheck, and with `grub-common` (for `grub-script-check`), `mawk` and `gawk` installed |
| `ci/system` | the container suite in `tests/container` on a Kali rolling image built from `ci/kali`; with the pinned bats, `tests/ntfs` and `tests/fat` as root on a synthetic stick in a loop file |

Both fail on any failed or skipped test. Neither can prove a boot of a real stick: after a
change to the menu or the hooks, boot the stick's Kali natively and in the VM.

### Test seams

The tests point the tool at files and tools of their own through these variables. The tool takes
them from the environment only with `KU_TEST=1`, which the tests set. So a stray `KU_ROOT` never
reaches the hooks.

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

### What the suites cover

Each test's name says what it checks, as a sentence: `grep -h '@test' tests/migrate.bats` lists
those of one suite. The suites in `tests/` run with stub tools and need no root:

| Suite | Runs | Covers |
|---|---|---|
| `disk.bats`, `deploy.bats`, `baseline.bats` | the partition-1 code, with stub `lsblk`, `blkid`, `findmnt`, `mount`, `stat`, `ntfs-3g.probe` and `systemd-detect-virt` | finding the stick and telling it apart; mounts and the probe's verdicts; `p1_path`; the deploy modes in and out of a VM; the safe writer, its backups, failures and restores; the reader, the export, and the baseline with a disk image |
| `menu.bats` | migrate's reading and writing of GRUB menus. The fixtures are stored LF, and the tests make the CRLF copies MultiBootUSB writes | `menu.awk`'s scan of the Kali submenu; the kernel parameters; `kali.cfg` rendered for `tests/fixtures/grub/migrate-before.cfg`, which must equal `kali.expected.cfg`; the new `grub.cfg`, which must equal `migrate-after.cfg`, CRLF kept; the byte guard; finalize's removal of the legacy entries |
| `migrate.bats` | every stage and `--rollback` on a `KU_ROOT` tree and a partition-1 tree with stub tools. Its `linux-update-symlinks` chooses the links as linux-base 4.17 does | each stage's preconditions, refusals, writes and exports; changes while a stage asks; the baseline entries each write keeps; byte-exact rollbacks and their refusals; how backups are named and cleared; the exit codes |
| `cleanup.bats` | `cleanup` on a `KU_ROOT` tree of a migrated system with stub tools. Its `apt-get` answers the simulations and logs every call | the checks before the plan; what each purge takes, keeps and only lists; the one purge with its exact options; failures and signals; each reason that keeps a module tree; the quarantine and its expiry; the plan's records |
| `grub-lint.bats`, `common.bats` | `lint`, and the lock | `grub-script-check` on the example configs and on a syntax error for `lint`; the lint fixture under both `mawk` and `gawk`; one test takes a real `flock` |
| `contrib.bats` | `contrib/initramfs/overlayroot-rw` with stub `mount`, `umount` and `mkdir`, and a mounts file in place of `/proc/mounts` | a root it leaves alone; a read-only overlay remounted read-write; `/dev` mounted anew; a failed step that leaves the root read-only |
| `tools.bats` | the Windows scripts in `tools/windows`, the steps around `migrate --write-fat` that docs/migration.md lists, under `pwsh` with a stub `Get-Volume` | each refuses, changing nothing, when BOOT is not there, is there twice, is not FAT or holds no MultiBootUSB menu; each works on a BOOT without a drive letter, and touches no letter |

### Suites that change the system

These three run real tools, so each runs only when its variable is set:

| Suite | Runs | Covers |
|---|---|---|
| `tests/container`, with `KU_CONTAINER=1` inside a container | dummy kernel packages built with equivs, whose maintainer scripts call `linux-update-symlinks` and run the hooks as real kernels do; a tmpfs, or an ext4 image with a synthetic UUID, on `/boot`; real `dpkg`, `apt-get` and `linux-run-hooks`; stubs only for `uname` and `lsinitramfs` | `check` on real installs, holds and removals; the hooks of a kernel-updater installed with `install.sh`; the system stage with the real `linux-update-symlinks`, and the real `grub-script-check` on what the menu stage writes; real purges by `cleanup`, and a real `fcntl` lock on dpkg's frontend lock |
| `tests/ntfs`, with `KU_NTFS=1`, as root | a synthetic stick in a loop file, made with `sfdisk`: an MBR with the disk signature `5ca1ab1e`; partition 1 made with `mkntfs` and given the serial `5CA1AB1E00000001` with `ntfslabel`; partition 2 with ext4, mounted as `/boot` under their `KU_ROOT` | finding and telling apart partition 1; `ntfs3` and `ntfs-3g` mounts, and volumes marked hibernated or dirty; the safe writer on NTFS; a baseline that catches one changed byte; the menu stage end to end with `/boot` on a device-mapper device, and its rollback |
| `tests/fat`, with `KU_FAT=1`, as root | the same kind of stick with a FAT partition 1, as MultiBootUSB makes it: made FAT32 with `mkfs.vfat` and the serial `5CA1-AB1E`, with `syslinux` installed in `multibootusb`, which writes its boot sector | the read-only `vfat` mount; every deploy mode exporting; the tripwire and the "not cleanly unmounted" flag; `--write-fat` under a stub VMware, each check before it, and a copy of partition 1 after every step the writer syncs passing `fsck.vfat -n`, FAT16 too |

With its variable set, the container suite fails anywhere but in a container, and the NTFS suite
when not run as root; the FAT suite runs as root. Without the variable, each skips, and
`bats tests/` leaves the subdirectories out. To run them:

```bash
docker build --tag kernel-updater-kali ci/kali
docker run --rm --privileged --volume "$PWD:/src:ro" kernel-updater-kali
sudo env "PATH=$PATH" KU_NTFS=1 bats --tap tests/ntfs
sudo env "PATH=$PATH" KU_FAT=1 bats --tap tests/fat
```

Run the NTFS suite only on a machine you can spare. The image of `ci/system` comes from
`ci/kali/Dockerfile`, pinned by digest and updated by Dependabot. For the NTFS suite `ci/system`
installs `ntfs-3g` and `dmsetup` and loads `ntfs3`; for the FAT suite it installs `dosfstools`,
`syslinux`, `mtools` and `dmsetup`.

## Test data

Never commit a real `grub.cfg`, `blkid` output or any identifier read from a real disk.
`.gitignore` excludes a `grub.cfg` in the repository root, and any `*.real.cfg` and `*.bak`
copies.

- Examples and fixtures use made-up identifiers built from `5ca1ab1e`: `5CA1-AB1E` for FAT
  serials and `5ca1ab` for LVM UUIDs. The `disk` pack lets them through. By-id names use
  `Synthetic`.
- `examples/grub.cfg` is a synthetic MultiBootUSB config with versioned Kali entries of the kind
  `migrate` replaces. Every identifier in it starts with `5ca1ab1e`. Keep real configs out.
- A value that looks private only as a whole, as an ISO 9660 date that has the shape of a MAC
  address, is built from fragments at run time.
- A value with no recognisable shape, such as a disk signature, can go in the clone's untracked
  `.git/info/privacy-denylist`, so that the hooks refuse it too.

The config sets one exemption and no accepted finding: the ISO 9660 date of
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

A release is installed on the stick's Kali by hand, as the README's
[Get it](README.md#get-it) says. Releases are not sealed.
