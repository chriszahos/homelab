# labstatus (Docker Compose)

Tiny helpdesk ticket logger used to practise Docker in the homelab: a Flask web app and PostgreSQL, run with Docker Compose on UBU01 (Ubuntu Server 26.04, Docker Engine 29).

## Design

| Part | Choice | Why |
| --- | --- | --- |
| App image | python:3.13-slim, runs as user app (uid 999), code owned by root | A compromised app is not root and cannot change its own code |
| Health | HEALTHCHECK on /health; app starts only after the database is healthy | Problems show as (unhealthy) in docker ps |
| Database | postgres:17-alpine, no published port, runs as uid 70 | Only the app can reach it |
| Networks | frontend for the published port, backend with internal: true | The database has no route to the internet or the LAN |
| Port | 192.168.114.30:8080 only | Docker-published ports bypass ufw, so the bind address decides exposure |
| Data | Named volume dbdata | Tickets survive container rebuilds |
| Secret | secrets/db_password.txt mounted at /run/secrets/db_password | Never in the image, an environment variable or Git |
| Versions | Pinned base image tags, major versions capped in requirements.txt | Rebuilds stay predictable |

## Run

Create the secret first (the secrets folder is ignored by Git):

    mkdir -p secrets && chmod 700 secrets
    openssl rand -base64 24 | tr -d '/+=' > secrets/db_password.txt
    chmod 644 secrets/db_password.txt

Start, check, stop:

    sudo docker compose up -d
    sudo docker compose ps
    sudo docker compose logs --tail 20
    sudo docker compose down

Warning: docker compose down -v also deletes the database volume and every ticket.

## Verified

- Web port reachable from the host; database port 5432 closed from outside; service not reachable from labnet
- Database container cannot resolve or reach the internet
- No password in the image history, container config or environment
