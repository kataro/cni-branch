#!/usr/bin/env bash
# Т8: время от kubectl apply до первого блокированного запроса (требуется синхронизация времени NTP)
NS=netpol-test; KB=${KUBECTL:-kubectl}
$KB -n $NS delete networkpolicy --all >/dev/null 2>&1; sleep 3
$KB -n $NS exec client-frontend -- sh -c 'while :; do c=$(curl -s -o /dev/null -m 0.3 -w "%{http_code}" http://web/); echo "$(date +%s%N) $c"; sleep 0.05; done' > probe.log &
PID=$!; sleep 3
T0=$(date +%s%N); $KB apply -f netpol/10-default-deny-ingress.yaml >/dev/null; sleep 6; kill $PID 2>/dev/null
awk -v t0=$T0 '$1>=t0 && $2=="000"{printf "Время применения политики: %.0f мс\n",($1-t0)/1e6; exit}' probe.log
