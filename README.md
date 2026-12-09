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
