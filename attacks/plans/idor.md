## Attack Plan -- IDOR (ticket export)

### Rules of engagement

Attacks are limited to the local dockerized instance.
No third-party targets, no network scanning outside scope.
Single target: the SupportDesk application on 127.0.0.1:3000.
Source IP used: 203.0.113.42 (via X-Forwarded-For).

### Scope

The /tickets/:id/export endpoint (GET) of the SupportDesk application.

### Attack vectors

Insecure Direct Object Reference: a regular authenticated user
(jdupont) iterates over ticket ids (1..42) and exports every ticket,
including those owned by other users, because the route never checks
ownership.

### Tools used

- curl (HTTP requests with the session cookie, with X-Forwarded-For)

### Success criteria

The detection system must generate an alert with severity >= 10 and
rule ID 100104 (probable IDOR enumeration: 10 ticket exports in 20 s
from the same IP) during the attack.

### Stop criteria

- Natural end: the attack stops when all ticket ids (1..42) have been
  requested.
- Manual stop (Ctrl+C) if the application becomes unavailable or goes
  out of scope.

### MITRE ATT&CK mapping

Targeted technique: T1213 -- Data from Information Repositories.
