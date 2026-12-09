# Contrat MQTT de SensorHub

Ce document décrit les échanges entre les capteurs (objets) et l'application. Il remplace le `TOPICS.md` de l'atelier 06.

## 1. Qui échange quoi

| Qui | Publie | Écoute |
|---|---|---|
| Capteur | ses mesures, son statut, ses accusés de commande | ses commandes |
| Application | les commandes | les mesures, les statuts, les accusés |

## 2. Gabarit de topics

```
sensorhub/<id>/<famille>
```

- `sensorhub` : racine du projet.
- `<id>` : identifiant du capteur (`thermo-01`, `thermo-02`…).
- `<famille>` : `telemetry`, `status`, `cmd` ou `ack`.

Le lieu du capteur n'est pas dans le topic : il est dans le payload. Un seul abonnement `sensorhub/+/telemetry` reçoit toutes les mesures de tous les capteurs.

## 3. Tableau du contrat

| Topic | Sens | QoS | Retenu | Exemple de payload |
|---|---|---|---|---|
| `sensorhub/<id>/telemetry` | objet → app | 0 | non | `{"v":1,"ts":"2026-12-09T10:15:00Z","lieu":"salon","temperature":21.5,"humidite":48}` |
| `sensorhub/<id>/status` | objet → app | 1 | oui | `{"v":1,"state":"online"}` |
| `sensorhub/<id>/cmd` | app → objet | 1 | non | `{"v":1,"intervalle_s":10}` |
| `sensorhub/<id>/ack` | objet → app | 1 | non | `{"v":1,"intervalle_s":10,"ok":true}` |

## 4. Format des payloads

Tous les payloads sont du JSON. Le champ `v` donne la version du format (ici `1`).

### telemetry

```json
{"v":1,"ts":"2026-12-09T10:15:00Z","lieu":"salon","temperature":21.5,"humidite":48}
```

- `ts` : date de la mesure, en ISO 8601 UTC (avec le `Z` final), écrite par l'objet.
- `lieu` : emplacement du capteur.
- `temperature` : nombre, en °C.
- `humidite` : nombre, en %.
- L'identifiant du capteur n'est pas répété : il est déjà dans le topic.

### status

```json
{"v":1,"state":"online"}
```

`state` vaut `online` ou `offline`. Le message `offline` est celui du testament : il est enregistré par le broker à la connexion de l'objet et publié si l'objet disparaît sans prévenir.

### cmd

```json
{"v":1,"intervalle_s":10}
```

Règle l'intervalle entre deux mesures, en secondes.

### ack

```json
{"v":1,"intervalle_s":10,"ok":true}
```

Confirme la valeur appliquée.

## 5. Justification de chaque topic

- **telemetry** (QoS 0, non retenu) : les mesures arrivent régulièrement, perdre une mesure est sans conséquence car la suivante arrive peu après ; rejouer une vieille mesure à un nouvel abonné serait trompeur.
- **status** (QoS 1, retenu) : c'est un état, un nouvel abonné doit connaître tout de suite le dernier ; QoS 1 pour qu'un changement ne se perde pas. Le retenu permet aussi à l'application d'obtenir la liste des capteurs avec un seul abonnement `sensorhub/+/status`, sans attendre chaque capteur.
- **cmd** (QoS 1, non retenu) : une commande ne doit pas se perdre ; elle n'est pas retenue pour ne pas être rejouée à chaque reconnexion du capteur. Les doublons de QoS 1 sont sans effet car « régler à N » est idempotente.
- **ack** (QoS 1, non retenu) : l'accusé doit arriver pour confirmer la commande ; il concerne un événement précis, donc pas de retenu.

Un seul sens par topic : l'objet ne publie jamais sur `cmd`, l'application ne publie jamais sur `telemetry`, `status` ni `ack`. Aucun topic n'est en QoS 2 : QoS 1 suffit, grâce à la tolérance aux doublons.

## 6. Vérification du dernier statut retenu et du testament

L'alias `mq` doit être défini dans chaque terminal :

```bash
alias mq='DOCKER_CLI_HINTS=false docker exec -it mosquitto'
```

### Dernier statut retenu

Terminal 1 : l'objet publie son statut retenu.

```bash
mq mosquitto_pub -t sensorhub/thermo-01/status -m '{"v":1,"state":"online"}' -q 1 -r
```

Terminal 2 : un abonné qui arrive après reçoit le statut tout de suite.

```bash
mq mosquitto_sub -t 'sensorhub/+/status' -v
```

Résultat : l'abonné reçoit `online` dès son abonnement, sans attendre.

![Statut retenu](img/etape4-retenu.png)

### Testament

Terminal 1 : abonné.

```bash
mq mosquitto_sub -t 'sensorhub/+/status' -v
```

Terminal 2 : l'objet, avec son testament. Une fois lancé, taper `{"v":1,"state":"online"}` puis Entrée.

```bash
mq mosquitto_pub -i thermo-01 -t sensorhub/thermo-01/status -l -q 1 -r --will-topic sensorhub/thermo-01/status --will-payload '{"v":1,"state":"offline"}' --will-qos 1 --will-retain
```

Terminal 3 : coupure sans prévenir. Le terminal 1 affiche alors `offline`.

```bash
docker exec mosquitto pkill -9 -f thermo-01
```

Résultat : le premier `online` est le statut retenu rejoué à l'abonnement, le second est celui de l'objet à sa connexion, puis `offline` apparaît après la coupure.

![Testament](img/etape4-testament.png)
