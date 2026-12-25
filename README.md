# Запуск без установки Linux: GitHub Actions
1. Создайте на github.com пустой репозиторий (публичный – Actions бесплатны без лимита).
2. Загрузите в корень репозитория СОДЕРЖИМОЕ этой папки (run_bench.sh, manifests/, netpol/, kind/, .github/ и т. д.), включая скрытую папку .github.
3. Вкладка Actions → workflow «cni-bench» → Run workflow (n=10, длительность 20 с). Выполнится 6 параллельных заданий (К0–К5), около 1–1,5 часа.
4. Когда все задания завершатся, внизу страницы запуска скачайте артефакты results-* (zip). Пришлите их Claude или положите в папку results/ и выполните `python3 summarize.py`.
Ограничения: «узлы» – контейнеры kind на одной виртуальной машине GitHub, соседние задания могут влиять на результат; для курсовой это нужно указать в тексте (раздел 3.1).

# Ручной запуск на своём кластере
Пометьте рабочие узлы: kubectl label node <узел1> perf-node=worker1; kubectl label node <узел2> perf-node=worker2
Далее: kubectl apply -f manifests/00-perf-pods.yaml; ./run_bench.sh K2-calico-vxlan 10; ./policy_tests.sh K2-calico-vxlan calico; ./apply_time.sh; python3 summarize.py
