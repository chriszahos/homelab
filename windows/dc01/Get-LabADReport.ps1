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

Write-Output "`n== Organizational units =="
Get-ADOrganizationalUnit -Filter * | Sort-Object DistinguishedName |
    Select-Object Name, DistinguishedName | Format-Table -AutoSize

Write-Output "== Users in Lab Users =="
Get-ADUser -SearchBase "OU=Lab Users,$domainDN" -Filter * -Properties Department, MemberOf, LockedOut, LastLogonDate, PasswordLastSet |
    Select-Object SamAccountName, Name, Enabled, LockedOut, LastLogonDate, PasswordLastSet, Department,
        @{ Name = 'Groups'; Expression = { ($_.MemberOf | ForEach-Object { ($_ -split ',')[0] -replace '^CN=' }) -join ', ' } } |
    Format-Table -AutoSize

Write-Output "== Groups in Lab Groups =="
Get-ADGroup -SearchBase "OU=Lab Groups,$domainDN" -Filter * | ForEach-Object {
    [pscustomobject]@{
        Group   = $_.Name
        Members = (Get-ADGroupMember -Identity $_ | Select-Object -ExpandProperty SamAccountName) -join ', '
    }
} | Format-Table -AutoSize

Write-Output "== GPO links on lab OUs =="
$labOUs | ForEach-Object {
    [pscustomobject]@{
        OU   = $_
        GPOs = (Get-GPInheritance -Target "OU=$_,$domainDN").GpoLinks.DisplayName -join ', '
    }
} | Format-Table -AutoSize

Write-Output "== File shares (excluding admin and system shares) =="
Get-SmbShare | Where-Object { -not $_.Special -and $_.Name -notin 'NETLOGON', 'SYSVOL' } | ForEach-Object {
    [pscustomobject]@{
        Share       = $_.Name
        Path        = $_.Path
        SharePerms  = (Get-SmbShareAccess -Name $_.Name | ForEach-Object { "$($_.AccountName): $($_.AccessRight)" }) -join '; '
        NtfsPerms   = ((Get-Acl -Path $_.Path).Access | ForEach-Object { "$($_.IdentityReference): $($_.FileSystemRights)" }) -join '; '
    }
} | Format-List
