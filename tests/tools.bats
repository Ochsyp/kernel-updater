#!/usr/bin/env bats
# -------------------------------------------------------
# kernel-updater's Windows scripts
#
# Runs tools/windows/stick-*.ps1 under pwsh, where one is installed, as on GitHub's runners,
# with a stub Get-Volume in place of Windows' list of volumes: each script refuses with a plain
# sentence and exit status 1 when BOOT is not there, is there twice, is not FAT or holds no
# MultiBootUSB menu, before it asks for administrator rights or changes anything; and each works
# on a BOOT without a drive letter. Skips without pwsh.
# -------------------------------------------------------

load helpers

# Step B, which adds a line to each refusal, is in ALL only.
SCRIPTS=(stick-a-copy-menu stick-d-chkdsk stick-e-restore-menu)
ALL=("${SCRIPTS[@]}" stick-b-check-boot)
# A volume of the stub's, labelled BOOT, on the drive letter Q, with the filesystem given.
fat_boot() {
    printf "[pscustomobject]@{ FileSystemLabel = 'BOOT'; DriveLetter = '%s'; FileSystem = '%s' }" \
        "${2:-Q}" "${1:-FAT32}"
}

setup() {
    command -v pwsh > /dev/null || skip "pwsh is not installed"
    export HOME="$BATS_TEST_TMPDIR/home"
    # Where steps A and E keep the copies of the menu, under kernel-updater\stick-grub.
    export LOCALAPPDATA="$HOME/AppData/Local"
    HARNESS="$BATS_TEST_TMPDIR/harness.ps1"
    mkdir -p "$HOME"
}

# Run the script NAME under pwsh, where Get-Volume returns what the PowerShell code VOLUMES
# makes, nothing when it is empty.
run_script() {
    local script="$REPO_DIR/tools/windows/$1.ps1"
    # A Windows pwsh, as under Git Bash, takes a Windows path.
    if command -v cygpath > /dev/null; then
        script=$(cygpath -w "$script")
    fi
    run pwsh -NoProfile -NonInteractive -Command "function global:Get-Volume { $2 }
        & '$script'
        exit \$LASTEXITCODE"
}

# Fail, naming them, when anything but pwsh's own folders is under HOME: pwsh on Linux keeps
# its caches and settings there, under .cache, .local/share and .config, while a script that
# refuses makes nothing, such as step A's copy or its folder. Lists HOME in the TAP output.
home_untouched() {
    local left
    (cd "$HOME" && find . -mindepth 1 -maxdepth 4 | sort) | sed 's/^/# HOME: /' >&3
    left=$(cd "$HOME" && find . -mindepth 1 |
        grep -v -E '^\./\.(cache|config|local|local/share)(/powershell(/.*)?)?$' || true)
    if [[ -n $left ]]; then
        printf 'Left in HOME:\n%s\n' "$left" >&2
        return 1
    fi
}

@test "Each Windows script refuses, changing nothing, when no drive labelled BOOT is there" {
    local name
    for name in "${SCRIPTS[@]}"; do
        run_script "$name" ""
        [ "$status" -eq 1 ]
        [[ "$output" == "No BOOT was found on this PC. Looked for a volume labelled BOOT: one"* ]]
        [[ "$output" == *" with a drive letter, or one without a letter on a USB disk."* ]]
        [[ "$output" == *"Nothing was changed." ]]
        # One with neither a letter nor a path is not there either.
        run_script "$name" "[pscustomobject]@{ FileSystemLabel = 'BOOT'; DriveLetter = \$null }"
        [ "$status" -eq 1 ]
        [[ "$output" == "No BOOT was found on this PC."* ]]
    done
    home_untouched
}

# Run the script NAME under pwsh on Linux, with partition 1's files in the folder STICK as the
# drive Q:, which Get-Volume names BOOT on a disk on BUS, USB by default, whose MBR signature is
# STICK_SIG, 1234 by default, and with ANSWER, yes by default, as what Read-Host returns.
# LOCALAPPDATA is under HOME.
run_on_stick() {
    local name=$1 stick=$2 bus=${3:-USB} answer=${4:-yes}
    run pwsh -NoProfile -NonInteractive -Command "
        New-PSDrive -Name Q -PSProvider FileSystem -Root '$stick' -Scope Global | Out-Null
        function global:Get-Volume { $(fat_boot) }
        function global:Get-Partition { [CmdletBinding()] param(\$DriveLetter)
            [pscustomobject]@{ DriveLetter = \$DriveLetter } }
        function global:Get-Disk { [CmdletBinding()] param([Parameter(ValueFromPipeline)]\$Partition)
            process {
                [pscustomobject]@{ BusType = '$bus'; Signature = '${STICK_SIG:-1234}' } } }
        function global:Read-Host { param(\$Prompt) Write-Host \"\${Prompt}: $answer\"; '$answer' }
        & '$REPO_DIR/tools/windows/$name.ps1'
        exit \$LASTEXITCODE"
}

@test "Step A copies the stick's menu to LOCALAPPDATA, not the Desktop; E copies it back" {
    [[ $(uname -s) == Linux ]] || skip "gives pwsh Linux paths, which only Linux's pwsh takes"
    local stick="$BATS_TEST_TMPDIR/stick" copies="$LOCALAPPDATA/kernel-updater/stick-grub"
    local copy name
    mkdir -p "$stick/multibootusb/grub/i386-pc" "$HOME/Desktop"
    printf 'menuentry "Old" {\r\n}\r\n' > "$stick/multibootusb/grub/grub.cfg"
    printf 'module\n' > "$stick/multibootusb/grub/i386-pc/linux.mod"
    cp "$stick/multibootusb/grub/grub.cfg" "$BATS_TEST_TMPDIR/old.cfg"
    # With no copy yet, E refuses and makes no folder.
    run_on_stick stick-e-restore-menu "$stick"
    [ "$status" -eq 1 ]
    [[ "$output" == "No stick-grub-* folder is in $copies, so there is nothing to put back."* ]]
    [[ "$output" == *"older step A left on the Desktop must be moved into that folder first."* ]]
    [[ "$output" == *"Nothing was changed." ]]
    [ ! -e "$LOCALAPPDATA/kernel-updater" ]
    # A refuses when it cannot make the folder, as when a file has its name.
    mkdir -p "$LOCALAPPDATA"
    printf 'file\n' > "$LOCALAPPDATA/kernel-updater"
    run_on_stick stick-a-copy-menu "$stick"
    [ "$status" -eq 1 ]
    [[ "$output" == "Cannot make $copies: "* ]]
    [[ "$output" == *". The stick was not changed." ]]
    [ -f "$LOCALAPPDATA/kernel-updater" ]
    rm "$LOCALAPPDATA/kernel-updater"
    # Without LOCALAPPDATA, A refuses and copies nothing.
    LOCALAPPDATA="" run_on_stick stick-a-copy-menu "$stick"
    [ "$status" -eq 1 ]
    [[ "$output" == "LOCALAPPDATA is not set, so there is no folder for the copies of the menu."* ]]
    [[ "$output" == *"Nothing was changed." ]]
    [ ! -e "$LOCALAPPDATA/kernel-updater" ]
    # A makes the folder when it is missing.
    run_on_stick stick-a-copy-menu "$stick"
    [ "$status" -eq 0 ] || { printf '%s\n' "$output" >&2; return 1; }
    [[ "$output" == *"Copied BOOT (Q:) multibootusb\\grub to: $copies/stick-grub-"* ]]
    [[ "$output" == *"Files: 2 on the stick, 2 in the copy"* ]]
    [[ "$output" == *"The copy matches the stick. Next: start the VM through the launcher." ]]
    copy=$(find "$copies" -mindepth 1 -maxdepth 1 -type d)
    [[ "$copy" == "$copies/stick-grub-"* ]]
    # Beside the copy, not in it, A notes which stick it is of.
    [ "$(< "$copy.stick")" = 1234 ]
    [ -z "$(find "$copy" -name '*.stick')" ]
    cmp "$BATS_TEST_TMPDIR/old.cfg" "$copy/grub.cfg"
    cmp "$stick/multibootusb/grub/i386-pc/linux.mod" "$copy/i386-pc/linux.mod"
    # Nothing lands on the Desktop.
    [ -z "$(find "$HOME/Desktop" -mindepth 1)" ]
    # E takes the newest copy of this stick, and passes over an older one, as one moved there by
    # hand, and a newer one of another stick.
    mkdir "$copies/stick-grub-20000101-0000" "$copies/stick-grub-29990101-000000"
    printf 'older\n' > "$copies/stick-grub-20000101-0000/grub.cfg"
    printf 'other\n' > "$copies/stick-grub-29990101-000000/grub.cfg"
    printf '9999' > "$copies/stick-grub-29990101-000000.stick"
    # The write changes grub.cfg and adds kali.cfg; E puts grub.cfg back only after a yes.
    printf 'menuentry "New" {\r\n}\r\n' > "$stick/multibootusb/grub/grub.cfg"
    printf 'kali\n' > "$stick/multibootusb/grub/kali.cfg"
    run_on_stick stick-e-restore-menu "$stick" USB no
    [ "$status" -eq 1 ]
    [[ "$output" == *"Not copied. Nothing was changed." ]]
    grep -q New "$stick/multibootusb/grub/grub.cfg"
    run_on_stick stick-e-restore-menu "$stick"
    [ "$status" -eq 0 ] || { printf '%s\n' "$output" >&2; return 1; }
    [[ "$output" == *"This copies $copy over BOOT (Q:) multibootusb\\grub."* ]]
    # Only grub.cfg differs; GRUB's module stays as it was on the stick.
    [[ "$output" == *"Copied 1 changed file(s); every other file on the stick was the same"* ]]
    [[ "$output" == *"The stick's grub.cfg is the saved one again."* ]]
    cmp "$BATS_TEST_TMPDIR/old.cfg" "$stick/multibootusb/grub/grub.cfg"
    [ -f "$stick/multibootusb/grub/kali.cfg" ]
    # Folders go back in place, not into themselves.
    [ ! -e "$stick/multibootusb/grub/i386-pc/i386-pc" ]
    # Another stick takes the untagged copy, only with a warning, and never a tagged one.
    STICK_SIG=5555 run_on_stick stick-e-restore-menu "$stick"
    [ "$status" -eq 0 ] || { printf '%s\n' "$output" >&2; return 1; }
    [[ "$output" == *"stick-grub-20000101-0000 was made by an older step A and names no stick"* ]]
    [ "$(< "$stick/multibootusb/grub/grub.cfg")" = older ]
    rm -r "$copies/stick-grub-20000101-0000"
    STICK_SIG=7777 run_on_stick stick-e-restore-menu "$stick"
    [ "$status" -eq 1 ]
    [[ "$output" == *"is of another stick, or Windows does not say which disk BOOT is on, so"* ]]
    [[ "$output" == *"Nothing was changed." ]]
    [ "$(< "$stick/multibootusb/grub/grub.cfg")" = older ]
    # A BOOT that is not on a USB disk is no stick, for every script.
    for name in "${SCRIPTS[@]}"; do
        run_on_stick "$name" "$stick" SATA
        [ "$status" -eq 1 ]
        [ "$output" = "BOOT (Q:) is not on a USB disk, so it is not the stick. Nothing was changed." ]
    done
}

@test "Each Windows script refuses two BOOT drives, an NTFS BOOT and one without the menu" {
    local name
    for name in "${SCRIPTS[@]}"; do
        run_script "$name" "$(fat_boot); $(fat_boot FAT32 R)"
        [ "$status" -eq 1 ]
        [[ "$output" == "More than one drive is labelled BOOT, so this cannot tell which"* ]]
        run_script "$name" "$(fat_boot NTFS)"
        [ "$status" -eq 1 ]
        [ "$output" = "BOOT (Q:) is NTFS, not FAT: these steps are for a FAT stick. Nothing was changed." ]
        run_script "$name" "$(fat_boot)"
        [ "$status" -eq 1 ]
        [[ "$output" == "BOOT (Q:) holds no multibootusb\\grub\\grub.cfg, so it is not the"* ]]
        [[ "$output" == *"MultiBootUSB stick. Nothing was changed." ]]
    done
    home_untouched
}

# Write the PowerShell harness run_boot starts: stubs for Windows' lists of volumes, partitions
# and disks, for the question, and for a start as administrator, which no test may make. Its
# values come from the environment. BOOT is the folder KU_STICK, reached without a drive letter:
# on Windows through the real volume path of the drive that holds it, on Linux, where there is
# none, through its own path. A missing folder is a BOOT that cannot be opened.
boot_harness() {
    cat > "$HARNESS" << 'EOF'
$global:KuRoot = $env:KU_STICK + '/'
if ($env:OS -eq 'Windows_NT') {
    $real = (Get-Volume -DriveLetter $env:KU_STICK.Substring(0, 1)).Path
    $global:KuRoot = $real + $env:KU_STICK.Substring(3) + '\'
}
if ($env:KU_VOLUMES -match 'letter' -and (Test-Path -LiteralPath $env:KU_STICK)) {
    New-PSDrive -Name KuQ -PSProvider FileSystem -Root $env:KU_STICK -Scope Global | Out-Null
}
function global:New-Boot($Letter, $Bus, $Fs = 'FAT32', $System = $false, $Root = $global:KuRoot) {
    [pscustomobject]@{ FileSystemLabel = 'BOOT'; DriveLetter = $Letter; FileSystem = $Fs
        Path = $Root; KuBus = $Bus; KuSystem = $System }
}
function global:Get-Volume {
    foreach ($kind in ($env:KU_VOLUMES -split ' ')) {
        switch ($kind) {
            'usb' { New-Boot $null 'USB' }
            'usb2' { New-Boot $null 'USB' -Root 'W:\' }
            'ntfs' { New-Boot $null 'USB' 'NTFS' }
            'sata' { New-Boot $null 'SATA' -Root 'W:\' }
            'system' { New-Boot $null 'USB' -System $true }
            'unnamed' { New-Boot $null '' }
            'letter' { New-Boot 'KuQ' 'USB' }
        }
    }
}
function global:Get-Partition {
    [CmdletBinding()]
    param($DriveLetter, $DiskNumber, [Parameter(ValueFromPipeline)]$Volume)
    process {
        if ($PSBoundParameters.ContainsKey('DiskNumber')) {
            return [pscustomobject]@{ AccessPaths = @($(if ($env:KU_PATHS -ne 'none') {
                $global:KuRoot })) }
        }
        if ($Volume.DriveLetter -or $DriveLetter) {
            return [pscustomobject]@{ KuBus = 'USB'; KuSystem = $false }
        }
        if (-not $Volume.KuBus) { throw 'no partition' }
        [pscustomobject]@{ KuBus = $Volume.KuBus; KuSystem = $Volume.KuSystem }
    }
}
function global:Get-Disk {
    [CmdletBinding()] param([Parameter(ValueFromPipeline)]$Partition)
    process {
        if ($Partition) {
            return [pscustomobject]@{ Number = 5; BusType = $Partition.KuBus
                IsBoot = $Partition.KuSystem; IsSystem = $false; Signature = $env:KU_SIG }
        }
        if ($env:KU_PLUGGED -ne 'no') {
            [pscustomobject]@{ Number = 5; BusType = 'USB'; IsBoot = $false; IsSystem = $false
                Signature = $env:KU_SIG }
        }
    }
}
function global:Start-Sleep { }
function global:Start-Process { Write-Host 'START-PROCESS' }
function global:Read-Host { param($Prompt) Write-Host "${Prompt}: $env:KU_ANSWER"; $env:KU_ANSWER }
function global:chkdsk.exe {
    Write-Host "CHKDSK <$args>"
    $global:LASTEXITCODE = [int]$env:KU_CHKDSK
}
& (Join-Path $env:KU_TOOLS "$env:KU_SCRIPT.ps1")
exit $LASTEXITCODE
EOF
}

# Print PATH as the pwsh here takes it.
ps_path() {
    if command -v cygpath > /dev/null; then
        cygpath -w "$1"
    else
        printf '%s\n' "$1"
    fi
}

# Run the script NAME under pwsh, from / as the working directory, with what Get-Volume lists
# in VOLUMES: usb, usb2 and ntfs are BOOT volumes without a letter on a USB disk, sata, system
# and unnamed ones on a disk inside the PC, on Windows' own disk and on one Windows does not
# name, and letter one whose letter is the name of a PowerShell drive, so that it never meets a
# real one. KU_SIG is the disk's signature, KU_ANSWER what Read-Host returns, KU_PLUGGED=no
# takes the disk away, KU_PATHS=none its partition's paths, KU_CHKDSK is chkdsk's exit status, and
# TOOLS another folder of scripts.
run_boot() {
    [[ -f $HARNESS ]] || boot_harness
    run env KU_SCRIPT="$1" KU_VOLUMES="${2:-}" KU_STICK="$(ps_path "$STICK")" \
        KU_TOOLS="$(ps_path "${TOOLS:-$REPO_DIR/tools/windows}")" KU_SIG="${KU_SIG:-1234}" \
        KU_ANSWER="${KU_ANSWER:-yes}" KU_PLUGGED="${KU_PLUGGED:-yes}" KU_PATHS="${KU_PATHS:-some}" \
        KU_CHKDSK="${KU_CHKDSK:-0}" LOCALAPPDATA="$(ps_path "$LOCALAPPDATA")" \
        sh -c "cd / && exec pwsh -NoProfile -NonInteractive -File '$(ps_path "$HARNESS")'"
}

# Make the stick's menu in the folder STICK.
make_stick() {
    STICK="$BATS_TEST_TMPDIR/stick"
    mkdir -p "$STICK/multibootusb/grub/i386-pc"
    printf 'menuentry "Old" {\r\n}\r\n' > "$STICK/multibootusb/grub/grub.cfg"
    printf 'module\n' > "$STICK/multibootusb/grub/i386-pc/linux.mod"
}

@test "Each Windows script uses a BOOT without a letter only on USB and not on Windows' disk" {
    local name want
    make_stick
    for name in "${ALL[@]}"; do
        run_boot "$name" sata
        [ "$status" -eq 1 ]
        [[ "$output" == "A BOOT without a drive letter was found, but not on a USB disk, so"* ]]
        run_boot "$name" system
        [ "$status" -eq 1 ]
        [[ "$output" == "A BOOT without a drive letter was found, but on Windows' own disk, so"* ]]
        run_boot "$name" unnamed
        [ "$status" -eq 1 ]
        [[ "$output" == "A BOOT without a drive letter was found, but Windows does not"* ]]
        [[ "$output" == *" say which disk it is on, so it is not used."* ]]
        for want in "usb usb2" "letter usb" "letter usb2 sata"; do
            run_boot "$name" "$want"
            [ "$status" -eq 1 ]
            [[ "$output" == "More than one drive is labelled BOOT, so this cannot tell which"* ]]
        done
        run_boot "$name" ntfs
        [ "$status" -eq 1 ]
        [[ "$output" == "BOOT (no drive letter) is NTFS, not FAT: these steps are for a"* ]]
        [[ "$output" == *"Nothing was changed."* ]]
        [[ "$output" != *START-PROCESS* ]]
    done
    home_untouched
}

@test "Each Windows script refuses a BOOT without a letter that has no menu or does not open" {
    local name
    make_stick
    rm "$STICK/multibootusb/grub/grub.cfg"
    for name in "${ALL[@]}"; do
        run_boot "$name" usb
        [ "$status" -eq 1 ]
        [[ "$output" == "BOOT (no drive letter) holds no multibootusb\\grub\\grub.cfg, so"* ]]
    done
    mv "$STICK" "$STICK.away"
    for name in "${ALL[@]}"; do
        run_boot "$name" usb
        [ "$status" -eq 1 ]
        [[ "$output" == "BOOT (no drive letter) cannot be opened: the VM holds it"* ]]
    done
    home_untouched
}

@test "Steps A and E work on a BOOT without a letter, also with a BOOT inside the PC" {
    local copies="$LOCALAPPDATA/kernel-updater/stick-grub" copy before
    make_stick
    cp "$STICK/multibootusb/grub/grub.cfg" "$BATS_TEST_TMPDIR/old.cfg"
    run_boot stick-a-copy-menu "usb sata"
    [ "$status" -eq 0 ] || { printf '%s\n' "$output" >&2; return 1; }
    [[ "$output" == *"Copied BOOT (no drive letter) multibootusb\\grub to: "*stick-grub-* ]]
    [[ "$output" == *"Files: 2 on the stick, 2 in the copy"* ]]
    [[ "$output" == *"The copy matches the stick. Next: start the VM through the launcher."* ]]
    copy=$(find "$copies" -mindepth 1 -maxdepth 1 -type d)
    [ "$(< "$copy.stick")" = 1234 ]
    cmp "$BATS_TEST_TMPDIR/old.cfg" "$copy/grub.cfg"
    cmp "$STICK/multibootusb/grub/i386-pc/linux.mod" "$copy/i386-pc/linux.mod"
    # E right after A writes nothing.
    # A names a copy after the second and refuses one that exists, so the first one becomes older.
    mv "$copy" "$copies/stick-grub-20000101-000000"
    mv "$copy.stick" "$copies/stick-grub-20000101-000000.stick"
    run_boot stick-a-copy-menu "letter sata"
    [ "$status" -eq 0 ] || { printf '%s\n' "$output" >&2; return 1; }
    [[ "$output" == *"Copied BOOT (KuQ:) multibootusb\\grub to: "* ]]
    copy=$(find "$copies" -mindepth 1 -maxdepth 1 -type d | sort | tail -n 1)
    before=$(find "$STICK" -printf '%P %s %T@\n' | sort)
    run_boot stick-e-restore-menu usb
    [ "$status" -eq 0 ] || { printf '%s\n' "$output" >&2; return 1; }
    [[ "$output" == *"over BOOT (no drive letter) multibootusb\\grub."* ]]
    [[ "$output" == *"Copied 0 changed file(s); every other file on the stick was the same"* ]]
    [ "$(find "$STICK" -printf '%P %s %T@\n' | sort)" = "$before" ]
    # After a write, E puts back only once yes is typed, and only the copy of this stick.
    printf 'menuentry "New" {\r\n}\r\n' > "$STICK/multibootusb/grub/grub.cfg"
    KU_ANSWER=no run_boot stick-e-restore-menu usb
    [ "$status" -eq 1 ]
    [[ "$output" == *"Not copied. Nothing was changed."* ]]
    KU_SIG=7777 run_boot stick-e-restore-menu usb
    [ "$status" -eq 1 ]
    [[ "$output" == *"is of another stick, or Windows does not say which disk BOOT is on, so"* ]]
    grep -q New "$STICK/multibootusb/grub/grub.cfg"
    rm "$STICK/multibootusb/grub/i386-pc/linux.mod"
    rmdir "$STICK/multibootusb/grub/i386-pc"
    run_boot stick-e-restore-menu usb
    [ "$status" -eq 0 ] || { printf '%s\n' "$output" >&2; return 1; }
    [[ "$output" == *"Copied 2 changed file(s);"* ]]
    cmp "$BATS_TEST_TMPDIR/old.cfg" "$STICK/multibootusb/grub/grub.cfg"
    cmp "$copy/i386-pc/linux.mod" "$STICK/multibootusb/grub/i386-pc/linux.mod"
}

@test "Step E stops when BOOT is another stick once yes was typed" {
    make_stick
    run_boot stick-a-copy-menu usb
    [ "$status" -eq 0 ]
    printf 'menuentry "New" {\r\n}\r\n' > "$STICK/multibootusb/grub/grub.cfg"
    boot_harness
    # While the question waits, another stick takes BOOT's place.
    # shellcheck disable=SC2016 # PowerShell's variable, not the shell's
    sed -i '/^function global:Read-Host /s/param.*/$env:KU_SIG = 7777; "yes" }/' "$HARNESS"
    grep -q 'KU_SIG = 7777' "$HARNESS"
    run_boot stick-e-restore-menu usb
    [ "$status" -eq 1 ]
    [[ "$output" == *"BOOT is not the one it was before the question. Nothing was changed."* ]]
    grep -q New "$STICK/multibootusb/grub/grub.cfg"
}

@test "Step B says whether BOOT can be opened, and tells no from a BOOT that is not there" {
    local note="$LOCALAPPDATA/kernel-updater/stick-grub/boot-volume.txt" volumes
    make_stick
    # Without a run before the VM starts, a BOOT that is not there is no answer.
    run_boot stick-b-check-boot ""
    [ "$status" -eq 1 ]
    [[ "$output" == "No BOOT was found on this PC."* ]]
    [[ "$output" == *"This is no answer to step B: do not answer y in Kali."* ]]
    [[ "$output" != *"can be opened:"* ]]
    home_untouched
    # Before the VM starts: yes, with exit 0, and which BOOT it is.
    run_boot stick-b-check-boot letter
    [ "$status" -eq 0 ] || { printf '%s\n' "$output" >&2; return 1; }
    [[ "$output" == "BOOT can be opened: yes"*"BOOT (KuQ:)"* ]]
    run_boot stick-b-check-boot usb
    [ "$status" -eq 0 ] || { printf '%s\n' "$output" >&2; return 1; }
    [[ "$output" == "BOOT can be opened: yes"*"BOOT (no drive letter)"* ]]
    [ -f "$note" ]
    # While the VM holds it, Windows may list it with its label, or not: no, with exit 3, only
    # for the errors that say that another program holds it. Those come from a copy of the scripts.
    TOOLS="$BATS_TEST_TMPDIR/tools"
    cp -R "$REPO_DIR/tools/windows" "$TOOLS"
    # shellcheck disable=SC2016 # PowerShell's variable, not the shell's
    sed -i 's/^function Get-OpenError(.*{/&\n    if ($env:KU_OPEN) { return [int]$env:KU_OPEN }/' \
        "$TOOLS/stick.ps1"
    grep -q 'env:KU_OPEN' "$TOOLS/stick.ps1"
    export KU_OPEN
    for KU_OPEN in 5 32 33; do
        volumes=""
        if (( KU_OPEN == 5 )); then
            volumes=usb
        fi
        run_boot stick-b-check-boot "$volumes"
        [ "$status" -eq 3 ] || { printf '%s\n' "$output" >&2; return 1; }
        [[ "$output" == "BOOT can be opened: no"*"BOOT (no drive letter)"* ]]
    done
    # Not ready, as a BOOT taken offline, and a read error.
    for KU_OPEN in 21 23; do
        run_boot stick-b-check-boot usb
        [ "$status" -eq 1 ] || { printf '%s\n' "$output" >&2; return 1; }
        [[ "$output" == *"not because another program holds it: error $KU_OPEN."* ]]
        [[ "$output" == *"This is no answer to step B: do not answer y in Kali."* ]]
        [[ "$output" != *"can be opened:"* ]]
    done
    KU_OPEN=5
    # Never no for a stick that is pulled, another stick, or a volume Windows does not list.
    KU_PLUGGED=no run_boot stick-b-check-boot ""
    [ "$status" -eq 1 ]
    KU_SIG=7777 run_boot stick-b-check-boot ""
    [ "$status" -eq 1 ]
    [[ "$output" == *"This is no answer to step B: do not answer y in Kali."* ]]
    KU_PATHS=none run_boot stick-b-check-boot ""
    [ "$status" -eq 1 ]
    [[ "$output" != *"can be opened:"* ]]
    # Two are no answer, and one that opens, label or not, is yes.
    run_boot stick-b-check-boot "usb usb2"
    [ "$status" -eq 1 ]
    [[ "$output" != *"can be opened:"* ]]
    unset KU_OPEN
    run_boot stick-b-check-boot ""
    [ "$status" -eq 0 ]
    [[ "$output" == "BOOT can be opened: yes"* ]]
    # Nor for a note of the day before, or a volume that is gone, by the real look.
    touch -d '2 days ago' "$note"
    KU_OPEN=5 run_boot stick-b-check-boot ""
    [ "$status" -eq 1 ]
    touch "$note"
    mv "$STICK" "$STICK.away"
    run_boot stick-b-check-boot ""
    [ "$status" -eq 1 ]
    [[ "$output" == *"not because another program holds it: error 3."* ]]
    mv "$STICK.away" "$STICK"
    # A stick.ps1 that is not this script's own, without the function that looks, is no answer.
    sed -i 's/^function Get-OpenError(/function Get-OtherError(/' "$TOOLS/stick.ps1"
    run_boot stick-b-check-boot ""
    [ "$status" -eq 1 ]
    [[ "$output" != *"can be opened:"* ]]
    # A damaged note is no answer.
    printf 'x\n' > "$note"
    mv "$STICK" "$STICK.away"
    run_boot stick-b-check-boot ""
    [ "$status" -eq 1 ]
}

@test "Step D gives chkdsk BOOT's letter, or its volume path without the last backslash" {
    make_stick
    # Not as administrator, it only starts itself again, which the harness does not.
    run_boot stick-d-chkdsk usb
    if [[ $(uname -s) != Linux ]]; then
        [ "$status" -eq 0 ]
        [[ "$output" == *START-PROCESS* ]]
    fi
    # As administrator, by a copy of the scripts that says so.
    TOOLS="$BATS_TEST_TMPDIR/tools"
    cp -R "$REPO_DIR/tools/windows" "$TOOLS"
    # shellcheck disable=SC2016 # PowerShell's variable, not the shell's
    sed -i 's/^function Test-Admin {/&\n    return $true/' "$TOOLS/stick.ps1"
    grep -q 'return .true' "$TOOLS/stick.ps1"
    run_boot stick-d-chkdsk letter
    [ "$status" -eq 0 ] || { printf '%s\n' "$output" >&2; return 1; }
    [[ "$output" == "chkdsk KuQ:, read-only:"*"CHKDSK <KuQ:>"* ]]
    [[ "$output" == *"chkdsk found no problems on BOOT (KuQ:), exit 0."* ]]
    run_boot stick-d-chkdsk usb
    [ "$status" -eq 0 ] || { printf '%s\n' "$output" >&2; return 1; }
    # One argument, whose end is not a backslash.
    if [[ $(uname -s) == Linux ]]; then
        [[ "$output" == *"CHKDSK <$STICK/>"* ]]
    else
        [[ "$output" == *'CHKDSK <\\?\Volume{'*'\stick>'* ]]
    fi
    [[ "$output" == *"chkdsk found no problems on BOOT (no drive letter), exit 0."* ]]
    KU_CHKDSK=3 run_boot stick-d-chkdsk letter
    [ "$status" -eq 1 ]
    [[ "$output" == *"chkdsk did not report BOOT (KuQ:) clean, exit 3: read its output above."* ]]
    [[ "$output" == *"run 'chkdsk KuQ: /f' as administrator, then step E;"* ]]
    KU_CHKDSK=3 run_boot stick-d-chkdsk usb
    [ "$status" -eq 1 ]
    [[ "$output" == *"chkdsk did not report BOOT (no drive letter) clean, exit 3:"* ]]
    [[ "$output" == *"run 'chkdsk \""*"\" /f' as administrator, then step E;"* ]]
}

@test "No Windows script goes on without stick.ps1 beside it" {
    local name
    make_stick
    TOOLS="$BATS_TEST_TMPDIR/tools"
    cp -R "$REPO_DIR/tools/windows" "$TOOLS"
    rm "$TOOLS/stick.ps1"
    for name in "${ALL[@]}"; do
        run_boot "$name" usb
        [ "$status" -eq 1 ]
        [[ "$output" == "Cannot read stick.ps1, which belongs beside this script: "* ]]
        [[ "$output" == *"Nothing was changed."* && "$output" != *CHKDSK* ]]
    done
    home_untouched
}

@test "No Windows script changes a drive letter, a volume or a disk" {
    run grep -r -i -n -E 'mountvol|diskpart|(Set|New|Remove|Add|Clear|Format|Initialize|Resize)-'\
'(Partition|PartitionAccessPath|Volume|Disk)|\bsubst\b|-NewDriveLetter|AssignDriveLetter' \
        "$REPO_DIR/tools/windows"
    [ "$status" -eq 1 ]
}
