# shellcheck shell=bash
# kernel-updater: what the stick-*.sh scripts beside this file share. They are the steps on a
# Linux PC that docs/migration.md gives beside the Windows ones: copy the stick's menu, copy an
# export onto the stick, and put the menu back. Each finds the stick's BOOT by its label, mounts
# it through udisks as the user, without root, refuses with a plain sentence when it is not
# there, and changes nothing else. A Linux PC here is any Linux but the one the stick runs.

set -Eeuo pipefail
shopt -s inherit_errexit

# The stick's BOOT once ks_find_boot found it: the partition, its disk and what
# tells the stick apart from another one, the partition table's UUID (lsblk's PTUUID).
KS_DEV="" KS_DISK="" KS_ID=""
# Where BOOT is mounted, and whether this script mounted it, so that it unmounts it at the end.
KS_MNT="" KS_MOUNTED=0

# Print MESSAGE on stderr and stop the script with exit status 1.
ks_stop() {
    printf '%s\n' "$*" >&2
    exit 1
}

# Stop unless every TOOL is on PATH, naming the package that has it.
ks_need() {
    local tool pkg
    for tool in "$@"; do
        command -v "$tool" > /dev/null && continue
        case $tool in
            udisksctl) pkg=udisks2 ;;
            lsblk | findmnt) pkg=util-linux ;;
            pgrep) pkg=procps ;;
            *) pkg=coreutils ;;
        esac
        ks_stop "$tool is not installed: install the package $pkg, then run this again." \
            "Nothing was changed."
    done
}

# Stop when the script runs as root: it reaches BOOT through udisks as the user, and keeps the
# copies of the menu in the user's own folder. KU_TEST=1 lets the tests that mount real
# filesystems run it as root.
ks_not_root() {
    if [[ $(id -u) == 0 && ${KU_TEST:-} != 1 ]]; then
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
# looks for the VM's process instead: VirtualBox's, VMware's or QEMU's.
ks_no_vm() {
    local vm
    vm=$(pgrep -l -x 'VirtualBoxVM|VBoxHeadless|vmware-vmx|qemu-system-.*' | head -n 1) || true
    if [[ -n $vm ]]; then
        ks_stop "A VM runs on this PC (${vm#* }), and it may have the stick: shut it down, then" \
            "run this again. Nothing was changed."
    fi
}

# Return 0 when MOUNTPOINT is one a running Linux runs from: the root, swap, a system folder
# such as /boot, /usr or /home, or the medium of a live system. A data mount, as under /media,
# /run/media or /mnt, is none.
ks_system_mount() {
    [[ $1 == / || $1 == '[SWAP]' ]] ||
        [[ $1 =~ ^/(boot|usr|var|home|etc|opt|srv|root|lib/live|run/live)(/|$) ]]
}

# Find the stick's BOOT: the one partition labelled BOOT, FAT or NTFS, on a USB disk of which
# nothing else is mounted on this PC, while no VM runs here (ks_no_vm). Sets KS_DEV, KS_DISK and
# KS_ID, or stops with the sentence that says why there is none. Changes nothing.
ks_find_boot() {
    local line key value row=0 i up hops
    ks_no_vm
    local -a name=() parent=() type=() label=() fstype=() tran=() ptuuid=() mnt=() found=()
    local -A index=()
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
            esac
        done
        [[ -n ${name[row]:-} ]] || continue
        [[ -n ${index[${name[row]}]+set} ]] || index[${name[row]}]=$row
        [[ ${label[row]:-} == BOOT && ${type[row]:-} == part ]] && found+=("$row")
        row=$((row + 1))
    done < <(lsblk -P -p -o NAME,PKNAME,TYPE,LABEL,FSTYPE,TRAN,PTUUID,MOUNTPOINT)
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
        ks_stop "BOOT (${name[${other[*]%% *}]}) is not on a USB disk, so it is not the stick." \
            "Plug the stick in, then run this again. Nothing was changed."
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
    local dev disk fs id
    i=${usb[*]}
    dev=${name[i]} disk=${parent[i]:-} fs=${fstype[i]:-} id=${ptuuid[i]:-}
    up=${index[$disk]}
    [[ -n $id ]] || id=${ptuuid[up]:-}
    case $fs in
        vfat | ntfs | ntfs3) ;;
        *) ks_stop "BOOT ($dev) is ${fs:-of no known type}, not FAT or NTFS, so it is not the" \
            "MultiBootUSB stick. Nothing was changed." ;;
    esac
    # Kali on the stick, booted natively, runs from the stick's partitions: there kernel-updater
    # writes BOOT itself, and a second writer must stay away. A mount this system runs from, of
    # the stick or of a device on it, tells; a data partition the desktop mounted does not.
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
    KS_DEV=$dev KS_DISK=$disk KS_ID=$id
}

# Print each mount of the device DEV as a line of its mount point, a tab and its options.
ks_mounts() {
    local line target
    while IFS= read -r line; do
        [[ $line =~ TARGET=\"([^\"]*)\"\ OPTIONS=\"([^\"]*)\" ]] || continue
        printf -v target '%b' "${BASH_REMATCH[1]}"
        printf '%s\t%s\n' "$target" "${BASH_REMATCH[2]}"
    done < <(findmnt -P -n -o TARGET,OPTIONS -S "$1" || true)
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
        trap ks_unmount EXIT
        mapfile -t mounts < <(ks_mounts "$KS_DEV")
        (( ${#mounts[@]} == 1 )) || ks_stop "udisks mounted BOOT ($KS_DEV), but not once" \
            "where findmnt sees it. Nothing was changed."
    fi
    target=${mounts[0]%%$'\t'*} options=${mounts[0]#*$'\t'}
    if [[ $mode == rw && ,$options, == *,ro,* ]]; then
        ks_stop "BOOT ($KS_DEV) is mounted read-only at $target: unmount it, then run this" \
            "again. Nothing was changed."
    fi
    KS_MNT=$target
    if [[ ! -f $KS_MNT/multibootusb/grub/grub.cfg ]]; then
        ks_stop "BOOT ($KS_DEV) holds no multibootusb/grub/grub.cfg, so it is not the" \
            "MultiBootUSB stick. Nothing was changed."
    fi
}

# At exit, unmount BOOT when this script mounted it: after a write, only once the data is on the
# stick. Says so when that fails, and then sets the exit status to 1.
ks_unmount() {
    local status=$?
    (( KS_MOUNTED )) || return "$status"
    KS_MOUNTED=0
    ks_flush
    if ! udisksctl unmount -b "$KS_DEV" > /dev/null; then
        echo "BOOT ($KS_DEV) could not be unmounted, as udisksctl says above. Close what uses" \
            "it, then eject it in the file manager before you unplug the stick." >&2
        exit 1
    fi
    exit "$status"
}

# Write what is cached for BOOT to the stick, the renames of ks_put included, whoever mounted it.
ks_flush() {
    if [[ -n $KS_MNT ]]; then
        sync -f "$KS_MNT/." 2> /dev/null || sync
    fi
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

# Print the SHA-256 of FILE, or stop when it cannot be read, so that two unreadable files never
# pass for equal.
ks_sha256() {
    local sum
    sum=$(sha256sum -- "$1" 2> /dev/null) || ks_stop "Cannot read $1."
    printf '%s\n' "${sum%% *}"
}

# Print the SHA-256 and relative path of every file under DIR, sorted, so that two folders hold
# the same files when the lists are equal.
ks_tree_sums() {
    (cd -- "$1" && find . -type f -print0 | LC_ALL=C sort -z | xargs -0 -r sha256sum --)
}

# Write the file SOURCE to DEST on the stick: through DEST.ku-new, synced and renamed into place,
# so that an unplug in the middle leaves DEST whole, old or new; then read DEST back. Returns 1,
# leaving no DEST.ku-new behind where it can, when a step fails, and 2 when DEST, once in place,
# differs from SOURCE.
ks_put() {
    local source=$1 dest=$2 want
    want=$(ks_sha256 "$source") || return 1
    mkdir -p -- "${dest%/*}" || return 1
    if ! cp -- "$source" "$dest.ku-new" || ! sync -- "$dest.ku-new" ||
        ! mv -f -- "$dest.ku-new" "$dest"; then
        rm -f -- "$dest.ku-new" || true
        return 1
    fi
    [[ $(ks_sha256 "$dest") == "$want" ]] || return 2
}

# Stop after ks_put returned STATUS for the file NAME, with COPIED files written before it.
ks_put_failed() {
    if (( $1 == 2 )); then
        ks_stop "$2 on the stick differs from the copy after it was written, after $3 other" \
            "file(s): the stick may be failing. Do not boot it; run this again."
    fi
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

# Stop unless BOOT is still the one ks_find_boot found and where ks_mount found it: the question
# before a write may wait long, and the stick may be another one by then.
ks_same_boot() {
    local dev=$KS_DEV disk=$KS_DISK id=$KS_ID where=$KS_MNT
    local -a mounts=()
    ks_find_boot
    mapfile -t mounts < <(ks_mounts "$KS_DEV")
    if [[ $KS_DEV != "$dev" || $KS_DISK != "$disk" || $KS_ID != "$id" ]] ||
        (( ${#mounts[@]} != 1 )) || [[ ${mounts[0]%%$'\t'*} != "$where" ]]; then
        KS_DEV=$dev KS_DISK=$disk KS_ID=$id
        ks_stop "BOOT is not the one it was before the question. Nothing was changed."
    fi
}
