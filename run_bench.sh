#!/usr/bin/env bash
# Использование: ./run_bench.sh <конфигурация> [число_запусков]
# Пример:        ./run_bench.sh K2-calico-vxlan 10     (К0: ./run_bench.sh K0-host 10 host)
set -euo pipefail
CFG=${1:?укажите идентификатор конфигурации}; RUNS=${2:-10}; MODE=${3:-pod}
NS=perf; K="kubectl -n $NS"; OUT=results/$CFG; mkdir -p "$OUT"
T=${T:-30}; OMIT=${OMIT:-5}; UDP_RATE=${UDP_RATE:-800M}
echo "cfg,scenario,proto,streams,run,mbps,retr,lost_pct,jitter_ms" > "$OUT/throughput.csv"
echo "cfg,scenario,run,tool,avg,p50,p99,max,mdev" > "$OUT/latency.csv"

if [[ $MODE == host ]]; then
  SRV=$(kubectl -n $NS get pod host-server -o jsonpath='{.status.hostIP}'); PORT=5301
  SC=("S0:host-client:$SRV"); SVC=""
else
  SRV=$($K get pod perf-server -o jsonpath='{.status.podIP}'); PORT=5201
  SVCIP=$($K get svc perf-server -o jsonpath='{.spec.clusterIP}')
  SC=("S1:perf-client-w1:$SRV" "S2:perf-client-w2:$SRV" "S3:perf-client-w2:$SVCIP")
fi

iperf() { # pod target proto streams -> stdout CSV (mbps,retr,lost,jitter)
  local pod=$1 tgt=$2 proto=$3 P=$4 extra=""
  [[ $proto == udp ]] && extra="-u -b $UDP_RATE"
  $K exec "$pod" -- iperf3 -c "$tgt" -p $PORT -t $T -O $OMIT -P "$P" $extra -J |
  if [[ $proto == tcp ]]; then
    jq -r '[.end.sum_received.bits_per_second/1e6,(.end.sum_sent.retransmits//0),"",""]|@csv'
  else
    jq -r '[.end.sum.bits_per_second/1e6,"",.end.sum.lost_percent,.end.sum.jitter_ms]|@csv'
  fi
}
for run in $(seq 1 "$RUNS"); do
  for s in $(shuf -e "${SC[@]}"); do
    IFS=: read -r name pod tgt <<<"$s"
    for spec in "tcp 1" "tcp 4" "udp 1"; do
      read -r proto P <<<"$spec"
      [[ $name == S3 && $proto == udp ]] && continue
      echo "$CFG,$name,$proto,$P,$run,$(iperf "$pod" "$tgt" "$proto" "$P")" >> "$OUT/throughput.csv"
    done
    # RTT: ICMP (не для ClusterIP), TCP-задержка qperf (не для ClusterIP), HTTP до nginx
    if [[ $name != S3 ]]; then
      r=$($K exec "$pod" -- ping -c 200 -i 0.2 -q "$tgt" | awk -F'[ /=]+' '/^rtt/{print $7","","","$8","$9}')
      IFS=, read -r avg _ _ mx md <<<"$r"
      echo "$CFG,$name,$run,ping,$avg,,,$mx,$md" >> "$OUT/latency.csv"
      q=$($K exec "$pod" -- qperf -uu -m 64 -t 20 "$tgt" tcp_lat | awk '/latency/{v=$3;if($4=="ms")v*=1000;else if($4=="sec")v*=1e6;print v/1000}')
      echo "$CFG,$name,$run,qperf,$q,,,," >> "$OUT/latency.csv"
    fi
    if [[ $MODE != host ]]; then
      h=$($K exec "$pod" -- bash -c "for i in \$(seq 200); do curl -s -o /dev/null -w '%{time_total}\n' http://$tgt/; done" |
          sort -n | awk '{a[NR]=$1;s+=$1} END{printf "%.3f,%.3f,%.3f,%.3f", s/NR*1000,a[int(NR*0.5)]*1000,a[int(NR*0.99)]*1000,a[NR]*1000}')
      IFS=, read -r avg p50 p99 mx <<<"$h"
      echo "$CFG,$name,$run,http,$avg,$p50,$p99,$mx," >> "$OUT/latency.csv"
    fi
  done
done
echo "Готово: $OUT"
