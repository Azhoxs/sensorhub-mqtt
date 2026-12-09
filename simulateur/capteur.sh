#!/usr/bin/env bash
# Simule un capteur SensorHub : statut retenu, testament, mesures, écoute des commandes.
# Usage : ./capteur.sh <id> [lieu]     exemple : ./capteur.sh thermo-01 salon

id=${1:?usage: $0 <id> [lieu]}
lieu=${2:-salon}

# L'intervalle entre deux mesures est gardé dans un fichier, pour qu'une commande
# reçue par l'écoute de cmd puisse le changer pendant que la boucle de mesures tourne.
etat="/tmp/sensorhub-$id.intervalle"
echo 5 > "$etat"

# Pas de -t côté Docker dans un script : il n'y a pas de terminal.
mq_pub() { docker exec -i mosquitto mosquitto_pub "$@"; }
mq_sub() { docker exec -i mosquitto mosquitto_sub "$@"; }

# À l'arrêt du script (Ctrl+C), on arrête aussi l'écoute des commandes.
trap 'trap - EXIT; kill 0' EXIT INT TERM

# Palier D : écoute de cmd en QoS 1, avec un identifiant client différent de celui qui publie.
# "régler à N" est idempotente : recevoir deux fois la même commande donne le même état.
mq_sub -i "$id-cmd" -t "sensorhub/$id/cmd" -q 1 -F '%p' |
while read -r commande; do
  n=$(echo "$commande" | jq -e '.intervalle_s | select(type == "number" and . >= 1)' 2>/dev/null) || {
    echo "Commande invalide ignorée : $commande"
    continue
  }
  echo "$n" > "$etat"
  echo "Commande reçue : intervalle = $n s"
  # < /dev/null : sans ça, docker exec -i lirait l'entrée de la boucle et avalerait la commande suivante.
  mq_pub -t "sensorhub/$id/ack" -q 1 -m "{\"v\":1,\"intervalle_s\":$n,\"ok\":true}" < /dev/null
done &

# 1) Statut "online" retenu, publié à part juste avant d'ouvrir la connexion.
mq_pub -t "sensorhub/$id/status" -m '{"v":1,"state":"online"}' -q 1 -r

# 2) Une seule connexion qui dure (-l lit stdin), avec identifiant fixe et testament.
while true; do
  ts=$(date -u +%FT%TZ)
  temp="$((18 + RANDOM % 8)).$((RANDOM % 10))"
  hum=$((40 + RANDOM % 30))
  echo "{\"v\":1,\"ts\":\"$ts\",\"lieu\":\"$lieu\",\"temperature\":$temp,\"humidite\":$hum}"
  sleep "$(cat "$etat")"
done | mq_pub -i "$id" -t "sensorhub/$id/telemetry" -l \
  --will-topic "sensorhub/$id/status" \
  --will-payload '{"v":1,"state":"offline"}' \
  --will-qos 1 --will-retain
