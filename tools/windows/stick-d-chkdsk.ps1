# Step D: after the VM is shut down and BOOT is back in Windows, run chkdsk on BOOT read-only,
# without /f, as administrator, and print its result. Changes nothing. Started without
# administrator rights, it starts itself again as administrator, which Windows asks you to
# allow, in a window of its own that shows the result and its exit status; the first one then
# exits 0. Exits 1, saying why, when BOOT is not there or chkdsk reports problems.
param([switch]$Window)

try {
    . (Join-Path $PSScriptRoot 'stick.ps1')
} catch {
    Write-Host (('Cannot read stick.ps1, which belongs beside this script: {0}. Nothing was ' +
        'changed.') -f $_.Exception.Message.TrimEnd('.'))
    exit 1
}
$script:KuWindow = $Window.IsPresent

$boot = Get-Boot
if (-not (Test-Admin)) {
    Restart-AsAdmin $PSCommandPath
}
# The letter, or the volume path, which chkdsk takes without its last backslash.
$volume = $boot.Root
Write-Host "chkdsk $volume, read-only:"
& chkdsk.exe $volume
$status = $LASTEXITCODE
if ($status -ne 0) {
    $named = $volume
    if (-not $boot.Letter) {
        $named = '"{0}"' -f $volume
    }
    Stop-Step ("chkdsk did not report $($boot.Name) clean, exit ${status}: read its output " +
        "above. If it lists errors, run 'chkdsk $named /f' as administrator, then step E; if it " +
        'could not check the drive, run this again.')
}
Write-Host "chkdsk found no problems on $($boot.Name), exit 0."
Wait-Close
