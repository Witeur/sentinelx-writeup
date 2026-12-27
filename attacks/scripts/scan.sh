#!/usr/bin/env bash
# Scenario 2 : scan de repertoires (ffuf) -- MITRE T1595

ffuf -u http://127.0.0.1:3000/FUZZ \
     -w /usr/share/seclists/Discovery/Web-Content/common.txt \
     -H "X-Forwarded-For: 203.0.113.42" \
     -fc 404