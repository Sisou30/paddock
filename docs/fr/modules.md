# Ce dont chaque écran a besoin

Un écran apparaît quand sa partie de `paddock.yaml` est remplie. Accueil et Volets sont toujours là, Éclairage dès qu'il y a une lumière ou une scène ;
les autres sont facultatifs. Cette page dit ce que chacun attend de Home Assistant.

| Écran | Réglage | Ce qu'il faut dans Home Assistant |
|---|---|---|
| Accueil | `home`, `sidebar`, `people`, `calendars` | Des personnes, des agendas, une entité météo, des capteurs de température. Tout est facultatif sauf `home.alerts`. |
| Éclairage | `lighting` | Des entités `light` et, si vous voulez, des `scene`. |
| Volets | `covers` | Des entités `cover`. |
| Cinéma | `home.cinema` | Un `input_boolean` qui lance vos propres automatisations « mode cinéma », quatre `script` (écran bas / haut, projecteur allumé / éteint), un interrupteur d'ampli. |
| Films | `movies` | Un serveur Plex, le petit service **plex-info** de ce dépôt, et un script qui ouvre un film sur une télé. Voir plus bas. |
| Jeux | `gaming` | L'intégration **PlayStation Network**. Facultatif : un interrupteur d'alimentation (par exemple [ps5-mqtt](https://github.com/FunkeyFlo/ps5-mqtt)) et une clé [RAWG](https://rawg.io/apidocs) gratuite pour les fiches de jeux. |
| Musique | `music` | **[Music Assistant](https://www.music-assistant.io)** et son intégration Home Assistant. Les lecteurs listés doivent être des lecteurs Music Assistant. |
| Chauffage | `heating` | Des entités `climate`, des capteurs de température, et si vous voulez un `input_select` de mode et des `input_boolean` / `script` pour les boutons. |
| Énergie | `energy` | Des capteurs d'énergie cumulée en kWh (solaire, réseau, batterie). `consumers` facultatif (pompe à chaleur, ballon…) : chaque capteur doit avoir une `state_class` pour que Home Assistant garde ses statistiques : voir plus bas. |
| Extérieur | `outdoor` | Des interrupteurs (pompe de piscine, lumières du jardin…) et un capteur de température de piscine. |
| Ménage | `cleaning` | Des entités `vacuum`. Le nettoyage par pièce utilise `vacuum.clean_area` : les pièces du robot doivent être reliées aux pièces de Home Assistant. Tout robot fonctionne sans grille `modes` : ses intensités sont les vitesses de ventilation qu'il annonce, et `kinds` (son sélecteur de type de nettoyage) est facultatif : voir [Robots sans grille de modes](#robots-sans-grille-de-modes). |
| Caméras | `cameras` | Des entités `camera`. Facultatif : capteurs de personne, entité `event` de sonnette, sélecteurs de mode de sécurité, dossier des événements enregistrés (sans lui l'onglet *Événements* reste vide : voir plus bas). |
| Automatisations | — | L'intégration Paddock 0.4.0 ou plus. Utilise les appareils déjà dans `paddock.yaml` : voir [automations.md](automations.md). |

## Portails et portes de garage

`home.gates` affiche une tuile par porte ou portail sur l'accueil (les deux premières). Seuls `name`, `type`,
`command` et `alertAfterMinutes` sont obligatoires ; chaque autre réglage est facultatif et ajoute une chose.

```yaml
home:
  gates:
    # une porte de garage qu'on ferme soi-même, avec un capteur de contact
    - name: Garage
      type: garage
      command: switch.garage_door            # une impulsion ouvre, arrête ou ferme
      sensor: binary_sensor.garage_contact   # allumé = ouvert
      travelSeconds: 20                      # pendant qu'elle bouge, un appui l'arrête
      alertAfterMinutes: 10
    # un portail qui se referme seul, avec ouverture piétonne et maintien ouvert
    - name: Portail
      type: portail
      command: cover.gate
      closesByItself: true
      openSeconds: 80                        # combien de temps il reste ouvert
      pedestrian: script.open_gate_on_foot
      hold: switch.gate_hold                 # ouvert tant qu'il est allumé
      pedestrianHold: switch.gate_foot_hold
      alertAfterMinutes: 2
```

| Vous voulez | Réglage |
|---|---|
| Un bouton pour passer à pied | `pedestrian` (un interrupteur, un script ou un bouton) |
| L'ouverture piétonne dure un autre temps que l'ouverture complète | `pedestrianSeconds` |
| L'état réel de l'ouverture piétonne | `pedestrianSensor` (allumé = ouvert) ; sans lui, Paddock l'estime d'après la dernière fois que Home Assistant a vu la commande : une télécommande n'est pas vue |
| Un cadenas qui le garde ouvert | `hold`, `pedestrianHold` : un `switch` ou `input_boolean` qui maintient le portail tant qu'il est allumé |
| Pas d'appui pendant qu'il se referme seul | `closesByItself: true` |

Ce que font les boutons :

- **Ouvert à pied :** les deux patientent. Le bouton piéton est aussi grisé tant que le portail n'est pas fermé.
- **Se referme seul** (`closesByItself`) : les deux patientent jusqu'à la fermeture. Une porte qu'on ferme soi-même
  garde « Fermer ».
- **Maintenu :** la tuile devient corail et les deux boutons sont grisés ; le cadenas lève le maintien. Sur une tuile
  à cadenas, le corail veut dire « maintenu » et rien d'autre.

Le cadenas demande confirmation. Un interrupteur qu'un appui ne fait qu'impulser n'est pas pris pour un maintien : il
doit rester allumé deux secondes. **Essayez le maintien une fois devant le portail**, pour vérifier que votre moteur
reste ouvert et ce qu'il fait quand on le lève.

## Portes et fenêtres

`home.openings` liste les capteurs de contact à surveiller :

```yaml
home:
  openings:
    - { entity: binary_sensor.front_door, name: Porte d'entrée }
    - { entity: binary_sensor.kitchen_window, name: Cuisine }
```

- **Tout est fermé :** rien n'est affiché.
- **Quelque chose est ouvert :** un indicateur discret apparaît dans la barre du haut. Un appui liste toutes les
  portes et fenêtres.
- **Ouvert alors que personne n'est à la maison :** le bandeau d'alertes de l'accueil les nomme à la place. « Personne
  à la maison » veut dire que chaque personne de `people` est connue comme absente ; quelqu'un d'introuvable est
  peut-être là. Le bandeau est sur les écrans ; aucune notification n'est envoyée aux téléphones.
- **Un capteur qui ne répond plus** (pile vide, hors de portée) est signalé « Hors ligne » dans le bandeau d'alertes :
  il n'est jamais compté comme fermé.

Les fenêtres sont les capteurs dont la classe d'appareil est `window` ; tous les autres sont rangés avec les portes.
La classe se change dans Home Assistant, dans les réglages de l'entité (« Afficher comme »). `pnpm discover` liste les
capteurs trouvés. L'app iPhone affiche la même chose ; les apps Mac et Apple TV ne l'affichent pas.

## Les cas particuliers

**Modes de sécurité des caméras.** `cameras.security` liste des entités `select` dont les options sont exactement
`Home`, `Away` et `Disarmed`, ce que fournit l'intégration Eufy. Pour un autre système d'alarme, créez un
`select` modèle avec ces trois options, ou laissez le réglage de côté : les caméras fonctionnent quand même.

**Sonnette.** `cameras.doorbell.event` est une entité `event` qui émet `ring`. Quand on sonne, la tablette
affiche la caméra de la sonnette en plein écran.

**Parler par une caméra ou une sonnette** (app iPhone uniquement, pas encore la tablette). La vue en direct
affiche un micro quand la caméra accepte la parole. Il faut l'intégration Anker eufy Home Security, une caméra
qu'elle prend en charge pour parler, une image en direct et l'autorisation du micro sur l'iPhone. Il n'y a rien à
ajouter à `paddock.yaml`. L'appareil décide du fonctionnement, comme dans l'application eufy : *maintenir pour
parler* (le son de la caméra est coupé pendant ce temps, 60 secondes au maximum) ou une *conversation* commencée
et arrêtée d'un appui. Le mode conversation n'a pas encore été essayé sur un appareil.

**Groupes de caméras** (plusieurs lieux, ou beaucoup de caméras). Donnez un `group` à chaque caméra et l'écran
Caméras propose un filtre par groupe, au-dessus du direct et des événements. Les groupes apparaissent dans l'ordre de la
liste, et les caméras aussi à l'intérieur : déplacez les lignes pour changer l'un ou l'autre. `defaultGroup` désigne
celui affiché en premier, à chaque ouverture de l'écran ; seules ses images sont alors chargées. Sans lui, toutes les
caméras sont affichées, et sans aucun `group` il n'y a pas de filtre.

```yaml
cameras:
  defaultGroup: Maison
  list:
    - entity: camera.front_door
      name: Porte d'entrée
      group: Maison
    - entity: camera.cabin_gate
      name: Portail
      group: Chalet
```

Un filtre ne change que l'affichage : les modes de sécurité (`cameras.security`) règlent toujours toutes les caméras
qu'ils listent. Un dossier d'événements suit le groupe de la caméra dont il porte le nom ou l'entité ; s'il ne
correspond à aucune, il n'apparaît que sous *Toutes*. L'app iPhone a les mêmes filtres ; les apps Mac et Apple TV
affichent toutes les caméras.

**Événements des caméras.** L'onglet *Événements* de l'écran Caméras montre les détections des sept derniers jours,
caméra par caméra : l'image, et la vidéo quand il y en a une. Paddock n'enregistre rien lui-même : il lit un dossier
de médias de Home Assistant, celui que désigne `cameras.eventsRoot`. **Sans ce réglage, l'onglet reste vide**
(« Aucun événement ces 7 derniers jours »), même si les caméras fonctionnent.

Avec l'intégration **Anker eufy Home Security**, les fichiers existent déjà, il ne manque que le réglage :

1. Dans Home Assistant, ouvrez **Médias → Mes médias** : un dossier `eufy_home_security` doit s'y trouver, avec un
   sous-dossier par caméra. L'intégration y range chaque image de détection.
2. Dans `paddock.yaml`, ajoutez la ligne `eventsRoot` au bloc `cameras`, puis redéployez :

   ```yaml
   cameras:
     eventsRoot: media-source://media_source/local/eufy_home_security
     list:
       - …
   ```

3. Rechargez Paddock : l'onglet se remplit, avec un filtre par caméra.

Si l'onglet reste vide :

| Ce que vous voyez | Cause probable |
|---|---|
| Pas de dossier `eufy_home_security` dans *Mes médias* | L'option **Event history (days)** de l'intégration eufy est à 0 (rien n'est gardé), ou Home Assistant tourne en conteneur sans dossier `/media` monté (Home Assistant le signale par une réparation). |
| Le dossier existe, l'onglet est vide | `cameras.eventsRoot` est absent ou mal écrit dans le `paddock.yaml` que Home Assistant sert (celui à côté de `configuration.yaml`), ou aucune détection depuis sept jours. |
| Des images, jamais de vidéo | L'option **Save event videos** de l'intégration eufy est désactivée (c'est son réglage d'origine). |
| Le dossier de médias ne s'appelle pas `local` | Votre `configuration.yaml` déclare ses propres `media_dirs` : remplacez `local` par le nom que vous y avez donné. |

Pour une autre source que eufy (un script, une autre intégration), Paddock attend cette forme, un dossier par caméra :

```
<dossier>/<caméra>/<AAAA-MM-JJ>_<HH-MM-SS>_<caméra>_<type>.jpg     (ou .png, .mp4)
```

`<type>` donne le titre de l'événement : `person`, `motion`, `pet`, `vehicle`, `ring`, `crying`, `sound`, `event` ;
un autre mot est affiché tel quel. Les fichiers d'une même caméra à moins d'une minute d'écart forment un seul
événement (son image et sa vidéo). Les images `live` ne sont pas des événements : elles servent seulement
d'illustration à une vidéo qui n'a pas d'image.

**Alertes météo.** `home.alerts.vigilance` et `nextRain` attendent les capteurs de l'intégration **Météo-France**.
Ailleurs, laissez-les de côté.

**Résumé du jour.** `home.summary` est un `input_text` (ou toute entité dont l'état est une phrase) que votre
propre automatisation remplit, par exemple avec un résumé de la journée écrit par une IA. Paddock se contente de l'afficher.

**Une pompe à plusieurs états.** `outdoor.poolDevice.mode` (et `mode` sur n'importe quelle tuile de
`outdoor.devices`) est un `select` ou un `input_select` de deux à cinq options, par exemple une entrée créée dans
Home Assistant avec *Marche*, *Auto*, *Arrêt*. Paddock affiche les options en un seul bouton, avec leurs propres
mots, et y écrit le choix ; il ne décide pas de ce qu'elles font. C'est votre automatisation qui le fait : en *Auto*
la pompe suit son horaire, *Marche* et *Arrêt* la forcent. La tuile continue d'indiquer si la pompe tourne d'après `entity`.

**Une pompe de piscine avec son propre boîtier.** Beaucoup de boîtiers donnent à Home Assistant l'état de la
filtration comme un capteur, et ses commandes comme des listes de choix. Mettez le capteur dans `entity` et les
listes dans les réglages :

```yaml
outdoor:
  poolDevice:
    entity: binary_sensor.pool_filtration   # la pompe tourne-t-elle vraiment
    name: Filtration
    icon: valve
    'on': En cours
    'off': Arrêtée
    mode: select.pool_filtration_mode       # obligatoire quand entity est un capteur : il ne se commute pas
    boost: select.pool_filtration_boost     # options : off, 2h, 4h…
    program: select.pool_filtration_program
    remaining: sensor.pool_filtration_remaining_time
    labels: { 'on': Marche, 'off': Arrêt, schedule: Horaires }
```

Les heures du programme du boîtier se règlent dans l'application du fabricant. Une tuile dont `entity` est un
capteur n'est pas proposée aux programmations et aux modes de Paddock ; si l'une d'elles pilotait l'ancien
interrupteur de la pompe, refaites-la ou supprimez-la.

Les noms de `labels` sont reconnus quelle que soit leur casse. Tous ces réglages sont facultatifs. Sur l'app iPhone,
la tuile reste courte : le mode est une rangée de choix, le programme et le boost sont deux menus, et choisir une
durée lance le boost. Programmer les tuiles de `poolDevices` demande l'intégration Paddock 0.17.0 ou plus
(redémarrez Home Assistant après sa mise à jour).

**Son des bandes-annonces.** `gaming.trailerSound` monte le volume de la tablette pendant une bande-annonce de jeu
et le remet ensuite. Il faut l'intégration **Fully Kiosk Browser** (le `media_player` de la tablette). Certaines
tablettes saccadent quand une vidéo joue avec le son ; dans ce cas, laissez ce réglage de côté.

## D'où vient l'énergie

Un bouton **Provenance** sur le graphique du jour colore, sous la courbe de consommation, d'où l'énergie a été prise,
et au-dessus ce qui est parti en batterie ; la légende donne alors les totaux du jour. Il est désactivé tant qu'on ne
l'a pas touché, et chaque appareil retient le choix. Le bouton apparaît quand la maison a un capteur `green`,
`discharge` ou `charge` : il n'y a rien à régler.

| Zone | Couleur | Capteur |
|---|---|---|
| Soleil direct | jaune | `green` (solaire consommé sur place) |
| Pris dans la batterie | corail, comme sur la carte batterie | `discharge` |
| Pris au réseau | bleu | `grid` |
| Mis en batterie | vert, comme sur la carte batterie | `charge` |

Sans le capteur, la zone n'apparaît pas : une maison avec des panneaux et sans batterie voit le soleil et le réseau.
Cela vaut pour une batterie physique comme virtuelle. Quand c'est activé, les courbes des consommateurs sont masquées
au départ (un appui sur leur nom dans la légende les affiche). Sur la tablette, dans un navigateur et dans l’app iPhone.

## Consommateurs d'énergie

`energy.consumers` trace une ligne de plus par pompe à chaleur, ballon d'eau chaude, borne de recharge… sur le graphique
du jour de la page Énergie. Chacun demande un capteur dont Home Assistant garde les **statistiques à long terme**, car le
graphique les lit (comme pour les lignes solaire et réseau) :

- `device_class: energy`, unité `kWh` (ou Wh, MWh) ;
- `state_class: total` ou `total_increasing` (un compteur cumulé, pas une puissance en W) ;
- une entité `sensor`. Sans `state_class`, Home Assistant n'enregistre aucune statistique et la ligne reste à plat.

Où en trouver un : le capteur d'énergie d'une prise connectée ou de l'intégration d'une pompe à chaleur ; ou, à partir d'un
capteur de puissance en W, l'assistant **Intégrale** (*Paramètres → Appareils et services → Entrées → Capteur intégral*,
unité kWh) qui donne un capteur cumulé.
Pour vérifier : *Outils de développement → Statistiques* liste les capteurs qui ont des statistiques ; le vôtre doit y figurer.

Trois consommateurs au plus sont tracés (une couleur chacun) ; le quatrième est ignoré et `pnpm config:check` le signale,
comme pour un capteur listé deux fois. Les lignes sont des détails de la consommation totale, pas des ajouts.

L'écran Énergie de l'app iPhone Paddock trace les mêmes lignes sur son graphique du jour ; un appui sur un nom de la
légende masque ou affiche sa ligne.

## Chauffage : les pièces et la machine qui chauffe la maison

La page Chauffage a une tuile par pièce (`heating.zones`) et, si vous le souhaitez, une pour la machine qui
chauffe toute la maison : pompe à chaleur, chaudière, système air-eau (`heating.machine`). Tout est facultatif :
ajoutez ce que votre installation possède, le reste n'apparaît pas.

```yaml
heating:
  machine:
    name: Pompe à chaleur
    icon: heat_pump
    mode: select.heat_pump_mode          # ce qu'elle fait
    labels: { heating: Chauffage, cooling: Froid }
    stop: stop                           # cette option est le bouton marche/arrêt
    cooling: cooling                     # les pièces montrent alors leurs températures de froid
    temperature: sensor.outdoor_temperature
    temperatureName: Extérieur
    readings:
      - { name: Conso du jour, entity: sensor.heat_pump_energy_today }
    error: sensor.heat_pump_error_code
    absence:
      entity: switch.heat_pump_absence
      from: datetime.heat_pump_absence_from
      to: datetime.heat_pump_absence_to
      temperature: number.heat_pump_absence_temperature
  zones:
    - name: Salon
      icon: thermostat
      entity: climate.living_room
      temperatures:
        - { name: Confort, entity: number.living_room_comfort, when: comfort }
        - { name: Éco, entity: number.living_room_eco, when: eco }
      profile: sensor.living_room_profile
      override: { entity: switch.living_room_override, remaining: sensor.living_room_override_left, duration: number.living_room_override_duration }
  actions: []
```

**Trouver les entités.** `pnpm discover` ne les trie pas encore : dans Home Assistant, ouvrez
Paramètres → Appareils, puis votre chauffage, et lisez la liste de ses entités. Les valeurs de `stop`, `cooling`
et `when` sont les états tels que Home Assistant les donne (Outils de développement → États), pas leurs noms
traduits. Une option nommée `off` ou `on` s'écrit entre guillemets.

**À savoir**

- Une seule machine par maison. Une seconde ne peut apparaître que comme pièce ou dans `heating.mode`.
- Un changement de mode agit tout de suite sur toute la maison. Seul l'arrêt demande une confirmation.
- Le bouton marche relance la machine dans le dernier mode que cet écran a vu ; un écran qui ne l'a jamais vue
  en marche lance la première option qui n'est pas `stop`.
- Les boutons « Mode » d'une pièce sont ceux du thermostat. Beaucoup de systèmes ne proposent que le côté où se
  trouve la machine (arrêt et chauffage, ou arrêt et froid).
- Paddock ne vérifie pas que la date de retour suit celle du départ : c'est votre intégration qui décide.
- Trois cartes (la machine et deux pièces) tiennent sur une ligne quand la colonne de droite est vide (`mode`,
  `actions`, `readings`) ; sinon elles occupent deux lignes.
- Les applications iPhone et Mac affichent aussi la machine, les températures et la dérogation. L'Apple TV
  également, mais les dates d'absence s'y lisent seulement (sa télécommande n'a pas de sélecteur de date).

**Sur la page d'accueil.** La tuile du thermostat (`home.climate`) propose les modes qu'a le thermostat. Quand son
entité est aussi celle d'une zone de `heating.zones`, elle ajoute, sans autre réglage :

- la température en cours à côté de la consigne (`temperatures`, `profile`) ;
- une ligne avec le temps restant et le retour au programme pendant une dérogation (`override`).

Avec une `machine`, cette même ligne signale l'absence de la maison (`absence` ; elle prend la place de la
dérogation et ouvre la fenêtre de la machine), et une panne (`error`) rejoint les alertes en haut de la page.

L'accueil de l'app iPhone fait de même. La durée d'une dérogation (`override.duration`) se règle dans le panneau de
la pièce, sur la page Chauffage, pas sur l'accueil.

## Robots sans grille de modes

La plupart des aspirateurs robots de Home Assistant fonctionnent avec seulement `entity` et `name`. Ce que Paddock montre vient du robot lui-même :

- **Intensité** : les vitesses de ventilation que le robot annonce. Vérifiez-les dans *Outils de développement → États* :
  ouvrez votre `vacuum.…` et lisez son attribut `fan_speed_list`. Sans cet attribut, pas de rangée d'intensités (le robot
  démarre, se met en pause et rentre quand même). Les vitesses sont envoyées avec le service `vacuum.set_fan_speed` de
  Home Assistant, donc toute intégration qui le gère convient. `off` n'est jamais proposé.
- **Type de nettoyage** (aspirateur, serpillière, les deux…) : pas standard, chaque marque le nomme à sa façon. Si le robot
  a une entité `select` pour cela, mettez-la dans `kinds` et nommez ses options avec `modeLabels` (sinon elles s'affichent
  telles quelles). Sans `kinds`, pas de rangée de types.
- **En plus**, chacun facultatif : `currentRoom` (un capteur qui nomme la pièce), `progress` et `cleanedArea` (affichés
  pendant le nettoyage), `alerts` (des `binary_sensor`, comme « bac plein » : leur nom s'affiche, avec ⚠, tant qu'ils sont actifs).

Un choix fait pendant que le robot est au repos est préparé et envoyé quand vous appuyez sur démarrer ; pendant qu'il
travaille, il est envoyé tout de suite. Si vous avez écrit une grille `modes`, elle sert comme avant et `kinds` est ignoré.

## Widgets de l'iPhone

L'app iPhone Paddock a deux widgets de quatre boutons : **Commandes maison** (écran d'accueil) et **Voiture** (aussi
dans CarPlay). Il n'y a rien à ajouter à `paddock.yaml` : les boutons proposés viennent de ce qu'il nomme déjà.

Pour les choisir, restez appuyé sur le widget, puis **Modifier le widget**, et choisissez chacun des quatre boutons :

- portails et portes de garage ;
- chaque lumière, et tout éteindre ;
- chaque volet, et tout ouvrir ou tout fermer ;
- la pompe de la piscine et les appareils extérieurs qui se commandent (une pompe seulement lue par un capteur ne se
  commande pas) ;
- cinéma, musique ;
- surveillance, absent et maison ;
- l'alarme Paddock, **en affichage seul** : désarmée, armée, en alerte. Un appui ouvre l'app, où l'on arme et désarme.
  Il faut l'intégration Paddock 0.19.0 ou plus, et une alarme avec au moins un capteur.

Un bouton non choisi prend un appareil que votre maison possède : il n'y a pas de bouton mort. Le même widget peut
être posé plusieurs fois avec des boutons différents.

- **Désactiver la surveillance** (bouton Surveillance et bouton Maison) demande de déverrouiller l'iPhone.
- **Un bouton de portail ou de garage agit tout de suite**, même iPhone verrouillé, pour servir depuis la voiture. N'en
  placez un sur un widget que si cela vous convient.
- Les widgets lisent les derniers réglages reçus par l'app : après un changement de `paddock.yaml`, ouvrez l'app une fois.
- Après la mise à jour depuis une version à liste de boutons figée, choisissez à nouveau les boutons de vos widgets.

Un troisième widget, **Sonnette**, montre la dernière image de la sonnette quand il y en a une configurée.

## Films : plex-info et le script de lecture

L'écran Films lit votre bibliothèque Plex à travers un petit service, pour que votre jeton Plex n'arrive jamais sur la tablette.

1. Sur une machine toujours allumée (celle de Plex convient), avec Docker :

   ```bash
   cd server/plex-info
   cp .env.example .env      # mettez-y PLEX_URL et PLEX_TOKEN
   docker compose up -d
   ```

   Vérifiez : `http://<cette-machine>:8098/health` répond `{"ok": true, "token": true, "plex": true}`.

2. Ajoutez à Home Assistant un script qui ouvre un film sur une télé. Un exemple pour Apple TV se trouve dans
   [docs/examples/plex_play_script.yaml](../examples/plex_play_script.yaml). Paddock l'appelle avec
   `title`, `library`, `resume`, `tv` (le lecteur multimédia) et `room` (le `plexKeyword` de la télé).

3. Remplissez `movies` dans `paddock.yaml` :

   ```yaml
   movies:
     server: http://192.168.1.20:8098
     playScript: script.paddock_plex_play
     tvs:
       - media: media_player.apple_tv
         remote: remote.apple_tv
         name: Salon
         plexKeyword: salon
         where: au salon
         remoteTitle: Apple TV du salon
   ```

Le service est en lecture seule et sans mot de passe : gardez-le sur votre réseau local, jamais sur Internet.
