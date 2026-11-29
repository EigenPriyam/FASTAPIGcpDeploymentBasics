# Cloud SQL (Postgres) from a local app, using the Auth Proxy

```
local app -> Auth Proxy (127.0.0.1:5433) -> Cloud SQL
```

Commands are for Command Prompt on Windows. Needs a logged-in `gcloud` with a project set.

## 1. Enable the API
```bat
gcloud services enable sqladmin.googleapis.com
```

## 2. Create the server (billing starts)
```bat
gcloud sql instances create linkrot-db --database-version=POSTGRES_16 --edition=enterprise --tier=db-f1-micro --region=asia-south1 --storage-type=SSD --storage-size=10GB --no-storage-auto-increase --availability-type=zonal --no-backup
gcloud sql instances list
```
Wait for `RUNNABLE`. These are demo settings: smallest machine, no backups.

## 3. Create the database and user
Use only letters and numbers in the password (see "Problem I hit").
```bat
gcloud sql databases create linkrot --instance=linkrot-db
gcloud sql users create linkrot_app --instance=linkrot-db --password=YOUR_PASSWORD
gcloud sql databases list --instance=linkrot-db
gcloud sql users list --instance=linkrot-db
```

## 4. Install and start the Auth Proxy
```bat
gcloud components install cloud-sql-proxy
gcloud auth application-default login
cloud-sql-proxy PROJECT_ID:asia-south1:linkrot-db --port 5433
```
Replace `PROJECT_ID` with your real project ID, or the proxy fails with
`Invalid full instance name`. To get the exact connection name:
```bat
gcloud sql instances describe linkrot-db --format="value(connectionName)"
```
Leave this window open. Port 5433 avoids a clash with local Postgres on 5432.

## 5. Run the app (second window, in the project folder)
```bat
set /p DBPASS=Cloud SQL password: 
set "DATABASE_URL=postgresql+asyncpg://linkrot_app:%DBPASS%@127.0.0.1:5433/linkrot"
uv run uvicorn gcpbasicdeployment.main:app --reload
```
The variable lasts only in that window and overrides `.env`.
Look for `database tables ensured`, then test at http://127.0.0.1:8000/docs.
Check the rows in the console under Cloud SQL Studio.

## Problem I hit
`socket.gaierror: [Errno 11003] getaddrinfo failed` at startup.
My password contained `@`, which separates the password from the host in the URL,
so the host was read wrongly. Fix: set a new password.
```bat
gcloud sql users set-password linkrot_app --instance=linkrot-db --password=NEW_PASSWORD
```
(The other option is to percent-encode it: `@` becomes `%40`.)

## Save money
```bat
gcloud sql instances patch linkrot-db --activation-policy=NEVER
gcloud sql instances patch linkrot-db --activation-policy=ALWAYS
gcloud sql instances delete linkrot-db
```
Pause, resume, delete. Disk and IP are still billed while paused. Delete removes the data.

## Interview points
- **Instance, database, user:** the server, a database inside it, and a login.
- **Auth Proxy:** checks your Google identity and encrypts the connection.
  The database username and password are still required.
- **Public IP with no authorized networks:** has an address, but direct connections are refused.
- **Private IP:** reachable only through a VPC. Cloud Run would use Direct VPC egress;
  a laptop would need a VPN or jump server.
