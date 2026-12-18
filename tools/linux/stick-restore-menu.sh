#!/bin/bash
# kernel-updater, on a Linux PC, only if needed: copy the newest stick-grub-* folder that
# stick-copy-menu.sh left for this stick in ~/.local/share/kernel-updater/stick-grub back over
# the multibootusb/grub of a FAT BOOT, once you typed yes. Only the files that differ from the
# stick's are written, each through a temporary file read back and renamed into place; then
# every file of the copy is checked on the stick, and the SHA-256 of grub.cfg in the copy and on
# the stick is printed. A copy of another stick is never put back; one that names no stick only
# when no copy of this stick is there, and with a warning. A kali.cfg the run wrote may stay
# beside it, which the old grub.cfg does not read. Exits 1, saying why, when BOOT or the copy is
# not there, BOOT is NTFS, or a file on the stick differs from the copy; 64 when given an
# argument, as it takes none.

here=$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")
# shellcheck source=tools/linux/stick.sh
if ! . "$here/stick.sh"; then
    echo "Cannot read stick.sh, which belongs beside this script. Nothing was changed." >&2
    exit 1
fi

ks_no_args "$@"
ks_not_root
ks_need lsblk findmnt udisksctl sha256sum pgrep find xargs sort
ks_find_boot
ks_need_fat "Put the menu back in Windows instead, with step E, as docs/migration.md says."
folder=$(ks_copy_folder)
copies=()
if [[ -d $folder ]]; then
    # A .partial folder is a copy that stick-copy-menu.sh did not finish.
    list=$(find "$folder" -mindepth 1 -maxdepth 1 -type d -name 'stick-grub-*' \
        ! -name '*.partial' | LC_ALL=C sort) || ks_stop "Cannot list $folder. Nothing was changed."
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
[[ -f $from/grub.cfg && ! -L $from/grub.cfg ]] || ks_stop "$from holds no grub.cfg, so it is" \
    "no copy of the menu. Nothing was changed."
# The copy's files and their sums, read once before the question.
sums=$(ks_tree_sums "$from") || ks_stop "Cannot read $from. Nothing was changed."
while IFS= read -r line; do
    [[ $line =~ ^([0-9a-f]{64})\ [\ *]\./(.+)$ ]] || ks_stop "$from holds a file whose name" \
        "this cannot copy. Nothing was changed."
    KS_FILES+=("${BASH_REMATCH[2]}")
    KS_SUMS[${BASH_REMATCH[2]}]=${BASH_REMATCH[1]}
done <<< "$sums"
echo "This copies $from over BOOT ($KS_DEV) multibootusb/grub."
ks_confirm "Type yes to go on:"
ks_same_stick
ks_mount rw
to="$KS_MNT/multibootusb/grub"
# Only what differs is written: FAT keeps no journal, so each file left alone, GRUB's modules
# among them, is one an unplug in the middle cannot damage.
ks_copy_files "$from" "$to"
echo "Copied $KS_COPIED changed file(s); every other file on the stick was the same already."
# Each file as the stick holds it, not as the PC's cache does.
differ=0
for name in "${KS_FILES[@]}"; do
    have=""
    [[ ! -f $to/$name ]] || have=$(ks_sum_stick "$to/$name") || have=""
    [[ $have == "${KS_SUMS[$name]}" ]] || differ=$((differ + 1))
done
# Outside printf's arguments, so that a sum that cannot be read stops the script.
sum_stick=$(ks_sha256 "$to/grub.cfg") || exit 1
printf '%s\n' "grub.cfg SHA-256 in the copy:  ${KS_SUMS[grub.cfg]}" \
    "grub.cfg SHA-256 on the stick: $sum_stick"
(( differ == 0 )) || ks_stop "$differ file(s) on the stick differ from the copy: the old menu" \
    "is not back. Run this again."
ks_unplug_hint
echo "The stick's grub.cfg is the saved one again."
