#!/usr/bin/env bash
# Simule un capteur SensorHub : statut retenu, testament, mesure toutes les 5 s.
# Usage : ./capteur.sh <id> [lieu]     exemple : ./capteur.sh thermo-01 salon

id=${1:?usage: $0 <id> [lieu]}
lieu=${2:-salon}
intervalle=5

# Pas de -t côté Docker dans un script : il n'y a pas de terminal.
mq_pub() { docker exec -i mosquitto mosquitto_pub "$@"; }

# 1) Statut "online" retenu, publié à part juste avant d'ouvrir la connexion.
mq_pub -t "sensorhub/$id/status" -m '{"v":1,"state":"online"}' -q 1 -r

# 2) Une seule connexion qui dure (-l lit stdin), avec identifiant fixe et testament.
while true; do
  ts=$(date -u +%FT%TZ)
  temp="$((18 + RANDOM % 8)).$((RANDOM % 10))"
  hum=$((40 + RANDOM % 30))
  echo "{\"v\":1,\"ts\":\"$ts\",\"lieu\":\"$lieu\",\"temperature\":$temp,\"humidite\":$hum}"
  sleep "$intervalle"
done | mq_pub -i "$id" -t "sensorhub/$id/telemetry" -l \
  --will-topic "sensorhub/$id/status" \
  --will-payload '{"v":1,"state":"offline"}' \
  --will-qos 1 --will-retain
