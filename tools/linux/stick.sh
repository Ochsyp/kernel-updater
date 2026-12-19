# shellcheck shell=bash
# kernel-updater: what the stick-*.sh scripts beside this file share. They are the steps on a
# Linux PC that docs/migration.md gives beside the Windows ones: copy the stick's menu, copy an
# export onto the stick, and put the menu back. Each finds the stick's BOOT by its label, refuses
# with a plain sentence when it is not there, asks before it writes, mounts BOOT through udisks
# as the user, without root, and changes nothing else. The two that write take only a FAT BOOT.
# A Linux PC here is any Linux but the one the stick runs.

set -euo pipefail
shopt -s inherit_errexit

# The stick's BOOT once ks_find_boot found it: the partition, its disk, its file system's type,
# and what tells this stick apart from another one: the partition table's UUID (lsblk's PTUUID)
# and the UUID of BOOT's file system.
KS_DEV="" KS_DISK="" KS_FS="" KS_ID="" KS_UUID=""
# Where BOOT is mounted, whether this script mounted it, the temporary file ks_put is writing, and
# what of the user's a script is making, removed when the script ends before it is whole.
KS_MNT="" KS_MOUNTED=0 KS_TMP=""
KS_PARTIAL=()
# The files ks_copy_files writes, in order, their SHA-256 sums, and how many it wrote.
KS_FILES=()
declare -A KS_SUMS=()
KS_COPIED=0

ks_stop() {
    printf '%s\n' "$*" >&2
    exit 1
}

# At the end, however the script ends, and with signals ignored so that it runs to its end:
# remove the temporary file a write left and what KS_PARTIAL names, and unmount BOOT when this
# script mounted it and it is still the BOOT it mounted (ks_ours). Says so, and sets the exit
# status to 1, when BOOT stays mounted; says nothing when it is gone, as when the stick was
# pulled.
ks_exit() {
    local status=$?
    # Signals first: one that came between the two would end the script here, past the unmount.
    trap '' HUP INT TERM
    trap - EXIT
    if [[ -n $KS_TMP ]]; then
        rm -f -- "$KS_TMP" 2> /dev/null || true
    fi
    if (( ${#KS_PARTIAL[@]} )); then
        rm -rf -- "${KS_PARTIAL[@]}" 2> /dev/null || true
    fi
    if (( KS_MOUNTED )); then
        if ks_ours; then
            if ! udisksctl unmount -b "$KS_DEV" > /dev/null; then
                echo "BOOT ($KS_DEV) could not be unmounted, as udisksctl says above. Close what" \
                    "uses it, then eject it in the file manager before you unplug the stick." >&2
                (( status )) || status=1
            fi
        elif [[ -n $(ks_mounts "$KS_DEV") ]]; then
            echo "BOOT ($KS_DEV) is left mounted, as it may no longer be the stick this script" \
                "mounted. Eject it in the file manager before you unplug the stick." >&2
            (( status )) || status=1
        fi
    fi
    exit "$status"
}
trap ks_exit EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

# Stop unless every TOOL is on PATH.
ks_need() {
    local tool
    for tool in "$@"; do
        command -v "$tool" > /dev/null && continue
        [[ $tool != udisksctl ]] || ks_stop "udisksctl is not installed: install the package" \
            "udisks2, then run this again. Nothing was changed."
        ks_stop "$tool is not installed: install it, then run this again. Nothing was changed."
    done
}

# Stop with a usage error, exit 64, when a script that takes no argument got one: an option such
# as --help must not run the step.
ks_no_args() {
    if (( $# > 0 )); then
        echo "Usage: ${0##*/}, which takes no argument. docs/migration.md says what it does." >&2
        exit 64
    fi
}

# Stop when the script runs as root: it reaches BOOT through udisks as the user, and keeps the
# copies of the menu in the user's own folder.
ks_not_root() {
    if [[ $(id -u) == 0 ]]; then
        ks_stop "Run this as your own user, not as root or with sudo: udisks mounts the stick" \
            "for you. Nothing was changed."
    fi
}

# Print the folder where the copies of the menu are kept, whether it exists or not.
ks_copy_folder() {
    [[ -n ${HOME:-} ]] || ks_stop "HOME is not set, so there is no folder for the copies of the" \
        "menu. Nothing was changed."
    printf '%s\n' "$HOME/.local/share/kernel-updater/stick-grub"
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

# Read LINE, KEY="value" pairs as lsblk -P and findmnt -P print them, into the associative array
# named ARRAY, decoding the \x escapes of the values.
# shellcheck disable=SC2034,SC2004 # ks_into names the caller's associative array
ks_fields() {
    local line=$1 value
    local -n ks_into=$2
    ks_into=()
    while [[ $line =~ ^\ *([A-Z:-]+)=\"([^\"]*)\"(.*)$ ]]; do
        line=${BASH_REMATCH[3]}
        printf -v value '%b' "${BASH_REMATCH[2]}"
        ks_into[${BASH_REMATCH[1]}]=$value
    done
}

# Return 0 when MOUNTPOINT is one a running Linux runs from: the root, swap, /boot, /usr, or the
# medium of a live system. A data mount, as under /media, /run/media or /mnt, is none.
ks_system_mount() {
    [[ $1 == / || $1 == '[SWAP]' || $1 =~ ^/(boot|usr|run/live|lib/live)(/|$) ]]
}

# Print the first of the mount points MOUNTS, one per line, that ks_system_mount takes, or return
# 1 when there is none.
ks_system_mounts() {
    local mount
    while IFS= read -r mount; do
        if ks_system_mount "$mount"; then
            printf '%s\n' "$mount"
            return 0
        fi
    done <<< "$1"
    return 1
}

# Find the stick's BOOT: the one partition labelled BOOT, FAT or NTFS, on a USB disk that this
# Linux does not run from, while no VM runs here (ks_no_vm). Sets KS_DEV, KS_DISK, KS_FS, KS_ID
# and KS_UUID, or stops with the sentence that says why there is none. Changes nothing.
ks_find_boot() {
    local line list row=0 i up hops dev disk sys columns
    local -A f=() index=() usb=() other=()
    local -a name=() parent=() type=() fstype=() tran=() ptuuid=() mnt=() uuid=() found=()
    ks_no_vm
    # MOUNTPOINTS lists every mount of a device, as a root mounted more than once; MOUNTPOINT
    # names one of them. An lsblk older than util-linux 2.37 knows only MOUNTPOINT.
    columns=NAME,PKNAME,TYPE,LABEL,FSTYPE,TRAN,PTUUID
    list=$(lsblk -P -p -o "$columns,MOUNTPOINTS,UUID" 2> /dev/null) ||
        list=$(lsblk -P -p -o "$columns,MOUNTPOINT,UUID") || ks_stop "lsblk failed, as it says" \
        "above, so this cannot look for BOOT. Nothing was changed."
    while IFS= read -r line; do
        ks_fields "$line" f
        [[ -n ${f[NAME]:-} ]] || continue
        name[row]=${f[NAME]} parent[row]=${f[PKNAME]:-} type[row]=${f[TYPE]:-}
        fstype[row]=${f[FSTYPE]:-} tran[row]=${f[TRAN]:-} ptuuid[row]=${f[PTUUID]:-}
        mnt[row]=${f[MOUNTPOINTS]:-${f[MOUNTPOINT]:-}} uuid[row]=${f[UUID]:-}
        [[ -n ${index[${name[row]}]+set} ]] || index[${name[row]}]=$row
        [[ ${f[LABEL]:-} == BOOT && ${type[row]} == part ]] && found+=("$row")
        row=$((row + 1))
    done <<< "$list"
    # Only a BOOT on a USB disk counts: the PC's own disk may hold one too, as Ubuntu's /boot.
    # A partition listed under two parents shows twice; it is still one.
    for i in "${found[@]}"; do
        up=""
        [[ -z ${parent[i]} ]] || up=${index[${parent[i]}]:-}
        if [[ -n $up && ${type[up]} == disk && ${tran[up]} == usb ]]; then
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
    for i in "${usb[@]}"; do
        break
    done
    dev=${name[i]} disk=${parent[i]}
    case ${fstype[i]} in
        vfat | ntfs) ;;
        *) ks_stop "BOOT ($dev) is ${fstype[i]:-of no known type}, not FAT or NTFS, so it is not" \
            "the MultiBootUSB stick. Nothing was changed." ;;
    esac
    # Kali on the stick, booted natively, runs from the stick's partitions: there kernel-updater
    # writes BOOT itself, and a second writer must stay away. A mount this system runs from, of
    # the stick or of a device on it, tells; a data partition the desktop mounted does not, nor
    # an unlocked partition of the stick that is not mounted, as neither writes BOOT.
    for (( i = 0; i < row; i++ )); do
        sys=$(ks_system_mounts "${mnt[i]}") || continue
        up=${name[i]} hops=0
        while [[ -n $up && $up != "$disk" ]] && (( hops++ < 16 )); do
            up=${index[$up]:+${parent[${index[$up]}]}}
        done
        if [[ $up == "$disk" ]]; then
            ks_stop "A partition of the stick is in use on this PC ($sys): this Linux runs" \
                "from the stick, where kernel-updater writes BOOT itself. Use these steps on" \
                "another Linux PC. Nothing was changed."
        fi
    done
    i=${usb[$dev]} up=${index[$disk]}
    KS_DEV=$dev KS_DISK=$disk KS_FS=${fstype[i]} KS_UUID=${uuid[i]}
    KS_ID=${ptuuid[i]:-${ptuuid[up]}}
}

# Stop unless BOOT is FAT, saying ROUTE..., the way to do the step on an NTFS BOOT. The scripts that
# write take no NTFS BOOT: a rename over a file there is not safe, and Windows may have left the
# volume hibernated.
ks_need_fat() {
    [[ $KS_FS == vfat ]] || ks_stop "BOOT ($KS_DEV) is NTFS, and this script writes only a FAT" \
        "BOOT. $* Nothing was changed."
}

# Stop unless BOOT is still the one ks_find_boot found before the question: the question may wait
# long, and the stick may be another one by then.
ks_same_stick() {
    local before="$KS_DEV $KS_DISK $KS_ID $KS_UUID"
    ks_find_boot
    [[ "$KS_DEV $KS_DISK $KS_ID $KS_UUID" == "$before" ]] ||
        ks_stop "BOOT is not the one it was before the question. Nothing was changed."
}

# Print each mount of the device DEV as a line of its options, a tab and its mount point, which
# comes last so that a tab in it stays.
ks_mounts() {
    local line
    local -A f=()
    while IFS= read -r line; do
        ks_fields "$line" f
        [[ -z ${f[TARGET]:-} ]] || printf '%s\t%s\n' "${f[OPTIONS]:-}" "${f[TARGET]}"
    done < <(findmnt -P -n -o TARGET,OPTIONS -S "$1" || true)
}

# Return 0 while KS_DEV is mounted once, at KS_MNT, and holds the file system ks_find_boot found:
# a stick that took BOOT's name and mount point has a file system of its own.
ks_ours() {
    local line fsid=""
    local -a mounts=()
    local -A f=()
    mapfile -t mounts < <(ks_mounts "$KS_DEV")
    (( ${#mounts[@]} == 1 )) && [[ ${mounts[0]#*$'\t'} == "$KS_MNT" ]] || return 1
    while IFS= read -r line; do
        ks_fields "$line" f
        [[ ${f[NAME]:-} != "$KS_DEV" ]] || fsid=${f[UUID]:-}
    done < <(lsblk -P -p -o NAME,UUID 2> /dev/null || true)
    [[ $fsid == "$KS_UUID" ]]
}

# Set KS_MNT to where BOOT is mounted, mounting it through udisks first when it is not, read-only
# when MODE is ro. A mount there already is used as it is, and stays; one this script made is
# unmounted at its exit. Stops when BOOT is mounted more than once, read-only for a MODE of rw,
# or cannot be mounted, and when there is a link at or under multibootusb/grub, or no grub.cfg.
ks_mount() {
    local mode=$1 options
    local -a mounts=() opts=()
    mapfile -t mounts < <(ks_mounts "$KS_DEV")
    if (( ${#mounts[@]} > 1 )); then
        ks_stop "BOOT ($KS_DEV) is mounted more than once: unmount it, then run this again." \
            "Nothing was changed."
    fi
    if (( ${#mounts[@]} == 0 )); then
        [[ $mode == rw ]] || opts=(-o ro)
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
    options=${mounts[0]%%$'\t'*} KS_MNT=${mounts[0]#*$'\t'}
    if [[ $mode == rw && ,$options, == *,ro,* ]]; then
        (( ! KS_MOUNTED )) || ks_stop "udisks could mount BOOT ($KS_DEV) only read-only: the" \
            "stick's write-protect switch may be on, or Linux found an error on BOOT. See" \
            "docs/migration.md, step 2. Nothing was changed."
        ks_stop "BOOT ($KS_DEV) is mounted read-only at $KS_MNT: unmount it, then run this" \
            "again. Nothing was changed."
    fi
    if [[ -L $KS_MNT/multibootusb || -L $KS_MNT/multibootusb/grub ||
        -n $(find "$KS_MNT/multibootusb/grub/" -type l -print -quit 2> /dev/null) ]]; then
        ks_stop "BOOT ($KS_DEV) has a link at or under multibootusb/grub, which this does not" \
            "follow. Nothing was changed."
    fi
    if [[ ! -f $KS_MNT/multibootusb/grub/grub.cfg ]]; then
        ks_stop "BOOT ($KS_DEV) holds no multibootusb/grub/grub.cfg, so it is not the" \
            "MultiBootUSB stick. Nothing was changed."
    fi
}

# Say how to unplug the stick safely: power it off when this script unmounts BOOT at its end, or
# else eject BOOT, which stays mounted as it was.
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

# Write SOURCE to DEST on the stick, the file FILE below multibootusb/grub, which ks_mount found
# free of links, SOURCE having the SHA-256 WANT that was checked before the question: into
# DEST.ku-new, synced, read back from the stick (ks_sum_stick), and only when it has WANT renamed
# into place and the rename synced, so that DEST is whole, old or new, and new only once checked.
# Stops, naming FILE and the DONE files written before it, when a step fails.
ks_put() {
    local source=$1 dest=$2 want=$3 file=$4 done=$5 have
    have=$(ks_sum "$source") || have=""
    [[ $have == "$want" ]] || ks_stop "$file changed, or cannot be read, since it was checked" \
        "before the question, so it was not written; $done file(s) were written before it." \
        "Run this again."
    KS_TMP=$dest.ku-new
    if ! mkdir -p -- "${dest%/*}" || ! rm -f -- "$KS_TMP" || ! cp -- "$source" "$KS_TMP" ||
        ! sync -- "$KS_TMP"; then
        ks_stop "The copy failed at $file, after $done file(s): run this again. Each file on the" \
            "stick is whole, the old or the new one."
    fi
    have=$(ks_sum_stick "$KS_TMP") || have=""
    [[ $have == "$want" ]] || ks_stop "$file read back from the stick differs from what was" \
        "written, or cannot be read, so it was not put in place, after $done other file(s)." \
        "Run this again; if it says so again, the stick may be failing."
    mv -T -f -- "$KS_TMP" "$dest" || ks_stop "The copy failed at $file, after $done file(s):" \
        "run this again. Each file on the stick is whole, the old or the new one."
    KS_TMP=""
    sync -f -- "$dest" || ks_stop "Writing $file to the stick failed after it was put in place," \
        "after $done other file(s), so the stick may not hold it whole. Do not boot the stick:" \
        "run this again."
}

# Write each file KS_FILES names from the folder FROM into the folder TO on the stick, in that
# order and through ks_put: only those whose SHA-256, as the stick holds it, differs from
# KS_SUMS. Then flush BOOT once more, even when nothing was written: a run before may have
# stopped with a file put in place but not yet on the stick, which the PC's cache would show.
# Sets KS_COPIED to how many it wrote. Stops when the flush fails, or when BOOT is no longer the
# stick it began on.
ks_copy_files() {
    local from=$1 to=$2 file have
    KS_COPIED=0
    for file in "${KS_FILES[@]}"; do
        have=""
        if [[ -f $to/$file ]]; then
            have=$(ks_sum_stick "$to/$file") || have=""
        fi
        [[ $have != "${KS_SUMS[$file]}" ]] || continue
        ks_put "$from/$file" "$to/$file" "${KS_SUMS[$file]}" "$file" "$KS_COPIED"
        KS_COPIED=$((KS_COPIED + 1))
    done
    sync -f -- "$to" || ks_stop "Writing to the stick failed at the end, after $KS_COPIED" \
        "file(s), so the stick may not hold them whole. Do not boot the stick: run this again."
    ks_ours || ks_stop "BOOT ($KS_DEV) is no longer the stick, mounted at $KS_MNT, that the" \
        "files were written to, so this cannot say which stick holds them. Plug in only the" \
        "stick, then run this again."
}

# Ask QUESTION and stop unless the answer, read from stdin, is yes.
ks_confirm() {
    local answer=""
    printf '%s ' "$1"
    IFS= read -r answer || true
    [[ $answer == yes ]] || ks_stop "Not copied. Nothing was changed."
}
