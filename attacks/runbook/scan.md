# Runbook -- Directory scanning

## Tools used
- ffuf (web path fuzzing)
- wordlist: /usr/share/seclists/Discovery/Web-Content/common.txt

## Commands executed
```
./attacks/scripts/scan.sh
```
```
ffuf -u http://127.0.0.1:3000/FUZZ \
     -w /usr/share/seclists/Discovery/Web-Content/common.txt \
     -mc all
```

## Observations
- 4751 paths tested in ~2 seconds.
- Most paths returned 404 (nonexistent pages).
- Real pages found: /login, /tickets, /admin, /dashboard,
  /profile, /kb, /logout.
- The application stayed available throughout the attack.

## Wazuh alerts
| Rule | Level | Count | Description |
|-------|--------|--------|-------------|
| 100200 | 3 | 4091 | Page not found (404) |
| 100201 | 8 | 436 | Probable directory scanning from the source IP |

## Detection time
~2 seconds (start 11:08:16, first 100201 alert at 11:08:17).

## Exploited weakness
The application does not rate-limit requests: an attacker can
enumerate thousands of paths in a few seconds without being blocked.
