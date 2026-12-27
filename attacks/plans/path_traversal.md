## Attack Plan -- Path traversal / LFI

### Rules of engagement

Attacks are limited to the local dockerized instance.
No third-party targets, no network scanning outside scope.
Single target: the SupportDesk application on 127.0.0.1:3000.
Source IP used: 203.0.113.42 (via X-Forwarded-For).

### Scope

The /kb/view endpoint (GET), parameter doc, of the SupportDesk
application.

### Attack vectors

Path traversal / Local File Inclusion: a regular authenticated user
sends ../ sequences in the doc parameter to escape the public/kb
directory and read arbitrary files on the server (e.g. /etc/passwd,
application source, seeded database).

### Tools used

- curl (HTTP requests with the session cookie, with X-Forwarded-For)

### Success criteria

The detection system must generate an alert with severity >= 12 and
rule ID 100102 (path traversal attempt detected in the query) during
the attack.

### Stop criteria

- Natural end: the attack stops after the targeted files have been
  requested.
- Manual stop (Ctrl+C) if the application becomes unavailable or goes
  out of scope.

### MITRE ATT&CK mapping

Targeted technique: T1190 -- Exploit Public-Facing Application.
