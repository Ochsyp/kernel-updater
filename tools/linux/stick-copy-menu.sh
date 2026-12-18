#!/bin/bash
# kernel-updater, on a Linux PC: copy the stick's multibootusb/grub folder to a dated folder in
# ~/.local/share/kernel-updater/stick-grub, which it makes when it is missing, and print its path
# and the SHA-256 of grub.cfg on the stick and in the copy. Reads a FAT or an NTFS BOOT, mounted
# read-only when it is not mounted, and writes nothing on the stick. The copy gets its dated name
# only once it matches the stick. Exits 1, saying why, when BOOT is not there or the copy fails.

here=$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")
# shellcheck source=tools/linux/stick.sh
if ! . "$here/stick.sh"; then
    echo "Cannot read stick.sh, which belongs beside this script. Nothing was changed." >&2
    exit 1
fi

# Stop with MESSAGE, removing the unfinished copy and its note.
give_up() {
    rm -rf -- "${partial:?}"
    rm -f -- "${target:?}.stick"
    ks_stop "$@"
}

ks_not_root
ks_need lsblk findmnt udisksctl sha256sum pgrep find xargs sort
ks_find_boot
ks_mount ro
source="$KS_MNT/multibootusb/grub"
folder=$(ks_copy_folder)
mkdir -p -- "$folder" 2> /dev/null && [[ -d $folder && ! -L $folder ]] ||
    ks_stop "Cannot make $folder. The stick was not changed."
target="$folder/stick-grub-$(date +%Y%m%d-%H%M%S)"
partial="$target.partial"
[[ ! -e $target && ! -e $partial && ! -e $target.stick ]] || ks_stop "$target exists already:" \
    "run this again in a second. Nothing was changed."
cp -R --preserve=timestamps -- "$source" "$partial" ||
    give_up "The copy failed, as cp says above. The stick was not changed; run this again."
on_stick=$(ks_tree_sums "$source") ||
    give_up "Cannot read the stick's menu. The stick was not changed; run this again."
in_copy=$(ks_tree_sums "$partial") ||
    give_up "Cannot read the copy. The stick was not changed; run this again."
[[ $on_stick == "$in_copy" ]] ||
    give_up "The copy differs from the stick. The stick was not changed; run this again."
# Which stick the copy is of, beside the copy rather than in it, so that it never goes onto a
# stick; stick-restore-menu.sh puts back only a copy of the same stick.
if [[ -n $KS_ID ]]; then
    printf '%s' "$KS_ID" > "$target.stick" ||
        give_up "Cannot note which stick the copy is of. The stick was not changed."
fi
mv -T -- "$partial" "$target" ||
    give_up "Cannot name the copy $target. The stick was not changed; run this again."
printf '%s\n' "Copied BOOT ($KS_DEV) multibootusb/grub to: $target" \
    "Files: $(grep -c . <<< "$on_stick") on the stick, $(grep -c . <<< "$in_copy") in the copy" \
    "grub.cfg SHA-256 on the stick: $(ks_sha256 "$source/grub.cfg")" \
    "grub.cfg SHA-256 in the copy:  $(ks_sha256 "$target/grub.cfg")"
if [[ -z $KS_ID ]]; then
    echo "lsblk does not say which stick this is, so the copy names none; stick-restore-menu.sh" \
        "then asks you to check that it is this stick's."
fi
ks_unplug_hint
echo "The copy matches the stick."
