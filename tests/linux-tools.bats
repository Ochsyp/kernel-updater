#!/usr/bin/env bats
# -------------------------------------------------------
# kernel-updater's Linux scripts
#
# Runs tools/linux/stick-*.sh with stub lsblk, findmnt and udisksctl, and a folder that stands
# for the stick's BOOT: each script refuses with a plain sentence and exit status 1, changing
# nothing, when BOOT is not there, is there twice, is not on USB, is no FAT or NTFS, holds no
# MultiBootUSB menu or is on the disk this Linux runs from; each mounts BOOT only when it is not
# mounted and unmounts only what it mounted; and the copies of the menu and of an export land
# whole, of the right stick, once the question was answered yes. tests/fat/linux.bats runs them
# on a real FAT stick.
# -------------------------------------------------------

load helpers

SCRIPTS=(stick-copy-menu stick-copy-export stick-restore-menu)

# A line of lsblk -P -p for the device NAME, with parent PKNAME, TYPE, LABEL, FSTYPE, TRAN, PTUUID,
# MOUNTPOINT and the file system's UUID, empty when left out.
row() {
    printf 'NAME="%s" PKNAME="%s" TYPE="%s" LABEL="%s" FSTYPE="%s" TRAN="%s" PTUUID="%s" MOUNTPOINT="%s" UUID="%s"\n' \
        "$@" >> "$FAKE/lsblk${LSBLK_SUFFIX:-}"
}

# The PC's own disk, with its root, and the stick on USB: BOOT, FAT, on /dev/sdb1, and the
# encrypted partition 2 with nothing open.
default_disks() {
    row /dev/sda "" disk "" "" nvme 5ca1ab1e-0000-4000-8000-000000000d15 ""
    row /dev/sda1 /dev/sda part "" ext4 "" 5ca1ab1e-0000-4000-8000-000000000d15 /
    row /dev/sdb "" disk "" "" usb 5ca1ab1e ""
    row /dev/sdb1 /dev/sdb part BOOT vfat "" 5ca1ab1e "" 5CA1-AB1E
    row /dev/sdb2 /dev/sdb part "" crypto_LUKS "" 5ca1ab1e ""
}

setup() {
    stub_init
    FAKE="$BATS_TEST_TMPDIR/fake"
    STICK="$FAKE/stick"
    export FAKE STICK HOME="$BATS_TEST_TMPDIR/home" XDG_DATA_HOME=""
    mkdir -p "$FAKE" "$HOME" "$STICK/multibootusb/grub/i386-pc"
    printf 'menuentry "Kali" {\r\n\tconfigfile /multibootusb/grub/kali.cfg\r\n}\r\n' \
        > "$STICK/multibootusb/grub/grub.cfg"
    printf 'old kali.cfg\r\n' > "$STICK/multibootusb/grub/kali.cfg"
    printf 'module\n' > "$STICK/multibootusb/grub/i386-pc/linux.mod"
    printf 'other\n' > "$STICK/multibootusb/syslinux.cfg"
    : > "$FAKE/mounts"
    COPIES="$HOME/.local/share/kernel-updater/stick-grub"
    # lsblk prints $FAKE/lsblk, and from its second call on $FAKE/lsblk.2 when that exists; with
    # -o NAME,UUID only those two fields.
    mkstub lsblk << 'EOF'
n=$(grep -c '^lsblk' "$STUB_LOG") file=$FAKE/lsblk
if (( n >= 2 )) && [[ -f $FAKE/lsblk.2 ]]; then file=$FAKE/lsblk.2; fi
if [[ " $* " == *" NAME,UUID "* ]]; then
    sed -E 's/^(NAME="[^"]*").* (UUID="[^"]*")$/\1 \2/' "$file"
else
    cat "$file"
fi
EOF
    # findmnt -P -n -o TARGET,OPTIONS -S DEV, from $FAKE/mounts: DEV, TARGET, OPTIONS by tabs.
    mkstub findmnt << 'EOF'
dev=${@: -1} found=1
while IFS=$'\t' read -r d target options; do
    [[ $d == "$dev" ]] || continue
    printf 'TARGET="%s" OPTIONS="%s"\n' "${target// /\\x20}" "$options"
    found=0
done < "$FAKE/mounts"
exit "$found"
EOF
    # udisksctl mount and unmount: they add and remove the stick's line in $FAKE/mounts, or
    # fail, printing the text of $FAKE/mount-fail or $FAKE/unmount-fail.
    mkstub udisksctl << 'EOF'
case $1 in
    mount)
        [[ -f $FAKE/mount-fail ]] && { cat "$FAKE/mount-fail" >&2; exit 1; }
        mode=rw
        [[ " $* " == *" -o ro "* ]] && mode=ro
        printf '%s\t%s\t%s\n' "$3" "$STICK" "$mode,relatime" >> "$FAKE/mounts"
        echo "Mounted $3 at $STICK" ;;
    unmount)
        [[ -f $FAKE/unmount-fail ]] && { cat "$FAKE/unmount-fail" >&2; exit 1; }
        grep -v "^$3"$'\t' "$FAKE/mounts" > "$FAKE/mounts.new" || true
        mv "$FAKE/mounts.new" "$FAKE/mounts"
        echo "Unmounted $3." ;;
    *) exit 2 ;;
esac
EOF
    # No VM runs, whatever runs the tests.
    mkstub pgrep <<< 'exit 1'
    default_disks
}

# Run tools/linux/NAME.sh with the stubs first on PATH and ANSWER on stdin, yes by default; the
# rest of the arguments follow the script's name.
run_tool() {
    local name=$1 answer=${ANSWER-yes}
    shift
    run env PATH="$STUB_BIN:$PATH" bash "$REPO_DIR/tools/linux/$name.sh" "$@" <<< "$answer"
}

# Write an export into the folder DIR as kernel-updater does: kali.cfg and grub.cfg, CRLF, with
# DEPLOY.txt listing them and SHA256SUMS. Prints DIR.
make_export() {
    local dir=${1:-$BATS_TEST_TMPDIR/export} name
    mkdir -p "$dir"
    printf 'new kali.cfg\r\n' > "$dir/kali.cfg"
    printf 'menuentry "Kali" {\r\n\tconfigfile /multibootusb/grub/kali.cfg\r\n}\r\n#new\r\n' \
        > "$dir/grub.cfg"
    printf '%s\n' "kernel-updater export" "" "These files are for the stick's partition 1." "" \
        "1. Copy them, in this order, into multibootusb/grub on the stick, replacing the" \
        "   files of the same name there: in Windows into BOOT:\\multibootusb\\grub\\, or from a" \
        "   Linux PC with tools/linux/stick-copy-export.sh of the release, given this folder:" \
        "" "     kali.cfg" "     grub.cfg" "" \
        "2. Eject the stick before you boot from it." > "$dir/DEPLOY.txt"
    : > "$dir/SHA256SUMS"
    for name in kali.cfg grub.cfg; do
        (cd "$dir" && sha256sum "$name") >> "$dir/SHA256SUMS"
    done
    printf '%s\n' "$dir"
}

# Fail, naming them, when the stick's files differ from what setup wrote.
stick_untouched() {
    [ "$(cat "$STICK/multibootusb/grub/kali.cfg")" = $'old kali.cfg\r' ]
    [ "$(find "$STICK" -type f | wc -l)" -eq 4 ]
}

# Make a copy of the stick's menu in COPIES named stick-grub-STAMP, of the stick ID, none when
# empty, holding grub.cfg with the text MENU.
make_copy() {
    local stamp=$1 id=$2 menu=$3
    mkdir -p "$COPIES/stick-grub-$stamp/i386-pc"
    printf '%s\r\n' "$menu" > "$COPIES/stick-grub-$stamp/grub.cfg"
    printf 'module\n' > "$COPIES/stick-grub-$stamp/i386-pc/linux.mod"
    [[ -z $id ]] || printf '%s' "$id" > "$COPIES/stick-grub-$stamp.stick"
}

@test "Each Linux script refuses, changing nothing, when no partition labelled BOOT is there" {
    local name dir
    dir=$(make_export)
    : > "$FAKE/lsblk"
    row /dev/sda "" disk "" "" nvme "" ""
    for name in "${SCRIPTS[@]}"; do
        run_tool "$name" "$dir"
        [ "$status" -eq 1 ]
        [ "$output" = "No BOOT was found on this PC. Looked for a partition labelled BOOT on a USB disk. Plug the stick in, then run this again. Nothing was changed." ]
    done
    run ! grep -q '^udisksctl' "$STUB_LOG"
    [ ! -e "$HOME/.local" ]
}

@test "Each Linux script refuses when two partitions are labelled BOOT" {
    local name dir
    dir=$(make_export)
    row /dev/sdc "" disk "" "" usb 5ca1ab2e ""
    row /dev/sdc1 /dev/sdc part BOOT vfat "" 5ca1ab2e ""
    for name in "${SCRIPTS[@]}"; do
        run_tool "$name" "$dir"
        [ "$status" -eq 1 ]
        [[ "$output" == "More than one partition on USB is labelled BOOT, so this cannot tell which is the stick: unplug the others"* ]]
    done
    run ! grep -q '^udisksctl' "$STUB_LOG"
    stick_untouched
}

@test "A Linux script says so when lsblk fails, rather than that no BOOT is there" {
    mkstub lsblk << 'EOF'
echo "lsblk: failed to access sysfs directory" >&2
exit 32
EOF
    run_tool stick-copy-menu
    [ "$status" -eq 1 ]
    [ "${lines[-1]}" = "lsblk failed, as it says above, so this cannot look for BOOT. Nothing was changed." ]
    run ! grep -q '^udisksctl' "$STUB_LOG"
}

@test "A partition labelled BOOT on the PC's own disk does not count" {
    # Ubuntu's /boot, as on GitHub's runners.
    row /dev/sda2 /dev/sda part BOOT ext4 "" 5ca1ab1e-0000-4000-8000-000000000d15 /boot
    run_tool stick-copy-menu
    [ "$status" -eq 0 ]
    [[ "$output" == *"Copied BOOT (/dev/sdb1) multibootusb/grub to: "* ]]
}

@test "BOOTs only on the PC's own disks, or with no parent, are refused in a plain sentence" {
    : > "$FAKE/lsblk"
    row /dev/sda "" disk "" "" nvme "" ""
    row /dev/sda1 /dev/sda part BOOT ext4 "" "" /boot
    row /dev/sda2 /dev/sda part BOOT vfat "" "" ""
    row /dev/md0p1 "" part BOOT vfat "" "" ""
    run_tool stick-copy-menu
    [ "$status" -eq 1 ]
    [[ "$output" =~ ^"BOOT (/dev/"(sda1|sda2|md0p1)") is not on a USB disk, so it is not the stick." ]]
    [ "${#lines[@]}" -eq 1 ]
}

@test "A BOOT that lsblk lists under two parents counts once" {
    row /dev/sdb1 /dev/sdb part BOOT vfat "" 5ca1ab1e "" 5CA1-AB1E
    run_tool stick-copy-menu
    [ "$status" -eq 0 ]
}

@test "Each Linux script refuses a BOOT that is not on a USB disk" {
    local name dir
    dir=$(make_export)
    sed -i 's/TRAN="usb"/TRAN="sata"/' "$FAKE/lsblk"
    for name in "${SCRIPTS[@]}"; do
        run_tool "$name" "$dir"
        [ "$status" -eq 1 ]
        [ "$output" = "BOOT (/dev/sdb1) is not on a USB disk, so it is not the stick. Plug the stick in, then run this again. Nothing was changed." ]
    done
    run ! grep -q '^udisksctl' "$STUB_LOG"
}

@test "Each Linux script refuses a BOOT that is not FAT or NTFS, and takes NTFS" {
    local name dir
    dir=$(make_export)
    sed -i 's/FSTYPE="vfat"/FSTYPE="ext4"/' "$FAKE/lsblk"
    for name in "${SCRIPTS[@]}"; do
        run_tool "$name" "$dir"
        [ "$status" -eq 1 ]
        [ "$output" = "BOOT (/dev/sdb1) is ext4, not FAT or NTFS, so it is not the MultiBootUSB stick. Nothing was changed." ]
    done
    run ! grep -q '^udisksctl' "$STUB_LOG"
    sed -i 's/FSTYPE="ext4"/FSTYPE="ntfs"/' "$FAKE/lsblk"
    run_tool stick-copy-menu
    [ "$status" -eq 0 ]
}

@test "Each Linux script refuses on the Linux that runs from the stick" {
    local name dir
    dir=$(make_export)
    # Kali on the stick: partition 2 open as /dev/mapper/root and mounted as /.
    row /dev/mapper/root /dev/sdb2 crypt "" ext4 "" "" /
    for name in "${SCRIPTS[@]}"; do
        run_tool "$name" "$dir"
        [ "$status" -eq 1 ]
        [ "$output" = "/dev/mapper/root on the stick is in use on this PC (/): this Linux runs from the stick, where kernel-updater writes BOOT itself. Use these steps on another Linux PC. Nothing was changed." ]
    done
    run ! grep -q '^udisksctl' "$STUB_LOG"
    stick_untouched
}

@test "Each Linux script refuses while a VM runs on this PC, also after its question" {
    local name dir
    dir=$(make_export)
    mkstub pgrep <<< 'echo "4242 VirtualBoxVM"'
    for name in "${SCRIPTS[@]}"; do
        run_tool "$name" "$dir"
        [ "$status" -eq 1 ]
        [ "$output" = "A VM runs on this PC (VirtualBoxVM), and it may have the stick: shut it down, then run this again. Nothing was changed." ]
    done
    run ! grep -q -e '^lsblk' -e '^udisksctl' "$STUB_LOG"
    # A VM started while the question waited stops the copy too.
    : > "$STUB_LOG"
    mkstub pgrep << 'EOF'
(( $(grep -c '^pgrep' "$STUB_LOG") >= 2 )) || exit 1
echo "4242 vmware-vmx"
EOF
    run_tool stick-copy-export "$dir"
    [ "$status" -eq 1 ]
    [[ "$output" == *"A VM runs on this PC (vmware-vmx), and it may have the stick"* ]]
    stick_untouched
    grep -qx 'udisksctl unmount -b /dev/sdb1' "$STUB_LOG"
    # A pgrep that fails tells nothing, so it stops the script too.
    mkstub pgrep <<< 'exit 2'
    run_tool stick-copy-menu
    [ "$status" -eq 1 ]
    [ "$output" = "pgrep failed, so this cannot tell whether a VM runs on this PC and has the stick. Nothing was changed." ]
}

@test "A VM that runs as qemu-kvm, as libvirt starts it, is found" {
    local pid i before after
    # A script runs under its own file's name, whatever sleep is on this system. It lives about
    # 30 seconds, the whole test; only this pid is signalled.
    printf '#!/bin/bash\nfor (( i = 0; i < 300; i++ )); do sleep 0.1; done\n' \
        > "$BATS_TEST_TMPDIR/qemu-kvm"
    chmod +x "$BATS_TEST_TMPDIR/qemu-kvm"
    "$BATS_TEST_TMPDIR/qemu-kvm" > /dev/null 2>&1 3>&- &
    pid=$!
    for (( i = 0; i < 50; i++ )); do
        [[ $(cat "/proc/$pid/comm" 2> /dev/null) != qemu-kvm ]] || break
        sleep 0.1
    done
    # The stand-in runs as qemu-kvm before the check and still after it, so the check saw it.
    before=$(cat "/proc/$pid/comm" 2> /dev/null || true)
    run bash -c '. "$1"; ks_no_vm' _ "$REPO_DIR/tools/linux/stick.sh"
    after=$(cat "/proc/$pid/comm" 2> /dev/null || true)
    kill "$pid" 2> /dev/null || true
    [ "$before" = qemu-kvm ]
    [ "$after" = qemu-kvm ]
    [ "$status" -eq 1 ]
    [[ "$output" == "A VM runs on this PC ("*"), and it may have the stick"* ]]
}

@test "A data partition of the stick that the desktop mounted does not stop the scripts" {
    local dir
    dir=$(make_export)
    row /dev/sdb3 /dev/sdb part Data exfat "" 5ca1ab1e /run/media/user/Data
    run_tool stick-copy-menu
    [ "$status" -eq 0 ]
    [[ "$output" == *"The copy matches the stick." ]]
    run_tool stick-copy-export "$dir"
    [ "$status" -eq 0 ]
    [[ "$output" == *"The stick holds the export."* ]]
}

@test "A partition of the stick mounted at / or /boot, or BOOT as a live medium, is refused" {
    local mount
    for mount in / /boot /run/live/medium; do
        : > "$FAKE/lsblk"
        default_disks
        if [[ $mount == /run/live/* ]]; then
            row /dev/sdb1 /dev/sdb part BOOT vfat "" 5ca1ab1e "$mount"
        else
            row /dev/sdb3 /dev/sdb part "" ext4 "" 5ca1ab1e "$mount"
        fi
        run_tool stick-copy-menu
        [ "$status" -eq 1 ]
        [[ "$output" == "/dev/sdb"[13]" on the stick is in use on this PC ($mount): this Linux runs from the stick"* ]]
    done
    run ! grep -q '^udisksctl' "$STUB_LOG"
}

@test "Each Linux script refuses to run as root, before it looks for BOOT" {
    local name
    mkstub id <<< 'echo 0'
    for name in "${SCRIPTS[@]}"; do
        run_tool "$name" "$BATS_TEST_TMPDIR"
        [ "$status" -eq 1 ]
        [ "$output" = "Run this as your own user, not as root or with sudo: udisks mounts the stick for you. Nothing was changed." ]
    done
    run ! grep -q -e '^lsblk' -e '^udisksctl' "$STUB_LOG"
}

@test "A Linux script names the package of a tool that is missing" {
    run bash -c '. "$1"; PATH=/nonexistent; ks_need lsblk udisksctl' _ \
        "$REPO_DIR/tools/linux/stick.sh"
    [ "$status" -eq 1 ]
    [ "$output" = "lsblk is not installed: install the package util-linux, then run this again. Nothing was changed." ]
    run bash -c '. "$1"; PATH=/nonexistent; ks_need udisksctl' _ "$REPO_DIR/tools/linux/stick.sh"
    [[ "$output" == "udisksctl is not installed: install the package udisks2,"* ]]
    run bash -c '. "$1"; PATH=/nonexistent; ks_need find' _ "$REPO_DIR/tools/linux/stick.sh"
    [[ "$output" == "find is not installed: install the package findutils,"* ]]
}

@test "stick-copy-menu.sh mounts BOOT read-only, copies the menu whole, notes the stick and unmounts" {
    run_tool stick-copy-menu
    [ "$status" -eq 0 ]
    grep -qx 'udisksctl mount -b /dev/sdb1 -o ro' "$STUB_LOG"
    grep -qx 'udisksctl unmount -b /dev/sdb1' "$STUB_LOG"
    [ ! -s "$FAKE/mounts" ]
    local copy
    copy=$(find "$COPIES" -mindepth 1 -maxdepth 1 -type d -name 'stick-grub-*')
    [[ "${copy##*/}" =~ ^stick-grub-[0-9]{8}-[0-9]{6}$ ]]
    diff -r "$STICK/multibootusb/grub" "$copy"
    [ "$(cat "$copy.stick")" = 5ca1ab1e ]
    local sum
    sum=$(sha256sum "$STICK/multibootusb/grub/grub.cfg")
    [[ "$output" == *"Copied BOOT (/dev/sdb1) multibootusb/grub to: $copy"* ]]
    [[ "$output" == *"Files: 3 on the stick, 3 in the copy"* ]]
    [[ "$output" == *"grub.cfg SHA-256 on the stick: ${sum%% *}"* ]]
    [[ "$output" == *"grub.cfg SHA-256 in the copy:  ${sum%% *}"* ]]
    [[ "$output" == *"udisksctl power-off -b /dev/sdb"* ]]
    [[ "$output" == *"The copy matches the stick." ]]
    stick_untouched
}

@test "stick-copy-menu.sh uses a mount that is there already and leaves it mounted" {
    printf '/dev/sdb1\t%s\trw,nosuid\n' "$STICK" > "$FAKE/mounts"
    run_tool stick-copy-menu
    [ "$status" -eq 0 ]
    [[ "$output" == *"BOOT stays mounted at $STICK, as it was: eject it in the file manager"* ]]
    run ! grep -q '^udisksctl' "$STUB_LOG"
    [ -s "$FAKE/mounts" ]
    [ -n "$(find "$COPIES" -name 'stick-grub-*.stick')" ]
}

@test "A Linux script refuses a BOOT mounted twice, or one udisks cannot mount" {
    printf '/dev/sdb1\t/a\trw\n/dev/sdb1\t/b\trw\n' > "$FAKE/mounts"
    run_tool stick-copy-menu
    [ "$status" -eq 1 ]
    [ "$output" = "BOOT (/dev/sdb1) is mounted more than once: unmount it, then run this again. Nothing was changed." ]
    : > "$FAKE/mounts"
    echo "Error mounting /dev/sdb1: wrong fs type" > "$FAKE/mount-fail"
    run_tool stick-copy-menu
    [ "$status" -eq 1 ]
    [[ "$output" == "Error mounting /dev/sdb1: wrong fs type"$'\n'"BOOT (/dev/sdb1) cannot be mounted, as udisksctl says above."* ]]
    [ ! -e "$COPIES" ]
}

@test "A Linux script refuses a BOOT without the MultiBootUSB menu, and unmounts what it mounted" {
    rm "$STICK/multibootusb/grub/grub.cfg"
    run_tool stick-copy-menu
    [ "$status" -eq 1 ]
    [ "$output" = "BOOT (/dev/sdb1) holds no multibootusb/grub/grub.cfg, so it is not the MultiBootUSB stick. Nothing was changed." ]
    grep -qx 'udisksctl unmount -b /dev/sdb1' "$STUB_LOG"
    [ ! -s "$FAKE/mounts" ]
    [ ! -e "$COPIES" ]
}

@test "A Linux script says so, exiting 1, when BOOT cannot be unmounted at its end" {
    echo "Error unmounting /dev/sdb1: target is busy" > "$FAKE/unmount-fail"
    run_tool stick-copy-menu
    [ "$status" -eq 1 ]
    [[ "$output" == *"The copy matches the stick."* ]]
    [[ "$output" == *"Error unmounting /dev/sdb1: target is busy"$'\n'"BOOT (/dev/sdb1) could not be unmounted, as udisksctl says above. Close what uses it, then eject it in the file manager before you unplug the stick." ]]
}

@test "stick-copy-export.sh copies the files DEPLOY.txt lists once you type yes, and only those that differ" {
    local dir
    dir=$(make_export)
    cp "$dir/grub.cfg" "$STICK/multibootusb/grub/grub.cfg"
    run_tool stick-copy-export "$dir/"
    [ "$status" -eq 0 ]
    [[ "$output" == *"This copies 2 file(s) from $dir into BOOT (/dev/sdb1) multibootusb/grub:"* ]]
    [[ "$output" == *$'\n  kali.cfg\n  grub.cfg\n'* ]]
    [[ "$output" == *"Copied 1 changed file(s); the others were on the stick already."* ]]
    [[ "$output" == *"The stick holds the export. Next, in Kali: sudo /usr/local/bin/kernel-updater check, whose deployed item is ok." ]]
    cmp "$dir/kali.cfg" "$STICK/multibootusb/grub/kali.cfg"
    cmp "$dir/grub.cfg" "$STICK/multibootusb/grub/grub.cfg"
    [ -z "$(find "$STICK" -name '*.ku-new')" ]
    grep -qx 'udisksctl mount -b /dev/sdb1' "$STUB_LOG"
    grep -qx 'udisksctl unmount -b /dev/sdb1' "$STUB_LOG"
}

@test "stick-copy-export.sh changes nothing unless the answer is yes" {
    local dir
    dir=$(make_export)
    ANSWER=no run_tool stick-copy-export "$dir"
    [ "$status" -eq 1 ]
    [[ "$output" == *"Not copied. Nothing was changed." ]]
    stick_untouched
    [ ! -s "$FAKE/mounts" ]
}

@test "stick-copy-export.sh refuses a folder that is no whole export, before it looks for BOOT" {
    local dir
    run_tool stick-copy-export
    [ "$status" -eq 64 ]
    [[ "$output" == "Usage: "* ]]
    run_tool stick-copy-export "$BATS_TEST_TMPDIR"
    [ "$status" -eq 1 ]
    [[ "$output" == *"holds no DEPLOY.txt and SHA256SUMS, so it is no export of kernel-updater. Nothing was changed." ]]
    dir=$(make_export)
    printf 'changed\r\n' > "$dir/kali.cfg"
    run_tool stick-copy-export "$dir"
    [ "$status" -eq 1 ]
    [ "$output" = "kali.cfg in $dir does not match its SHA256SUMS: carry the export again. Nothing was changed." ]
    dir=$(make_export "$BATS_TEST_TMPDIR/export2")
    sed -i '/     grub.cfg/d' "$dir/DEPLOY.txt"
    run_tool stick-copy-export "$dir"
    [ "$status" -eq 1 ]
    [ "$output" = "DEPLOY.txt and SHA256SUMS in $dir do not list the same files. Nothing was changed." ]
    dir=$(make_export "$BATS_TEST_TMPDIR/export3")
    sed -i '1s/.*/something else/' "$dir/DEPLOY.txt"
    run_tool stick-copy-export "$dir"
    [ "$status" -eq 1 ]
    [ "$output" = "$dir/DEPLOY.txt is not kernel-updater's. Nothing was changed." ]
    run ! grep -q -e '^lsblk' -e '^udisksctl' "$STUB_LOG"
    stick_untouched
}

@test "stick-copy-export.sh refuses a BOOT mounted read-only" {
    local dir
    dir=$(make_export)
    printf '/dev/sdb1\t%s\tro,relatime\n' "$STICK" > "$FAKE/mounts"
    run_tool stick-copy-export "$dir"
    [ "$status" -eq 1 ]
    [ "$output" = "BOOT (/dev/sdb1) is mounted read-only at $STICK: unmount it, then run this again. Nothing was changed." ]
    stick_untouched
}

@test "stick-copy-export.sh writes nothing when the stick changed while it asked" {
    local dir
    dir=$(make_export)
    LSBLK_SUFFIX=.2 row /dev/sdc "" disk "" "" usb 5ca1ab2e ""
    LSBLK_SUFFIX=.2 row /dev/sdc1 /dev/sdc part BOOT vfat "" 5ca1ab2e ""
    run_tool stick-copy-export "$dir"
    [ "$status" -eq 1 ]
    [[ "$output" == *"BOOT is not the one it was before the question. Nothing was changed." ]]
    stick_untouched
    # BOOT is unmounted as the one it mounted, /dev/sdb1.
    grep -qx 'udisksctl unmount -b /dev/sdb1' "$STUB_LOG"
}

@test "A swapped stick that fails a check after the question leaves it alone, and the first unmounted" {
    local dir
    dir=$(make_export)
    # The other stick's BOOT is ext4 and mounted by the desktop.
    LSBLK_SUFFIX=.2 row /dev/sdc "" disk "" "" usb 5ca1ab2e ""
    LSBLK_SUFFIX=.2 row /dev/sdc1 /dev/sdc part BOOT ext4 "" 5ca1ab2e /media/other
    run_tool stick-copy-export "$dir"
    [ "$status" -eq 1 ]
    [[ "$output" == *"BOOT (/dev/sdc1) is ext4, not FAT or NTFS"* ]]
    grep -qx 'udisksctl unmount -b /dev/sdb1' "$STUB_LOG"
    run ! grep -q 'udisksctl unmount -b /dev/sdc1' "$STUB_LOG"
    stick_untouched
}

@test "A stick swapped in under the same name, also without a table's UUID, is neither written nor unmounted" {
    local dir id
    dir=$(make_export)
    for id in 5ca1ab1e ""; do
        : > "$FAKE/lsblk"
        : > "$STUB_LOG"
        row /dev/sdb "" disk "" "" usb "$id" ""
        row /dev/sdb1 /dev/sdb part BOOT vfat "" "$id" "" 5CA1-AB1E
        # The other stick: the same names, a file system of its own, mounted where BOOT was.
        rm -f "$FAKE/lsblk.2"
        LSBLK_SUFFIX=.2 row /dev/sdb "" disk "" "" usb "${id:+5ca1ab2e}" ""
        LSBLK_SUFFIX=.2 row /dev/sdb1 /dev/sdb part BOOT vfat "" "${id:+5ca1ab2e}" "" 5CA1-AB2E
        run_tool stick-copy-export "$dir"
        [ "$status" -eq 1 ]
        [[ "$output" == *"BOOT is not the one it was before the question. Nothing was changed."* ]]
        [[ "$output" == *"BOOT (/dev/sdb1) is left mounted, since it is no longer just the one this script mounted."* ]]
        run ! grep -q '^udisksctl unmount' "$STUB_LOG"
        stick_untouched
        : > "$FAKE/mounts"
    done
}

@test "A file that reads back different is not put in place, and the old one stays" {
    local dir
    dir=$(make_export)
    # Other bytes reach the stick than were written, as on a failing stick.
    mkstub sync << 'EOF'
[[ $1 == -- ]] && printf 'damaged\r\n' > "$2"
exit 0
EOF
    run_tool stick-copy-export "$dir"
    [ "$status" -eq 1 ]
    [[ "$output" == *"kali.cfg read back from the stick differs from what was written, so it was not put in place, after 0 other file(s). Run this again; if it says so again, the stick may be failing." ]]
    stick_untouched
    [ -z "$(find "$STICK" -name '*.ku-new')" ]
}

@test "A written file is read back once its cached pages are dropped, also by a dd without nocache" {
    local dir tmp sha
    dir=$(make_export)
    tmp=$(printf '%q' "$STICK/multibootusb/grub/kali.cfg.ku-new")
    # A dd without nocache: the plain read counts.
    mkstub dd <<< 'exit 1'
    run_tool stick-copy-export "$dir"
    [ "$status" -eq 0 ]
    grep -qx "dd if=$tmp iflag=nocache count=0 status=none" "$STUB_LOG"
    [ "$(cat "$STICK/multibootusb/grub/kali.cfg")" = $'new kali.cfg\r' ]
    # A file on the stick that cannot be read back is said so, and is not put in place.
    printf 'old kali.cfg\r\n' > "$STICK/multibootusb/grub/kali.cfg"
    sha=$(command -v sha256sum)
    mkstub sha256sum << EOF
[[ \$(readlink /proc/self/fd/0) != *.ku-new ]] || exit 1
exec $(printf '%q' "$sha") "\$@"
EOF
    run_tool stick-copy-export "$dir"
    [ "$status" -eq 1 ]
    [[ "$output" == *"kali.cfg could not be read back from the stick, so it was not put in place, after 0 other file(s). Run this again; if it says so again, the stick may be failing." ]]
    stick_untouched
    [ -z "$(find "$STICK" -name '*.ku-new')" ]
}

@test "A file of the export that changed after the question is not written" {
    local dir
    dir=$(make_export)
    # lsblk's second call comes after the question: kali.cfg changes there.
    mkstub lsblk << EOF
(( \$(grep -c '^lsblk' "\$STUB_LOG") < 2 )) || echo changed >> $(printf '%q' "$dir/kali.cfg")
cat "\$FAKE/lsblk"
EOF
    run_tool stick-copy-export "$dir"
    [ "$status" -eq 1 ]
    [[ "$output" == *"kali.cfg changed since it was checked before the question, so it was not written; 0 file(s) were written before it. Run this again." ]]
    stick_untouched
}

@test "A failed flush at the end says the stick may not hold the files" {
    local dir mounted
    dir=$(make_export)
    mkstub sync << 'EOF'
[[ $1 != -f ]]
EOF
    for mounted in desktop script; do
        stick_untouched
        [[ $mounted == script ]] || printf '/dev/sdb1\t%s\trw,nosuid\n' "$STICK" > "$FAKE/mounts"
        run_tool stick-copy-export "$dir"
        [ "$status" -eq 1 ]
        [[ "$output" == *"Writing to BOOT (/dev/sdb1) failed at the end, so the stick may not hold the files. Do not boot it: plug it in again and run this again." ]]
        [ "$(grep -c 'failed at the end' <<< "$output")" -eq 1 ]
        [[ "$output" != *"The stick holds the export"* ]]
        printf 'old kali.cfg\r\n' > "$STICK/multibootusb/grub/kali.cfg"
        : > "$FAKE/mounts"
    done
}

@test "A file is not written into a folder of its name, and Ctrl-C leaves no temporary file" {
    local dir
    dir=$(make_export)
    rm "$STICK/multibootusb/grub/kali.cfg"
    mkdir "$STICK/multibootusb/grub/kali.cfg"
    run_tool stick-copy-export "$dir"
    [ "$status" -eq 1 ]
    [[ "$output" == *"The copy failed at kali.cfg, after 0 file(s)"* ]]
    [ -d "$STICK/multibootusb/grub/kali.cfg" ]
    [ -z "$(ls -A "$STICK/multibootusb/grub/kali.cfg")" ]
    rmdir "$STICK/multibootusb/grub/kali.cfg"
    # cp is cut off by Ctrl-C half way.
    mkstub cp << 'EOF'
head -c 3 -- "${@: -2:1}" > "${@: -1}"
kill -INT "$PPID"
EOF
    run_tool stick-copy-export "$dir"
    [ "$status" -eq 130 ]
    [ -z "$(find "$STICK" -name '*.ku-new')" ]
    grep -qx 'udisksctl unmount -b /dev/sdb1' "$STUB_LOG"
}

@test "An export file that cannot be read when its turn comes is named once, with the reason" {
    local dir
    dir=$(make_export)
    # After the question, kali.cfg is a folder, which cannot be read as a file.
    mkstub lsblk << EOF
if (( \$(grep -c '^lsblk' "\$STUB_LOG") == 2 )); then
    mv $(printf '%q' "$dir/kali.cfg") $(printf '%q' "$dir/kali.old") &&
        mkdir $(printf '%q' "$dir/kali.cfg")
fi
cat "\$FAKE/lsblk"
EOF
    run_tool stick-copy-export "$dir"
    [ "$status" -eq 1 ]
    [[ "$output" == *"Type yes to go on: kali.cfg cannot be read, so it was not written; 0 file(s) were written before it. Run this again." ]]
    [[ "$output" != *"Cannot read"* ]]
    stick_untouched
}

@test "An export in a folder whose path has a backslash is taken" {
    local dir
    dir=$(make_export "$BATS_TEST_TMPDIR/ex\\port")
    run_tool stick-copy-export "$dir"
    [ "$status" -eq 0 ]
    [[ "$output" == *"The stick holds the export."* ]]
}

@test "A copy onto a BOOT the desktop mounted is synced before the script ends" {
    local dir
    dir=$(make_export)
    printf '/dev/sdb1\t%s\trw,nosuid\n' "$STICK" > "$FAKE/mounts"
    mkstub sync << 'EOF'
exit 0
EOF
    run_tool stick-copy-export "$dir"
    [ "$status" -eq 0 ]
    grep -qx "sync -f -- $(printf '%q' "$STICK/.")" "$STUB_LOG"
}

@test "stick-restore-menu.sh puts back the newest copy of this stick, and only what differs" {
    make_copy 20261201-100000 5ca1ab1e "older"
    make_copy 20261202-100000 5ca1ab1e "saved menu"
    make_copy 20261203-100000 5ca1ab2e "another stick's"
    run_tool stick-restore-menu
    [ "$status" -eq 0 ]
    [[ "$output" == *"This copies $COPIES/stick-grub-20261202-100000 over BOOT (/dev/sdb1) multibootusb/grub."* ]]
    [[ "$output" == *"Copied 1 changed file(s); every other file on the stick was the same already."* ]]
    [ "$(cat "$STICK/multibootusb/grub/grub.cfg")" = $'saved menu\r' ]
    # The kali.cfg a run wrote stays; the old grub.cfg does not read it.
    [ -f "$STICK/multibootusb/grub/kali.cfg" ]
    local sum
    sum=$(sha256sum "$COPIES/stick-grub-20261202-100000/grub.cfg")
    [[ "$output" == *"grub.cfg SHA-256 in the copy:  ${sum%% *}"$'\n'"grub.cfg SHA-256 on the stick: ${sum%% *}"* ]]
    [[ "$output" == *"The stick's grub.cfg is the saved one again." ]]
    [ -z "$(find "$STICK" -name '*.ku-new')" ]
}

@test "stick-restore-menu.sh never puts back a copy of another stick" {
    make_copy 20261203-100000 5ca1ab2e "another stick's"
    run_tool stick-restore-menu
    [ "$status" -eq 1 ]
    [ "$output" = "Every copy in $COPIES is of another stick, or lsblk does not say which stick this is, so none is put back on BOOT (/dev/sdb1). Nothing was changed." ]
    run ! grep -q '^udisksctl' "$STUB_LOG"
    stick_untouched
}

@test "stick-restore-menu.sh takes a copy that names no stick only with a warning" {
    make_copy 20261203-100000 "" "untagged"
    run_tool stick-restore-menu
    [ "$status" -eq 0 ]
    [[ "$output" == "$COPIES/stick-grub-20261203-100000 names no stick: check that it is a copy of this stick before you type yes."* ]]
    [ "$(cat "$STICK/multibootusb/grub/grub.cfg")" = $'untagged\r' ]
}

@test "stick-restore-menu.sh changes nothing without a copy or without a yes" {
    run_tool stick-restore-menu
    [ "$status" -eq 1 ]
    [ "$output" = "No stick-grub-* folder is in $COPIES, so there is nothing to put back. Nothing was changed." ]
    make_copy 20261202-100000 5ca1ab1e "saved menu"
    ANSWER="" run_tool stick-restore-menu
    [ "$status" -eq 1 ]
    [[ "$output" == *"Not copied. Nothing was changed." ]]
    stick_untouched
    [ ! -s "$FAKE/mounts" ]
}

@test "The Linux scripts are stored executable, beside the library they read" {
    cd "$REPO_DIR"
    local name
    for name in "${SCRIPTS[@]}"; do
        run git ls-files -s -- "tools/linux/$name.sh"
        [[ "$output" == "100755 "* ]]
    done
    run git ls-files -s -- tools/linux/stick.sh
    [[ "$output" == "100644 "* ]]
}
