#!/bin/bash
# kernel-updater, on a Linux PC: copy an export of kernel-updater onto the stick. DIR is the
# exported folder, carried from Kali, with DEPLOY.txt and SHA256SUMS. Checks the folder against
# its SHA256SUMS, then, once you typed yes, writes the files DEPLOY.txt lists, in its order, into
# BOOT's multibootusb/grub: only those that differ from the stick's, each through a temporary file
# renamed into place and read back. Exits 1, saying why, when the folder is no whole export, BOOT
# is not there, or a write fails; 64 on a usage error.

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
ks_need lsblk findmnt udisksctl sha256sum pgrep

# The export, as kernel-updater writes it: DEPLOY.txt lists the files, each on a line of its
# own indented by five spaces, in the order to copy them, and SHA256SUMS holds their sums.
[[ -f $dir/DEPLOY.txt && -f $dir/SHA256SUMS ]] || ks_stop "$dir holds no DEPLOY.txt and" \
    "SHA256SUMS, so it is no export of kernel-updater. Nothing was changed."
[[ $(head -n 1 -- "$dir/DEPLOY.txt" | tr -d '\r') == "kernel-updater export" ]] ||
    ks_stop "$dir/DEPLOY.txt is not kernel-updater's. Nothing was changed."
names=()
while IFS= read -r line; do
    line=${line%$'\r'}
    [[ $line =~ ^\ {5}([A-Za-z0-9][A-Za-z0-9._+-]*)$ ]] && names+=("${BASH_REMATCH[1]}")
done < "$dir/DEPLOY.txt"
declare -A sum=()
while IFS= read -r line; do
    line=${line%$'\r'}
    [[ $line =~ ^([0-9a-f]{64})\ [\ *]([A-Za-z0-9][A-Za-z0-9._+-]*)$ ]] ||
        ks_stop "$dir/SHA256SUMS has a line that is no sum of a file: $line. Nothing was changed."
    sum[${BASH_REMATCH[2]}]=${BASH_REMATCH[1]}
done < "$dir/SHA256SUMS"
(( ${#names[@]} > 0 )) || ks_stop "$dir/DEPLOY.txt lists no file. Nothing was changed."
declare -A listed=()
for name in "${names[@]}"; do
    [[ -n ${sum[$name]+set} && -z ${listed[$name]+set} ]] || ks_stop "DEPLOY.txt and" \
        "SHA256SUMS in $dir do not list the same files. Nothing was changed."
    listed[$name]=1
done
(( ${#listed[@]} == ${#sum[@]} )) || ks_stop "DEPLOY.txt and SHA256SUMS in $dir do not list" \
    "the same files. Nothing was changed."
for name in "${names[@]}"; do
    [[ -f $dir/$name && ! -L $dir/$name && $(ks_sha256 "$dir/$name") == "${sum[$name]}" ]] ||
        ks_stop "$name in $dir does not match its SHA256SUMS: carry the export again." \
            "Nothing was changed."
done

ks_find_boot
ks_mount rw
to="$KS_MNT/multibootusb/grub"
echo "This copies ${#names[@]} file(s) from $dir into BOOT ($KS_DEV) multibootusb/grub:"
printf '  %s\n' "${names[@]}"
ks_confirm "Type yes to go on:"
ks_same_boot
copied=0
for name in "${names[@]}"; do
    if [[ -f $to/$name && $(ks_sha256 "$to/$name") == "${sum[$name]}" ]]; then
        continue
    fi
    ks_put "$dir/$name" "$to/$name" || ks_stop "The copy failed at $name, after $copied" \
        "file(s): run this again. Each file on the stick is whole, the old or the new one."
    copied=$((copied + 1))
done
echo "Copied $copied changed file(s); the others were on the stick already."
ks_unplug_hint
echo "The stick holds the export. Next, in Kali: sudo /usr/local/bin/kernel-updater check," \
    "whose deployed item is ok."
