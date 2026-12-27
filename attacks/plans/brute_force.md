## Attack Plan -- Authentication brute force

### Rules of engagement

Attacks are limited to the local dockerized instance.
No third-party targets, no network scanning outside scope.
Single target: the SupportDesk application on 127.0.0.1:3000.
Target account: admin@supportdesk.local.

### Scope

The /login endpoint (POST) of the SupportDesk application.

### Attack vectors

Authentication brute force: repeated password attempts against the
login form using a password wordlist.

### Tools used

- ffuf (POST form fuzzing, with X-Forwarded-For header for a real source IP)
- Wordlist: common passwords + the real password

### Success criteria

The detection system must generate an alert with severity >= 10 and
rule ID 100011 (probable brute force: 5 failures in 60 s from the same
IP) during the attack.

### Stop criteria

- Natural end: the attack stops when the password wordlist is
  exhausted (102 passwords).
- Manual stop (Ctrl+C) if the application becomes unavailable or goes
  out of scope.

### MITRE ATT&CK mapping

Targeted technique: T1110 -- Brute Force.