# LinkRot Watchdog

A REST API that checks whether your links are still alive. For dead links it looks for an
archived copy on the Wayback Machine.

## Run with Docker

1. Copy `.env.example` to `.env` and set your own database password.
   Avoid `@ : / # ?` in it, because it becomes part of a URL.
2. Start the app and Postgres:

   ```
   docker compose up --build
   ```

3. Open http://127.0.0.1:8000/docs

Stop with `Ctrl+C`, then `docker compose down`. The data is kept in a Docker volume.

## Run without Docker for the app

```
uv sync
docker compose up -d db
uv run uvicorn gcpbasicdeployment.main:app --reload
```

## Tests

```
uv run pytest
```

## Endpoints

| Method and path | What it does |
|---|---|
| `GET /health` | Is the service up |
| `POST /links` | Add a link |
| `GET /links` | List links |
| `GET /links/{id}` | Get one link |
| `DELETE /links/{id}` | Delete a link |
| `POST /links/{id}/check` | Check one link |
| `POST /check-all` | Check every link |
| `GET /links/{id}/checks` | Check history of a link |

The full list is in `/docs`.
