# shellcheck shell=bash
# kernel-updater: what the stick-*.sh scripts beside this file share. They are the steps on a
# Linux PC that docs/migration.md gives beside the Windows ones: copy the stick's menu, copy an
# export onto the stick, and put the menu back. Each finds the stick's BOOT by its label, mounts
# it through udisks as the user, without root, refuses with a plain sentence when it is not
# there, and changes nothing else. A Linux PC here is any Linux but the one the stick runs.

set -Eeuo pipefail
shopt -s inherit_errexit

# The stick's BOOT once ks_find_boot found it: the partition, its disk, what tells the stick
# apart from another one, the partition table's UUID (lsblk's PTUUID), and the UUID of BOOT's
# file system, which tells this BOOT apart from another stick's of the same name.
KS_DEV="" KS_DISK="" KS_ID="" KS_UUID=""
# Where BOOT is mounted, whether this script mounted it, so that it unmounts it at the end, and
# the temporary file ks_put is writing, which the end removes when a stop or a signal cut it off.
KS_MNT="" KS_MOUNTED=0 KS_TMP=""
# Whether a failed flush was reported already, so that the exit says it only once.
KS_FLUSH_SAID=0

# Print MESSAGE on stderr and stop the script with exit status 1.
ks_stop() {
    printf '%s\n' "$*" >&2
    exit 1
}

# At the end, however the script ends: remove the temporary file a write left, and when this
# script mounted BOOT, write what is cached to the stick and unmount it, but only while it is
# still the BOOT this script mounted (ks_ours). Each step that fails says so and sets the exit
# status to 1.
ks_exit() {
    local status=$?
    trap - EXIT
    if [[ -n $KS_TMP ]]; then
        rm -f -- "$KS_TMP" 2> /dev/null || true
        KS_TMP=""
    fi
    if (( KS_MOUNTED )); then
        KS_MOUNTED=0
        if ! ks_ours; then
            echo "BOOT ($KS_DEV) is left mounted, since it is no longer just the one this" \
                "script mounted. Eject it in the file manager before you unplug the stick." >&2
            (( status )) || status=1
        elif ! ks_flush; then
            ks_flush_said
            (( status )) || status=1
        elif ! udisksctl unmount -b "$KS_DEV" > /dev/null; then
            echo "BOOT ($KS_DEV) could not be unmounted, as udisksctl says above. Close what" \
                "uses it, then eject it in the file manager before you unplug the stick." >&2
            status=1
        fi
    fi
    exit "$status"
}
trap ks_exit EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

# Stop unless every TOOL is on PATH, naming the package that has it.
ks_need() {
    local tool pkg
    for tool in "$@"; do
        command -v "$tool" > /dev/null && continue
        case $tool in
            udisksctl) pkg=udisks2 ;;
            lsblk | findmnt) pkg=util-linux ;;
            pgrep) pkg=procps ;;
            find | xargs) pkg=findutils ;;
            *) pkg=coreutils ;;
        esac
        ks_stop "$tool is not installed: install the package $pkg, then run this again." \
            "Nothing was changed."
    done
}

# Stop when the script runs as root: it reaches BOOT through udisks as the user, and keeps the
# copies of the menu in the user's own folder.
ks_not_root() {
    if [[ $(id -u) == 0 ]]; then
        ks_stop "Run this as your own user, not as root or with sudo: udisks mounts the stick" \
            "for you. Nothing was changed."
    fi
}

# Return the folder where the copies of the menu are kept, whether it exists or not:
# kernel-updater/stick-grub in XDG_DATA_HOME, ~/.local/share by default.
ks_copy_folder() {
    local data=${XDG_DATA_HOME:-}
    if [[ -z $data ]]; then
        [[ -n ${HOME:-} ]] || ks_stop "HOME is not set, so there is no folder for the copies" \
            "of the menu. Nothing was changed."
        data=$HOME/.local/share
    fi
    printf '%s\n' "$data/kernel-updater/stick-grub"
}

# Stop while a VM runs on this PC: it may run Kali from the stick, which then must not be
# mounted here too. VirtualBox hides from the user which devices it has open, so the check
# looks for the VM's process instead: VirtualBox's, VMware's or QEMU's, which libvirt and GNOME
# Boxes start as qemu-kvm on some systems. Stops too when pgrep fails, as then no one can tell.
ks_no_vm() {
    local vm status=0
    vm=$(pgrep -l -x 'VirtualBoxVM|VBoxHeadless|vmware-vmx|qemu-system-.*|qemu-kvm') ||
        status=$?
    case $status in
        0)
            vm=${vm%%$'\n'*}
            ks_stop "A VM runs on this PC (${vm#* }), and it may have the stick: shut it down," \
                "then run this again. Nothing was changed." ;;
        1) ;;
        *) ks_stop "pgrep failed, so this cannot tell whether a VM runs on this PC and has the" \
            "stick. Nothing was changed." ;;
    esac
}

# Return 0 when MOUNTPOINT is one a running Linux runs from: the root, swap, a system folder
# such as /boot, /usr or /home, or the medium of a live system. A data mount, as under /media,
# /run/media or /mnt, is none.
ks_system_mount() {
    [[ $1 == / || $1 == '[SWAP]' ]] ||
        [[ $1 =~ ^/(boot|usr|var|home|etc|opt|srv|root|lib/live|run/live)(/|$) ]]
}

# Find the stick's BOOT: the one partition labelled BOOT, FAT or NTFS, on a USB disk that this
# Linux does not run from, while no VM runs here (ks_no_vm). Sets KS_DEV, KS_DISK, KS_ID and
# KS_UUID, or stops with the sentence that says why there is none. Changes nothing.
ks_find_boot() {
    local line key value row=0 i up hops list
    ks_no_vm
    local -a name=() parent=() type=() label=() fstype=() tran=() ptuuid=() mnt=() uuid=()
    local -a found=()
    local -A index=()
    list=$(lsblk -P -p -o NAME,PKNAME,TYPE,LABEL,FSTYPE,TRAN,PTUUID,MOUNTPOINT,UUID) ||
        ks_stop "lsblk failed, as it says above, so this cannot look for BOOT. Nothing was changed."
    while IFS= read -r line; do
        while [[ $line =~ ^\ *([A-Z:-]+)=\"([^\"]*)\"(.*)$ ]]; do
            key=${BASH_REMATCH[1]} value=${BASH_REMATCH[2]} line=${BASH_REMATCH[3]}
            printf -v value '%b' "$value"
            case $key in
                NAME) name[row]=$value ;;
                PKNAME) parent[row]=$value ;;
                TYPE) type[row]=$value ;;
                LABEL) label[row]=$value ;;
                FSTYPE) fstype[row]=$value ;;
                TRAN) tran[row]=$value ;;
                PTUUID) ptuuid[row]=$value ;;
                MOUNTPOINT) mnt[row]=$value ;;
                UUID) uuid[row]=$value ;;
            esac
        done
        [[ -n ${name[row]:-} ]] || continue
        [[ -n ${index[${name[row]}]+set} ]] || index[${name[row]}]=$row
        [[ ${label[row]:-} == BOOT && ${type[row]:-} == part ]] && found+=("$row")
        row=$((row + 1))
    done <<< "$list"
    # Only a BOOT on a USB disk counts: the PC's own disk may hold one too, as Ubuntu's /boot.
    # A partition listed under two parents shows twice; it is still one.
    local -A usb=() other=()
    for i in "${found[@]}"; do
        up=""
        [[ -z ${parent[i]:-} ]] || up=${index[${parent[i]}]:-}
        if [[ -n $up && ${type[up]:-} == disk && ${tran[up]:-} == usb ]]; then
            usb[${name[i]}]=$i
        else
            other[${name[i]}]=$i
        fi
    done
    if (( ${#usb[@]} == 0 && ${#other[@]} > 0 )); then
        for i in "${other[@]}"; do
            break
        done
        ks_stop "BOOT (${name[i]}) is not on a USB disk, so it is not the stick. Plug the stick" \
            "in, then run this again. Nothing was changed."
    fi
    if (( ${#usb[@]} == 0 )); then
        ks_stop "No BOOT was found on this PC. Looked for a partition labelled BOOT on a USB" \
            "disk. Plug the stick in, then run this again. Nothing was changed."
    fi
    if (( ${#usb[@]} > 1 )); then
        ks_stop "More than one partition on USB is labelled BOOT, so this cannot tell which is" \
            "the stick: unplug the others and run this again. Nothing was changed."
    fi
    # Set KS_* only once every check passed: a stop after the question unmounts KS_DEV, which
    # must stay the BOOT this script mounted.
    local dev disk fs id fsid
    for i in "${usb[@]}"; do
        break
    done
    dev=${name[i]} disk=${parent[i]:-} fs=${fstype[i]:-} id=${ptuuid[i]:-} fsid=${uuid[i]:-}
    up=${index[$disk]}
    [[ -n $id ]] || id=${ptuuid[up]:-}
    case $fs in
        vfat | ntfs | ntfs3) ;;
        *) ks_stop "BOOT ($dev) is ${fs:-of no known type}, not FAT or NTFS, so it is not the" \
            "MultiBootUSB stick. Nothing was changed." ;;
    esac
    # Kali on the stick, booted natively, runs from the stick's partitions: there kernel-updater
    # writes BOOT itself, and a second writer must stay away. A mount this system runs from, of
    # the stick or of a device on it, tells; a data partition the desktop mounted does not, nor
    # an unlocked partition of the stick that is not mounted, as neither writes BOOT.
    for (( i = 0; i < row; i++ )); do
        ks_system_mount "${mnt[i]:-}" || continue
        up=${name[i]} hops=0
        while [[ -n $up && $up != "$disk" ]] && (( hops++ < 16 )); do
            up=${index[$up]:+${parent[${index[$up]}]:-}}
        done
        if [[ $up == "$disk" ]]; then
            ks_stop "${name[i]} on the stick is in use on this PC (${mnt[i]}): this Linux runs" \
                "from the stick, where kernel-updater writes BOOT itself. Use these steps on" \
                "another Linux PC. Nothing was changed."
        fi
    done
    KS_DEV=$dev KS_DISK=$disk KS_ID=$id KS_UUID=$fsid
}

# Print each mount of the device DEV as a line of its options, a tab and its mount point, which
# comes last so that a tab in it stays.
ks_mounts() {
    local line target options
    while IFS= read -r line; do
        target="" options=""
        while [[ $line =~ ^\ *([A-Z-]+)=\"([^\"]*)\"(.*)$ ]]; do
            line=${BASH_REMATCH[3]}
            case ${BASH_REMATCH[1]} in
                TARGET) printf -v target '%b' "${BASH_REMATCH[2]}" ;;
                OPTIONS) options=${BASH_REMATCH[2]} ;;
            esac
        done
        if [[ -n $target ]]; then
            printf '%s\t%s\n' "$options" "$target"
        fi
    done < <(findmnt -P -n -o TARGET,OPTIONS -S "$1" || true)
}

# Print the UUID of the file system on the device DEV, as lsblk reads it now; return 1 when
# lsblk lists no DEV, and 2 when lsblk fails.
ks_fs_uuid() {
    local line list
    list=$(lsblk -P -p -o NAME,UUID 2> /dev/null) || return 2
    while IFS= read -r line; do
        if [[ $line =~ ^NAME=\"([^\"]*)\"\ UUID=\"([^\"]*)\" && ${BASH_REMATCH[1]} == "$1" ]]; then
            printf '%s\n' "${BASH_REMATCH[2]}"
            return 0
        fi
    done <<< "$list"
    return 1
}

# Return 0 while KS_DEV is still the BOOT that ks_find_boot found, mounted once, at KS_MNT, and
# lsblk lists no other file system on it: a stick that took its name has one of its own.
ks_ours() {
    local -a mounts=()
    local fsid status=0
    mapfile -t mounts < <(ks_mounts "$KS_DEV")
    (( ${#mounts[@]} == 1 )) && [[ ${mounts[0]#*$'\t'} == "$KS_MNT" ]] || return 1
    fsid=$(ks_fs_uuid "$KS_DEV") || status=$?
    case $status in
        0) [[ $fsid == "$KS_UUID" ]] ;;
        1) return 0 ;;
        *) return 1 ;;
    esac
}

# Set KS_MNT to where BOOT is mounted, mounting it through udisks first when it is not, read-only
# when MODE is ro. A mount there already is used as it is, and stays; one this script made is
# unmounted at its exit. Stops when BOOT is mounted more than once, read-only for a MODE of rw,
# or cannot be mounted, and when it holds no multibootusb/grub/grub.cfg.
ks_mount() {
    local mode=$1 target options
    local -a mounts=() opts=()
    mapfile -t mounts < <(ks_mounts "$KS_DEV")
    if (( ${#mounts[@]} > 1 )); then
        ks_stop "BOOT ($KS_DEV) is mounted more than once: unmount it, then run this again." \
            "Nothing was changed."
    fi
    if (( ${#mounts[@]} == 0 )); then
        [[ $mode == ro ]] && opts=(-o ro)
        # udisksctl writes its errors, and any password prompt of polkit, to the terminal.
        if ! udisksctl mount -b "$KS_DEV" "${opts[@]}" > /dev/null; then
            ks_stop "BOOT ($KS_DEV) cannot be mounted, as udisksctl says above. If the stick" \
                "was unplugged without being ejected, see docs/migration.md, step 2. Nothing" \
                "was changed."
        fi
        KS_MOUNTED=1
        mapfile -t mounts < <(ks_mounts "$KS_DEV")
        (( ${#mounts[@]} == 1 )) || ks_stop "udisks mounted BOOT ($KS_DEV), but not once" \
            "where findmnt sees it. Nothing was changed."
    fi
    options=${mounts[0]%%$'\t'*} target=${mounts[0]#*$'\t'}
    KS_MNT=$target
    if [[ $mode == rw && ,$options, == *,ro,* ]]; then
        ks_stop "BOOT ($KS_DEV) is mounted read-only at $target: unmount it, then run this" \
            "again. Nothing was changed."
    fi
    if [[ ! -f $KS_MNT/multibootusb/grub/grub.cfg ]]; then
        ks_stop "BOOT ($KS_DEV) holds no multibootusb/grub/grub.cfg, so it is not the" \
            "MultiBootUSB stick. Nothing was changed."
    fi
}

# Write what is cached for BOOT's file system to the stick, the renames of ks_put included,
# whoever mounted it. Returns 1 when that fails, as on an I/O error or an unplug.
ks_flush() {
    [[ -z $KS_MNT ]] || sync -f -- "$KS_MNT/."
}

# Say, once, that a ks_flush failed: the stick may not hold what was written.
ks_flush_said() {
    (( KS_FLUSH_SAID )) && return 0
    KS_FLUSH_SAID=1
    echo "Writing to BOOT ($KS_DEV) failed at the end, so the stick may not hold the files." \
        "Do not boot it: plug it in again and run this again." >&2
}

# Stop after a failed ks_flush, saying so.
ks_flush_failed() {
    ks_flush_said
    exit 1
}

# Say how to unplug the stick safely: power it off when this script unmounted BOOT, or else
# eject BOOT, which stays mounted as it was.
ks_unplug_hint() {
    if (( KS_MOUNTED )); then
        printf '%s\n' "BOOT is unmounted at the end. Before you unplug the stick, run:" \
            "  udisksctl power-off -b $KS_DISK"
    else
        echo "BOOT stays mounted at $KS_MNT, as it was: eject it in the file manager before" \
            "you unplug the stick."
    fi
}

# Print the SHA-256 of FILE, or return 1, quietly, when it cannot be read. Reads it on stdin, so
# that no name is escaped in what sha256sum prints.
ks_sum() {
    local sum
    sum=$(sha256sum 2> /dev/null < "$1") || return 1
    printf '%s\n' "${sum%% *}"
}

# Print the SHA-256 of FILE, or stop when it cannot be read, so that two unreadable files never
# pass for equal.
ks_sha256() {
    ks_sum "$1" || ks_stop "Cannot read $1."
}

# Print the SHA-256 of the synced FILE as the stick holds it, or return 1 when it cannot be read.
# First ask the kernel to drop the file's pages from its cache, with dd's nocache, which is
# posix_fadvise DONTNEED: advice, which the pages of a synced file follow, so that the read that
# follows comes from the stick. A dd without nocache leaves the cache, and the read is plain.
# No O_DIRECT: its alignment rules differ between file systems and dd builds.
ks_sum_stick() {
    dd if="$1" iflag=nocache count=0 status=none 2> /dev/null || true
    ks_sum "$1"
}

# Print the SHA-256 and relative path of every file under DIR, sorted, so that two folders hold
# the same files when the lists are equal. Returns 1 when one cannot be listed or read.
ks_tree_sums() {
    (cd -- "$1" && find . -type f -print0 | LC_ALL=C sort -z | xargs -0 -r sha256sum --)
}

# Write the file SOURCE to DEST on the stick, with the SHA-256 WANT that was checked before the
# question: into DEST.ku-new, synced, read back from the stick (ks_sum_stick) and only when it
# has WANT renamed into place, so that DEST is whole, old or new, and new only once checked.
# Returns 4 when SOURCE cannot be read and 3 when it changed, writing nothing; 5 when the stick
# cannot be read back, 2 when what it holds differs, and 1 when a step fails, leaving DEST as it
# was and no DEST.ku-new where it can.
ks_put() {
    local source=$1 dest=$2 want=$3 have status=0
    have=$(ks_sum "$source") || return 4
    [[ $have == "$want" ]] || return 3
    mkdir -p -- "${dest%/*}" || return 1
    KS_TMP=$dest.ku-new
    if ! cp -- "$source" "$KS_TMP" || ! sync -- "$KS_TMP"; then
        status=1
    elif ! have=$(ks_sum_stick "$KS_TMP"); then
        status=5
    elif [[ $have != "$want" ]]; then
        status=2
    elif ! mv -T -f -- "$KS_TMP" "$dest"; then
        status=1
    fi
    if (( status )); then
        rm -f -- "$KS_TMP" || true
    fi
    KS_TMP=""
    return "$status"
}

# Stop after ks_put returned STATUS for the file NAME, with COPIED files written before it.
ks_put_failed() {
    case $1 in
        2) ks_stop "$2 read back from the stick differs from what was written, so it was not put" \
            "in place, after $3 other file(s). Run this again; if it says so again, the stick" \
            "may be failing." ;;
        3) ks_stop "$2 changed since it was checked before the question, so it was not written;" \
            "$3 file(s) were written before it. Run this again." ;;
        4) ks_stop "$2 cannot be read, so it was not written; $3 file(s) were written before" \
            "it. Run this again." ;;
        5) ks_stop "$2 could not be read back from the stick, so it was not put in place, after" \
            "$3 other file(s). Run this again; if it says so again, the stick may be failing." ;;
    esac
    ks_stop "The copy failed at $2, after $3 file(s): run this again. Each file on the stick is" \
        "whole, the old or the new one."
}

# Ask QUESTION and stop unless the answer, read from stdin, is yes.
ks_confirm() {
    local answer=""
    printf '%s ' "$1"
    IFS= read -r answer || true
    [[ $answer == yes ]] || ks_stop "Not copied. Nothing was changed."
}

# Stop unless BOOT is still the one ks_find_boot found, with the same file system, and where
# ks_mount found it: the question before a write may wait long, and the stick may be another
# one by then, also one of the same device name and without a partition table's UUID.
ks_same_boot() {
    local dev=$KS_DEV disk=$KS_DISK id=$KS_ID fsid=$KS_UUID
    ks_find_boot
    if [[ $KS_DEV != "$dev" || $KS_DISK != "$disk" || $KS_ID != "$id" ||
        $KS_UUID != "$fsid" ]] || ! ks_ours; then
        KS_DEV=$dev KS_DISK=$disk KS_ID=$id KS_UUID=$fsid
        ks_stop "BOOT is not the one it was before the question. Nothing was changed."
    fi
}
