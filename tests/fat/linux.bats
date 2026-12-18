#!/usr/bin/env bats
# -------------------------------------------------------
# kernel-updater's Linux scripts on real FAT
#
# As root in ci/system, on the synthetic stick of fat.bash, runs tools/linux/stick-*.sh with the
# real lsblk and findmnt, an lsblk that shows the loop device as a USB disk, and a udisksctl that
# mounts with mount and umount, as udisks does: the copy of the menu matches the stick and leaves
# it as it was; the export and the restored menu land whole, leave no temporary file, and leave
# the volume clean, as fsck.vfat and its flags byte say; and a stick with partition 2 in use is
# refused. A stub id says the user is not root, so that the scripts run.
# -------------------------------------------------------

# shellcheck disable=SC2030,SC2031 # each test runs in a subshell of its own, so do its exports
load ../helpers
load fat

setup_file() {
    fat_enabled || return 0
    make_stick
}

teardown_file() {
    fat_enabled || return 0
    remove_stick
}

setup() {
    fat_only
    stub_init
    fresh_partition
    export HOME="$BATS_TEST_TMPDIR/home" XDG_DATA_HOME="" MEDIA="$BATS_TEST_TMPDIR/media"
    mkdir -p "$HOME" "$MEDIA"
    COPIES="$HOME/.local/share/kernel-updater/stick-grub"
    # The real lsblk, with the stick's loop device shown as a disk on USB.
    printf -v REAL_LSBLK '%q' "$(command -v lsblk)"
    mkstub lsblk << EOF
$REAL_LSBLK "\$@" | sed '/^NAME="${STICK_LOOP//\//\\/}" /{s/TYPE="loop"/TYPE="disk"/;s/TRAN="[^"]*"/TRAN="usb"/}'
EOF
    # No VM runs, whatever runs the job.
    mkstub pgrep <<< 'exit 1'
    # The scripts refuse root; udisks would mount as the user.
    mkstub id << 'EOF'
[[ $* == -u ]] && { echo 1000; exit 0; }
exec /usr/bin/id "$@"
EOF
    # udisksctl mount and unmount, with mount and umount under MEDIA.
    mkstub udisksctl << 'EOF'
case $1 in
    mount)
        opts=rw
        [[ " $* " == *" -o ro "* ]] && opts=ro
        mkdir -p "$MEDIA/BOOT"
        mount -t vfat -o "$opts" "$3" "$MEDIA/BOOT" && echo "Mounted $3 at $MEDIA/BOOT" ;;
    unmount) umount "$3" && echo "Unmounted $3." ;;
    *) exit 2 ;;
esac
EOF
}

teardown() {
    fat_enabled || return 0
    unmount_under "$BATS_TEST_TMPDIR"
}

# Run tools/linux/NAME.sh as root, the stubs first on PATH, the id stub among them, and yes on
# stdin; the other arguments follow the script's name.
run_tool() {
    local name=$1
    shift
    run env PATH="$STUB_BIN:$PATH" bash "$REPO_DIR/tools/linux/$name.sh" "$@" <<< yes
    # What the script said, and the stick as it saw it, in the TAP output of a failure.
    local line
    for line in "${lines[@]}"; do
        printf '# %s: %s\n' "$name" "$line"
    done >&3
    env PATH="$STUB_BIN:$PATH" lsblk -P -p -o NAME,PKNAME,TYPE,LABEL,FSTYPE,TRAN,PTUUID,MOUNTPOINT |
        grep -F "$STICK_LOOP" | sed 's/^/# lsblk: /' >&3 || true
}

# Fail unless partition 1 is mounted nowhere, fsck.vfat finds nothing to repair and its flags
# byte says it was unmounted cleanly.
p1_clean() {
    [ -z "$(findmnt -n -S "${STICK_LOOP}p1")" ]
    fsck_clean "${STICK_LOOP}p1"
    [ "$(fat_flags)" -eq 0 ]
}

@test "stick-copy-menu.sh copies the menu of a real FAT stick whole, and leaves the stick as it was" {
    local before copy view
    before=$(p1_sum)
    run_tool stick-copy-menu
    [ "$status" -eq 0 ]
    [[ "$output" == *"Copied BOOT (${STICK_LOOP}p1) multibootusb/grub to: $COPIES/stick-grub-"* ]]
    [[ "$output" == *"The copy matches the stick." ]]
    [ "$(p1_sum)" = "$before" ]
    p1_clean
    copy=$(find "$COPIES" -mindepth 1 -maxdepth 1 -type d -name 'stick-grub-*')
    [ "$(cat "$copy.stick")" = "$STICK_PTUUID" ]
    view=$(mount_p1 ro "$BATS_TEST_TMPDIR")
    diff -r "$view/multibootusb/grub" "$copy"
}

@test "stick-copy-export.sh writes an export onto a real FAT stick and leaves the volume clean" {
    local dir="$BATS_TEST_TMPDIR/export" name view
    mkdir -p "$dir"
    printf 'new kali.cfg\r\n' > "$dir/kali.cfg"
    printf 'new grub.cfg\r\n' > "$dir/grub.cfg"
    printf '%s\n' "kernel-updater export" "" "     kali.cfg" "     grub.cfg" > "$dir/DEPLOY.txt"
    for name in kali.cfg grub.cfg; do
        (cd "$dir" && sha256sum "$name") >> "$dir/SHA256SUMS"
    done
    run_tool stick-copy-export "$dir"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Copied 2 changed file(s)"* ]]
    p1_clean
    view=$(mount_p1 ro "$BATS_TEST_TMPDIR")
    cmp "$dir/kali.cfg" "$view/multibootusb/grub/kali.cfg"
    cmp "$dir/grub.cfg" "$view/multibootusb/grub/grub.cfg"
    [ -z "$(find "$view" -iname '*.ku-new')" ]
}

@test "stick-restore-menu.sh puts the saved menu back on a real FAT stick" {
    local view
    run_tool stick-copy-menu
    [ "$status" -eq 0 ]
    view=$(mount_p1 rw "$BATS_TEST_TMPDIR")
    printf 'changed\r\n' > "$view/multibootusb/grub/grub.cfg"
    printf 'written by a run\r\n' > "$view/multibootusb/grub/kali.cfg"
    umount "$view"
    run_tool stick-restore-menu
    [ "$status" -eq 0 ]
    [[ "$output" == *"Copied 1 changed file(s)"* ]]
    [[ "$output" == *"The stick's grub.cfg is the saved one again." ]]
    p1_clean
    view=$(mount_p1 ro "$BATS_TEST_TMPDIR")
    cmp <(printf "%s" "$STICK_GRUB_CFG") "$view/multibootusb/grub/grub.cfg"
    [ -f "$view/multibootusb/grub/kali.cfg" ]
}

@test "A real stick whose partition 2 is mounted as data still has its menu copied" {
    mkdir -p "$BATS_TEST_TMPDIR/p2"
    mount "${STICK_LOOP}p2" "$BATS_TEST_TMPDIR/p2"
    run_tool stick-copy-menu
    [ "$status" -eq 0 ]
    [[ "$output" == *"The copy matches the stick." ]]
    # Partition 2 stays mounted, as it was, and partition 1 is unmounted again.
    [ "$(findmnt -n -S "${STICK_LOOP}p2" -o TARGET)" = "$BATS_TEST_TMPDIR/p2" ]
    [ -z "$(findmnt -n -S "${STICK_LOOP}p1")" ]
}

@test "The read-back sees a change on the real FAT stick that the PC's cache does not hold" {
    local view file marker offset want
    view=$(mount_p1 rw "$BATS_TEST_TMPDIR")
    file=$view/ku-read-back.cfg
    marker=ku-read-back-5ca1ab1e-0000-4000-8000-000000000d15
    printf '%s\n' "$marker" > "$file"
    sync -- "$file"
    [ "$(cat "$file")" = "$marker" ]
    # Change the file's first bytes on the device, behind the cache of the mounted file.
    offset=$(grep -obUaF "$marker" "${STICK_LOOP}p1" | head -n 1 | cut -d : -f 1)
    [ -n "$offset" ]
    printf 'KU' | dd of="${STICK_LOOP}p1" bs=1 seek="$offset" conv=notrunc oflag=sync status=none
    want=$(printf 'KU%s\n' "${marker#ku}" | sha256sum | cut -d ' ' -f 1)
    printf '# dd nocache: %s\n' "$(dd if="$file" iflag=nocache count=0 status=none 2>&1 || echo "status $?")" >&3
    run bash -c '. "$1"; ks_sum_stick "$2"' _ "$REPO_DIR/tools/linux/stick.sh" "$file"
    [ "$status" -eq 0 ]
    [ "$output" = "$want" ]
    rm -f -- "$file"
    umount "$view"
    p1_clean
}
