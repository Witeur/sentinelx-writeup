# CONTRACT.md — SENTINEL X Technical Contract

Version: 0.3 (DRAFT) | Status: [ ] proposed  [ ] validated by the team
Team members / roles: Axel (app/instrumentation), Enzo (Wazuh/detection), Lucas (monitoring/Grafana)

> Any change to this document must be agreed by the whole team and bumped in the changelog at the bottom.
> Rows marked **(planned)** describe behaviour the app does not implement yet; they become normative once the code lands.

## 1. Architecture and networks

Target application: **SupportDesk** (Node/Express + SQLite, intentionally vulnerable), in `app/supportdesk/`.

| Compose service | Image / build | Internal port | Host port | Network |
|-----------------|---------------|---------------|-----------|---------|
| supportdesk | build `./app/supportdesk` | 3000 | 3000 | sentinel |
| prometheus | prom/prometheus | 9090 | 9090 | sentinel |
| grafana | grafana/grafana | 3000 | **3001** | sentinel |
| wazuh.manager | wazuh/wazuh-manager:4.14.9 | 1514, 1515, 514/udp, 55000 | same | sentinel |
| wazuh.indexer | wazuh/wazuh-indexer:4.14.9 | 9200 | 9200 | sentinel |
| wazuh.dashboard | wazuh/wazuh-dashboard:4.14.9 | 5601 | 443 (verify against compose) | sentinel |
| wazuh-certs-generator | wazuh/wazuh-certs-generator | - | - | sentinel (profile `setup`, one-shot) |

- Docker network name: `sentinel` (bridge, set via `networks.default.name`). Services reach each other by service name (e.g. Prometheus scrapes `supportdesk:3000`).
- Port conflicts: Grafana's default 3000 collides with the app, so Grafana is published on **3001**. Wazuh dashboard uses 443; Wazuh indexer 9200.
- Host prerequisite for the Wazuh indexer: `sysctl -w vm.max_map_count=262144`.
- Wazuh certificates are generated once: `docker compose --profile setup run --rm wazuh-certs-generator`; `wazuh/certs/` is git-ignored.

## 2. Environment variables

| Variable | Service | Default | Description |
|----------|---------|---------|-------------|
| PORT | supportdesk | 3000 | Port the app listens on |
| SESSION_SECRET | supportdesk | none, **required** | Express session secret (in `.env`) |
| LOG_FILE | supportdesk | /var/log/app/app.log | Path of the JSON log file (shared volume `app-logs`) |
| TRUST_PROXY | supportdesk | false | `true` = `source_ip` comes from `X-Forwarded-For` **(planned: `app.set('trust proxy', ...)`)** |
| GRAFANA_ADMIN_USER | grafana | admin | Grafana admin login |
| GRAFANA_ADMIN_PASSWORD | grafana | none, **required** | Grafana admin password |
| INDEXER_USERNAME / INDEXER_PASSWORD | wazuh | admin / (in .env) | Indexer credentials |
| API_USERNAME / API_PASSWORD | wazuh | wazuh-wui / (in .env) | Wazuh API credentials |
| DASHBOARD_USERNAME / DASHBOARD_PASSWORD | wazuh | kibanaserver / (in .env) | Dashboard service user |

- Secrets live in `.env` (git-ignored). `.env.example` is committed with placeholder values.
- Wazuh passwords in `.env` must match the bcrypt hashes in `wazuh/config/wazuh_indexer/internal_users.yml`; changing one without the other makes the dashboard fail with "Authentication finally failed".
- `LOG_LEVEL` and `METRICS_ENABLED` from draft 0.1 were removed: the app does not implement them.

## 3. Log contract

- Format: **one JSON object per line** (NDJSON), UTF-8, no pretty-printing, no multi-line.
- Destination: stdout AND file `LOG_FILE` (volume `app-logs`, mounted read-only in `wazuh.manager`).
- Compatible with the Wazuh native JSON decoder: flat top-level keys, snake_case, ISO-8601 UTC timestamp.
- The logger is `app/supportdesk/middleware/logger.js`, mounted after the session middleware and before the routers. Static files (`/public`) and `/metrics` are not logged.

### 3.1 Fields

| Field | Type | Required | Description / example |
|-------|------|----------|-----------------------|
| timestamp | string | yes | ISO-8601 UTC with ms: `2024-01-15T14:32:11.423Z` |
| level | string | yes | `INFO` `WARN` `ERROR` |
| event_type | string | yes | See 3.2 |
| source_ip | string | yes | Client IP, IPv4 without the `::ffff:` prefix (see 3.3) |
| user | string/null | no | On `POST /login`: the **submitted email** (even if it does not exist). Elsewhere: the session username. `null` if anonymous. |
| endpoint | string | yes | Real path without query string: `/tickets/12/export` (not the route template) |
| method | string | yes | HTTP verb |
| status_code | integer | yes | HTTP status. **Login attempts return 302 for both success and failure**, so rules must use `event_type`, never `status_code`, for authentication. |
| message | string | yes | Human-readable description |
| query | string | no | Query string, **URL-decoded (planned)**, truncated to 1024 chars, `""` if none |
| body | string | no | Parsed form body as a JSON string. Keys matching `pass|token|secret` are redacted (`***`). Truncated to 1024 chars, `""` if none |
| user_agent | string | no | `User-Agent` header |
| request_id | string | no | UUID per request |

Not emitted in V1: `duration_ms` (latency is available in the metrics instead).
Everything emitted MUST be listed here.

### 3.2 `event_type` values

| event_type | level | When emitted |
|------------|-------|--------------|
| auth_success | INFO | `POST /login` redirected to `/dashboard` |
| auth_failure | WARN | `POST /login` redirected to `/login?error=1` (bad password or unknown email) |
| access_denied | WARN | 401/403 (e.g. non-admin on `/admin`); **(planned)** unauthenticated access to a protected page (302 to `/login`, excluding `/` and `/logout`); **(planned)** ticket accessed by a non-owner who is not admin (status 200, message names owner and requester) |
| not_found | INFO | 404 (scan / dirbusting) |
| request | INFO | Anything else |
| validation_error | WARN | 400 or 422 |
| server_error | ERROR | 5xx (e.g. SQL syntax error caused by an injection probe) |

### 3.3 `source_ip`
Value is Express `req.ip`, with `::ffff:` stripped.
- `TRUST_PROXY=false` (default): the socket address. From the host through Docker this is the **bridge gateway IP** (e.g. `172.18.0.1`) for every client, so per-IP thresholds cannot tell attackers apart.
- `TRUST_PROXY=true`: the leftmost `X-Forwarded-For` value. **Spoofable by any client; use only for tests.** Attack and traffic scripts set it explicitly, e.g. `-H "X-Forwarded-For: 203.0.113.42"`, and each Attack Plan states the IP it uses.

### 3.4 Example lines

```json
{"timestamp":"2026-10-29T09:01:12.400Z","level":"WARN","event_type":"auth_failure","source_ip":"203.0.113.42","user":"admin@supportdesk.local","endpoint":"/login","method":"POST","status_code":302,"message":"Invalid credentials","query":"","body":"{\"email\":\"admin@supportdesk.local\",\"password\":\"***\"}","user_agent":"curl/8.5.0","request_id":"7b1c0e1a-..."}
{"timestamp":"2026-10-29T09:03:40.118Z","level":"ERROR","event_type":"server_error","source_ip":"203.0.113.50","user":"jdupont","endpoint":"/tickets/search","method":"POST","status_code":500,"message":"Internal server error","query":"","body":"{\"search\":\"' OR 1=1--\"}","user_agent":"sqlmap/1.8","request_id":"41d9..."}
{"timestamp":"2026-10-29T09:05:02.771Z","level":"INFO","event_type":"request","source_ip":"203.0.113.60","user":"jdupont","endpoint":"/kb/view","method":"GET","status_code":200,"message":"Request handled","query":"doc=../../../../etc/passwd","body":"","user_agent":"curl/8.5.0","request_id":"9a02..."}
```

## 4. Metrics contract (`GET /metrics`)

- Prometheus text exposition format via `prom-client` (`Content-Type: text/plain; version=0.0.4; charset=utf-8`).
- Scrape: job `supportdesk`, target `supportdesk:3000`, path `/metrics`, interval 5s (`monitoring/prometheus.yml`).
- Naming: snake_case, base units, `_total` suffix for counters.
- **Low-cardinality labels only**: never `source_ip`, `user`, `request_id`, or raw URLs containing IDs. The `endpoint` label is the **route template**; requests matching no route get `unmatched` (all 404s).
- `/metrics` and static files are not counted.

| Metric | Type | Labels | Description |
|--------|------|--------|-------------|
| http_requests_total | counter | method, endpoint, status_code | All HTTP requests |
| http_request_duration_seconds | histogram | method, endpoint | Latency, buckets 0.01 to 2 s |
| auth_failures_total | counter | endpoint | Failed logins (`endpoint="/login"`) |
| auth_success_total | counter | endpoint | Successful logins |
| http_requests_in_flight | gauge | | Concurrent requests |
| app_errors_total | counter | type | `type` is `4xx` or `5xx` |
| process_*, nodejs_* | various | | Default Node metrics (`collectDefaultMetrics`, **planned**) |

- `auth_*` and `app_errors_total` series are created at 0 on startup **(planned)** so dashboards do not show "No data".
- Known `endpoint` values: `/login`, `/logout`, `/dashboard`, `/tickets/`, `/tickets/search`, `/tickets/:id`, `/tickets/:id/export`, `/tickets/:id/comment`, `/profile/`, `/kb/`, `/kb/view`, `/admin/`, `/admin/fetch`, `unmatched`.
- Blind spot by design: a successful SQLi, traversal or IDOR returns 200 and is invisible in metrics; only the Wazuh rules on the logged payload see it.

## 5. Wazuh integration

- Logs reach Wazuh through the shared `./logs` bind mount, read directly by `wazuh.manager` with a `<localfile>` block (no agent): `<log_format>json</log_format>` on `/var/log/app/app.log`, appended to `wazuh/config/wazuh_cluster/wazuh_manager.conf`.
- Custom rules: `wazuh/rules/local_rules.xml`, reserved IDs **100000-100999**: 100010-100099 auth, 100100-100199 web attacks, 100200-100299 scan, 100300-100399 errors.
- Level convention: 3 = info, 7 = suspicious, 10 = attack likely, 12+ = critical.
- Rules depend on `event_type`, `source_ip`, `user`, `endpoint`, `status_code`, `query`, `body`, `user_agent`; changing these fields requires team approval.

| Rule ID | Status | Detects |
|---------|--------|---------|
| 100000 | done | Base rule: SupportDesk JSON event |
| 100010 | done | `auth_failure` (level 3) |
| 100011 | done | Brute force: 5 failures / 60 s, same IP, level 10 |
| 100012 | done | Attack tool detected via `user_agent` (sqlmap/nikto/nmap), level 12 |
| 100100 | done | SQL injection in `query` (GET), level 12 |
| 100101 | done | SQL injection in `body` (POST), level 12 |
| 100200 | done | `not_found` (404), level 3 |
| 100201 | done | Scan: 15 not_found / 20 s, same IP, level 8 |
| 100102 | done | Path traversal (`../` in `query`), level 12 |
| 100103 | done | Ticket export access (`/tickets/:id/export`), level 3 |
| 100104 | done | IDOR enumeration: 10 exports / 20 s, same IP, level 10 |
| 100300 | planned | `server_error` burst |

## 6. Grafana / Prometheus (monitoring)

- Grafana UI: `http://localhost:3001`, admin credentials from `.env`.
- Datasource (provisioned): name `Prometheus`, **uid `prometheus`**, `http://prometheus:9090`. Dashboards reference this uid.
- Files: `monitoring/grafana/provisioning/datasources/prometheus.yml`, `monitoring/grafana/provisioning/dashboards/dashboards.yml`, dashboards in `monitoring/grafana/dashboards/` (`app-health.json`, `security.json`), mounted at `/etc/grafana/dashboards`.
- Dashboards use only metrics from section 4.
- Change workflow: edit in the UI, export to JSON, overwrite the file in the repo, commit. The repo copy is the source of truth.

## 7. Repository layout and conventions

```
.
├── CONTRACT.md
├── docker-compose.yml
├── .env.example
├── app/supportdesk/   (code, Dockerfile, package.json)
├── monitoring/        (prometheus.yml, grafana/provisioning, grafana/dashboards)
├── wazuh/             (config, rules, decoders; certs git-ignored)
├── tests/             (functional + non-functional)
├── attacks/           (attack plans + runbooks)
└── docs/
```

- Branching: <TBD: main + feature branches, PR review by 1 person>
- Commit style: <TBD>
- Check-ins / collaboration channel: <TBD>

## 8. Attack surface (for rules and Attack Plans)

Test accounts (seed data, demo only): `admin@supportdesk.local` / `Admin_123`, `helpdesk@supportdesk.local` / `Help_123`, and eight users such as `jdupont@supportdesk.local` / `User_123`. All users share one password, which makes password spraying possible.

| Scenario | Endpoint | Flaw | Logged signal | MITRE |
|----------|----------|------|---------------|-------|
| Brute force / spraying | `POST /login` | No lockout, plain-text passwords | `auth_failure` x N | T1110.001 / .003 |
| SQL injection | `GET /tickets?status=&priority=&sort=`, `POST /tickets/search` | String-concatenated SQL | payload in `query`/`body`, possible `server_error` | T1190 |
| Path traversal | `GET /kb/view?doc=` | Unvalidated path | `../` in `query` | T1190 |
| SSRF | `POST /admin/fetch` (admin) | Unrestricted `fetch(url)` | internal host in `body` | T1190 |
| IDOR | `GET /tickets/:id/export`, `/tickets/:id` | No ownership check | repeated ticket-export `request` events (status 200) from one IP, detected by volume (rule 100104); future: log ticket owner for a precise `access_denied` | T1213 |
| Reconnaissance | any | None | burst of `not_found` | T1595.003 |

## 9. Changelog

| Version | Date | Change | Validated by |
|---------|------|--------|--------------|
| 0.1 | 2026-10-15 | Initial draft | |
| 0.2 | 2026-10-29 | Aligned with the code and compose: real service names and ports (Grafana on 3001), `PORT`/`SESSION_SECRET`/Wazuh env vars, removed `LOG_LEVEL` and `METRICS_ENABLED`, login logged as 302 with email in `user`, `source_ip` decision, route-template `endpoint` label, Grafana provisioning, Wazuh rule ID plan, attack surface table | |
| 0.3 | 2026-11-03 | Section 5 updated: rules 100000/100100/100101/100201 marked done (implemented and tested), threshold 5/60s, logs via ./logs bind mount, brute force uses ffuf | Enzo |