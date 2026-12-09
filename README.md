# SensorHub MQTT

Séance 07 : organiser et fiabiliser les messages MQTT.

## Étape 1 : concevoir les topics (07.A)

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
