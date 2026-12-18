#!/bin/bash
# kernel-updater, on a Linux PC: copy the stick's multibootusb/grub folder to a dated folder in
# ~/.local/share/kernel-updater/stick-grub, which it makes when it is missing, and print its path
# and the SHA-256 of grub.cfg on the stick and in the copy. Mounts BOOT read-only when it is not
# mounted, and writes nothing on the stick. Exits 1, saying why, when BOOT is not there or the
# copy differs from the stick.

here=$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")
# shellcheck source=tools/linux/stick.sh
if ! . "$here/stick.sh"; then
    echo "Cannot read stick.sh, which belongs beside this script. Nothing was changed." >&2
    exit 1
fi

ks_not_root
ks_need lsblk findmnt udisksctl sha256sum pgrep
ks_find_boot
ks_mount ro
source="$KS_MNT/multibootusb/grub"
folder=$(ks_copy_folder)
mkdir -p -- "$folder" 2> /dev/null && [[ -d $folder && ! -L $folder ]] ||
    ks_stop "Cannot make $folder. The stick was not changed."
target="$folder/stick-grub-$(date +%Y%m%d-%H%M%S)"
[[ ! -e $target ]] || ks_stop "$target exists already: run this again in a second. Nothing" \
    "was changed."
if ! cp -R --preserve=timestamps -- "$source" "$target"; then
    ks_stop "The copy failed. Delete $target if it exists, and run this again. The stick was" \
        "not changed."
fi
on_stick=$(ks_tree_sums "$source")
in_copy=$(ks_tree_sums "$target")
stick_sum=$(ks_sha256 "$source/grub.cfg")
copy_sum=$(ks_sha256 "$target/grub.cfg")
printf '%s\n' "Copied BOOT ($KS_DEV) multibootusb/grub to: $target" \
    "Files: $(grep -c . <<< "$on_stick") on the stick, $(grep -c . <<< "$in_copy") in the copy" \
    "grub.cfg SHA-256 on the stick: $stick_sum" \
    "grub.cfg SHA-256 in the copy:  $copy_sum"
if [[ $on_stick != "$in_copy" ]]; then
    ks_stop "The copy differs from the stick: do not go on. Delete $target and run this again."
fi
# Which stick the copy is of, beside the copy rather than in it, so that it never goes onto a
# stick; stick-restore-menu.sh puts back only a copy of the same stick.
if [[ -n $KS_ID ]]; then
    printf '%s' "$KS_ID" > "$target.stick" ||
        ks_stop "Cannot note which stick the copy is of. Delete $target and run this again." \
            "The stick was not changed."
else
    echo "lsblk does not say which stick this is, so the copy names none; stick-restore-menu.sh" \
        "then asks you to check that it is this stick's."
fi
ks_unplug_hint
echo "The copy matches the stick."
