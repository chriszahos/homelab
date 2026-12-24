# Kubernetes (K3s, two nodes)

| Folder | Contents |
| --- | --- |
| `labstatus/` | Flask app with PostgreSQL in its own namespace |
| `web/` | nginx test app: Deployment, Service, Ingress |

## Security in labstatus

- The database password is not in this repository. It only exists as a Secret in the cluster.
- Helpdesk account (RBAC) can read pods and logs in this namespace, but not Secrets.
- NetworkPolicy: only the app can reach the database, only the ingress controller can reach the app.
- Containers run as non-root users, and the namespace enforces the `restricted` pod security level.

## Deploy labstatus

The image is built from `docker/labstatus/app` and imported on every node (no registry yet).

~~bash
cd labstatus
kubectl apply -f labstatus-namespace.yaml
openssl rand -hex 24 | tr -d '\n' | kubectl create secret generic labstatus-db -n labstatus --from-file=db_password=/dev/stdin
kubectl apply -f labstatus-config.yaml -f labstatus-db.yaml -f labstatus-netpol.yaml -f helpdesk-rbac.yaml
kubectl rollout status statefulset/labstatus-db -n labstatus
kubectl apply -f labstatus.yaml -f labstatus-web.yaml
~~
