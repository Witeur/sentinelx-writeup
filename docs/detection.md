# Documentation -- Detection (Wazuh)

This document describes how the detection built with Wazuh works on the
SupportDesk application.

## 1. How logs reach Wazuh

The application writes its logs in JSON format (one event per line) to
the file `/var/log/app/app.log`.

This file is shared between the application container and the Wazuh
container. The Wazuh manager reads it through a `<localfile>` block
added to its configuration
(wazuh/config/wazuh_cluster/wazuh_manager.conf):

```xml
<localfile>
  <log_format>json</log_format>
  <location>/var/log/app/app.log</location>
</localfile>
```

Agentless mode: the manager reads the shared file directly. An agent
would only be needed to monitor remote machines or to use advanced
features (file integrity monitoring, active response), which is out of
scope for this project.

## 2. Decoding

Wazuh automatically decodes the JSON. Every log field (event_type,
source_ip, user, endpoint, status_code, query, body, user_agent...)
becomes available to the rules.

## 3. Rule chaining

All custom rules are in `wazuh/rules/local_rules.xml`. They are chained:

```
86600 (Wazuh native JSON decoder)
  └─ 100000 (SupportDesk application log)
        ├─ 100010 (auth_failure) ──── 100011 (brute force)
        ├─ 100200 (not_found) ─────── 100201 (scan)
        ├─ 100012 (attack tool via user_agent)
        ├─ 100100 (SQL injection in query)
        ├─ 100101 (SQL injection in body)
        ├─ 100102 (path traversal in query)
        └─ 100103 (ticket export) ──── 100104 (IDOR enumeration)
```

Rule 100000 recognizes an application log through the `event_type`
field. All other rules depend on it.

## 4. The rules

| ID | Level | Detects | Condition | MITRE |
|----|-------|---------|-----------|-------|
| 100000 | 2 | SupportDesk application log | known event_type | - |
| 100010 | 3 | Single failed login | event_type = auth_failure | - |
| 100011 | 10 | Brute force | 5 auth_failure in 60 s, same IP | T1110 |
| 100012 | 12 | Attack tool | user_agent = sqlmap, nikto, nmap | T1595 |
| 100200 | 3 | Page not found (404) | event_type = not_found | - |
| 100201 | 8 | Directory scanning | 15 not_found in 20 s, same IP | T1595 |
| 100100 | 12 | SQL injection (GET) | SQL pattern in the query field | T1190 |
| 100101 | 12 | SQL injection (POST) | SQL pattern in the body field | T1190 |
| 100102 | 12 | Path traversal / LFI | traversal pattern in the query field | T1190 |
| 100103 | 3 | Ticket export access | endpoint = /tickets/:id/export | T1213 |
| 100104 | 10 | IDOR enumeration | 10 exports in 20 s, same IP | T1213 |

## 5. Simple rules and threshold rules

- Simple rules (100010, 100012, 100100, 100101, 100102, 100103, 100200):
  they analyze a single log line.
- Threshold rules (100011, 100201, 100104): they count how many times
  another rule fired (frequency + timeframe) from the same IP
  (same_field). They distinguish an isolated event from a real attack.

## 6. Severity levels

- 3: information (isolated event)
- 8: suspicious (scan)
- 10: likely attack (brute force, IDOR enumeration)
- 12: critical attack (SQL injection, path traversal, attack tool)

## 7. Testing a rule

To test a rule without launching a real attack:

```
docker compose exec wazuh.manager /var/ossec/bin/wazuh-logtest
```
Paste a JSON log line: Wazuh shows the decoding (phase 2) and the
triggered rule (phase 3).

## 8. Viewing alerts

Alerts are available in the Wazuh dashboard:
https://localhost:5601 -> Threat Hunting menu.