# How checking a link works

## The big picture
```
POST /links/{id}/check   or   POST /check-all
        |
routers/checks.py           receives the request
        |
services/check_runner.py    runs the three phases
        |
   1. READ    repositories/checks.py   get the link(s), end the transaction
   2. ONLINE  services/checker.py      request each URL (uses url_safety.py)
              services/archive.py      find copies for dead links
   3. SAVE    repositories/checks.py   store the check, update the link
        |
JSON response
```

Adding a link (`POST /links`) only saves it. Nothing is requested until a check is
triggered, so `last_status` starts as `null`.

## Phase 1: Read
Load `id`, `url` and `archive_url`, then commit straight away.
No transaction is held open while waiting on slow websites.

## Phase 2: Go online (no database work)

**For each URL (`checker.py`):**
1. **SSRF guard:** only `http`/`https`, no username in the URL, and every IP address
   the host resolves to must be public.
2. Connect to the checked IP address, so a second DNS answer cannot redirect us
   to a private one.
3. Send a `GET` and read only the status and headers.
4. Follow up to 5 redirects by hand, running the guard again on each one.
5. Record the status code and time taken.

**Many at once:** `asyncio.gather` starts all the checks, and a semaphore lets only
`MAX_CONCURRENCY` (default 10) run at the same time.
Each check has a total time limit (`CHECK_TIMEOUT_SECONDS`, default 10).

**Result:**

| Situation | Status | `error` |
|---|---|---|
| 2xx, or 401 / 403 / 429 | `alive` | none |
| Any other final code | `dead` | none |
| Host does not resolve | `dead` | `dns` |
| Certificate or TLS problem | `dead` | `ssl` |
| Took too long | `dead` | `timeout` |
| Could not connect | `dead` | `connection` |
| More than 5 redirects | `dead` | `too_many_redirects` |
| Anything unexpected | `dead` | `unknown` |
| Failed the SSRF guard | `blocked` | `blocked_url` |

A broken website is a normal result, not a server error.

**Archive lookup (`archive.py`):** only for links that are `dead` and have no saved copy.
- Asks the Wayback Machine for the closest snapshot, at most 3 requests at a time.
- Accepts only a successful snapshot on `web.archive.org`, stored as `https`.
- If Wayback is down, the check is still saved, just without a copy.
- Blocked links are never sent, because they may name internal machines.

## Phase 3: Save
One transaction per link:
- insert a row in `checks` (`status_code`, `latency_ms`, `error`, `checked_at`)
- update `links.last_status`
- `archive_url`: set if a copy was found, cleared if the link is `alive`, otherwise unchanged

Saves happen one at a time, because one database session cannot be shared by
concurrent tasks. If a link was deleted during the check, `/check-all` skips it.

## Reading the results
- `GET /links`: latest status and archive copy
- `GET /links/{id}/checks`: history, newest first

`links` to `checks` is one-to-many. Deleting a link deletes its checks.

## Known limits
- `/check-all` saves only after all checks finish; a very large run could time out.
- The concurrency cap is per request, not for the whole app.
- No pagination and no rate limit.

## Interview points
- **Why async?** Checking is mostly waiting on the network, so many checks can wait together.
- **Why a semaphore?** To avoid opening too many connections at once.
- **Why read, go online, then save?** To keep transactions short.
- **What is SSRF?** Tricking a server into requesting internal addresses, such as
  cloud metadata at `169.254.169.254`.
