# Monitoring and detection setup: Prometheus, Grafana, Wazuh

How to install and check the three tools. They all start from the same `docker-compose.yml`. For the application itself, see the SupportDesk setup.

## 0. Before you start

| Need | Detail |
|---|---|
| Docker + Compose v2 | `docker compose version` |
| RAM | About 6 GB free (the Wazuh indexer is heavy) |
| Linux host | `sudo sysctl -w vm.max_map_count=262144` (once per boot; add `vm.max_map_count=262144` to `/etc/sysctl.conf` to keep it) |
| Free ports | 3001, 5601, 9090, 9200, 1514, 1515, 55000 |

```bash
cp .env.example .env     # then edit the values (see below)
```

| Variable | Tool | Note |
|---|---|---|
| `GRAFANA_ADMIN_USER` / `GRAFANA_ADMIN_PASSWORD` | Grafana | password required |
| `INDEXER_USERNAME` / `INDEXER_PASSWORD` | Wazuh | also the Wazuh dashboard login |
| `API_USERNAME` / `API_PASSWORD` | Wazuh API | |
| `DASHBOARD_USERNAME` / `DASHBOARD_PASSWORD` | Wazuh dashboard | |

`.env` is never committed.

## 1. Start

```bash
# once: generate the Wazuh TLS certificates (git-ignored)
docker compose --profile setup run --rm wazuh-certs-generator

docker compose up -d --build
docker compose ps          # wait about a minute for Wazuh
```

If Docker says a certificate file already exists or is not readable, the certs are root-owned:
`sudo chown -R $USER:$USER wazuh/config/wazuh_indexer_ssl_certs && chmod 644 wazuh/config/wazuh_indexer_ssl_certs/*.pem`

## 2. Prometheus

| | |
|---|---|
| URL | http://localhost:9090 |
| Config | `monitoring/prometheus.yml` |
| Role | Scrapes the app's `/metrics` every 5 s |

The config has a scrape job for the app (target `supportdesk:3000`, path `/metrics`) and one for Prometheus itself. The `job_name` must match the `job` label used in the Grafana queries.

**Check**
1. Open Status > Targets: the app target must be **UP**.
2. In the Graph tab, run `up` (1 = reachable) and `http_requests_total` (data appears after some traffic).

**After editing `prometheus.yml`:** `docker compose restart prometheus`

## 3. Grafana

| | |
|---|---|
| URL | http://localhost:3001 (3000 is the app) |
| Login | `GRAFANA_ADMIN_USER` / `GRAFANA_ADMIN_PASSWORD` |
| Role | Draws dashboards from Prometheus |

Everything is provisioned from files, so nothing is configured in the UI:

| File | Role |
|---|---|
| `monitoring/grafana/provisioning/datasources/prometheus.yml` | Prometheus datasource (`http://prometheus:9090`) |
| `monitoring/grafana/provisioning/dashboards/dashboards.yml` | Loads dashboards from `/etc/grafana/dashboards` into the SentinelX folder (reload every 10 s) |
| `monitoring/grafana/dashboards/` | The dashboards: **AppHealth** and **Security** |

The compose mounts `./monitoring/grafana/provisioning` and `./monitoring/grafana/dashboards` into the container, read-only.

**Check**
1. Log in and open the **SentinelX** folder: both dashboards are listed.
2. Open AppHealth: panels show data once the app has received some requests.
3. Check the datasource from a terminal:
   ```bash
   curl -u admin:<GRAFANA_ADMIN_PASSWORD> localhost:3001/api/datasources
   ```
   The Prometheus datasource must be listed, and its `uid` must be the one used in the dashboard JSON.

**Change a dashboard:** edit it in the UI, export as **classic JSON** (not the v2 resource format), overwrite the file in `monitoring/grafana/dashboards/`, commit. Grafana reloads the files every 10 s, so an unexported UI edit is lost.

**After editing a datasource file:** `docker compose restart grafana`

## 4. Wazuh

Four containers: `wazuh.manager` (analyses logs, raises alerts), `wazuh.indexer` (stores alerts), `wazuh.dashboard` (UI), and a one-shot certificate generator.

| | |
|---|---|
| Dashboard | https://localhost:5601 (accept the self-signed certificate) |
| Login | `INDEXER_USERNAME` / `INDEXER_PASSWORD` |
| Indexer | https://localhost:9200 |
| API | https://localhost:55000 (`API_*`) |

### 4.1 Passwords

The Wazuh passwords in `.env` must match the bcrypt hashes in `wazuh/config/wazuh_indexer/internal_users.yml`. Change one without the other and the dashboard fails with "Authentication finally failed". Keep the official defaults unless you change both.

### 4.2 How the app log reaches Wazuh

- The app writes JSON lines to `/var/log/app/app.log`, which is the `./logs` bind mount on the host. The manager mounts the same folder read-only.
- `wazuh/config/wazuh_cluster/wazuh_manager.conf` contains a `<localfile>` block that reads it:
  ```xml
  <localfile>
    <log_format>json</log_format>
    <location>/var/log/app/app.log</location>
  </localfile>
  ```
- No agent is needed.

### 4.3 Custom rules

Rules are in `wazuh/rules/local_rules.xml` (IDs 100000-100999), mounted into the manager at `/wazuh-config-mount/etc/rules/`. The list is in CONTRACT section 5.

**Important:** the manager keeps `/var/ossec/etc` in a persistent volume (`wazuh_etc`) and only copies the mounted files on its *first* start. A plain `docker compose restart wazuh.manager` does **not** reload an edited `local_rules.xml`. Use one of these instead:

```bash
# resync the file into the live ruleset, then reload
docker compose exec wazuh.manager \
  cp /wazuh-config-mount/etc/rules/local_rules.xml /var/ossec/etc/rules/local_rules.xml
docker compose exec wazuh.manager /var/ossec/bin/wazuh-control restart
```

```bash
# or start clean (wipes Wazuh data)
docker compose down && docker compose up -d
```

Test a rule against a log line (paste one line from `logs/app.log`):

```bash
docker compose exec wazuh.manager /var/ossec/bin/wazuh-logtest
```

### 4.4 Wazuh dashboard configuration

1. Open https://localhost:5601 and log in.
2. In Discover (or Threat Hunting), use the index pattern `wazuh-alerts-*` and filter on `rule.groups: sentinel`.
3. Required views:

| View | Field |
|---|---|
| Filter by severity | `rule.level` |
| Timeline | `@timestamp` |
| Filter by event type | `data.event_type` |
| Filter by source | `data.source_ip` |

4. Import the saved views: Dashboard management > Saved objects > Import `wazuh/dashboard/export.ndjson`.

### 4.5 Check

```bash
# containers healthy
docker compose ps

# the manager is reading the app log
docker compose exec wazuh.manager grep "app.log" /var/ossec/logs/ossec.log

# watch alerts live
docker compose exec wazuh.manager tail -f /var/ossec/logs/alerts/alerts.json
```

Then send a few failed logins to the app: rule 100010 (and 100011 after 5 failures in 60 s) must appear in the dashboard.

## 5. End-to-end check

1. Prometheus: the app target is UP.
2. Grafana: AppHealth shows data after some traffic.
3. Run a brute force against the app (see `attacks/`): the Auth Failures panel on the Security dashboard turns yellow, then red.
4. Wazuh: rule 100011 shows in the dashboard.

## 6. Stop and reset

| Goal | Command |
|---|---|
| Stop, keep data | `docker compose down` |
| Restart one tool | `docker compose restart prometheus` (or `grafana`, `wazuh.manager`) |
| Reset everything (wipes Grafana, Prometheus and Wazuh data) | `docker compose down -v` |

## 7. Troubleshooting

| Symptom | Fix |
|---|---|
| `compose up` says a variable is missing | No `.env` next to `docker-compose.yml` |
| Wazuh indexer exits immediately | `vm.max_map_count` not set |
| Wazuh dashboard: "Authentication finally failed" | `.env` passwords do not match `internal_users.yml` |
| Certificate file "exists" or permission error | Certs are root-owned: see the `chown` command in section 1 |
| Wazuh shows no app alerts | Check `logs/app.log` has lines, that `ossec.log` mentions `app.log`, and test a line with `wazuh-logtest` |
| An edited rule has no effect | A plain restart does not reload the mounted rules (persistent `wazuh_etc` volume); resync the file then `wazuh-control restart`, or `down -v && up` -- see section 4.3 |
| Prometheus target DOWN | The app is not running, or the target name or port in `prometheus.yml` is wrong |
| Grafana "Datasource ... was not found" | The datasource uid in the dashboard JSON does not match the provisioned one: check `/api/datasources`, then `docker compose restart grafana` |
| Dashboards missing in Grafana | Check the dashboards mount and `docker compose logs grafana` |
| Grafana panels "No data" | Target not UP, no traffic yet, or the `job` label in the query does not match `prometheus.yml` |
| Dashboard JSON is ignored | It was exported in the v2 format: re-export as classic JSON |