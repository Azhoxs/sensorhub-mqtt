#!/usr/bin/env bash
# Superviseur : lit toutes les mesures et signale une ALERTE au-dessus d'un seuil.
# Usage : ./superviseur.sh <seuil>     exemple : ./superviseur.sh 22

seuil=${1:?usage: $0 <seuil en °C>}

# Pas d'alias mq ici : son -t ajouterait un \r en fin de ligne qui fausse jq.
# -F '%t %p' affiche le topic puis le payload.
docker exec -i mosquitto mosquitto_sub -t 'sensorhub/+/telemetry' -F '%t %p' |
while read -r topic payload; do
  id=${topic#sensorhub/}
  id=${id%/telemetry}

  # Le réseau est une entrée non fiable : on vérifie que la température est un nombre.
  # Si jq échoue (JSON cassé, champ absent ou texte), on ignore le message et on continue.
  temp=$(echo "$payload" | jq -e '.temperature | numbers' 2>/dev/null) || {
    echo "Message invalide ignoré ($id)"
    continue
  }

  # bash ne compare pas les décimaux : on laisse awk le faire.
  if awk -v t="$temp" -v s="$seuil" 'BEGIN { exit !(t > s) }'; then
    echo "ALERTE $id : ${temp} °C (seuil ${seuil} °C)"
  else
    echo "OK $id : ${temp} °C"
  fi
done
