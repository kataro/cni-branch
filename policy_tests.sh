#!/usr/bin/env bash
# Использование: ./policy_tests.sh <конфигурация> <flannel|calico|cilium>
set -uo pipefail
CFG=${1:?}; CNI=${2:?}; SETTLE=${SETTLE:-8}; OUT=results/$CFG; mkdir -p "$OUT"
KB=${KUBECTL:-kubectl}; D=netpol; NS=netpol-test
echo "cfg,test,description,expected,actual,pass" > "$OUT/policy.csv"
req() { $KB -n "$1" exec "$2" -- curl -sk -o /dev/null -m 3 -w '%{http_code}' "$3" 2>/dev/null || true; }
check() { # id описание ожидание(allow|deny) ns pod url
  local code got; code=$(req "$4" "$5" "$6")
  if [[ $code == 2* || $code == 3* || ( ${7:-} == any && $code != 000 ) ]]; then got=allow; else got=deny; fi
  local ok=FAIL; [[ $got == "$3" ]] && ok=PASS
  echo "$CFG,$1,\"$2\",$3,$got,$ok" | tee -a "$OUT/policy.csv"
}
reset() { $KB -n $NS delete networkpolicy --all >/dev/null 2>&1; $KB delete globalnetworkpolicy --all >/dev/null 2>&1 || true
          $KB -n $NS delete ciliumnetworkpolicy --all >/dev/null 2>&1 || true; sleep 3; }
apply() { $KB apply -f "$1" >/dev/null; sleep "$SETTLE"; }
WEB=http://web.$NS
$KB apply -f $D/00-test-env.yaml >/dev/null
$KB -n $NS wait --for=condition=Ready pod --all --timeout=180s >/dev/null
$KB -n other-ns wait --for=condition=Ready pod --all --timeout=180s >/dev/null
reset
check T1a "Связность без политик (frontend)" allow $NS client-frontend $WEB:80
check T1b "Связность без политик (other)" allow $NS client-other $WEB:80
apply $D/10-default-deny-ingress.yaml
check T2 "default-deny ingress: frontend -> web" deny $NS client-frontend $WEB:80
reset; apply $D/11-allow-frontend-80.yaml
check T3a "allow role=frontend: frontend -> web:80" allow $NS client-frontend $WEB:80
check T3b "allow role=frontend: other -> web:80" deny $NS client-other $WEB:80
check T5 "ограничение порта: frontend -> web:8080" deny $NS client-frontend $WEB:8080
reset; apply $D/10-default-deny-ingress.yaml; $KB apply -f $D/12-allow-other-ns.yaml >/dev/null; sleep "$SETTLE"
check T4a "namespaceSelector: client-ns -> web:80" allow other-ns client-ns $WEB:80
check T4b "namespaceSelector: client-other -> web:80" deny $NS client-other $WEB:80
reset; apply $D/14-egress-frontend.yaml
check T6a "egress: frontend -> web:80 (с DNS)" allow $NS client-frontend $WEB:80
check T6b "egress: frontend -> web:8080" deny $NS client-frontend $WEB:8080
reset; apply $D/15-egress-ipblock.yaml
NODE=${NODE_IP:-192.168.56.10}
check T7a "ipBlock: other -> узел $NODE:6443" allow $NS client-other https://$NODE:6443 any
check T7b "ipBlock: other -> pod web (исключён)" deny $NS client-other $WEB:80
if [[ $CNI == calico ]]; then reset; apply $D/20-calico-gnp.yaml
  check T9a "GlobalNetworkPolicy deny: other -> web" deny $NS client-other $WEB:80
  check T9b "GlobalNetworkPolicy: frontend -> web" allow $NS client-frontend $WEB:80; fi
if [[ $CNI == cilium ]]; then reset; apply $D/21-cilium-l7.yaml
  check T10a "L7 HTTP: GET / разрешён" allow $NS client-frontend $WEB:80/
  code=$($KB -n $NS exec client-frontend -- curl -sk -o /dev/null -m 3 -w '%{http_code}' -X POST $WEB:80/ 2>/dev/null || true)
  [[ $code == 403 ]] && r=PASS || r=FAIL
  echo "$CFG,T10b,\"L7 HTTP: POST отклонён (код 403)\",403,$code,$r" | tee -a "$OUT/policy.csv"; fi
reset
