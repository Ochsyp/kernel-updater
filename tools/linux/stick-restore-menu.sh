#!/bin/bash
# kernel-updater, on a Linux PC, only if needed: copy the newest stick-grub-* folder that
# stick-copy-menu.sh left for this stick in ~/.local/share/kernel-updater/stick-grub back over
# BOOT's multibootusb/grub, once you typed yes. Only the files that differ from the stick's are
# written, each through a temporary file renamed into place and read back, and the SHA-256 of
# grub.cfg in the copy and on the stick is printed. A copy of another stick is never put back; one
# that names no stick only when no copy of this stick is there, and with a warning. A kali.cfg the
# run wrote may stay beside it, which the old grub.cfg does not read. Exits 1, saying why, when
# BOOT or the copy is not there, or the hashes differ.

here=$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")
# shellcheck source=tools/linux/stick.sh
if ! . "$here/stick.sh"; then
    echo "Cannot read stick.sh, which belongs beside this script. Nothing was changed." >&2
    exit 1
fi

ks_not_root
ks_need lsblk findmnt udisksctl sha256sum pgrep find xargs sort
ks_find_boot
folder=$(ks_copy_folder)
copies=()
if [[ -d $folder ]]; then
    list=$(find "$folder" -mindepth 1 -maxdepth 1 -type d -name 'stick-grub-*' | LC_ALL=C sort) ||
        ks_stop "Cannot list $folder. Nothing was changed."
    [[ -z $list ]] || mapfile -t copies <<< "$list"
fi
(( ${#copies[@]} > 0 )) || ks_stop "No stick-grub-* folder is in $folder, so there is nothing" \
    "to put back. Nothing was changed."
# Each copy's stick, as stick-copy-menu.sh noted it beside the copy.
mine=() untagged=()
for copy in "${copies[@]}"; do
    if [[ ! -f $copy.stick ]]; then
        untagged+=("$copy")
    elif [[ -n $KS_ID && $(< "$copy.stick") == "$KS_ID" ]]; then
        mine+=("$copy")
    fi
done
if (( ${#mine[@]} > 0 )); then
    from=${mine[-1]}
elif (( ${#untagged[@]} > 0 )); then
    from=${untagged[-1]}
    echo "$from names no stick: check that it is a copy of this stick before you type yes."
else
    ks_stop "Every copy in $folder is of another stick, or lsblk does not say which stick this" \
        "is, so none is put back on BOOT ($KS_DEV). Nothing was changed."
fi
[[ -f $from/grub.cfg ]] || ks_stop "$from holds no grub.cfg, so it is no copy of the menu." \
    "Nothing was changed."
# The copy's files and their sums, read once before the question: each is written only while it
# still has its sum, and the stick must hold every one of them at the end.
sums=$(ks_tree_sums "$from") || ks_stop "Cannot read $from. Nothing was changed."
files=()
declare -A want=()
while IFS= read -r line; do
    [[ $line =~ ^([0-9a-f]{64})\ [\ *]\./(.+)$ ]] || ks_stop "$from holds a file whose name" \
        "this cannot copy. Nothing was changed."
    files+=("${BASH_REMATCH[2]}")
    want[${BASH_REMATCH[2]}]=${BASH_REMATCH[1]}
done <<< "$sums"
ks_mount rw
to="$KS_MNT/multibootusb/grub"
echo "This copies $from over BOOT ($KS_DEV) multibootusb/grub."
ks_confirm "Type yes to go on:"
ks_same_boot
# Only what differs is written: FAT keeps no journal, so each file left alone, GRUB's modules
# among them, is one an unplug in the middle cannot damage.
copied=0
for relative in "${files[@]}"; do
    if [[ -f $to/$relative && $(ks_sha256 "$to/$relative") == "${want[$relative]}" ]]; then
        continue
    fi
    ks_put "$from/$relative" "$to/$relative" "${want[$relative]}" ||
        ks_put_failed $? "$relative" "$copied"
    copied=$((copied + 1))
done
ks_flush || ks_flush_failed
echo "Copied $copied changed file(s); every other file on the stick was the same already."
differ=0
for relative in "${files[@]}"; do
    [[ -f $to/$relative && $(ks_sha256 "$to/$relative") == "${want[$relative]}" ]] ||
        differ=$((differ + 1))
done
stick_sum=$(ks_sha256 "$to/grub.cfg")
printf '%s\n' "grub.cfg SHA-256 in the copy:  ${want[grub.cfg]}" \
    "grub.cfg SHA-256 on the stick: $stick_sum"
(( differ == 0 )) || ks_stop "$differ file(s) on the stick differ from the copy: the old menu" \
    "is not back. Run this again."
ks_unplug_hint
echo "The stick's grub.cfg is the saved one again."
