#!/usr/bin/env bash
# Одна конфигурация целиком: кластер kind -> плагин -> замеры -> тесты политик -> удаление кластера
set -uo pipefail
CFG=${1:?}; export RUNS=${RUNS:-5} T=${T:-10} OMIT=${OMIT:-3}
case $CFG in
  K0-host) PLUGIN=host; KC=default;;
  K1-flannel) PLUGIN=flannel; KC=base;;
  K2-calico-vxlan) PLUGIN=calico; KC=base; ENC=VXLAN;;
  K3-calico-bgp) PLUGIN=calico; KC=base; ENC=None;;
  K4-cilium-tunnel) PLUGIN=cilium; KC=base; MODE=tunnel;;
  K5-cilium-native) PLUGIN=cilium; KC=noproxy; MODE=native;;
  *) echo "неизвестная конфигурация $CFG"; exit 2;;
esac
step() { echo; echo "### $*"; }
cleanup() { kind delete cluster --name cni >/dev/null 2>&1; }
trap cleanup EXIT
kind delete cluster --name cni >/dev/null 2>&1
step "создание кластера kind ($KC)"
kind create cluster --name cni --config kind/$KC.yaml --wait 0s || exit 1
docker network connect kind "$(hostname)" 2>/dev/null || true
kind get kubeconfig --name cni --internal > /root/.kube/config
W=($(kubectl get nodes -l '!node-role.kubernetes.io/control-plane' -o name | sort))
kubectl label "${W[0]}" perf-node=worker1 --overwrite; kubectl label "${W[1]}" perf-node=worker2 --overwrite
CP_IP=$(docker inspect -f '{{.NetworkSettings.Networks.kind.IPAddress}}' cni-control-plane)
case $PLUGIN in
 flannel) step "Flannel"; kubectl apply -f https://github.com/flannel-io/flannel/releases/latest/download/kube-flannel.yml || exit 1;;
 calico) step "Calico $ENC"
  kubectl create -f https://raw.githubusercontent.com/projectcalico/calico/v3.33.1/manifests/tigera-operator.yaml || exit 1
  cat <<EOF | kubectl create -f - || exit 1
apiVersion: operator.tigera.io/v1
kind: Installation
metadata: {name: default}
spec:
  calicoNetwork:
    ipPools:
    - {cidr: 10.244.0.0/16, encapsulation: $ENC, natOutgoing: Enabled, nodeSelector: all()}
---
apiVersion: operator.tigera.io/v1
kind: APIServer
metadata: {name: default}
spec: {}
EOF
  ;;
 cilium) step "Cilium $MODE"
  if [ "$MODE" = tunnel ]; then
    cilium install --version 1.20.5 --set ipam.mode=kubernetes --set routingMode=tunnel --set tunnelProtocol=vxlan || exit 1
  else
    cilium install --version 1.20.5 --set ipam.mode=kubernetes --set routingMode=native \
      --set ipv4NativeRoutingCIDR=10.244.0.0/16 --set autoDirectNodeRoutes=true \
      --set kubeProxyReplacement=true --set k8sServiceHost=$CP_IP --set k8sServicePort=6443 || exit 1
  fi
  cilium status --wait --wait-duration 10m;;
esac
step "ожидание узлов"
kubectl wait --for=condition=Ready node --all --timeout=900s || exit 1
kubectl -n kube-system rollout status deploy/coredns --timeout=300s
mkdir -p results/$CFG
{ uname -r; kubectl version; kubectl get pods -A -o jsonpath='{range .items[*]}{.spec.containers[*].image}{"\n"}{end}' | sort -u; nproc; free -m; } > results/$CFG/env.txt 2>&1
step "замеры (n=$RUNS, t=${T}s)"
if [ "$PLUGIN" = host ]; then
  kubectl apply -f manifests/00-perf-pods.yaml -f manifests/01-perf-hostnet.yaml
  kubectl -n perf wait --for=condition=Ready pod/host-server pod/host-client --timeout=900s || exit 1
  ./run_bench.sh $CFG $RUNS host
else
  kubectl apply -f manifests/00-perf-pods.yaml
  kubectl -n perf wait --for=condition=Ready pod --all --timeout=900s || exit 1
  ./run_bench.sh $CFG $RUNS
  step "тесты политик"
  NODE_IP=$CP_IP SETTLE=8 ./policy_tests.sh $CFG $PLUGIN
  [ "$PLUGIN" != flannel ] && ./apply_time.sh | tee results/$CFG/apply_time.txt
fi
echo "### готово: $CFG"
