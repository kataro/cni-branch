#!/usr/bin/env bash
# Создаёт N лишних NetworkPolicy в namespace netpol-test: ./gen_policies.sh 1000 | kubectl apply -f -
N=${1:-100}
for i in $(seq 1 "$N"); do
cat <<EOF
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata: {name: load-$i, namespace: netpol-test}
spec:
  podSelector: {matchLabels: {app: load-$i}}
  policyTypes: [Ingress]
  ingress:
  - from: [{ipBlock: {cidr: 172.16.$((i/250)).$((i%250))/32}}]
    ports: [{protocol: TCP, port: $((1000+i%60000))}]
EOF
done
