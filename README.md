# SensorHub MQTT

Séance 07 : organiser et fiabiliser les messages MQTT.

## Étape 1 : concevoir les topics

Manipulation : une seule souscription `serre/+/telemetry` reçoit les mesures de tous les objets.

Terminal 1 (abonné) :

![Terminal 1 : abonné](docs/img/etape1-terminal1.png)

Terminal 2 (publications) :

![Terminal 2 : publications](docs/img/etape1-terminal2.png)

L'abonné reçoit les deux mesures (device-01 et device-02), mais pas le message `status`.

### Questions de lecture

1. **Pourquoi mettre le lieu dans le payload plutôt que dans le topic ?**
   Le lieu peut changer (l'objet est déplacé) alors que le topic doit rester stable. Dans le payload, on change le lieu sans casser les abonnements ni les filtres.

2. **Que reçoit le terminal 1 ? Pourquoi pas le message `status` ?**
   Il reçoit les deux messages de telemetry (device-01 et device-02). Le filtre `serre/+/telemetry` impose que le dernier niveau soit `telemetry`, or `serre/device-02/status` se termine par `status`.

3. **Pourquoi un objet ne doit-il jamais publier sur `cmd` ?**
   `cmd` va de l'application vers l'objet. Si l'objet y publie aussi, les deux sens se mélangent et il peut recevoir ses propres messages.

4. **Différence entre `+` et `#` ?**
   `+` remplace un seul niveau, par exemple `serre/+/telemetry`. `#` remplace tous les niveaux restants et se place en dernier, par exemple `serre/#`.

## Étape 2 : contrat de messages

Manipulation : publication d'un message volontairement invalide, que le broker accepte.

Terminal 1 (abonné) :

![Terminal 1 : abonné](docs/img/etape2-terminal1.png)

Terminal 2 (publication) :

![Terminal 2 : publication](docs/img/etape2-terminal2.png)

### Questions de lecture

5. **En quoi `{"t": "21,5"}` ne respecte-t-il pas le contrat, et qui doit le détecter ?**
   Le JSON est valide, mais la température est une chaîne avec une virgule et non un nombre, et le champ ne porte pas le nom prévu. Le broker ne regarde pas le contenu des messages : c'est à l'application qui reçoit de valider le format.

6. **Pourquoi `ts` est-il écrit par l'objet et non à la réception ?**
   C'est l'objet qui connaît l'heure réelle de la mesure. Si le réseau coupe et que l'objet renvoie ses mesures plus tard, une date posée à la réception donnerait toutes les mesures à la même heure, alors que `ts` garde leur heure d'origine.

7. **À quoi sert le champ `v` ?**
   Il indique la version du format du payload. On peut ainsi faire évoluer le contrat sans casser les objets qui utilisent encore l'ancienne version.

8. **JSON ou binaire pour des capteurs LoRaWAN, une mesure par heure, facturés à l'octet ?**
   Le binaire, parce que chaque octet est facturé et que le JSON ajoute beaucoup de texte inutile (noms de champs, accolades, guillemets). Une mesure peut tenir en quelques octets.

## Étape 3 : fiabiliser la livraison

### 3.1 Le message retenu

Un statut publié avec `-r` est gardé par le broker : un abonné qui arrive après le reçoit tout de suite.

📸 **Preuve 1** : abonné tardif qui reçoit le statut retenu dès son abonnement.

![Preuve 1 : abonné tardif](docs/img/preuve1-retenu.png)

Sans `-r`, le message n'est pas gardé : un abonné qui arrive après la publication ne reçoit rien.

### 3.2 Le testament

L'objet se connecte avec un testament (`--will-*`) : le broker publie `offline` à sa place s'il disparaît sans prévenir.

📸 **Preuve 2** : `online` à la connexion, puis `offline` après `pkill -9`.

![Preuve 2 : testament](docs/img/preuve2-testament.png)

Avec Ctrl+D, l'objet se déconnecte proprement : le testament ne se déclenche pas et `offline` n'apparaît pas.

### 3.3 La QoS

Publication et abonnement en QoS 1 : l'abonné reçoit le `PUBLISH` en `q1` et répond par un `PUBACK`.

Abonné :

![QoS 1 : abonné](docs/img/etape3-qos1-abonne.png)

Publieur :

![QoS 1 : publieur](docs/img/etape3-qos1-publieur.png)

Abonné sans `-q 1` : la commande arrive en `q0` et l'abonné n'envoie plus de `PUBACK`. Le broker livre avec la QoS la plus basse entre la publication et l'abonnement.

![QoS 0 : abonné](docs/img/etape3-qos0-abonne.png)

### Questions de lecture

9. **Pourquoi QoS 1 impose-t-il de tolérer les doublons ? Quelle commande est tolérante ?**
   Avec QoS 1, si le `PUBACK` se perd, l'émetteur renvoie le message : il peut donc arriver deux fois. « Régler à 20 °C » est tolérante, car la rejouer donne le même résultat. « Monter de 1 °C » ne l'est pas, car elle serait appliquée deux fois.

10. **Pourquoi `online` est-il retenu, alors qu'un flux de mesures ne l'est pas ?**
    Le statut est un état : un nouvel abonné doit connaître le dernier tout de suite. Une mesure est vite dépassée et une nouvelle arrive régulièrement, donc rejouer une vieille mesure à un nouvel abonné serait trompeur.

11. **Le testament se déclenche-t-il à une déconnexion propre ? Que doit publier l'objet ?**
    Non, le testament ne se déclenche que si la connexion est coupée sans prévenir. Avant de se déconnecter proprement, l'objet doit publier lui-même `offline` sur son topic de statut.

12. **Quand une mesure de température peut-elle rester en QoS 0 ?**
    Quand les mesures sont fréquentes et qu'en perdre une est sans conséquence, parce que la suivante arrive peu après. Par exemple une mesure toutes les 5 secondes pour un simple affichage.

## Étape 4 : le contrat de SensorHub

Le contrat complet (topics, QoS, retenu, payloads, justifications) est dans [docs/mqtt-contract.md](docs/mqtt-contract.md).

Vérification sur les topics du contrat :

Statut retenu :

![Statut retenu](docs/img/etape4-retenu.png)

Testament :

![Testament](docs/img/etape4-testament.png)

## Étape 5 : mini-flotte simulée

### Palier A : trois capteurs qui publient

Lancer un capteur (depuis le dossier `sensorhub-mqtt`, le broker Mosquitto doit tourner) :

Chaque capteur tourne dans son propre terminal.

**Pourquoi la connexion reste ouverte :** la boucle `while` écrit les mesures dans un tube (`|`) branché sur un seul `mosquitto_pub -l`, qui lit chaque ligne et la publie : il n'y a donc qu'une seule connexion pendant toute la vie du capteur, et c'est ce qui donne un sens au testament (le broker le publie quand cette connexion disparaît sans prévenir).

📸 **Preuve 3** : un abonné `sensorhub/+/telemetry` reçoit les mesures des 3 capteurs.

![Preuve 3 : mesures des 3 capteurs](docs/img/preuve3-telemetry.png)

### Palier B : un superviseur qui détecte les pannes

Un abonné sur `sensorhub/+/status` affiche les 3 statuts dès son démarrage, car ils sont retenus :

```bash
mq mosquitto_sub -t 'sensorhub/+/status' -v
```

Puis `thermo-02` est coupé sans prévenir :

```bash
docker exec mosquitto pkill -9 -f thermo-02
```

L'abonné affiche `offline` pour `thermo-02`. Après la relance du capteur, `online` réapparaît.

📸 **Preuve 4** : trois `online`, puis `offline` après la coupure, puis `online` à la relance.

![Preuve 4 : séquence des statuts](docs/img/preuve4-statuts.png)

Arrêt avec Ctrl+C dans le terminal où le capteur tourne :

![Arrêt avec Ctrl+C](docs/img/preuve4-ctrlc.png)

**Ctrl+C : `offline` n'apparaît pas.** Le Ctrl+C ferme le flux d'entrée de `mosquitto_pub`, qui se déconnecte alors proprement : le broker voit une déconnexion normale et ne publie pas le testament, qui ne sert que pour une coupure sans prévenir.

### Palier C : une alerte, un message invalide

Lancer le superviseur avec un seuil en °C (`jq` doit être installé) :

```bash
./simulateur/superviseur.sh 22
```

Il s'abonne à `sensorhub/+/telemetry`, lit la température avec `jq` et affiche `ALERTE` quand elle dépasse le seuil. La comparaison se fait avec `awk`, car bash ne compare pas les nombres décimaux.

Message invalide publié à la main :

```bash
mq mosquitto_pub -t sensorhub/thermo-01/telemetry -m '{"t":"21,5"}'
```

Le superviseur affiche `Message invalide ignoré (thermo-01)` et continue : `jq` échoue sur ce message (pas de champ `temperature` numérique) et `|| { ... continue; }` passe au message suivant.

![Palier C : alertes et message invalide ignoré](docs/img/palierC-superviseur.png)

**Pourquoi « le réseau est une entrée non fiable » :** n'importe quel client peut publier n'importe quoi sur un topic, et le broker ne vérifie pas le contenu des messages. Le superviseur doit donc valider chaque message reçu (format et type des champs) avant de l'utiliser, au lieu de supposer qu'il respecte le contrat.

### Palier D (bonus) : commande et accusé

Le capteur écoute `sensorhub/<id>/cmd` en QoS 1 avec un identifiant client différent (`<id>-cmd`) de celui qui publie (`<id>`), car deux connexions de même identifiant s'éjectent mutuellement. À chaque commande reçue, il applique la nouvelle valeur et publie un message sur `sensorhub/<id>/ack`.

Commande envoyée deux fois de suite :

```bash
mq mosquitto_pub -t sensorhub/thermo-01/cmd -m '{"v":1,"intervalle_s":10}' -q 1
```

Le capteur répond par un `ack` à chaque fois et reste cohérent : « régler à N » est idempotente, donc recevoir deux fois la même commande donne le même état (intervalle de 10 s, mesures espacées de 10 s).

![Palier D : commande, accusé, mesures à 10 s](docs/img/palierD-commande-ack.png)

## Paliers réalisés

- Palier A : trois capteurs qui publient (obligatoire)
- Palier B : un superviseur qui détecte les pannes (obligatoire)
- Palier C : une alerte, un message invalide (obligatoire)
- Palier D : commande et accusé (bonus)
