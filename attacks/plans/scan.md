## Attack Plan -- Directory scanning

### Rules of engagement

Attacks are limited to the local dockerized instance.
No third-party targets, no network scanning outside scope.
Single target: the SupportDesk application on 127.0.0.1:3000.

### Scope

All HTTP routes of the SupportDesk application (path enumeration),
without authentication.

### Attack vectors

Directory scanning / enumeration: GET requests against a large number
of paths to discover existing pages and generate 404 errors in bursts.

### Tools used

- ffuf (web path fuzzing)
- Path list: /usr/share/seclists/Discovery/Web-Content/common.txt

### Success criteria

The detection system must generate an alert with severity >= 8 and
rule ID 100201 (probable directory scanning) during the attack.

### Stop criteria

- Natural end: the attack stops when the path list is exhausted.
- Manual stop (Ctrl+C) if the application becomes unavailable or goes
  out of scope.

### MITRE ATT&CK mapping

Targeted technique: T1595 -- Active Scanning.