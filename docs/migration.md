# Migrating the stick's Kali entries

<!-- doc-check: runbook -->

This is the walkthrough for the one-time switch that `kernel-updater migrate` makes:

- from Kali entries that name a kernel version, which every kernel update breaks;
- to entries that boot the links linux-base keeps in `/boot`.

Afterwards kernel-updater only watches, as the README's
[How it works](../README.md#how-it-works) says.

Do the steps in order, and do not skip a test. Each stage builds on the one before.

Always name a `--stage`: a bare `migrate` runs detect, system and menu in turn, past the tests of
steps 5 and 7.

- Where this page shows `<boot_luks_uuid>` and the like, read the value in
  `/etc/kernel-updater.conf`; no message prints it.
- `BOOT:\` stands for the root of the stick's BOOT volume in Windows, with or without a drive
  letter.
- A Linux PC is any Linux but Kali on the stick. Its steps use the scripts in `tools/linux`, as
  [The scripts on a Linux PC](#the-scripts-on-a-linux-pc) says.

## Map

The [README](../README.md#migrate-once) shows the same steps as a diagram.

| Step | Where | Done when |
|---|---|---|
| [1. Back up the menu](#1-back-up-the-menu) | Windows or a Linux PC | a copy of the stick's `multibootusb/grub` is in a safe place |
| [2. Leave the stick clean](#2-leave-the-stick-clean) | Windows or a Linux PC | Fast Startup is off in Windows, and the stick is ejected |
| [3. Install](#3-install-kernel-updater) | Kali | `sha256sum` printed `OK` and `install.sh` ended |
| [4. Detect](#4-detect-the-identity) | Kali | `/etc/kernel-updater.conf` holds the values |
| [5. Check](#5-check-the-system) | Kali | no item fails but `grub-pc`; `boot-identity`, `boot-luks` and `boot-ext` are `ok` |
| [6. Links](#6-configure-the-kernel-links) | Kali | the system stage ended with exit 0 |
| [7. Test the links](#7-test-both-pairs-of-links-at-the-grub-prompt) | GRUB prompt, natively and in the VM | each `linux` and `initrd` returned without a message |
| [8. New menu](#8-write-the-new-menu) | Kali, natively; or the VM, with `--write-fat` on FAT or [`deploy = path`](commands.md#configuration) on NTFS; or Windows or a Linux PC for an export | `kali.cfg` and the new `grub.cfg` are on the stick |
| [9. Boot](#9-boot-the-new-entries) | natively and in the VM | each new entry boots |
| [10. Finalize](#10-remove-the-legacy-entries) | as in step 8 | the legacy entries are gone from the stick |
| [11. Baseline](#11-record-the-baseline) | Kali | `check` shows no failed item |

Progress, to tick off as you go:

- [ ] 1. Back up the menu
- [ ] 2. Leave the stick clean
- [ ] 3. Install
- [ ] 4. Detect
- [ ] 5. Check
- [ ] 6. Links
- [ ] 7. Test the links, natively and in the VM
- [ ] 8. New menu
- [ ] 9. Boot the new entries, natively and in the VM
- [ ] 10. Finalize
- [ ] 11. Baseline

## 1. Back up the menu

Copy the folder `multibootusb/grub` from the stick's BOOT to a safe place:

- in Windows, copy `BOOT:\multibootusb\grub`;
- on a Linux PC, run `./tools/linux/stick-copy-menu.sh` in the unpacked release, as the next
  section says.

The folder holds `grub.cfg`, the menu MultiBootUSB boots, which the menu stage changes.
kernel-updater keeps backups of its own, but this copy works even when Kali does not boot.

### The scripts on a Linux PC

The scripts in `tools/linux` need `udisks2`, which a desktop has. Run them as your own user:
they refuse to run as root or with `sudo`.

To get them, download and check the release as the README's [Get it](../README.md#get-it)
shows, with `v` set the same way. Then unpack it; it needs no install:

```bash
tar -xzf "kernel-updater-$v.tar.gz"
cd "kernel-updater-$v"
```

Each script finds the stick by its partition labelled `BOOT` on a USB disk. When BOOT is not
mounted, it mounts it through udisks, unmounts it at the end, and prints the line that powers the
stick off. A BOOT mounted already, as by a file manager, stays mounted, and you eject it there.
The two that write ask first, and mount BOOT only after your `yes`.

Each script refuses with a plain sentence, and changes nothing, when BOOT:

- is not there, or is there twice;
- is not FAT or NTFS;
- holds no `multibootusb/grub/grub.cfg`, or has a link at or under `multibootusb/grub`;
- is on the stick this Linux runs from, as Kali on the stick does. A data partition of the stick
  that the desktop mounted does not count.

They also refuse while a VM runs on the PC, VirtualBox, VMware or QEMU, since it may run Kali from
the stick. Shut it down first.

`stick-copy-export.sh` and `stick-restore-menu.sh` write only a FAT BOOT. On an NTFS BOOT they
refuse. Then copy an export in Windows, or run its menu or finalize stage again in Kali booted
natively, which writes an NTFS BOOT itself. Put a menu back in Windows, with step E.

They read each file on the stick past the PC's cache, and write only those that differ, each
under a temporary name. A file read back from the stick must have the sum its source had before
the question. Only then do they rename it into place and wait until the stick holds it. An unplug
leaves each file whole, old or new.

Before they report success, they flush BOOT once more. When a write fails, they stop and say so:
then do not boot the stick, and run the script again.

The scripts:

- `stick-copy-menu.sh`: step 1. It mounts BOOT read-only and copies `multibootusb/grub` to a
  dated `stick-grub-*` folder in `~/.local/share/kernel-updater/stick-grub`, which gets that
  name only once it matches the stick. A `.stick` file beside the copy names the stick. It
  prints the SHA-256 of `grub.cfg` on the stick and in the copy. Its last line is
  `The copy matches the stick.`
- `stick-copy-export.sh DIR`: copies an export onto the stick, as
  [Copying an export to the stick](#copying-an-export-to-the-stick) shows.
- `stick-restore-menu.sh`: puts back the newest copy that `stick-copy-menu.sh` made of this
  stick, and at the end checks every file of the copy on the stick. A copy of another stick is
  never put back. A copy that names no stick, as when lsblk could not say which stick it was, is
  taken only when no copy of this stick is there, with a warning. Its last line is
  `The stick's grub.cfg is the saved one again.`

## 2. Leave the stick clean

In Windows:

- Turn Fast Startup off (Control Panel, Power Options, "Choose what the power buttons do").
- Eject the stick before you boot from it natively. Before a boot in the VM, leave it plugged
  in: VMware takes BOOT from Windows then.

On a Linux PC, there is no Fast Startup. Eject BOOT, or power the stick off with the line the
scripts print, before you unplug it. Before a boot in a VM on that PC, unmount BOOT there too:
the VM and the PC must not use it at once.

The scripts on a Linux PC do not check whether BOOT was left unclean, as by an unplug without
eject. Linux may then mount it read-only, and the scripts that write say so. Repair it before
they write: let Windows check the stick, or run `sudo fsck.vfat -a` on the unmounted BOOT
partition, which `lsblk -o NAME,LABEL,TRAN` names. A write-protect switch on the stick must be
off.

A mount that kernel-updater makes itself never writes a volume that Windows hibernated, kept in
its cache or left unclean. It exports the files instead, and says why. A share at `p1_path`, or a
read-write mount that root made, is written as it is.

With `--write-fat`, a FAT volume left unclean makes the run refuse (exit 3) instead. Then
nothing is written or exported. [internals.md, Partition 1](internals.md#partition-1) has the
rules.

## 3. Install kernel-updater

Already installed? Go to step 4.

In Kali, in a new empty folder, download, check and install the newest release, as the README's
[Get it](../README.md#get-it) shows. Stop when a check fails.

The unpacked folder `kernel-updater-X.Y.Z` also holds the example config, `contrib` and the
Windows and Linux scripts this guide uses.

## 4. Detect the identity

Unlock and mount `/boot`, as the runbook's [Before anything](runbook.md#before-anything) shows.
Then run:

```bash
sudo /usr/local/bin/kernel-updater migrate --stage detect
```

The stage appends these values to `/etc/kernel-updater.conf`:

- the UUIDs of `/boot` and of its LUKS container;
- the stick's PTUUID and the serial of its partition 1;
- the `root=` device of the running kernel;
- `grub_floor`, from the version of the stick's GRUB.

Setting `boot_fs_uuid` arms the hooks.

When the file already sets one of these keys to another value, the stage stops with exit 78
and names the key. Correct or remove that line. Until then, a wrong `boot_fs_uuid` or
`boot_luks_uuid` stops `cleanup` and the system and menu stages with 78, and fails check's
`boot-identity`. A wrong `boot_fs_uuid` also makes the hooks and apt-guard refuse kernel changes.
A wrong `disk_ptuuid` or `p1_fs_uuid` fails check's `p1-identity`.

Read the values in the file. If you like, compare them with `sudo lsblk -o
NAME,LABEL,PTUUID,UUID` and `cat /proc/cmdline`.

## 5. Check the system

```bash
sudo /usr/local/bin/kernel-updater check
```

No item should fail but `grub-pc`, which the system stage settles. Some items warn or skip for
now:

- Until the system stage, `kernel-img` warns and the items about the links in `/boot` skip.
- `tripwire` warns while no baseline is stored.
- `kali-menu` skips until the menu stage, and warns until the finalize stage.

`boot-menu` names the hypervisor, and whether the stick's menu booted the running kernel.

`boot-identity`, `boot-luks` and `boot-ext` must be `ok`. They say whether `/boot` is the one
the configuration names, and whether the stick's GRUB unlocks and reads it. When one is not, stop
here and settle what it names: the stick's GRUB would not boot the new entries.

## 6. Configure the kernel links

See the plan first, then run the stage:

```bash
sudo /usr/local/bin/kernel-updater migrate --stage system -n
sudo /usr/local/bin/kernel-updater migrate --stage system
```

The stage points the links in `/boot` at the newest and the previous kernel, and has linux-base
keep them there from now on. [commands.md, The stages](commands.md#the-stages) says how, and when
it refuses.

A second question offers to empty grub-pc's install devices, for the reason the runbook's
[When apt-guard refuses a grub-pc upgrade](runbook.md#when-apt-guard-refuses-a-grub-pc-upgrade)
gives. Answer yes unless you know better. The old answer is kept nowhere, since it names devices.

The stage refuses when only one installed kernel would boot and `/boot` also holds the image of
another, such as an older kernel whose initrd lacks the key files. Then rebuild that kernel's
initrd as the runbook's [Rebuild one kernel's initrd](runbook.md#rebuild-one-kernels-initrd)
says, or remove the kernel, first.

## 7. Test both pairs of links at the GRUB prompt

GRUB must follow the new links on `/boot` before the menu relies on them.

First write down `boot_luks_uuid`, `boot_fs_uuid` and `root_device` from
`/etc/kernel-updater.conf`. The file sits on the encrypted root, which the GRUB prompt cannot read.

Boot the stick natively. In MultiBootUSB's menu, press `c` for the GRUB prompt. Then type these
lines, with those values (the LUKS UUID without its dashes):

```text
cryptomount -u <boot_luks_uuid without dashes>
search --no-floppy --fs-uuid --set=root <boot_fs_uuid>
linux /vmlinuz root=<root_device>
initrd /initrd.img
linux /vmlinuz.old root=<root_device>
initrd /initrd.img.old
```

- `cryptomount` asks for the passphrase of `/boot`.
- Each `linux` and `initrd` must return to the prompt without a message.
- `file not found` or `invalid symlink` means GRUB cannot follow that link.

A plain `ls` proves nothing. It lists the link names even when a link is absolute or dangles.
Only `linux` and `initrd` read through the link, as the menu will.

Press Esc to return to the menu, and boot Kali the old way.

Do the same in the VM that boots the stick, since its GRUB reaches the stick through another
path.

When either test fails, run `sudo /usr/local/bin/kernel-updater migrate --rollback` and stop
here.

## 8. Write the new menu

To get the live and forensic entries too, set them up first, as
[Live and forensic mode](#live-and-forensic-mode) says. Where to run this step:

- on an NTFS partition 1, natively, or in the VM with
  [`deploy = path`](commands.md#configuration), as below;
- on a FAT partition 1, in the VM under VMware with `--write-fat`, as
  [Writing a FAT partition 1 from the VM](#writing-a-fat-partition-1-from-the-vm) shows;
- otherwise as below; the stage then exports the files.

```bash
sudo /usr/local/bin/kernel-updater migrate --stage menu -n
sudo /usr/local/bin/kernel-updater migrate --stage menu
```

The stage writes `multibootusb/grub/kali.cfg`. Its entries boot `/vmlinuz` and `/initrd.img`,
and for the previous kernel `/vmlinuz.old` and `/initrd.img.old`. In `grub.cfg` it replaces the
Kali submenu with a block that loads `kali.cfg`. The old submenu stays behind that block as
"... (legacy entries)", a fallback until the finalize stage.
[commands.md, The stages](commands.md#the-stages) says what it checks before it writes.

The plan lists:

- the entries, with their kernel parameters;
- each change against the old entries, such as a `cryptdevice=` that goes;
- the old entries that are not carried over.

[commands.md, migrate](commands.md#migrate) says how the plan shows a parameter that may name a
device.

`menu_variants` and `previous_variants` choose the entries. To change them later, edit them and
run the menu stage again while the legacy entries remain. After the finalize stage, roll
finalize back first.

The plan may say that `grub.cfg` differs from the baseline of check's tripwire. Then something
changed it since, such as MultiBootUSB adding an ISO from Windows. Look at `grub.cfg` on the
stick before you answer, since what changed outside the Kali submenu stays. `tripwire` then
reports that change until step 11 records it.

Unless it writes FAT with `--write-fat`, the stage may export the files to `output_dir`, as
[internals.md, Partition 1](internals.md#partition-1) says when. Copy an export to the stick as
[Copying an export to the stick](#copying-an-export-to-the-stick) shows. Until step 11, check's
`tripwire` fails for the two files when a baseline is stored.

### Copying an export to the stick

`output_dir` lies on Kali's encrypted root, which neither Windows nor a Linux PC can read. Carry
the exported folder on something both Kali and that PC can read:

- a second USB stick, natively or in the VM;
- under VMware, a shared folder of the VM.

For a Linux PC, the second stick must be FAT or exFAT, as most are, so that your user can read
the copy.

Never mount the stick's BOOT in Kali for it.

`output_dir` is root's alone, so the copy needs `sudo`. With the default `output_dir`, and `DEST`
the mount point of the second stick or of the shared folder, in Kali:

`kernel-updater-export` must not exist in `DEST` yet. Into an existing one, `cp -r` would put the
export in a subfolder, and the old export would pass the check. So the first line stops the
copy while the folder exists; delete the old one first.

```bash
sudo test ! -e "DEST/kernel-updater-export" &&
  sudo cp -r /root/kernel-updater/out "DEST/kernel-updater-export" &&
  cd "DEST/kernel-updater-export" && sha256sum -c SHA256SUMS
```

`sha256sum` must print `OK` for each file.

In Windows, copy only the files that the folder's `DEPLOY.txt` lists, in its order, into
`BOOT:\multibootusb\grub\`.

On a Linux PC, when BOOT is FAT, run this in the unpacked release of
[The scripts on a Linux PC](#the-scripts-on-a-linux-pc), with the carried folder in place of
`DEST/kernel-updater-export`:

```bash
./tools/linux/stick-copy-export.sh "DEST/kernel-updater-export"
```

It checks the folder against its `SHA256SUMS`, lists the files and asks. Once you type `yes`, it
writes those that differ, in the order `DEPLOY.txt` gives. It worked when it prints
`The stick holds the export.`

Then run `sudo /usr/local/bin/kernel-updater check` in Kali: its `deployed` item is `ok` once
the stick holds the files `SHA256SUMS` lists.

The files name the stick's encryption container and partitions. Once `deployed` is `ok`, delete
the carried folder from the second stick or the shared folder.

### Writing a FAT partition 1 from the VM

`--write-fat` lets one run write a FAT partition 1, and only when all of these hold:

- `deploy` is `auto` or `direct`;
- nothing has partition 1 mounted;
- the VM runs under VMware;
- the stick's menu booted the running kernel;
- the volume was left clean.

The steps below are for VMware on Windows. On a Linux PC, `--write-fat` is not tested: leave it
out there, and copy the export from the Linux PC instead.

Windows must not use the volume meanwhile, as
[internals.md, Writing FAT](internals.md#writing-fat) explains. VMware sees to that itself.
When the VM starts, VMware locks and dismounts every Windows volume on the part of the stick it
gives the VM, BOOT among them. It holds them until the VM is off.

Do not take BOOT offline in Windows yourself, as with `mountvol X: /p`. VMware can then not lock
it, and Windows refuses the VM's writes to it ("The device is not ready").

Do steps A to D for each run that writes: the menu stage, finalize, and a rollback should you
need one. BOOT may have a drive letter in Windows or not.

`tools/windows` holds steps A, B, D and E as scripts. They find BOOT by its label and, when it has
no letter, reach it through its volume path. None assigns or removes a letter. Each script refuses
with a plain sentence, and changes nothing, when BOOT:

- is not there;
- is there twice;
- is not on USB, or has no letter and is on the disk Windows runs from;
- is not FAT;
- holds no `multibootusb\grub\grub.cfg`.

D asks Windows for administrator rights itself, and shows its result in a window of its own.

To get the scripts onto Windows, download the release there too. In PowerShell, not as
administrator, in a new empty folder, set `$v` to the version you installed in Kali and run:

```powershell
$v = '1.1.2'
curl.exe -fLO "https://github.com/Ochsyp/kernel-updater/releases/download/v$v/kernel-updater-$v.tar.gz"
curl.exe -fLO "https://github.com/Ochsyp/kernel-updater/releases/download/v$v/SHA256SUMS"
$want = ((Select-String -Path SHA256SUMS -Pattern "  kernel-updater-$v.tar.gz$").Line -split '  ')[0]
if ($want -and (Get-FileHash "kernel-updater-$v.tar.gz" -Algorithm SHA256).Hash -eq $want) { tar -xzf "kernel-updater-$v.tar.gz"; Set-Location "kernel-updater-$v" } else { Write-Error 'The archive does not match SHA256SUMS: do not use it' }
```

The last line unpacks the archive only when its SHA-256 matches `SHA256SUMS`. Otherwise it
prints an error and unpacks nothing. `curl.exe` and `tar` come with Windows 10 and 11.

If the archive came through a web browser instead, Windows marks it as downloaded from the
internet, and the scripts unpacked from it may carry the mark too. PowerShell's
`-ExecutionPolicy RemoteSigned` then refuses them with `... is not digitally signed. You cannot
run this script on the current system.` Take the mark off once, in the unpacked folder:

```powershell
Get-ChildItem .\tools\windows\*.ps1 | Unblock-File
```

Run each script from PowerShell in the unpacked release folder, for example:

```powershell
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\tools\windows\stick-a-copy-menu.ps1
```

- `stick-a-copy-menu.ps1`: step A. It copies the menu to a dated `stick-grub-*` folder in
  `%LOCALAPPDATA%\kernel-updater\stick-grub`, and makes that folder when it is missing. It never
  copies to the Desktop. Beside the copy, in a `.stick` file of the same name, it notes which
  stick the copy is of. It prints the copy's path, and the SHA-256 of `grub.cfg` on the stick and
  in the copy. Its last line starts with `The copy matches the stick.`
- `stick-b-check-boot.ps1`: step B. It says whether Windows can open BOOT, and which BOOT it
  means:
  - `BOOT can be opened: yes`, exit status 0;
  - `BOOT can be opened: no`, exit status 3: a program holds BOOT, which must be VMware. This
    answer takes about ten seconds;
  - no BOOT, or any doubt: it says so, with exit status 1, and gives no answer.

  It accepts a `no` only after a `yes` for the same stick within the last day. The `yes` notes
  BOOT's volume in `boot-volume.txt`, beside the copies.
- `stick-d-chkdsk.ps1`: step D, without `/f`. On success it prints a line that starts with
  `chkdsk found no problems`.
- `stick-e-restore-menu.ps1`: E. Once you type `yes`, it copies back the newest `stick-grub-*`
  folder in `%LOCALAPPDATA%\kernel-updater\stick-grub` that is a copy of this stick. It writes
  only the files that differ from the stick's, and checks each one after the copy. A copy of
  another stick is never put back. A copy that an older step A made names no stick: E takes it
  only when no copy of this stick is there, and says so. It prints both SHA-256 sums.

A. In Windows, before you start the VM, keep a copy of the menu, never on the Desktop.

By hand, in PowerShell, take BOOT's path first, and keep this window open for step B:

```powershell
$boot = @(Get-Volume | Where-Object FileSystemLabel -eq 'BOOT').Path; $boot
```

It worked when it prints one line. When it prints none or more than one, stop. Then see that it is
on the stick:

```powershell
Get-Volume | Where-Object FileSystemLabel -eq 'BOOT' | Get-Partition | Get-Disk
Test-Path -LiteralPath $boot
```

The first line must show one disk, your stick. The second must print `True`. Then make the folder
for the copy. This prints the folder:

```powershell
New-Item -ItemType Directory -Force "$env:LOCALAPPDATA\kernel-updater\stick-grub"
```

Then copy the menu into it. This prints nothing:

```powershell
Copy-Item -Recurse -LiteralPath "${boot}multibootusb\grub" -Destination `
    "$env:LOCALAPPDATA\kernel-updater\stick-grub\stick-grub-$(Get-Date -f yyyyMMdd-HHmmss)"
```

It worked when the two commands below print the same hash. The second one takes the newest copy
(a copy keeps the stick file's time, not today's):

```powershell
Get-FileHash -LiteralPath "${boot}multibootusb\grub\grub.cfg"
```

```powershell
Get-ChildItem "$env:LOCALAPPDATA\kernel-updater\stick-grub\stick-grub-*\grub.cfg" |
    Sort-Object FullName | Select-Object -Last 1 | Get-FileHash
```

Then close every Explorer window and program that uses BOOT.

B. Check that VMware holds BOOT while the VM runs. Before the VM starts, in Windows:

```powershell
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\tools\windows\stick-b-check-boot.ps1
```

It must say `BOOT can be opened: yes`. Then start the VM, and run the same
line again. It worked when it says `BOOT can be opened: no`. Explorer then cannot open BOOT either.

By hand, in the window of step A, whose `$boot` gave `True` before the VM started:

```powershell
Test-Path -LiteralPath $boot
```

It worked when it prints `False`. Type the line as it is: without `-LiteralPath`, or on a path
without its last backslash, it can print `False` for a BOOT that Windows still has.

When the script gives no answer, go on only with the line by hand. When it says `yes`, or the line
prints `True`, Windows still has BOOT. Shut the VM down, and close what uses BOOT. If BOOT stays,
plug the stick in again. Then start the VM again.

VMware's own log says the same at each start. The log is `vmware.log`, beside the VM's `.vmx`.
It shows `Successfully locked volume` for each volume VMware took from Windows.

C. In Kali, see the plan first. This writes nothing:

```bash
sudo /usr/local/bin/kernel-updater migrate --stage menu --write-fat -n
```

It worked when it prints the plan and this line:

```text
kernel-updater: info: --write-fat: VMware, the stick's menu booted the running kernel, and partition 1 was unmounted cleanly
```

A line that starts with `kernel-updater: error: refusing to write the FAT partition 1:` says
which check failed and what to do.
`sudo /usr/local/bin/kernel-updater check` shows in its `boot-menu` item which menu booted the
kernel.

Then write:

```bash
sudo /usr/local/bin/kernel-updater migrate --stage menu --write-fat
```

Answer `y` to the plan's question. Then answer `y` to `Write the FAT partition 1 now? In Windows,
step B (stick-b-check-boot.ps1) must say 'BOOT can be opened: no' while this VM runs`, which
`--yes` does not answer. Give that second answer only once step B said `no`, or by hand printed
`False`.

It worked when it prints `kernel-updater: info: wrote multibootusb/grub/kali.cfg` and
`kernel-updater: info: wrote multibootusb/grub/grub.cfg; the old one is kept as ...`, and exits 0, as `echo $?`
shows.

For finalize, the second write, use `--stage finalize`. For a rollback, use
`--rollback --write-fat`.

D. Shut the VM down. BOOT comes back in Windows once VMware lets go of it. Then run the script, or
by hand, in PowerShell as administrator:

```powershell
$boot = @(Get-Volume | Where-Object FileSystemLabel -eq 'BOOT').Path; $boot
chkdsk ($boot.TrimEnd('\'))
```

It worked when it reports that Windows found no problems. Then boot the new entries, step 9.

What can still go wrong, and how to get the old menu back:

- VMware shows "The operation on file ... failed" with Retry, Cancel and Continue while the run
  writes. Windows refused the write, as when BOOT was taken offline before the VM started.
  Choose Cancel, which powers the VM off. When Windows refused every write, as then, nothing
  reached BOOT. Check that with steps A and D: the same SHA-256 as before, and no problems.
  Then start again from A.
- chkdsk reports errors, as when Windows still used BOOT. In the window of step D, run
  `chkdsk ($boot.TrimEnd('\')) /f`, then E.
- The stick stops at a GRUB prompt or shows a menu error, as after a power loss in the few
  milliseconds between the two renames of `grub.cfg`. Run E from Windows.
- The new entries do not boot. Choose "... (legacy entries)", which stay until finalize. Then
  run `sudo /usr/local/bin/kernel-updater migrate --rollback --write-fat` with steps A to D.

E. Put back the menu you kept in step A. In PowerShell, take BOOT's path as in step A, then run
this, with the name of that copy in place of `stick-grub-<stamp>`:

```powershell
Copy-Item "$env:LOCALAPPDATA\kernel-updater\stick-grub\stick-grub-<stamp>\*" `
    -Destination "${boot}multibootusb\grub\" -Recurse -Force
```

It prints nothing. It worked when the stick boots its old menu, and these two print the same
hash:

```powershell
Get-FileHash -LiteralPath "${boot}multibootusb\grub\grub.cfg"
Get-FileHash "$env:LOCALAPPDATA\kernel-updater\stick-grub\stick-grub-<stamp>\grub.cfg"
```

A `kali.cfg` the run wrote may stay beside it. The old `grub.cfg` does not read it.

## 9. Boot the new entries

Boot the stick natively. Under the Kali submenu, choose "Kali GNU/Linux", then "Kali GNU/Linux
(previous kernel)", and the fail-safe ones if you use them. Do the same in the VM.

The legacy entries stay in the menu until the next step, should a new one fail. When one fails,
boot the legacy entries and run `sudo /usr/local/bin/kernel-updater migrate --rollback`, with
`--write-fat` and steps A to D where step 8 used them. Copy its export, if it made one, as
[Rolling back](#rolling-back) says.

## 10. Remove the legacy entries

Only once the new entries booted natively and in the VM, run it where you ran step 8:

```bash
sudo /usr/local/bin/kernel-updater migrate --stage finalize
```

On a FAT partition 1, in the VM, add `--write-fat` and do steps A to D around it. Without it, the
stage exports `grub.cfg`: copy it to the stick as
[step 8](#copying-an-export-to-the-stick) shows.

When it writes partition 1, finalize names each file that differs from a stored baseline, as
[commands.md, The stages](commands.md#the-stages) says. Step 11 looks at them.

## 11. Record the baseline

After an export that you copied, and whenever finalize named files that differ from the
baseline, look at those files. Then record the baseline. The command shows what differs, and
asks first:

```bash
sudo /usr/local/bin/kernel-updater baseline
```

After that, or when finalize wrote `grub.cfg` and named nothing else, run:

```bash
sudo /usr/local/bin/kernel-updater check
```

No item should fail now:

- `kali-menu` and `tripwire` are `ok`.
- `deployed` is `ok` after an export you copied, and skips when `output_dir` holds none.

## Live and forensic mode

`menu_variants` in `/etc/kernel-updater.conf` can add two more entries for the newest kernel:
`menu_variants = default,failsafe,live,forensic`. Both boot through overlayroot. overlayroot
puts a layer in RAM over the root filesystem, so nothing a session changes reaches the disk:

- live, `overlayroot=tmpfs:recurse=0`: the root alone gets the RAM layer;
- forensic, `overlayroot=tmpfs`: every mounted filesystem gets one, and swap stays off.

The package `overlayroot` must be installed and in the initrd. To check, read-only:

```bash
dpkg -l overlayroot | tail -1; sudo lsinitramfs /boot/initrd.img | grep -c overlayroot
```

An `ii  overlayroot` line and a number above 0 mean it is there.

Each block below changes the initrd of the kernel `/boot/vmlinuz` points at, and of no other.
First it keeps a copy of the current initrd in `/root`, as step 1 of the runbook's
[Rebuild one kernel's initrd](runbook.md#rebuild-one-kernels-initrd) does. The copy holds the key
files: never copy it to partition 1 or to Windows.

Should the new initrd not boot, that section says how to put the copy back; once it has booted,
delete the copy. Each line runs only when the one before it worked. A block stops before its
first change while a copy of that initrd is in `/root` already. So boot the new initrd once, and
delete that copy, before you run the next block.

When overlayroot is missing, install it. Its install rebuilds the initrd, so the copy comes
first:

```bash
k=$(readlink /boot/vmlinuz) && k=${k##*vmlinuz-} &&
  sudo test ! -e "/root/initrd.img-$k" &&
  sudo cp -p "/boot/initrd.img-$k" /root/ &&
  sudo apt install overlayroot &&
  sudo update-initramfs -u -k "$k"
```

The menu stage refuses `live` and `forensic` while the initrd lacks overlayroot. After the
finalize stage, the menu stage does not rewrite `kali.cfg`. So add them before finalize, as
[step 8](#8-write-the-new-menu) says.

On some kernels, as 7.1.5 with overlayroot 0.18, overlayroot builds its layer read-only, since
the entries keep `ro` on the kernel line. overlayfs refuses to make it writable later. The
login fails right after the password and comes back, because `/home` is read-only.

The script `contrib/initramfs/overlayroot-rw` fixes that from the initramfs:

- It runs right after overlayroot.
- Only when the root is overlayroot's overlay mounted read-only, it mounts the same layers again
  read-write.
- The disk below stays read-only, and a normal boot is left alone.
- When a step fails, the root stays read-only, as without the script.
- Only if the layers will not mount at all, neither read-write nor read-only, does that boot
  stop. The normal entry still boots.

From the unpacked release folder:

```bash
k=$(readlink /boot/vmlinuz) && k=${k##*vmlinuz-} &&
  sudo test ! -e "/root/initrd.img-$k" &&
  sudo cp -p "/boot/initrd.img-$k" /root/ &&
  sudo install -m 0755 contrib/initramfs/overlayroot-rw /etc/initramfs-tools/scripts/init-bottom/overlayroot-rw &&
  sudo update-initramfs -u -k "$k"
```

Leave the previous kernel's initrd alone. It is the fallback, and with the default
`previous_variants` its entries do not use overlayroot. It needs the same change only when
`previous_variants` names `live` or `forensic`. Even then, make the change only once the newest
kernel booted with it: the same commands with `/boot/vmlinuz.old` in place of `/boot/vmlinuz`.

The next kernel update builds the new kernel's initrd with the script in it.

It worked when all of these hold:

- A boot of the forensic entry logs in.
- `findmnt -no FSTYPE,OPTIONS /` prints `overlay rw,...`.
- `/run/overlayroot-rw.log` has the line `the overlay is mounted
  read-write`, followed by a `fstab:` line and, when `/dev` would not move, `mounted /dev and
  /dev/pts anew`. That log is the full record; the kernel log, marked `overlayroot-rw:`, gets
  only the steps taken while `/dev` is in place.

In a normal boot the log says `no overlayroot
overlay at /root: nothing to do`.

To take the script out again:

```bash
k=$(readlink /boot/vmlinuz) && k=${k##*vmlinuz-} &&
  sudo test ! -e "/root/initrd.img-$k" &&
  sudo cp -p "/boot/initrd.img-$k" /root/ &&
  sudo rm /etc/initramfs-tools/scripts/init-bottom/overlayroot-rw &&
  sudo update-initramfs -u -k "$k"
```

Should the previous kernel's initrd have been rebuilt too, as `update-initramfs -u -k all` would,
check it, read-only. It has not booted since:

```bash
sudo /usr/local/bin/kernel-updater check --porcelain | grep '^initrd'
```

It is whole when the line reads `initrd`, `ok` and, tab-separated, one of these two details:

- `2 initrd(s) hold their modules, cryptsetup, the cryptroot configuration and key files`, when
  an `/etc/crypttab` entry that the initramfs unlocks names a key file;
- `2 initrd(s) hold their modules, cryptsetup and the cryptroot configuration`, when none does.

The count is that of the installed kernels. A `fail` names the kernel and what its initrd
lacks.

For full proof, boot it once:

- In the stick's menu, open the Kali submenu and choose "Kali GNU/Linux (previous kernel)".
- Unlock `/boot` and log in. `uname -r` then prints the older version.
- `sudo reboot` and "Kali GNU/Linux" bring the newest kernel back.

Should it not boot, rebuild that kernel's initrd as the runbook's
[Rebuild one kernel's initrd](runbook.md#rebuild-one-kernels-initrd) says.

## Routine use afterwards

Update as usual with `/boot` unlocked and mounted: `sudo apt update`, then
`sudo apt full-upgrade`. [runbook.md](runbook.md#routine-use) covers routine use, `cleanup` and
recovery.

## Rolling back

`sudo /usr/local/bin/kernel-updater migrate --rollback` undoes the newest stage run that is not
rolled back yet: finalize, then menu, then system. `-n` shows what it would restore.
[commands.md, Rollback](commands.md#rollback) says how it picks and checks the backup.

- **finalize**: `grub.cfg` gets its legacy entries back. It is written or exported as for menu,
  below.
- **menu**: `grub.cfg` is as it was before, with the old entries, which boot kernels by their
  versions.
  - Once `/boot` holds none of the kernels they name, the rollback refuses (exit 3). That
    happens, for example, after kernel updates removed them. The stick would be left without a
    Kali entry that boots. The menu stage then stays.
  - `kali.cfg` stays on partition 1, unused. Check's `kali-menu` item fails until you delete it
    from Windows, or from a Linux PC when BOOT is FAT, or run the menu stage again.
  - The old `grub.cfg` is exported instead of written in the cases
    [internals.md, Partition 1](internals.md#partition-1) names for any write, such as on FAT
    without `--write-fat`. Copy it as
    [Copying an export to the stick](#copying-an-export-to-the-stick) says.
- **menu, run again**: a run that wrote `kali.cfg` alone puts back the `kali.cfg` it replaced.
  One that wrote a missing `kali.cfg` leaves it, since `grub.cfg` sources it.
- **system**: `/etc/kernel-img.conf` is as it was before, and the old links go back to `/`.
  - The links in `/boot` stay. So does grub-pc's answer, as the stage left it.
    `dpkg-reconfigure grub-pc` changes it; never select the stick there.
  - While partition 1's `grub.cfg` still loads `kali.cfg`, the rollback refuses (exit 3) to
    restore a `kernel-img.conf` that would stop linux-base keeping the links in `/boot`. The one
    from before the first run is such a file. Roll back the menu stage first, and copy its export
    if it made one.
- **detect** keeps no backup: edit `/etc/kernel-updater.conf` by hand.

`grub.cfg` on the stick may have changed after the run wrote it, as when MultiBootUSB added an
ISO. Then the plan says that the rollback drops those changes, and the question asks for that
too. To keep them, copy `grub.cfg` from the stick first.

[commands.md, Backups](commands.md#backups) says how the backups are named and kept.

## When a new kernel fails

Boot "Kali GNU/Linux (previous kernel)", then follow
[the runbook](runbook.md#when-a-new-kernel-fails).
