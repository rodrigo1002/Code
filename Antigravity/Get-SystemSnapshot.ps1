<#
.SYNOPSIS
    Displays a read-only snapshot of Windows system health and resource usage.

.DESCRIPTION
    Collects host information, uptime, CPU load, memory utilization, fixed disk
    free space, and the top memory-consuming processes without modifying anything.

.PARAMETER TopProcesses
    Number of top processes by memory (Working Set) to display. Defaults to 5.

.EXAMPLE
    .\Get-SystemSnapshot.ps1
    .\Get-SystemSnapshot.ps1 -TopProcesses 10
#>
[CmdletBinding()]
param(
    [ValidateRange(1, 50)]
    [int]$TopProcesses = 5
)

$ErrorActionPreference = 'Stop'

function Format-SizeGB {
    param([double]$Bytes)
    return [math]::Round($Bytes / 1GB, 2)
}

function Format-SizeMB {
    param([double]$Bytes)
    return [math]::Round($Bytes / 1MB, 1)
}

$os = Get-CimInstance -ClassName Win32_OperatingSystem
$cpu = Get-CimInstance -ClassName Win32_Processor | Select-Object -First 1
$uptime = (Get-Date) - $os.LastBootUpTime

$totalRamKB = [double]$os.TotalVisibleMemorySize
$freeRamKB = [double]$os.FreePhysicalMemory
$usedRamKB = $totalRamKB - $freeRamKB
$ramPercent = if ($totalRamKB -gt 0) { [math]::Round(($usedRamKB / $totalRamKB) * 100, 1) } else { 0 }

Write-Host "`n=== System Overview ===" -ForegroundColor Cyan
[PSCustomObject]@{
    HostName   = $env:COMPUTERNAME
    OS         = $os.Caption
    Version    = $os.Version
    PowerShell = $PSVersionTable.PSVersion.ToString()
    CPU        = $cpu.Name.Trim()
    CPULoadPct = $cpu.LoadPercentage
    Uptime     = "{0}d {1:D2}h {2:D2}m" -f $uptime.Days, $uptime.Hours, $uptime.Minutes
} | Format-List

Write-Host "=== Memory ===" -ForegroundColor Cyan
[PSCustomObject]@{
    TotalGB = [math]::Round($totalRamKB / 1MB, 2)
    UsedGB  = [math]::Round($usedRamKB / 1MB, 2)
    FreeGB  = [math]::Round($freeRamKB / 1MB, 2)
    UsedPct = "$ramPercent%"
} | Format-Table -AutoSize

Write-Host "=== Disks (Fixed) ===" -ForegroundColor Cyan
Get-Volume |
    Where-Object { $_.DriveType -eq 'Fixed' -and $_.DriveLetter } |
    Sort-Object DriveLetter |
    ForEach-Object {
        $usedBytes = $_.Size - $_.SizeRemaining
        $usedPct = if ($_.Size -gt 0) { [math]::Round(($usedBytes / $_.Size) * 100, 1) } else { 0 }
        [PSCustomObject]@{
            Drive   = "$($_.DriveLetter):"
            Label   = $_.FileSystemLabel
            SizeGB  = Format-SizeGB $_.Size
            FreeGB  = Format-SizeGB $_.SizeRemaining
            UsedPct = "$usedPct%"
        }
    } | Format-Table -AutoSize

Write-Host "=== Top $TopProcesses Processes (by RAM) ===" -ForegroundColor Cyan
Get-Process |
    Sort-Object WorkingSet64 -Descending |
    Select-Object -First $TopProcesses |
    ForEach-Object {
        [PSCustomObject]@{
            Name     = $_.ProcessName
            Id       = $_.Id
            MemoryMB = Format-SizeMB $_.WorkingSet64
            CPUSec   = if ($null -ne $_.CPU) { [math]::Round($_.CPU, 1) } else { 0 }
        }
    } | Format-Table -AutoSize
