#!/usr/bin/env bats
# -------------------------------------------------------
# kernel-updater's Linux scripts
#
# Runs tools/linux/stick-*.sh with stub lsblk, findmnt, udisksctl and pgrep, and a folder that
# stands for the stick's BOOT: each script refuses with a plain sentence and exit status 1,
# changing nothing, when BOOT is not there, is there twice, is not on USB, is no FAT or NTFS,
# holds no MultiBootUSB menu or is on the disk this Linux runs from, and the two that write refuse
# an NTFS BOOT; each asks before it mounts BOOT to write, mounts it only when it is not mounted
# and unmounts only what it mounted; and the copies of the menu and of an export land whole, of
# the right stick, once the question was answered yes. tests/fat/linux.bats runs them on a real
# FAT stick.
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
    export FAKE STICK HOME="$BATS_TEST_TMPDIR/home"
    mkdir -p "$FAKE" "$HOME" "$STICK/multibootusb/grub/i386-pc"
    printf 'menuentry "Kali" {\r\n\tconfigfile /multibootusb/grub/kali.cfg\r\n}\r\n' \
        > "$STICK/multibootusb/grub/grub.cfg"
    printf 'old kali.cfg\r\n' > "$STICK/multibootusb/grub/kali.cfg"
    printf 'module\n' > "$STICK/multibootusb/grub/i386-pc/linux.mod"
    printf 'other\n' > "$STICK/multibootusb/syslinux.cfg"
    : > "$FAKE/mounts"
    COPIES="$HOME/.local/share/kernel-updater/stick-grub"
    # lsblk prints $FAKE/lsblk, and from its second call on, after a question, $FAKE/lsblk.2 when
    # that exists.
    mkstub lsblk << 'EOF'
if (( $(grep -c '^lsblk' "$STUB_LOG") >= 2 )) && [[ -f $FAKE/lsblk.2 ]]; then
    cat "$FAKE/lsblk.2"
else
    cat "$FAKE/lsblk"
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
    # fail, printing the text of $FAKE/mount-fail or $FAKE/unmount-fail. With $FAKE/mount-ro,
    # a mount is read-only whatever was asked.
    mkstub udisksctl << 'EOF'
case $1 in
    mount)
        [[ -f $FAKE/mount-fail ]] && { cat "$FAKE/mount-fail" >&2; exit 1; }
        mode=rw
        [[ " $* " != *" -o ro "* && ! -f $FAKE/mount-ro ]] || mode=ro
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

# Run tools/linux/NAME.sh as run_tool does, giving the folder DIR only to stick-copy-export.sh,
# the one script that takes an argument.
run_script() {
    if [[ $1 == stick-copy-export ]]; then
        run_tool "$1" "$2"
    else
        run_tool "$1"
    fi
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
        "   files of the same name there: in Windows into BOOT:\\multibootusb\\grub\\, or, when" \
        "   BOOT is FAT, from a Linux PC with tools/linux/stick-copy-export.sh of the release," \
        "   given this folder:" "" "     kali.cfg" "     grub.cfg" "" \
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
        run_script "$name" "$dir"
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
        run_script "$name" "$dir"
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

@test "Each Linux script refuses a BOOT that is not on a USB disk" {
    local name dir
    dir=$(make_export)
    sed -i 's/TRAN="usb"/TRAN="sata"/' "$FAKE/lsblk"
    for name in "${SCRIPTS[@]}"; do
        run_script "$name" "$dir"
        [ "$status" -eq 1 ]
        [ "$output" = "BOOT (/dev/sdb1) is not on a USB disk, so it is not the stick. Plug the stick in, then run this again. Nothing was changed." ]
    done
    run ! grep -q '^udisksctl' "$STUB_LOG"
}

@test "Each Linux script refuses a BOOT that is not FAT or NTFS" {
    local name dir
    dir=$(make_export)
    sed -i 's/FSTYPE="vfat"/FSTYPE="ext4"/' "$FAKE/lsblk"
    for name in "${SCRIPTS[@]}"; do
        run_script "$name" "$dir"
        [ "$status" -eq 1 ]
        [ "$output" = "BOOT (/dev/sdb1) is ext4, not FAT or NTFS, so it is not the MultiBootUSB stick. Nothing was changed." ]
    done
    run ! grep -q '^udisksctl' "$STUB_LOG"
}

@test "An NTFS BOOT is copied, but the two scripts that write refuse it before they mount it" {
    local name dir
    dir=$(make_export)
    make_copy 20261202-100000 5ca1ab1e "saved menu"
    sed -i 's/FSTYPE="vfat"/FSTYPE="ntfs"/' "$FAKE/lsblk"
    run_tool stick-copy-export "$dir"
    [ "$status" -eq 1 ]
    [ "$output" = "BOOT (/dev/sdb1) is NTFS, and this script writes only a FAT BOOT. Copy the export in Windows instead, as docs/migration.md says. An export of the menu or finalize stage may instead be replaced by running that stage again in Kali booted natively, which writes an NTFS BOOT itself. Nothing was changed." ]
    run_tool stick-restore-menu
    [ "$status" -eq 1 ]
    [ "$output" = "BOOT (/dev/sdb1) is NTFS, and this script writes only a FAT BOOT. Put the menu back in Windows instead, with step E, as docs/migration.md says. Nothing was changed." ]
    run ! grep -q '^udisksctl' "$STUB_LOG"
    stick_untouched
    run_tool stick-copy-menu
    [ "$status" -eq 0 ]
    [[ "$output" == *"The copy matches the stick." ]]
}

@test "Each Linux script refuses on the Linux that runs from the stick, naming only the mount point" {
    local name dir
    dir=$(make_export)
    # Kali on the stick: partition 2 open under a name that holds an identifier, mounted as /.
    row /dev/mapper/luks-5ca1ab1e-0000-4000-8000-000000000d15 /dev/sdb2 crypt "" ext4 "" "" /
    for name in "${SCRIPTS[@]}"; do
        run_script "$name" "$dir"
        [ "$status" -eq 1 ]
        [ "$output" = "A partition of the stick is in use on this PC (/): this Linux runs from the stick, where kernel-updater writes BOOT itself. Use these steps on another Linux PC. Nothing was changed." ]
    done
    run ! grep -q '^udisksctl' "$STUB_LOG"
    stick_untouched
}

@test "A partition of the stick at /, /boot, /usr or a live medium is refused, a mount of one's own is not" {
    local mount
    for mount in / /boot /usr /run/live/medium /home /var/mnt/data; do
        rm -rf "$COPIES"
        : > "$FAKE/lsblk"
        default_disks
        if [[ $mount == /run/live/* ]]; then
            row /dev/sdb1 /dev/sdb part BOOT vfat "" 5ca1ab1e "$mount" 5CA1-AB1E
        else
            row /dev/sdb3 /dev/sdb part "" ext4 "" 5ca1ab1e "$mount"
        fi
        run_tool stick-copy-menu
        if [[ $mount == /home || $mount == /var/* ]]; then
            [ "$status" -eq 0 ]
        else
            [ "$status" -eq 1 ]
            [[ "$output" == "A partition of the stick is in use on this PC ($mount): this Linux runs from the stick"* ]]
        fi
    done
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

@test "Each Linux script refuses while a VM runs on this PC, also one started during its question" {
    local name dir
    dir=$(make_export)
    mkstub pgrep <<< 'echo "4242 VirtualBoxVM"'
    for name in "${SCRIPTS[@]}"; do
        run_script "$name" "$dir"
        [ "$status" -eq 1 ]
        [ "$output" = "A VM runs on this PC (VirtualBoxVM), and it may have the stick: shut it down, then run this again. Nothing was changed." ]
    done
    run ! grep -q -e '^lsblk' -e '^udisksctl' "$STUB_LOG"
    : > "$STUB_LOG"
    mkstub pgrep << 'EOF'
(( $(grep -c '^pgrep' "$STUB_LOG") >= 2 )) || exit 1
echo "4242 vmware-vmx"
EOF
    run_tool stick-copy-export "$dir"
    [ "$status" -eq 1 ]
    [[ "$output" == *"A VM runs on this PC (vmware-vmx), and it may have the stick"* ]]
    run ! grep -q '^udisksctl' "$STUB_LOG"
    stick_untouched
    # A pgrep that fails tells nothing, so it stops the script too.
    mkstub pgrep <<< 'exit 2'
    run_tool stick-copy-menu
    [ "$status" -eq 1 ]
    [ "$output" = "pgrep failed, so this cannot tell whether a VM runs on this PC and has the stick. Nothing was changed." ]
}

@test "Each Linux script refuses to run as root, before it looks for BOOT" {
    local name
    mkstub id <<< 'echo 0'
    for name in "${SCRIPTS[@]}"; do
        run_script "$name" "$BATS_TEST_TMPDIR"
        [ "$status" -eq 1 ]
        [ "$output" = "Run this as your own user, not as root or with sudo: udisks mounts the stick for you. Nothing was changed." ]
    done
    run ! grep -q -e '^lsblk' -e '^udisksctl' "$STUB_LOG"
}

@test "A Linux script names a tool that is missing, and udisksctl's package" {
    run bash -c '. "$1"; PATH=/nonexistent; ks_need lsblk udisksctl' _ \
        "$REPO_DIR/tools/linux/stick.sh"
    [ "$status" -eq 1 ]
    [ "$output" = "lsblk is not installed: install it, then run this again. Nothing was changed." ]
    run bash -c '. "$1"; PATH=/nonexistent; ks_need udisksctl' _ "$REPO_DIR/tools/linux/stick.sh"
    [ "$output" = "udisksctl is not installed: install the package udisks2, then run this again. Nothing was changed." ]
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

@test "A copy of the menu that fails leaves no folder that stick-restore-menu.sh could take" {
    local real
    # cp stops half way.
    mkstub cp << 'EOF'
mkdir -p -- "${@: -1}" && printf 'menu' > "${@: -1}/grub.cfg"
echo "cp: error reading: Input/output error" >&2
exit 1
EOF
    run_tool stick-copy-menu
    [ "$status" -eq 1 ]
    [ "${lines[-1]}" = "The copy failed, as cp says above. The stick was not changed; run this again." ]
    [ -z "$(ls -A "$COPIES")" ]
    grep -qx 'udisksctl unmount -b /dev/sdb1' "$STUB_LOG"
    # The sums of the stick cannot be read.
    real=$(command -v cp)
    rm "$STUB_BIN/cp"
    # It reads what find and sort give it, as xargs does, so that sort sees no broken pipe.
    mkstub xargs <<< 'cat > /dev/null; exit 123'
    run_tool stick-copy-menu
    [ "$status" -eq 1 ]
    [ "$output" = "Cannot read the stick's menu. The stick was not changed; run this again." ]
    [ -z "$(ls -A "$COPIES")" ]
    [ -n "$real" ]
    run_tool stick-restore-menu
    [ "$output" = "No stick-grub-* folder is in $COPIES, so there is nothing to put back. Nothing was changed." ]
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

@test "A BOOT whose mount is gone at the end, as when the stick was pulled, is not unmounted" {
    local real
    real=$(command -v cp)
    # The mount goes away while the menu is copied.
    mkstub cp << EOF
: > "\$FAKE/mounts"
exec $(printf '%q' "$real") "\$@"
EOF
    run_tool stick-copy-menu
    [ "$status" -eq 0 ]
    run ! grep -q '^udisksctl unmount' "$STUB_LOG"
    [[ "$output" != *"left mounted"* ]]
}

@test "Ctrl-C while BOOT is unmounted at the end does not cut the unmount off" {
    mkstub udisksctl << 'EOF'
case $1 in
    mount) printf '%s\t%s\t%s\n' "$3" "$STICK" "ro,relatime" >> "$FAKE/mounts" ;;
    unmount) kill -INT "$PPID"; sleep 0.2; : > "$FAKE/mounts" ;;
esac
EOF
    run_tool stick-copy-menu
    [ "$status" -eq 0 ]
    [ ! -s "$FAKE/mounts" ]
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

@test "stick-copy-export.sh does not even mount BOOT unless the answer is yes" {
    local dir
    dir=$(make_export)
    ANSWER=no run_tool stick-copy-export "$dir"
    [ "$status" -eq 1 ]
    [[ "$output" == *"Not copied. Nothing was changed." ]]
    run ! grep -q '^udisksctl' "$STUB_LOG"
    stick_untouched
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

@test "stick-copy-export.sh refuses a BOOT mounted read-only, and says so when udisks can mount it only so" {
    local dir
    dir=$(make_export)
    printf '/dev/sdb1\t%s\tro,relatime\n' "$STICK" > "$FAKE/mounts"
    run_tool stick-copy-export "$dir"
    [ "$status" -eq 1 ]
    [[ "$output" == *"BOOT (/dev/sdb1) is mounted read-only at $STICK: unmount it, then run this again. Nothing was changed." ]]
    run ! grep -q '^udisksctl' "$STUB_LOG"
    : > "$FAKE/mounts"
    touch "$FAKE/mount-ro"
    run_tool stick-copy-export "$dir"
    [ "$status" -eq 1 ]
    [[ "$output" == *"udisks could mount BOOT (/dev/sdb1) only read-only: the stick's write-protect switch may be on, or Linux found an error on BOOT. See docs/migration.md, step 2. Nothing was changed." ]]
    grep -qx 'udisksctl unmount -b /dev/sdb1' "$STUB_LOG"
    stick_untouched
}

@test "stick-copy-export.sh writes nothing, and mounts nothing, when the stick changed while it asked" {
    local dir id
    dir=$(make_export)
    # Another stick; then one under the same device name, also without a partition table's UUID.
    LSBLK_SUFFIX=.2 row /dev/sdc "" disk "" "" usb 5ca1ab2e ""
    LSBLK_SUFFIX=.2 row /dev/sdc1 /dev/sdc part BOOT vfat "" 5ca1ab2e "" 5CA1-AB2E
    run_tool stick-copy-export "$dir"
    [ "$status" -eq 1 ]
    [[ "$output" == *"BOOT is not the one it was before the question. Nothing was changed." ]]
    run ! grep -q '^udisksctl' "$STUB_LOG"
    for id in 5ca1ab1e ""; do
        : > "$FAKE/lsblk"
        : > "$FAKE/lsblk.2"
        row /dev/sdb "" disk "" "" usb "$id" ""
        row /dev/sdb1 /dev/sdb part BOOT vfat "" "$id" "" 5CA1-AB1E
        LSBLK_SUFFIX=.2 row /dev/sdb "" disk "" "" usb "${id:+5ca1ab2e}" ""
        LSBLK_SUFFIX=.2 row /dev/sdb1 /dev/sdb part BOOT vfat "" "${id:+5ca1ab2e}" "" 5CA1-AB2E
        : > "$STUB_LOG"
        run_tool stick-copy-export "$dir"
        [ "$status" -eq 1 ]
        [[ "$output" == *"BOOT is not the one it was before the question. Nothing was changed." ]]
        run ! grep -q '^udisksctl' "$STUB_LOG"
    done
    stick_untouched
}

@test "A file that reads back different, or cannot be read back, is not put in place" {
    local dir sha
    dir=$(make_export)
    # Other bytes reach the stick than were written, as on a failing stick.
    mkstub sync << 'EOF'
[[ $1 == -- ]] && printf 'damaged\r\n' > "$2"
exit 0
EOF
    run_tool stick-copy-export "$dir"
    [ "$status" -eq 1 ]
    [[ "$output" == *"kali.cfg read back from the stick differs from what was written, or cannot be read, so it was not put in place, after 0 other file(s). Run this again; if it says so again, the stick may be failing." ]]
    stick_untouched
    [ -z "$(find "$STICK" -name '*.ku-new')" ]
    rm "$STUB_BIN/sync"
    sha=$(command -v sha256sum)
    mkstub sha256sum << EOF
[[ \$(readlink /proc/self/fd/0) != *.ku-new ]] || exit 1
exec $(printf '%q' "$sha") "\$@"
EOF
    run_tool stick-copy-export "$dir"
    [ "$status" -eq 1 ]
    [[ "$output" == *"kali.cfg read back from the stick differs from what was written, or cannot be read, so it was not put in place"* ]]
    stick_untouched
}

@test "A dd without nocache still reads a written file back" {
    local dir
    dir=$(make_export)
    mkstub dd <<< 'exit 1'
    run_tool stick-copy-export "$dir"
    [ "$status" -eq 0 ]
    [ "$(cat "$STICK/multibootusb/grub/kali.cfg")" = $'new kali.cfg\r' ]
}

@test "A file of the export that changed, or cannot be read, after the question is not written" {
    local dir change
    for change in append folder; do
        dir=$(make_export "$BATS_TEST_TMPDIR/export-$change")
        # lsblk's second call comes after the question: kali.cfg changes there.
        if [[ $change == append ]]; then
            mkstub lsblk << EOF
(( \$(grep -c '^lsblk' "\$STUB_LOG") < 2 )) || echo changed >> $(printf '%q' "$dir/kali.cfg")
cat "\$FAKE/lsblk"
EOF
        else
            mkstub lsblk << EOF
if (( \$(grep -c '^lsblk' "\$STUB_LOG") == 2 )); then
    mv $(printf '%q' "$dir/kali.cfg") $(printf '%q' "$dir/kali.old") &&
        mkdir $(printf '%q' "$dir/kali.cfg")
fi
cat "\$FAKE/lsblk"
EOF
        fi
        : > "$STUB_LOG"
        run_tool stick-copy-export "$dir"
        [ "$status" -eq 1 ]
        [[ "$output" == *"Type yes to go on: kali.cfg changed, or cannot be read, since it was checked before the question, so it was not written; 0 file(s) were written before it. Run this again." ]]
        stick_untouched
    done
}

@test "Each file is synced once it is in place, and a failure there stops before the next file" {
    local dir mounted
    dir=$(make_export)
    mkstub sync << 'EOF'
[[ $1 != -f ]]
EOF
    for mounted in script desktop; do
        [[ $mounted == script ]] || printf '/dev/sdb1\t%s\trw,nosuid\n' "$STICK" > "$FAKE/mounts"
        : > "$STUB_LOG"
        run_tool stick-copy-export "$dir"
        [ "$status" -eq 1 ]
        [[ "$output" == *"Type yes to go on: Writing kali.cfg to the stick failed after it was put in place, after 0 other file(s), so the stick may not hold it whole. Do not boot the stick: run this again." ]]
        # grub.cfg, the next file, is not written.
        cmp "$STICK/multibootusb/grub/grub.cfg" <(printf 'menuentry "Kali" {\r\n\tconfigfile /multibootusb/grub/kali.cfg\r\n}\r\n')
        if [[ $mounted == script ]]; then
            grep -qx 'udisksctl unmount -b /dev/sdb1' "$STUB_LOG"
        else
            run ! grep -q '^udisksctl' "$STUB_LOG"
        fi
        printf 'old kali.cfg\r\n' > "$STICK/multibootusb/grub/kali.cfg"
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
    [ -z "$(find "$STICK" -name '*.ku-new')" ]
    rmdir "$STICK/multibootusb/grub/kali.cfg"
    # cp is cut off by Ctrl-C half way.
    mkstub cp << 'EOF'
head -c 3 -- "${@: -2:1}" > "${@: -1}"
kill -INT "$PPID"
EOF
    : > "$STUB_LOG"
    run_tool stick-copy-export "$dir"
    [ "$status" -eq 130 ]
    [ -z "$(find "$STICK" -name '*.ku-new')" ]
    grep -qx 'udisksctl unmount -b /dev/sdb1' "$STUB_LOG"
}

@test "The scripts that write refuse a link anywhere at or under multibootusb/grub, writing nothing" {
    local dir link name
    dir=$(make_export)
    make_copy 20261202-100000 5ca1ab1e "saved menu"
    printf 'mine\n' > "$HOME/mine"
    mkdir "$HOME/folder"
    # A temporary name, a file of the export, a folder of the menu, and the menu's folder itself.
    for link in grub/kali.cfg.ku-new grub/kali.cfg grub/i386-pc grub; do
        rm -rf "$STICK/multibootusb"
        mkdir -p "$STICK/multibootusb/grub/i386-pc"
        printf 'menuentry "Kali" {\r\n\tconfigfile /multibootusb/grub/kali.cfg\r\n}\r\n' \
            > "$STICK/multibootusb/grub/grub.cfg"
        printf 'old kali.cfg\r\n' > "$STICK/multibootusb/grub/kali.cfg"
        printf 'module\n' > "$STICK/multibootusb/grub/i386-pc/linux.mod"
        printf 'other\n' > "$STICK/multibootusb/syslinux.cfg"
        rm -rf "$HOME/grub"
        cp -R "$STICK/multibootusb/grub" "$HOME/grub"
        rm -rf "${STICK:?}/multibootusb/$link"
        if [[ $link == grub ]]; then
            ln -s "$HOME/grub" "$STICK/multibootusb/grub"
        elif [[ $link == */i386-pc ]]; then
            ln -s "$HOME/folder" "$STICK/multibootusb/$link"
        else
            ln -s "$HOME/mine" "$STICK/multibootusb/$link"
        fi
        for name in stick-copy-export stick-restore-menu; do
            : > "$STUB_LOG"
            run_script "$name" "$dir"
            [ "$status" -eq 1 ]
            [ "$output" = "Type yes to go on: BOOT (/dev/sdb1) has a link at or under multibootusb/grub, which this does not follow. Nothing was changed." ] ||
                [[ "$output" == *$'\n'"Type yes to go on: BOOT (/dev/sdb1) has a link at or under multibootusb/grub, which this does not follow. Nothing was changed." ]]
            [ "$(cat "$HOME/mine")" = mine ]
            [ -z "$(ls -A "$HOME/folder")" ]
            [ "$(cat "$HOME/grub/kali.cfg")" = $'old kali.cfg\r' ]
            grep -qx 'udisksctl unmount -b /dev/sdb1' "$STUB_LOG"
        done
    done
}

@test "A link to a file or a folder under multibootusb/grub is refused, and no copy is made" {
    local name
    printf 'outside\r\n' > "$HOME/outside"
    mkdir "$HOME/big"
    # grub.cfg is a link to a file outside BOOT.
    mv "$STICK/multibootusb/grub/grub.cfg" "$HOME/grub.cfg"
    ln -s "$HOME/outside" "$STICK/multibootusb/grub/grub.cfg"
    make_copy 20261202-100000 5ca1ab1e "saved menu"
    for name in "${SCRIPTS[@]}"; do
        run_script "$name" "$(make_export)"
        [ "$status" -eq 1 ]
        [[ "$output" == *"BOOT (/dev/sdb1) has a link at or under multibootusb/grub, which this does not follow. Nothing was changed." ]]
    done
    [ -z "$(find "$COPIES" -mindepth 1 -name 'stick-grub-2*' ! -name 'stick-grub-20261202-100000*')" ]
    [ "$(cat "$HOME/outside")" = $'outside\r' ]
    # A folder under it is a link to a folder outside BOOT.
    rm "$STICK/multibootusb/grub/grub.cfg"
    mv "$HOME/grub.cfg" "$STICK/multibootusb/grub/grub.cfg"
    ln -s "$HOME/big" "$STICK/multibootusb/grub/extra"
    run_tool stick-copy-menu
    [ "$status" -eq 1 ]
    [ "$output" = "BOOT (/dev/sdb1) has a link at or under multibootusb/grub, which this does not follow. Nothing was changed." ]
    [ -z "$(find "$COPIES" -mindepth 1 -name 'stick-grub-2*' ! -name 'stick-grub-20261202-100000*')" ]
    grep -qx 'udisksctl unmount -b /dev/sdb1' "$STUB_LOG"
}

@test "stick-restore-menu.sh takes no copy whose grub.cfg is a link" {
    make_copy 20261202-100000 5ca1ab1e "saved menu"
    mv "$COPIES/stick-grub-20261202-100000/grub.cfg" "$HOME/grub.cfg"
    ln -s "$HOME/grub.cfg" "$COPIES/stick-grub-20261202-100000/grub.cfg"
    run_tool stick-restore-menu
    [ "$status" -eq 1 ]
    [ "$output" = "$COPIES/stick-grub-20261202-100000 holds no grub.cfg, so it is no copy of the menu. Nothing was changed." ]
    run ! grep -q '^udisksctl' "$STUB_LOG"
    stick_untouched
}

@test "An export in a folder whose path has a backslash is taken" {
    local dir
    dir=$(make_export "$BATS_TEST_TMPDIR/ex\\port")
    run_tool stick-copy-export "$dir"
    [ "$status" -eq 0 ]
    [[ "$output" == *"The stick holds the export."* ]]
}

@test "stick-restore-menu.sh puts back the newest copy of this stick, and only what differs" {
    make_copy 20261201-100000 5ca1ab1e "older"
    make_copy 20261202-100000 5ca1ab1e "saved menu"
    make_copy 20261203-100000 5ca1ab2e "another stick's"
    # A copy that stick-copy-menu.sh did not finish is never taken.
    make_copy 20261204-100000.partial 5ca1ab1e "unfinished"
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

@test "stick-restore-menu.sh changes nothing, and mounts nothing, without a copy or without a yes" {
    run_tool stick-restore-menu
    [ "$status" -eq 1 ]
    [ "$output" = "No stick-grub-* folder is in $COPIES, so there is nothing to put back. Nothing was changed." ]
    make_copy 20261202-100000 5ca1ab1e "saved menu"
    ANSWER="" run_tool stick-restore-menu
    [ "$status" -eq 1 ]
    [[ "$output" == *"Not copied. Nothing was changed." ]]
    run ! grep -q '^udisksctl' "$STUB_LOG"
    stick_untouched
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

@test "A stick swapped in while the files are written is neither reported as written nor unmounted" {
    local dir
    dir=$(make_export)
    # From lsblk's third call on, after the writes, BOOT holds another file system.
    mkstub lsblk << 'EOF2'
if (( $(grep -c '^lsblk' "$STUB_LOG") >= 3 )); then
    sed 's/5CA1-AB1E/5CA1-AB2E/' "$FAKE/lsblk"
else
    cat "$FAKE/lsblk"
fi
EOF2
    run_tool stick-copy-export "$dir"
    [ "$status" -eq 1 ]
    [[ "$output" == *"BOOT (/dev/sdb1) is no longer the stick, mounted at $STICK, that the files were written to, so this cannot say which stick holds them."* ]]
    [[ "$output" == *"BOOT (/dev/sdb1) is left mounted, as it may no longer be the stick this script mounted."* ]]
    [[ "$output" != *"The stick holds the export"* ]]
    run ! grep -q '^udisksctl unmount' "$STUB_LOG"
}

@test "The scripts that take no argument stop with their usage, exit 64, before they look for BOOT" {
    local name arg
    for name in stick-copy-menu stick-restore-menu; do
        for arg in --help -h x; do
            : > "$STUB_LOG"
            run_tool "$name" "$arg"
            [ "$status" -eq 64 ]
            [ "$output" = "Usage: $name.sh, which takes no argument. docs/migration.md says what it does." ]
            run ! grep -q '^lsblk\|^udisksctl' "$STUB_LOG"
        done
    done
    stick_untouched
    [ ! -e "$HOME/.local" ]
}

@test "The root among several mounts of one device still tells that this Linux runs from the stick" {
    local name dir
    dir=$(make_export)
    # MOUNTPOINTS joins a device's mounts with an escaped newline; MOUNTPOINT names one of them.
    printf 'NAME="%s" PKNAME="%s" TYPE="crypt" MOUNTPOINT="%s" MOUNTPOINTS="%s"\n' \
        /dev/mapper/root /dev/sdb2 /home '/home\x0a/' >> "$FAKE/lsblk"
    for name in "${SCRIPTS[@]}"; do
        run_script "$name" "$dir"
        [ "$status" -eq 1 ]
        [ "$output" = "A partition of the stick is in use on this PC (/): this Linux runs from the stick, where kernel-updater writes BOOT itself. Use these steps on another Linux PC. Nothing was changed." ]
    done
    run ! grep -q '^udisksctl' "$STUB_LOG"
    # An lsblk older than util-linux 2.37 knows no MOUNTPOINTS: MOUNTPOINT is read instead.
    : > "$FAKE/lsblk"
    default_disks
    row /dev/mapper/root /dev/sdb2 crypt "" ext4 "" "" /
    mkstub lsblk << 'EOF2'
[[ $* != *MOUNTPOINTS* ]] || { echo "lsblk: unknown column: MOUNTPOINTS" >&2; exit 1; }
cat "$FAKE/lsblk"
EOF2
    run_tool stick-copy-menu
    [ "$status" -eq 1 ]
    [ "$output" = "A partition of the stick is in use on this PC (/): this Linux runs from the stick, where kernel-updater writes BOOT itself. Use these steps on another Linux PC. Nothing was changed." ]
    # And with no such partition, the older lsblk finds BOOT as before.
    : > "$FAKE/lsblk"
    default_disks
    run_tool stick-copy-menu
    [ "$status" -eq 0 ]
    [[ "$output" == *"The copy matches the stick." ]]
}

@test "A rerun reads each file from the stick, not the PC's cache, and flushes BOOT before it reports success" {
    local dir name real_sync real_dd real_cp
    dir=$(make_export)
    real_sync=$(command -v sync) real_dd=$(command -v dd) real_cp=$(command -v cp)
    # The flush after kali.cfg is put in place fails, as when the stick was pulled.
    mkstub sync << 'EOF2'
[[ $1 != -f ]]
EOF2
    run_tool stick-copy-export "$dir"
    [ "$status" -eq 1 ]
    [[ "$output" == *"Writing kali.cfg to the stick failed after it was put in place"* ]]
    mkstub sync << EOF2
exec $(printf '%q' "$real_sync") "\$@"
EOF2
    mkstub dd << EOF2
exec $(printf '%q' "$real_dd") "\$@"
EOF2
    cp "$dir/grub.cfg" "$STICK/multibootusb/grub/grub.cfg"
    : > "$STUB_LOG"
    run_tool stick-copy-export "$dir"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Copied 0 changed file(s); the others were on the stick already."* ]]
    grep -qx "dd if=$STICK/multibootusb/grub/kali.cfg iflag=nocache count=0 status=none" "$STUB_LOG"
    grep -qx "dd if=$STICK/multibootusb/grub/grub.cfg iflag=nocache count=0 status=none" "$STUB_LOG"
    grep -qx "sync -f -- $STICK/multibootusb/grub" "$STUB_LOG"
    # When that last flush fails, no success is reported, also when nothing was written.
    mkstub sync << EOF2
[[ \$* != "-f -- $STICK/multibootusb/grub" ]] || exit 1
exec $(printf '%q' "$real_sync") "\$@"
EOF2
    # A copy of the menu as the stick holds it, so that stick-restore-menu.sh writes nothing.
    mkdir -p "$COPIES"
    "$real_cp" -R "$STICK/multibootusb/grub" "$COPIES/stick-grub-20261202-100000"
    printf '5ca1ab1e' > "$COPIES/stick-grub-20261202-100000.stick"
    for name in stick-copy-export stick-restore-menu; do
        : > "$STUB_LOG"
        run_script "$name" "$dir"
        [ "$status" -eq 1 ]
        [[ "$output" == *"Type yes to go on: Writing to the stick failed at the end, after 0 file(s), so the stick may not hold them whole. Do not boot the stick: run this again." ]]
        grep -qx 'udisksctl unmount -b /dev/sdb1' "$STUB_LOG"
    done
}

@test "A file put back that the stick does not hold, read past the PC's cache, is reported as differing" {
    local real_dd
    make_copy 20261202-100000 5ca1ab1e "saved menu"
    real_dd=$(command -v dd)
    # The stick returns other bytes for grub.cfg once its pages are dropped from the cache.
    mkstub dd << EOF2
[[ \$1 != if=*/grub/grub.cfg ]] || printf 'stale\r\n' > "\${1#if=}"
exec $(printf '%q' "$real_dd") "\$@"
EOF2
    run_tool stick-restore-menu
    [ "$status" -eq 1 ]
    [[ "$output" == *"file(s) on the stick differ from the copy: the old menu is not back. Run this again." ]]
    [[ "$output" != *"is the saved one again"* ]]
}

@test "Ctrl-C while the menu is copied, or before the copy gets its name, leaves nothing behind" {
    mkstub cp << 'EOF2'
mkdir -p -- "${@: -1}" && printf 'menu' > "${@: -1}/grub.cfg"
kill -INT "$PPID"
sleep 1
EOF2
    run_tool stick-copy-menu
    [ "$status" -eq 130 ]
    [ -z "$(ls -A "$COPIES")" ]
    grep -qx 'udisksctl unmount -b /dev/sdb1' "$STUB_LOG"
    # Ctrl-C once the note of the stick is written, as the copy is named: mv does nothing.
    rm "$STUB_BIN/cp"
    mkstub mv << EOF2
if [[ \$* == *.partial* ]]; then
    kill -INT "\$PPID"
    sleep 1
    exit 0
fi
exec $(printf '%q' "$(command -v mv)") "\$@"
EOF2
    : > "$STUB_LOG"
    run_tool stick-copy-menu
    [ "$status" -eq 130 ]
    grep -q '^mv -T -- .*\.partial' "$STUB_LOG"
    [ -z "$(ls -A "$COPIES")" ]
    grep -qx 'udisksctl unmount -b /dev/sdb1' "$STUB_LOG"
}

@test "A grub.cfg that cannot be read once the copies were checked stops the script, printing no empty sum" {
    local real_sha
    real_sha=$(command -v sha256sum)
    # sha256sum on stdin, as the last sums read grub.cfg, fails; on named files, as the
    # comparison of the folders before them reads, it works.
    mkstub sha256sum << EOF2
(( \$# > 0 )) || exit 1
exec $(printf '%q' "$real_sha") "\$@"
EOF2
    run_tool stick-copy-menu
    [ "$status" -eq 1 ]
    [[ "$output" == *"Cannot read $STICK/multibootusb/grub/grub.cfg." ]]
    [[ "$output" != *"SHA-256 on the stick: "$'\n'* && "$output" != *"The copy matches the stick."* ]]
    grep -qx 'udisksctl unmount -b /dev/sdb1' "$STUB_LOG"
}
