# Step B: say whether Windows can open the stick's BOOT, which VMware must hold while the VM runs.
# Run it once before the VM starts, where it must say yes, and again while the VM runs, where it
# must say no. Then, and only then, the question of 'migrate --write-fat' in Kali may be answered
# with y. Changes nothing on the stick. While the VM holds BOOT, Windows may not show its label,
# so a yes notes which volume BOOT is in LOCALAPPDATA\kernel-updater\stick-grub\boot-volume.txt,
# and a no means exactly that volume, on the same stick, which is plugged in, within a day. A no
# is said only when every look in about ten seconds failed because another program holds BOOT.
#   "BOOT can be opened: yes"  exit status 0
#   "BOOT can be opened: no"   exit status 3
#   anything else, such as no BOOT found, is no answer to step B: exit status 1

try {
    . (Join-Path $PSScriptRoot 'stick.ps1')
} catch {
    Write-Host (('Cannot read stick.ps1, which belongs beside this script: {0}. Nothing was ' +
        'changed.') -f $_.Exception.Message.TrimEnd('.'))
    exit 1
}

# Print MESSAGE and that it does not say what step B asks, and stop with exit status 1.
function Stop-NoAnswer([string]$Message) {
    Write-Host $Message
    Stop-Step 'This is no answer to step B: do not answer y in Kali.'
}

# Return the note NOTE, the stick's id, the volume path and BOOT's name, as an object with Name,
# Path and Paths, every path Windows has for that volume, when it is whole and at most a day old
# and the volume is on that stick, plugged in, and $null otherwise.
function Read-Note([string]$Note) {
    if (-not (Test-Path -LiteralPath $Note -PathType Leaf)) {
        return $null
    }
    try {
        if ((Get-Item -LiteralPath $Note -ErrorAction Stop).LastWriteTime -lt
            (Get-Date).AddDays(-1)) {
            return $null
        }
        $lines = @(Get-Content -LiteralPath $Note -ErrorAction Stop)
        if ($lines.Count -ne 3 -or -not $lines[0] -or -not $lines[1] -or -not $lines[2]) {
            return $null
        }
        $disks = @(Get-Disk -ErrorAction Stop |
            Where-Object { (Get-StickId $_) -eq $lines[0] -and -not (Get-DiskProblem $_) })
        if ($disks.Count -ne 1) {
            return $null
        }
        $partition = @(Get-Partition -DiskNumber $disks[0].Number -ErrorAction Stop |
            Where-Object { @($_.AccessPaths) -contains $lines[1] })
    } catch {
        return $null
    }
    if ($partition.Count -ne 1) {
        return $null
    }
    return [pscustomobject]@{
        Name = $lines[2]; Path = $lines[1]; Paths = @($partition[0].AccessPaths) }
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
    Stop-NoAnswer ($boot.Problem + ' Run this once before the VM starts, with BOOT in Windows, ' +
        'on the same day.')
}
$codes = @()
foreach ($try in 1..5) {
    foreach ($path in $noted.Paths) {
        if ((Get-OpenError $path) -eq 0) {
            Write-Host 'BOOT can be opened: yes'
            Write-Host "It is $($noted.Name) of the last yes. While the VM runs, this must say no."
            exit 0
        }
    }
    $codes += Get-OpenError $noted.Path
    if ($try -lt 5) {
        Start-Sleep -Seconds 2
    }
}
# Access denied, a sharing violation and a lock violation: another program holds the volume. Any
# other reason, such as a read error or a volume taken offline, is not VMware's lock.
$other = @($codes | Where-Object { $_ -notin 5, 32, 33 })
if ($other.Count -gt 0) {
    Stop-NoAnswer (('Windows cannot open BOOT, but not because another program holds it: error ' +
        '{0}.') -f $other[0])
}
# As from a stick.ps1 of another version beside this script.
if ($codes.Count -ne 5) {
    Stop-NoAnswer 'BOOT could not be looked at: take all scripts from one release.'
}
Write-Host 'BOOT can be opened: no'
Write-Host ("It is $($noted.Name) of the last yes. Its stick is plugged in, and a program " +
    'holds BOOT.')
exit 3
