#Requires -Version 5.1
<#
.SYNOPSIS
    Stops BAQALIN processes that run from one install folder. Used by the uninstaller.
.DESCRIPTION
    Only processes whose executable lives under -AppRoot are stopped, so other programs
    named php or mysqld on the PC are left alone.
#>
param(
    [Parameter(Mandatory = $true)]
    [string]$AppRoot
)

$AppRoot = $AppRoot.TrimEnd('\')
$names = 'BAQALIN', 'php', 'mysqld'

foreach ($proc in Get-Process -Name $names -ErrorAction SilentlyContinue) {
    try {
        $path = $proc.Path
        if ($path -and $path.StartsWith($AppRoot, [System.StringComparison]::OrdinalIgnoreCase)) {
            Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue
        }
    }
    catch {
        # Access denied to another user's process: skip it.
    }
}

exit 0
