# Deploying a FastAPI + Postgres app on GCP, end to end

Commands are for Command Prompt on Windows.

## The picture
```
Your laptop --docker push--> Artifact Registry --image--> Cloud Run
                             Secret Manager --DATABASE_URL--> Cloud Run

User --HTTPS--> Cloud Run (FastAPI) --socket + built-in proxy--> Cloud SQL (Postgres)
```

| Service | Intuition |
|---|---|
| Artifact Registry | Shelf where the packaged app (image) is stored |
| Cloud Run | Runs the container and gives it a URL |
| Cloud SQL | Managed Postgres, so data survives restarts |
| Secret Manager | Safe for the database address and password |
| Service account | The app's own identity |
| IAM | Rules: who, has which role, on what |

## Set these first (in every new window)
Change the first line to your own project ID.
```bat
set PROJECT=your-project-id
set REGION=asia-south1
set CONN=%PROJECT%:%REGION%:linkrot-db
set IMAGE=%REGION%-docker.pkg.dev/%PROJECT%/linkrot/app
set SA=linkrot-run@%PROJECT%.iam.gserviceaccount.com
```

## 0. One-time setup
Create the project in the browser, link billing, add a budget alert (it warns, it does not stop spending).
```bat
winget install --id Google.CloudSDK
gcloud auth login
gcloud config set project %PROJECT%
gcloud config set run/region %REGION%
```

## 1. Enable the APIs
*Services are switched off in a new project.*
```bat
gcloud services enable sqladmin.googleapis.com run.googleapis.com artifactregistry.googleapis.com secretmanager.googleapis.com iam.googleapis.com
```

## 2. Database (billing starts)
*Server, then a database inside it, then a login.*
```bat
gcloud sql instances create linkrot-db --database-version=POSTGRES_16 --edition=enterprise --tier=db-f1-micro --region=%REGION% --storage-type=SSD --storage-size=10GB --no-storage-auto-increase --availability-type=zonal --no-backup
gcloud sql databases create linkrot --instance=linkrot-db
gcloud sql users create linkrot_app --instance=linkrot-db --password=YOUR_PASSWORD
```
Use only letters and numbers in the password, because it becomes part of a URL.

## 3. Check the database from your laptop (optional, recommended)
*Prove the app and database work before adding Cloud Run.*

Window 1:
```bat
gcloud components install cloud-sql-proxy
gcloud auth application-default login
cloud-sql-proxy %CONN% --port 5433
```
Window 2, in the project folder:
```bat
set /p DBPASS=Cloud SQL password: 
set "DATABASE_URL=postgresql+asyncpg://linkrot_app:%DBPASS%@127.0.0.1:5433/linkrot"
uv run uvicorn gcpbasicdeployment.main:app --reload
```

## 4. Image: test, then push
*Fix problems on your laptop, where it is easy.*
```bat
docker compose up --build
docker compose down
gcloud artifacts repositories create linkrot --repository-format=docker --location=%REGION%
gcloud auth configure-docker %REGION%-docker.pkg.dev
docker build --platform linux/amd64 -t %IMAGE%:v1 .
docker push %IMAGE%:v1
```
The app must listen on the `PORT` variable that Cloud Run sets.

## 5. Secret
*Keep the password out of the code and the image.*

In the browser, under Secret Manager, create `linkrot-database-url` with this value on one line
(type the real project ID and password; `%...%` does not work in the browser):
```
postgresql+asyncpg://linkrot_app:YOUR_PASSWORD@/linkrot?host=/cloudsql/PROJECT_ID:asia-south1:linkrot-db
```

## 6. Service account
*Give the app its own identity with only what it needs (least privilege).*
```bat
gcloud iam service-accounts create linkrot-run --display-name="LinkRot Cloud Run"
gcloud projects add-iam-policy-binding %PROJECT% --member="serviceAccount:%SA%" --role="roles/cloudsql.client" --condition=None
gcloud secrets add-iam-policy-binding linkrot-database-url --member="serviceAccount:%SA%" --role="roles/secretmanager.secretAccessor"
```

## 7. Deploy (private)
```bat
gcloud run deploy linkrot --image=%IMAGE%:v1 --region=%REGION% --service-account=%SA% --add-cloudsql-instances=%CONN% --set-secrets=DATABASE_URL=linkrot-database-url:latest --min-instances=0 --max-instances=1 --memory=512Mi --cpu=1 --no-allow-unauthenticated
gcloud run services proxy linkrot --region=%REGION% --port=8080
```
Test at http://127.0.0.1:8080/docs. Opening the service URL directly should give 403.

## 8. Make it public
*Anyone can then call it. This app has no login or rate limit.*
```bat
gcloud run services add-iam-policy-binding linkrot --region=%REGION% --member=allUsers --role=roles/run.invoker
gcloud run services describe linkrot --region=%REGION% --format="value(status.url)"
```
Make it private again:
```bat
gcloud run services remove-iam-policy-binding linkrot --region=%REGION% --member=allUsers --role=roles/run.invoker
```

## Who is checked, and when
1. **May you call the app?** IAM (`run.invoker`). Public means `allUsers` has it.
2. **May the app reach the database?** IAM (`cloudsql.client` on its service account).
3. **May it log in?** Postgres username and password, read from the secret.

At startup Cloud Run reads the secret as the service account and sets `DATABASE_URL`.
The code only reads an environment variable.

## Release a new version
```bat
docker build --platform linux/amd64 -t %IMAGE%:v2 .
docker push %IMAGE%:v2
gcloud run deploy linkrot --image=%IMAGE%:v2 --region=%REGION%
```
The other settings are kept. Use a new tag each time.

## When something fails
```bat
gcloud run services logs read linkrot --region=%REGION% --limit=50
```

| Error | Likely cause |
|---|---|
| `getaddrinfo failed` | Wrong host in the URL, for example `@` in the password |
| `ConnectionResetError` (local) | Read the proxy window: paused database or wrong connection name |
| `Invalid full instance name` | Placeholder left in the connection name |
| `password authentication failed` | Wrong password |
| 403 | Service is private |

## Cost control and cleanup
Pause or resume the database (the app does not work while paused):
```bat
gcloud sql instances patch linkrot-db --activation-policy=NEVER
gcloud sql instances patch linkrot-db --activation-policy=ALWAYS
```
Delete everything after the demo. **This is permanent, including the data.**
```bat
gcloud run services delete linkrot --region=%REGION%
gcloud sql instances delete linkrot-db
gcloud artifacts repositories delete linkrot --location=%REGION%
gcloud secrets delete linkrot-database-url
gcloud projects remove-iam-policy-binding %PROJECT% --member="serviceAccount:%SA%" --role="roles/cloudsql.client" --condition=None
gcloud iam service-accounts delete %SA%
```

## Interview summary
"I packaged the API as a container, pushed it to Artifact Registry and deployed it on Cloud Run.
It runs as a least-privilege service account, connects to Cloud SQL through the built-in
connector, and gets its database credentials from Secret Manager. I capped it at one instance
to control cost. Next I would add authentication, rate limits, pagination and a private IP."
