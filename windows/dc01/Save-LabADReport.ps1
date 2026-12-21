<#
.SYNOPSIS
    Saves the AD report to a dated text file and keeps only the newest reports.
.DESCRIPTION
    Runs Get-LabADReport.ps1 from the same folder and writes its output to
    <ReportDir>\ADReport-yyyy-MM-dd.txt. Reports beyond -Keep are deleted.
    Made to run unattended from Task Scheduler as SYSTEM.
.EXAMPLE
    .\Save-LabADReport.ps1 -WhatIf
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$ReportDir = 'C:\Scripts\Reports',

    [ValidateRange(1, 52)]
    [int]$Keep = 8
)

$ErrorActionPreference = 'Stop'
$reportScript = Join-Path -Path $PSScriptRoot -ChildPath 'Get-LabADReport.ps1'
$outFile = Join-Path -Path $ReportDir -ChildPath ('ADReport-{0}.txt' -f (Get-Date -Format 'yyyy-MM-dd'))

if (-not (Test-Path -Path $ReportDir)) {
    New-Item -Path $ReportDir -ItemType Directory | Out-Null
}

if ($PSCmdlet.ShouldProcess($outFile, 'Write AD report')) {
    & $reportScript | Out-File -FilePath $outFile -Width 250 -Encoding utf8
    Write-Output "Saved $outFile"
}

Get-ChildItem -Path $ReportDir -Filter 'ADReport-*.txt' -ErrorAction SilentlyContinue |
    Sort-Object -Property Name -Descending |
    Select-Object -Skip $Keep |
    Remove-Item