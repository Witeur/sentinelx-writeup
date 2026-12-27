#!/usr/bin/env bash
# Lance tous les scenarios d'attaque, un par un.
# A executer depuis la racine du projet : bash attacks/scripts/run_all.sh

for scenario in brute_force scan sql_injection idor path_traversal
do
     echo
     echo "######################################################"
     echo "###  Scenario : $scenario"
     echo "######################################################"
     bash "attacks/scripts/$scenario.sh"
done

echo
echo "[*] Tous les scenarios ont ete lances."
