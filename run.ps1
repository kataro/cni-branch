# Запуск: powershell -ExecutionPolicy Bypass -File run.ps1          (полный, около 3-5 часов)
#         powershell -ExecutionPolicy Bypass -File run.ps1 -Quick   (быстрый, около 1,5 часа)
param([switch]$Quick, [string[]]$Configs = @('K0-host','K1-flannel','K2-calico-vxlan','K3-calico-bgp','K4-cilium-tunnel','K5-cilium-native'))
docker info *> $null
if ($LASTEXITCODE -ne 0) { Write-Host 'Запустите Docker Desktop и повторите.'; exit 1 }
docker build -t cni-runner .
if ($LASTEXITCODE -ne 0) { Write-Host 'Сборка образа не удалась (см. вывод выше).'; exit 1 }
New-Item -ItemType Directory -Force results | Out-Null
if ($Quick) { $runs = 3; $dur = 8 } else { $runs = 10; $dur = 20 }
foreach ($c in $Configs) {
  Write-Host "=== $c ==="
  docker run --rm -v /var/run/docker.sock:/var/run/docker.sock -v "${PWD}\results:/work/results" -e RUNS=$runs -e T=$dur cni-runner ./one.sh $c 2>&1 | Tee-Object -FilePath "results\$c.log"
}
Compress-Archive -Path results\* -DestinationPath results.zip -Force
Write-Host 'Готово. Пришлите файл results.zip из этой папки.'
