# Homelab: hybrid Active Directory, Microsoft 365 and Linux

A small company network built on one PC to practise IT support and system administration: Windows Server, Active Directory, Microsoft 365 (Entra ID, Intune, Conditional Access), Linux, Docker, Kubernetes, and documented troubleshooting.

## Lab machines

| Machine | OS | Role |
| --- | --- | --- |
| DC01 | Windows Server 2022 | Domain controller for `lab.local`, DNS, file server |
| PC01 | Windows 11 Pro | Domain-joined client, hybrid joined to Microsoft Entra ID, managed by Intune |
| UBU01 | Ubuntu Server 26.04 LTS | Linux server joined to Active Directory (realmd/SSSD), key-only SSH, ufw firewall |
| K8S01 | Ubuntu Server 26.04 LTS | Kubernetes (K3s) control plane |
| K8S02 | Ubuntu Server 26.04 LTS | Kubernetes (K3s) worker |

Hypervisor: VMware Workstation Pro (migrated from VirtualBox). Networks: an isolated lab LAN (192.168.10.0/24) for domain traffic, plus NAT for internet access.

## What I built

- Migration: moved the live domain controller and client from VirtualBox to VMware Workstation, recovering DC01 from boot failures in WinRE, removing leftover drivers and ghost network adapters, and fixing a clock skew that broke Entra Connect
- Active Directory: OUs, users, security groups, Group Policy, department file shares with share and NTFS permissions
- Hybrid identity: Entra Connect Sync (Password Hash Sync, OU filtering, soft match of existing cloud users)
- Device management: hybrid join, Intune auto-enrolment, BitLocker compliance with a virtual TPM
- Conditional Access: MFA for all users, compliant device for IT, tested in Report-only first, break-glass account excluded
- Linux: static networking (netplan), LVM, users and permissions, sudo, SSH keys, ufw, AD join with login and sudo limited to an AD group
- Git and GitHub: this repository, one SSH key per machine, branches and pull requests, a GitHub Actions lint check, a ruleset on main, secret scanning with push protection
- Docker: Docker Engine on the Ubuntu server and a two-tier Compose service (Flask + PostgreSQL) with non-root containers, health checks, an internal-only database network, a named volume, and a database password mounted from a file kept out of Git. Published ports are bound to one IP, because Docker-published ports bypass the ufw firewall
- Automation: a PowerShell onboarding script that creates users from a CSV (dry run with `-WhatIf`, rolls back half-created accounts, safe to run twice); a weekly AD report run by Task Scheduler as SYSTEM; a Bash health check that reports through exit codes; a daily database backup run by a systemd timer, verified and proven with a test restore. CI runs PSScriptAnalyzer and ShellCheck and rejects Linux scripts with Windows line endings
- Kubernetes: a two-node K3s cluster running the Flask + PostgreSQL app with health probes, resource limits, persistent storage and an Ingress. The app has its own namespace with a read-only helpdesk role (RBAC), NetworkPolicies and the `restricted` pod security level. Tested node loss, a cluster restore from an etcd backup, and a version upgrade. GitHub Actions builds the app image and validates the Kubernetes files. Also built a cluster by hand with kubeadm

## Troubleshooting tickets

39 break-and-fix tickets, each documented with symptom, diagnosis, cause, fix and verification.

| Area | Examples |
| --- | --- |
| Active Directory | Disabled account, password reset, share access denied, GPO scope, DNS pointing to a public server |
| Microsoft 365 | Conditional Access block (non-compliant device), sync stopped, user soft-deleted after an OU move |
| Linux | AD login policy, SSH key file permissions, wrong DNS server in netplan, firewall rule order |
| Git | Rejected push, merge conflict, leaked secret removed from history, HTTPS remote and key permissions |
| Docker | Port taken by another container, crash loop from a Compose override file, database volume dropped from the config, typo in an image tag |
| Automation | Windows line endings in a Linux script, overridden backup schedule, wrong script path in a scheduled task, renamed database container |
| Kubernetes | Service without healthy pods, blocked network traffic, pod stuck in Pending, missing log permission, node left cordoned after maintenance, deleted records restored from a backup |

## Repository layout

| Folder | Contents |
| --- | --- |
| `windows/` | PowerShell scripts for DC01 and PC01 |
| `linux/` | Sanitised UBU01 configuration files, Bash scripts (`ubu01/scripts/`) and systemd units (`ubu01/systemd/`) |
| `docker/` | Docker Compose projects: `labstatus` (Dockerfile, compose.yaml, README) |
| `kubernetes/` | Kubernetes files for the K3s cluster: `labstatus` (app, database, access rules) and `web` (first test app) |
| `helm/` | A small Helm chart, `hello` (Deployment, Service, Ingress) |
| `.github/workflows/` | GitHub Actions: PSScriptAnalyzer, ShellCheck and a line-ending check on every pull request and push to main |

## Security

No passwords, keys, tenant names or other secrets are stored in this repository. Scripts run with the signed-in admin's rights, and unattended jobs read credentials from root-only files kept outside the repository. Scheduled jobs run as SYSTEM or root from folders only administrators can change, so they need no stored passwords. `.gitignore` blocks key, certificate, credential, `.env` and log files; staged changes are checked for secrets before each commit, and GitHub secret scanning with push protection is enabled. Container secrets are mounted from files outside Git at run time.

## Roadmap

Done: Active Directory, Microsoft 365, Ubuntu Linux (with Linux tickets L1-L4), Git and GitHub (branches, pull requests, Actions, tickets G1-G4), Docker (Engine, Compose service, tickets D1-D4), automation (PowerShell, Bash, systemd timers, GitHub Actions, tickets A1-A4), Kubernetes (K3s, kubeadm, K9s, Helm, tickets K1-K12). Next: Grafana and Prometheus monitoring.