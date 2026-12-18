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
ks_need lsblk findmnt udisksctl sha256sum pgrep
ks_find_boot
folder=$(ks_copy_folder)
copies=()
if [[ -d $folder ]]; then
    mapfile -t copies < <(find "$folder" -mindepth 1 -maxdepth 1 -type d -name 'stick-grub-*' |
        LC_ALL=C sort)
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
ks_mount rw
to="$KS_MNT/multibootusb/grub"
echo "This copies $from over BOOT ($KS_DEV) multibootusb/grub."
ks_confirm "Type yes to go on:"
ks_same_boot
# Only what differs is written: FAT keeps no journal, so each file left alone, GRUB's modules
# among them, is one an unplug in the middle cannot damage.
copied=0
while IFS= read -r -d '' file; do
    relative=${file#"$from"/}
    if [[ -f $to/$relative && $(ks_sha256 "$to/$relative") == "$(ks_sha256 "$file")" ]]; then
        continue
    fi
    ks_put "$file" "$to/$relative" || ks_stop "The copy failed at $relative, after $copied" \
        "file(s): run this again. Each file on the stick is whole, the old or the new one."
    copied=$((copied + 1))
done < <(find "$from" -type f -print0 | LC_ALL=C sort -z)
echo "Copied $copied changed file(s); every other file on the stick was the same already."
saved_sum=$(ks_sha256 "$from/grub.cfg")
stick_sum=$(ks_sha256 "$to/grub.cfg")
printf '%s\n' "grub.cfg SHA-256 in the copy:  $saved_sum" \
    "grub.cfg SHA-256 on the stick: $stick_sum"
[[ $saved_sum == "$stick_sum" ]] || ks_stop "The two differ: the old menu is not back. Run" \
    "this again."
ks_unplug_hint
echo "The stick's grub.cfg is the saved one again."
