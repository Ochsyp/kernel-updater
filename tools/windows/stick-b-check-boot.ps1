# Step B: say whether Windows can open the stick's BOOT, which VMware must hold while the VM runs.
# Run it once before the VM starts, where it must say yes, and again while the VM runs, where it
# must say no. Then, and only then, the question of 'migrate --write-fat' in Kali may be answered
# with y. Changes nothing on the stick. While the VM holds BOOT, Windows may not show its label,
# so a yes notes which volume BOOT is in LOCALAPPDATA\kernel-updater\stick-grub\boot-volume.txt,
# and a no means exactly that volume, on the same stick, which is plugged in.
#   "BOOT can be opened: yes"  exit status 0
#   "BOOT can be opened: no"   exit status 3
#   anything else, such as no BOOT found, is no answer to step B: exit status 1

. (Join-Path $PSScriptRoot 'stick.ps1')

# Print MESSAGE and that it does not say what step B asks, and stop with exit status 1.
function Stop-NoAnswer([string]$Message) {
    Write-Host $Message
    Stop-Step 'This is no answer to step B: do not answer y in Kali.'
}

# Return the lines of the note NOTE, the stick's id, the volume path and BOOT's name, when they
# are whole and the volume is on that stick, plugged in, and $null otherwise.
function Read-Note([string]$Note) {
    if (-not (Test-Path -LiteralPath $Note -PathType Leaf)) {
        return $null
    }
    try {
        $lines = @(Get-Content -LiteralPath $Note -ErrorAction Stop)
        if ($lines.Count -ne 3 -or -not $lines[0] -or -not $lines[1] -or -not $lines[2]) {
            return $null
        }
        $disks = @(Get-Disk -ErrorAction Stop |
            Where-Object { (Get-StickId $_) -eq $lines[0] -and -not (Get-DiskProblem $_) })
        if ($disks.Count -ne 1) {
            return $null
        }
        $paths = @(Get-Partition -DiskNumber $disks[0].Number -ErrorAction Stop |
            ForEach-Object { $_.AccessPaths })
    } catch {
        return $null
    }
    if ($paths -notcontains $lines[1]) {
        return $null
    }
    return $lines
}

$note = Join-Path (Get-CopyFolder) 'boot-volume.txt'
$boot = Find-Boot
if (-not $boot.Problem) {
    Write-Host 'BOOT can be opened: yes'
    Write-Host "It is $($boot.Name). While the VM runs, this must say no."
    if (-not $boot.Id) {
        Write-Host ('Windows does not say which disk BOOT is on, so this cannot say no later. ' +
            'Use the by-hand line of step B instead.')
        exit 0
    }
    try {
        New-Item -ItemType Directory -Path (Split-Path -Parent $note) -Force -ErrorAction Stop |
            Out-Null
        Set-Content -LiteralPath $note -Value @($boot.Id, $boot.Path, $boot.Name) `
            -ErrorAction Stop
    } catch {
        Write-Host (('Cannot note which volume BOOT is: {0}. So this cannot say no later. Use ' +
            'the by-hand line of step B instead.') -f $_.Exception.Message.TrimEnd('.'))
    }
    exit 0
}
if ($boot.Many) {
    Stop-NoAnswer $boot.Problem
}
$noted = Read-Note $note
if (-not $noted) {
    Stop-NoAnswer ($boot.Problem + ' Run this once before the VM starts, with BOOT in Windows.')
}
if (Test-Open $noted[1]) {
    Write-Host 'BOOT can be opened: yes'
    Write-Host "It is $($noted[2]) of the last yes. While the VM runs, this must say no."
    exit 0
}
Write-Host 'BOOT can be opened: no'
Write-Host "It is $($noted[2]) of the last yes, and its stick is plugged in."
exit 3
