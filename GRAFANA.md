# Grafana

Grafana is the metrics view of SENTINEL X. It reads Prometheus and answers two questions: **is the app healthy**, and **is something abnormal happening** (a possible attack). It sees volumes, errors and latency, not payloads. Payload-based detection is Wazuh's job.

## 1. Where it sits

```
SupportDesk :3000 --/metrics--> Prometheus :9090 --PromQL--> Grafana :3001
```

- URL: http://localhost:3001, login from `GRAFANA_ADMIN_USER` / `GRAFANA_ADMIN_PASSWORD` in `.env`.
- Prometheus scrapes the app's `/metrics` every 5 s.
- Everything is **provisioned from files**: nothing is configured by hand in the UI.
- Both dashboards sit in the **SentinelX** folder, refresh every 5 s and show the last 6 hours by default.

## 2. Files

| File | Role |
|---|---|
| `monitoring/grafana/provisioning/datasources/prometheus.yml` | Declares the Prometheus datasource (`http://prometheus:9090`) |
| `monitoring/grafana/provisioning/dashboards/dashboards.yml` | Loads dashboards from `/etc/grafana/dashboards` into the SentinelX folder (reload every 10 s) |
| `monitoring/grafana/dashboards/` | The two dashboard files: **AppHealth** and **Security** |

In `docker-compose.yml`, the grafana service mounts `./monitoring/grafana/provisioning` and `./monitoring/grafana/dashboards` read-only.

## 3. Dashboard: AppHealth

Question answered: **is SupportDesk up, fast and error-free?**

| Panel | Type | Query (summary) | What it tells you |
|---|---|---|---|
| Uptime | time series | `up{job="sentinelx-app",service="app"}` | Is Prometheus reaching the app (1 = up, 0 = down) |
| Number of Requests | time series | `sum(rate(http_requests_total[1m]))` | Request rate (req/s) |
| Error Rate | gauge | share of 4xx and 5xx among all requests, 5 min | Green below 1%, yellow from 1%, red from 5% |
| Availability | gauge | `avg(avg_over_time(up{job="sentinelx-app"}[5m]))` | Share of time the app was up. Red, then yellow from 95%, green from 99% |
| Average Latency | stat | `http_request_duration_seconds` sum / count, 5 min | Mean response time |
| P95 Latency by Endpoint | time series | `histogram_quantile(0.95, ...)` by `endpoint` | Slowest 5% per route. Yellow from 0.3 s, red from 1 s |
| Total Requests in Time Range | stat | `sum(increase(http_requests_total[$__range]))` | Requests over the selected time window |
| Traffic by HTTP Method | time series | `sum by (method) (rate(http_requests_total[1m]))` | GET vs POST mix |
| Slow Requests (> 0.5 seconds) | gauge | `1 - (requests under 0.5 s / all requests)`, 5 min | Share of requests slower than 0.5 s |

## 4. Dashboard: Security

Question answered: **does the traffic look like an attack?**

There are no separate alert tiles. The stat panels change colour when a threshold is crossed, and that colour is the alert.

| Panel | Type | Query (summary) | Threshold (yellow / red) | Points to |
|---|---|---|---|---|
| Auth Failures | stat | `sum(increase(auth_failures_total[5m]))` | 5 / 20 | Brute force, password spraying |
| Failed vs Successful Logins | stat, 2 queries | `auth_failures_total` and `auth_success_total`, 1 min | none | A success after many failures |
| 404 (Last Minute) | stat | `sum(increase(http_requests_total{status_code="404"}[1m]))` | 10 / 20 | Scan, dirbusting |
| 404 Over Time | time series | same query over time | none | When the scan started and stopped |
| 403 denied (Last minute) | stat | `sum(increase(http_requests_total{status_code=~"401\|403"}[1m]))` | 1 / 10 | Privilege probing (e.g. non-admin on `/admin`) |
| Errors By Type | time series | `sum by (type) (rate(app_errors_total[1m]))` | none | 4xx and 5xx bursts (a SQL injection probe that breaks the query gives 5xx) |
| Traffic Spike | time series | `sum(rate(http_requests_total[1m]))` | none | Flooding, load tests |

### Attack to panel to Wazuh rule

| Attack | Grafana panel | Wazuh rule |
|---|---|---|
| Brute force / spraying | Auth Failures, Failed vs Successful Logins | 100010, 100011 |
| Scan / dirbusting | 404 (Last Minute), 404 Over Time | 100200, 100201 |
| Privilege probing | 403 denied | none yet |
| SQL injection (when it errors) | Errors By Type | 100100, 100101 (payload), 100300 planned (5xx burst) |
| Flooding | Traffic Spike | none |
| Path traversal, SSRF, IDOR | no panel yet | 100102, 100103, 100104 (planned) |

## 5. What Grafana cannot see (important)

Metrics only know counts, status codes and timings. A **successful** SQL injection, path traversal or IDOR returns **HTTP 200**, so it looks like a normal request. These appear only in the logs and are detected by Wazuh. In the demo, Grafana shows "something is happening" and Wazuh names the attack.

## 6. Working on dashboards

1. Edit the dashboard in the UI.
2. Export it as **classic JSON** (not the v2 resource format).
3. Make sure the datasource reference matches the provisioned Prometheus datasource.
4. Overwrite the file in `monitoring/grafana/dashboards/` and commit (`feat(grafana): ...`).

The repo copy is the source of truth: Grafana reloads the files every 10 s, so an unexported UI edit is lost.