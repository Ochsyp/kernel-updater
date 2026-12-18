#!/bin/bash
# kernel-updater, on a Linux PC: copy an export of kernel-updater onto the stick. DIR is the
# exported folder, carried from Kali, with DEPLOY.txt and SHA256SUMS. Checks the folder against
# its SHA256SUMS and finds a FAT BOOT, then, once you typed yes, mounts BOOT and writes the files
# DEPLOY.txt lists, in its order, into its multibootusb/grub: only those that differ from the
# stick's, each through a temporary file read back and renamed into place. Exits 1, saying why,
# when the folder is no whole export, BOOT is not there or is NTFS, or a write fails; 64 on a
# usage error.

here=$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")
# shellcheck source=tools/linux/stick.sh
if ! . "$here/stick.sh"; then
    echo "Cannot read stick.sh, which belongs beside this script. Nothing was changed." >&2
    exit 1
fi

if (( $# != 1 )) || [[ $1 == -* ]]; then
    echo "Usage: $0 DIR, the folder of the export, which holds DEPLOY.txt and SHA256SUMS" >&2
    exit 64
fi
dir=${1%/}
ks_not_root
ks_need lsblk findmnt udisksctl sha256sum pgrep find

# The export, as kernel-updater writes it: DEPLOY.txt lists the files, each on a line of its
# own indented by five spaces, in the order to copy them, and SHA256SUMS holds their sums.
[[ -f $dir/DEPLOY.txt && -f $dir/SHA256SUMS ]] || ks_stop "$dir holds no DEPLOY.txt and" \
    "SHA256SUMS, so it is no export of kernel-updater. Nothing was changed."
[[ $(head -n 1 -- "$dir/DEPLOY.txt" | tr -d '\r') == "kernel-updater export" ]] ||
    ks_stop "$dir/DEPLOY.txt is not kernel-updater's. Nothing was changed."
while IFS= read -r line; do
    line=${line%$'\r'}
    [[ $line =~ ^\ {5}([A-Za-z0-9][A-Za-z0-9._+-]*)$ ]] && KS_FILES+=("${BASH_REMATCH[1]}")
done < "$dir/DEPLOY.txt"
while IFS= read -r line; do
    line=${line%$'\r'}
    [[ $line =~ ^([0-9a-f]{64})\ [\ *]([A-Za-z0-9][A-Za-z0-9._+-]*)$ ]] ||
        ks_stop "$dir/SHA256SUMS has a line that is no sum of a file: $line. Nothing was changed."
    KS_SUMS[${BASH_REMATCH[2]}]=${BASH_REMATCH[1]}
done < "$dir/SHA256SUMS"
(( ${#KS_FILES[@]} > 0 )) || ks_stop "$dir/DEPLOY.txt lists no file. Nothing was changed."
declare -A listed=()
for name in "${KS_FILES[@]}"; do
    [[ -n ${KS_SUMS[$name]+set} && -z ${listed[$name]+set} ]] || ks_stop "DEPLOY.txt and" \
        "SHA256SUMS in $dir do not list the same files. Nothing was changed."
    listed[$name]=1
done
(( ${#listed[@]} == ${#KS_SUMS[@]} )) || ks_stop "DEPLOY.txt and SHA256SUMS in $dir do not" \
    "list the same files. Nothing was changed."
for name in "${KS_FILES[@]}"; do
    [[ -f $dir/$name && ! -L $dir/$name && $(ks_sum "$dir/$name") == "${KS_SUMS[$name]}" ]] ||
        ks_stop "$name in $dir does not match its SHA256SUMS: carry the export again." \
            "Nothing was changed."
done

ks_find_boot
ks_need_fat "Copy the export in Windows instead, as docs/migration.md says. An export of the" \
    "menu or finalize stage may instead be replaced by running that stage again in Kali booted" \
    "natively, which writes an NTFS BOOT itself."
echo "This copies ${#KS_FILES[@]} file(s) from $dir into BOOT ($KS_DEV) multibootusb/grub:"
printf '  %s\n' "${KS_FILES[@]}"
ks_confirm "Type yes to go on:"
ks_same_stick
ks_mount rw
ks_copy_files "$dir" "$KS_MNT/multibootusb/grub"
echo "Copied $KS_COPIED changed file(s); the others were on the stick already."
ks_unplug_hint
echo "The stick holds the export. Next, in Kali: sudo /usr/local/bin/kernel-updater check," \
    "whose deployed item is ok."
