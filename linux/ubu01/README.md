# UBU01 configuration (Ubuntu Server 26.04 LTS)

Copies of the configuration files changed on UBU01 by hand. No secrets: the Kerberos keytab (`/etc/krb5.keytab`) and SSH keys are deliberately not stored here.

| File in repo | Location on the server | Purpose |
| --- | --- | --- |
| `netplan/01-lab.yaml` | `/etc/netplan/` | Static IPs: ens33 NAT 192.168.114.30, ens34 lab LAN 192.168.10.30 with DNS on DC01 |
| `netplan/99-disable-network-config.cfg` | `/etc/cloud/cloud.cfg.d/` | Stops cloud-init overwriting the netplan config |
| `ssh/10-lab-hardening.conf` | `/etc/ssh/sshd_config.d/` | Key-only SSH, no root login, password login only for the AD IT group |
| `sudoers/lab-ad-it` | `/etc/sudoers.d/` | sudo for the AD IT group |
| `chrony/lab-dc.sources` | `/etc/chrony/sources.d/` | DC01 as an extra time source |
| `sssd/sssd.conf` | `/etc/sssd/` | AD join settings, logins limited to the IT group |
| `ufw-status.txt` | output of `sudo ufw status verbose` | Firewall: deny incoming, allow OpenSSH |
| `realm-list.txt` | output of `realm list` | Domain join state and permitted group |

## Restoring a file

Git does not store owners or permissions, only the executable bit. `permissions.txt` records the original mode and owner of each file. Restore with `install`, which copies and sets both in one step, then validate before applying:

    sudo install -o root -g root -m 440 sudoers/lab-ad-it /etc/sudoers.d/lab-ad-it && sudo visudo -cf /etc/sudoers.d/lab-ad-it
    sudo install -o root -g root -m 600 netplan/01-lab.yaml /etc/netplan/01-lab.yaml && sudo netplan generate
    sudo sshd -t
