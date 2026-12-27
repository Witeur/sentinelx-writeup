## Attack Plan -- SQL injection

### Rules of engagement

Attacks are limited to the local dockerized instance.
No third-party targets, no network scanning outside scope.
Single target: the SupportDesk application on 127.0.0.1:3000.
Authentication required: account jdupont@supportdesk.local.

### Scope

The /tickets/search endpoint (POST), "search" field. Access restricted
to authenticated users.

### Attack vectors

SQL injection: inserting SQL payloads into the search field, which is
built by direct string concatenation in the query
(... WHERE t.title LIKE '%${search}%'). Allows displaying all tickets
(OR 1=1) and extracting the users table via UNION SELECT.

### Tools used

- curl (manual payload submission via POST with the session cookie)
- sqlmap (automated exploitation and database extraction)

### Success criteria

The detection system must generate an alert with severity >= 12 and
rule ID 100101 (SQL injection in the body) during the attack.

### Stop criteria

- Natural end: the attack stops after the SQL payloads are sent
  (users table extracted = objective reached).
- Manual stop (Ctrl+C) if the application becomes unavailable or goes
  out of scope.

### MITRE ATT&CK mapping

Targeted technique: T1190 -- Exploit Public-Facing Application.