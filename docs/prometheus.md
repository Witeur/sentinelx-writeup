# Prometheus

## Launch

```bash
docker compose up -d --build supportdesk prometheus grafana
```

## Verification

Open http://localhost:9090 then go to **Status -> Targets**. The `sentinelx-app` target using `supportdesk:3000` must be `UP`.

## Metrics

| Metric | Type | Labels |
|----------|------|--------|
| `http_requests_total` | counter | `method`, `endpoint`, `status_code` |
| `http_request_duration_seconds` | histogram | `method`, `endpoint` |
| `http_requests_in_flight` | gauge | none |
| `auth_failures_total` | counter | `endpoint` |
| `auth_success_total` | counter | `endpoint` |
| `app_errors_total` | counter | `type` |

Labeled counters are initialized to zero at startup so their series are available before the first event. This avoids false `No data` in the dashboards and `increase()` with no initial value.

## Test

```bash
node --test tests/metrics.test.js
```

## Known limitation

`/metrics` is accessible without authentication in this local test environment.
