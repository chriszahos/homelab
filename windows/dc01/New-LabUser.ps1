#Requires -Modules ActiveDirectory
<#
.SYNOPSIS
  Creates lab users from a CSV file and adds them to their department group.
.DESCRIPTION
  CSV columns: GivenName, Surname, Department (IT, Sales or HR).
  User name = first letter of GivenName + Surname, lower case (Dana Price = dprice).
  Existing users are skipped. A user that fails halfway is removed again (rollback).
  Every result is written to a log file. The temporary password is typed at runtime and never stored.
.EXAMPLE
  .\New-LabUser.ps1 -CsvPath .\new-users.csv -UpnSuffix contoso.com -WhatIf
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)]
    [ValidateScript({ Test-Path -Path $_ -PathType Leaf })]
    [string]$CsvPath,

    [Parameter(Mandatory)]
    [string]$UpnSuffix,

    [string]$OuPath = 'OU=Lab Users,DC=lab,DC=local',

    [string]$LogPath = 'C:\Scripts\Logs\New-LabUser.log'
)

$departmentGroups = @{ IT = 'IT'; Sales = 'Sales'; HR = 'HR' }
$count = @{ Created = 0; Skipped = 0; Errors = 0 }

function Write-LabLog {
    param([string]$Status, [string]$Message)
    $line = '{0}  {1,-7} {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Status, $Message
    Add-Content -Path $LogPath -Value $line -WhatIf:$false
    Write-Output $line
}

$logDir = Split-Path -Path $LogPath -Parent
if (-not (Test-Path -Path $logDir)) {
    New-Item -Path $logDir -ItemType Directory -WhatIf:$false | Out-Null
}

$users = Import-Csv -Path $CsvPath
Write-LabLog -Status 'START' -Message "$($users.Count) rows in $CsvPath (WhatIf: $WhatIfPreference)"

if (-not $WhatIfPreference) {
    $password = Read-Host -Prompt 'Temporary password for the new users' -AsSecureString
}

foreach ($u in $users) {
    $sam = ($u.GivenName.Substring(0, 1) + $u.Surname).ToLower()

    if (-not $departmentGroups.ContainsKey($u.Department)) {
        Write-LabLog -Status 'ERROR' -Message "$sam unknown department '$($u.Department)'"
        $count.Errors++
        continue
    }
    if (Get-ADUser -Filter "SamAccountName -eq '$sam'") {
        Write-LabLog -Status 'SKIP' -Message "$sam already exists"
        $count.Skipped++
        continue
    }

    $group = $departmentGroups[$u.Department]
    if ($PSCmdlet.ShouldProcess("$sam in $OuPath, group $group", 'Create user')) {
        try {
            $params = @{
                Name                  = "$($u.GivenName) $($u.Surname)"
                GivenName             = $u.GivenName
                Surname               = $u.Surname
                DisplayName           = "$($u.GivenName) $($u.Surname)"
                SamAccountName        = $sam
                UserPrincipalName     = "$sam@$UpnSuffix"
                Department            = $u.Department
                Path                  = $OuPath
                AccountPassword       = $password
                ChangePasswordAtLogon = $true
                Enabled               = $true
            }
            New-ADUser @params -ErrorAction Stop
            Add-ADGroupMember -Identity $group -Members $sam -ErrorAction Stop
            Write-LabLog -Status 'CREATED' -Message "$sam ($($u.Department), $group)"
            $count.Created++
        }
        catch {
            $reason = $_.Exception.Message
            if (Get-ADUser -Filter "SamAccountName -eq '$sam'") {
                Remove-ADUser -Identity $sam -Confirm:$false -WhatIf:$false
                $reason += ' (half-made account removed)'
            }
            Write-LabLog -Status 'ERROR' -Message "$sam $reason"
            $count.Errors++
        }
    }
}

Write-LabLog -Status 'END' -Message ('Created {0}, skipped {1}, errors {2}' -f $count.Created, $count.Skipped, $count.Errors)
