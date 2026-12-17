<#
.SYNOPSIS
    Read-only report of the lab.local AD setup: OUs, users, groups, GPO links and file shares.
.DESCRIPTION
    Run on DC01 as a domain admin. The script only reads; it changes nothing.
.EXAMPLE
    .\Get-LabADReport.ps1
#>
#Requires -Modules ActiveDirectory, GroupPolicy

$domainDN = (Get-ADDomain).DistinguishedName
$labOUs   = 'Lab Users', 'Lab Groups', 'Lab Computers'

Write-Host "`n== Organizational units ==" -ForegroundColor Cyan
Get-ADOrganizationalUnit -Filter * | Sort-Object DistinguishedName |
    Select-Object Name, DistinguishedName | Format-Table -AutoSize

Write-Host "== Users in Lab Users ==" -ForegroundColor Cyan
Get-ADUser -SearchBase "OU=Lab Users,$domainDN" -Filter * -Properties Department, MemberOf, LockedOut, LastLogonDate, PasswordLastSet |
    Select-Object SamAccountName, Name, Enabled, LockedOut, LastLogonDate, PasswordLastSet, Department,
        @{ Name = 'Groups'; Expression = { ($_.MemberOf | ForEach-Object { ($_ -split ',')[0] -replace '^CN=' }) -join ', ' } } |
    Format-Table -AutoSize

Write-Host "== Groups in Lab Groups ==" -ForegroundColor Cyan
Get-ADGroup -SearchBase "OU=Lab Groups,$domainDN" -Filter * | ForEach-Object {
    [pscustomobject]@{
        Group   = $_.Name
        Members = (Get-ADGroupMember -Identity $_ | Select-Object -ExpandProperty SamAccountName) -join ', '
    }
} | Format-Table -AutoSize

Write-Host "== GPO links on lab OUs ==" -ForegroundColor Cyan
$labOUs | ForEach-Object {
    [pscustomobject]@{
        OU   = $_
        GPOs = (Get-GPInheritance -Target "OU=$_,$domainDN").GpoLinks.DisplayName -join ', '
    }
} | Format-Table -AutoSize

Write-Host "== File shares (excluding admin and system shares) ==" -ForegroundColor Cyan
Get-SmbShare | Where-Object { -not $_.Special -and $_.Name -notin 'NETLOGON', 'SYSVOL' } | ForEach-Object {
    [pscustomobject]@{
        Share       = $_.Name
        Path        = $_.Path
        SharePerms  = (Get-SmbShareAccess -Name $_.Name | ForEach-Object { "$($_.AccountName): $($_.AccessRight)" }) -join '; '
        NtfsPerms   = ((Get-Acl -Path $_.Path).Access | ForEach-Object { "$($_.IdentityReference): $($_.FileSystemRights)" }) -join '; '
    }
} | Format-List
