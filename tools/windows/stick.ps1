# kernel-updater: what the stick-*.ps1 scripts beside this file share. They are the steps in
# Windows around 'kernel-updater migrate --write-fat' in the VM, as docs/migration.md lists
# them. Each finds the stick's BOOT by its label, with or without a drive letter, refuses with a
# plain sentence when it is not there, and changes nothing else. None assigns or removes a letter.

# Set by a script that runs in a window of its own as administrator, which then stays open.
$script:KuWindow = $false

# Wait for Enter in a window of its own, so that the result stays readable.
function Wait-Close {
    if ($script:KuWindow) {
        Read-Host 'Press Enter to close this window' | Out-Null
    }
}

# Print MESSAGE and stop the script with exit status 1.
function Stop-Step([string]$Message) {
    Write-Host $Message
    Wait-Close
    exit 1
}

# Return the disk the volume VOLUME is on, as Get-Disk does, or $null when Windows cannot say.
function Get-VolumeDisk($Volume) {
    try {
        if ($Volume.DriveLetter) {
            $partition = Get-Partition -DriveLetter $Volume.DriveLetter -ErrorAction Stop
        } else {
            $partition = $Volume | Get-Partition -ErrorAction Stop
        }
        $disks = @($partition | Get-Disk -ErrorAction Stop)
    } catch {
        return $null
    }
    if ($disks.Count -ne 1) {
        return $null
    }
    return $disks[0]
}

# Return why the disk DISK cannot be the stick, or an empty string when it can: the stick is on
# USB, and Windows does not run from it.
function Get-DiskProblem($Disk) {
    if (-not $Disk -or -not $Disk.BusType) {
        return 'Windows does not say which disk it is on'
    }
    if ([string]$Disk.BusType -ne 'USB') {
        return 'not on a USB disk'
    }
    if ($Disk.IsBoot -or $Disk.IsSystem) {
        return "on Windows' own disk"
    }
    return ''
}

# Return what tells the stick on the disk DISK apart from another one: the disk's GUID on a GPT
# disk, or else its MBR disk signature, or an empty string when Windows cannot say. Step A writes
# it beside each copy; E puts back only a copy of the same stick.
function Get-StickId($Disk) {
    if (-not $Disk) {
        return ''
    }
    if ($Disk.Guid) {
        return [string]$Disk.Guid
    }
    if ($Disk.Signature) {
        return [string]$Disk.Signature
    }
    return ''
}

# Find the stick's BOOT: the one FAT volume labelled BOOT that holds multibootusb\grub\grub.cfg
# and is on USB, with a drive letter or without one. Changes nothing and stops nothing. Returns
# Problem, a sentence that says why there is none, or an empty string, and Many, whether that is
# because there are several; and, when there is one:
#   Name    how a message names it: BOOT (X:) or BOOT (no drive letter)
#   Root    the path its folders are under, without the last backslash: X:, or its volume path
#           \\?\Volume{...}, which names this one volume and no other one, plugged in or not
#   Letter  whether it has a letter
#   Path    its volume path with the last backslash, or X:\ when Windows gives none
#   Id      its stick, as Get-StickId returns it
function Find-Boot {
    $boot = [pscustomobject]@{
        Problem = ''; Many = $false; Name = ''; Root = ''; Letter = $false; Path = ''; Id = '' }
    $found = @()
    $why = ''
    foreach ($volume in @(Get-Volume | Where-Object { $_.FileSystemLabel -eq 'BOOT' })) {
        if ($volume.DriveLetter) {
            $found += $volume
        } elseif ($volume.Path) {
            # A volume without a letter may be any, such as a disk's inside the PC, so it counts
            # only on the disk the stick could be.
            $why = Get-DiskProblem (Get-VolumeDisk $volume)
            if (-not $why) {
                $found += $volume
            }
        }
    }
    if ($found.Count -eq 0 -and $why) {
        $boot.Problem = ('A BOOT without a drive letter was found, but {0}, so it is not used. ' +
            'Plug the stick in; if the VM runs, shut it down first; then run this again. ' +
            'Nothing was changed.') -f $why
        return $boot
    }
    if ($found.Count -eq 0) {
        $boot.Problem = 'No BOOT was found on this PC. Looked for a volume labelled BOOT: one ' +
            'with a drive letter, or one without a letter on a USB disk. Plug the stick in; if ' +
            'the VM runs, shut it down first; then run this again. Nothing was changed.'
        return $boot
    }
    if ($found.Count -gt 1) {
        $boot.Many = $true
        $boot.Problem = 'More than one drive is labelled BOOT, so this cannot tell which is the ' +
            'stick: unplug the others and run this again. Nothing was changed.'
        return $boot
    }
    $volume = $found[0]
    if ($volume.DriveLetter) {
        $boot.Letter = $true
        $boot.Root = '{0}:' -f $volume.DriveLetter
        $boot.Name = 'BOOT ({0})' -f $boot.Root
        $boot.Path = "$($boot.Root)\"
    } else {
        $boot.Root = ([string]$volume.Path).TrimEnd('\')
        $boot.Name = 'BOOT (no drive letter)'
    }
    if ($volume.Path) {
        $boot.Path = [string]$volume.Path
    }
    if (-not $boot.Letter -and (Get-OpenError $boot.Path) -ne 0) {
        $boot.Problem = ('{0} cannot be opened: the VM holds it while it runs, or it was taken ' +
            'offline. Shut the VM down, or plug the stick in again, and run this again. ' +
            'Nothing was changed.') -f $boot.Name
        return $boot
    }
    if ($volume.FileSystem -notmatch '^FAT') {
        $boot.Problem = ('{0} is {1}, not FAT: these steps are for a FAT stick. Nothing was ' +
            'changed.') -f $boot.Name, $volume.FileSystem
        return $boot
    }
    $cfg = "$($boot.Root)\multibootusb\grub\grub.cfg"
    if (-not (Test-Path -LiteralPath $cfg -PathType Leaf)) {
        $boot.Problem = ('{0} holds no multibootusb\grub\grub.cfg, so it is not the ' +
            'MultiBootUSB stick. Nothing was changed.') -f $boot.Name
        return $boot
    }
    # A disk inside the PC may hold a copy of the stick; the stick itself is on USB.
    $disk = Get-VolumeDisk $volume
    if (-not $disk -or [string]$disk.BusType -ne 'USB') {
        $boot.Problem = ('{0} is not on a USB disk, so it is not the stick. Nothing was ' +
            'changed.') -f $boot.Name
        return $boot
    }
    $boot.Id = Get-StickId $disk
    return $boot
}

# Return the stick's BOOT as Find-Boot does, or stop with the sentence that says why there is
# none.
function Get-Boot {
    $boot = Find-Boot
    if ($boot.Problem) {
        Stop-Step $boot.Problem
    }
    return $boot
}

# Return 0 when Windows can open the folder PATH, such as a volume path with its last backslash, or
# else the Windows error code that says why not: 5, 32 and 33 when another program holds it. Not by
# Test-Path, which gives one answer for every reason, and says no to a volume path that opens when
# it is not literal or lacks the last backslash.
function Get-OpenError([string]$Path) {
    try {
        [void][IO.Directory]::GetFileSystemEntries($Path)
        return 0
    } catch {
        $why = $_.Exception
        while ($why.InnerException) {
            $why = $why.InnerException
        }
        $code = $why.HResult -band 0xFFFF
        if ($code -eq 0) {
            return 0xFFFF
        }
        return $code
    }
}

# Return the folder where step A keeps its copies of the menu and E looks for them,
# LOCALAPPDATA\kernel-updater\stick-grub, whether it exists or not, or stop when LOCALAPPDATA
# is not set. Never the Desktop: nothing of these steps belongs there.
function Get-CopyFolder {
    if (-not $env:LOCALAPPDATA) {
        Stop-Step ('LOCALAPPDATA is not set, so there is no folder for the copies of the menu. ' +
            'Nothing was changed.')
    }
    return Join-Path (Join-Path $env:LOCALAPPDATA 'kernel-updater') 'stick-grub'
}

# Return $true when this PowerShell runs as administrator.
function Test-Admin {
    $me = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
    return $me.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

# Run the script SCRIPT again as administrator in a window of its own, which Windows asks
# you to allow, and stop this one.
function Restart-AsAdmin([string]$Script) {
    Write-Host 'Windows asks for administrator rights now; the result shows in the new window.'
    try {
        Start-Process -FilePath powershell.exe -Verb RunAs -ErrorAction Stop -ArgumentList @(
            '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"{0}"' -f $Script), '-Window')
    } catch {
        Stop-Step 'Administrator rights were not given. Nothing was changed.'
    }
    exit 0
}

# Print the SHA-256 of the file PATH, in lower case; a file that cannot be read stops the
# caller with an error, so that two unreadable files never pass for equal.
function Get-Sha256([string]$Path) {
    $hash = Get-FileHash -LiteralPath $Path -Algorithm SHA256 -ErrorAction Stop
    return $hash.Hash.ToLowerInvariant()
}
