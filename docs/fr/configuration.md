# paddock.yaml, réglage par réglage

`paddock.yaml` se place à côté de `configuration.yaml` dans Home Assistant. Un exemple complet :
[paddock.example.yaml](../../paddock.example.yaml). `pnpm config:check` vérifie votre fichier.

- **Les identifiants d'entités** s'écrivent comme dans Home Assistant : `light.salon`. `pnpm discover` liste les vôtres.
- **Les icônes** sont des noms de [Material Symbols](https://fonts.google.com/icons) : `table_lamp`, `blinds`, `valve`.
- **Les secrets** : `rawgKey: !secret paddock_rawg_key`, avec la valeur dans le `secrets.yaml` de Home Assistant.
- **Les textes qui valent juste `on`, `off`, `yes` ou `no`** doivent être entre guillemets (`on: "On"`) : Home Assistant lit ces mots seuls comme vrai / faux. `pnpm config:check` le signale.
- Les réglages marqués *facultatif* peuvent être omis. Omettre tout un bloc facultatif masque son écran.

## Général

| Réglage | | |
|---|---|---|
| `locale` | obligatoire | Langue de l'interface : `fr` français, `en` anglais, `es` espagnol, `de` allemand, `it` italien, `pl` polonais, `ru` russe, `zh` chinois simplifié, `ja` japonais, `sv` suédois. Les dates et les nombres la suivent. Avant la connexion, l'écran de connexion prend la langue de l'appareil. |
| `idleMinutes` | obligatoire | Minutes sans toucher avant l'écran de veille (tablette seulement). `0` : jamais d'écran de veille, la page affichée reste (le bouton horloge l'ouvre quand même à la demande). |
| `automations.enabled` | facultatif | `false` : pas d'horaires ni de modes créés sur le mur. L'onglet Automatisations et les pastilles des tuiles disparaissent, et Home Assistant refuse d'en enregistrer ou d'en lancer (les existants sont gardés, mais ne s'exécutent plus ; une plage horaire déjà commencée va jusqu'à sa fin). Utile quand les automatisations de Home Assistant pilotent déjà la maison. Le refus côté Home Assistant demande l’intégration 0.6.0 ou plus. Par défaut : activés. |
| `automations.sensors[]` | facultatif | `{ entity, name, icon?, on?, off? }` : capteurs à deux états (`binary_sensor`, `input_boolean`) dont un horaire peut partir ou qu'il peut prendre comme condition, en plus des détecteurs de présence des lumières et des capteurs « personne » des caméras, proposés d'office. `on` / `off` : ses deux états en clair (« Ouverte » / « Fermée »). Demande l'intégration 0.7.0 ou plus. |
| `homeAfterMinutes` | facultatif | Minutes sans toucher avant de revenir à l'accueil, panneaux fermés (tablette seulement). Sans ce réglage, la page affichée reste. |
| `multiHome` | facultatif | Une maison secondaire, avec son propre Home Assistant et son propre Paddock : `name` (cette maison) et `others: [{ name, url }]` (l'autre ; seule la première entrée sert). `url` est l'adresse de son Home Assistant telle que cet appareil peut la joindre, sans rien après l'hôte : `https://cabin.example.org`. La tablette et le navigateur affichent alors le nom de la maison au-dessus de l'heure ; un toucher permet d'en changer. Déclarez aussi cette maison dans l'autre `paddock.yaml`, pour revenir. Des noms courts (12 caractères). Pas encore dans les apps iPhone, Apple TV, Mac ni bureau. Pas à pas : [install.md](install.md#ajouter-une-maison-secondaire). |
| `navigation.main` | facultatif | Le menu de la tablette : les écrans toujours dans la barre, dans cet ordre (`home`, `lights`, `covers`, `heating`, `cinema`, `gaming`, `music`, `energy`, `outdoor`, `cleaning`, `cameras`, `automations`), autant que vous voulez (nombreux, les onglets se resserrent). Les autres sont derrière ⋯ ; un écran ouvert de là s'affiche au bout de la barre tant qu'on y reste. Sans ce réglage : les 5 premiers écrans de la maison. **Modifier**, dans le menu ⋯, les change depuis la tablette, pour tous les écrans de la maison, et permet de revenir à cette liste (intégration Paddock 0.14.0 ou plus ; 0.16.0 pour dépasser 7 onglets sur la tablette ou 4 sur le téléphone). Un écran que la maison n'a pas n'est jamais montré. |
| `navigation.more` | facultatif | L'ordre des écrans derrière ⋯. Sans ce réglage, l'ordre habituel ; un écran qu'il oublie vient quand même après. |
| `navigation.hidden` | facultatif | Écrans jamais montrés, nulle part (la disposition téléphone non plus). |
| `navigation.phone` | facultatif | Les onglets du téléphone (la disposition téléphone de la page, et l'app iPhone), dans cet ordre, autant que vous voulez : au-delà de quatre, la barre défile sur le côté ; les autres écrans sont derrière **Plus**, et un écran ouvert de là prend la cinquième place tant qu'on y reste. Sans ce réglage : les 4 premiers écrans de la maison. **Modifier**, dans la feuille Plus, les change depuis un téléphone, pour tous les téléphones de la maison (intégration Paddock 0.14.0 ou plus ; 0.16.0 pour dépasser 7 onglets sur la tablette ou 4 sur le téléphone). |

## home — la page d'accueil

| Réglage | | |
|---|---|---|
| `home.openings` | facultatif | Liste de capteurs de contact des portes et fenêtres `{ entity, name }` (`binary_sensor`, on = ouvert). Voir [modules.md](modules.md#portes-et-fenêtres). |
| `home.summary` | facultatif | Entité dont l'état est une phrase, affichée comme « résumé du jour ». Sans ce réglage, la carte n'apparaît pas. |
| `home.climate.entity` | bloc facultatif | Entité `climate` de la tuile du thermostat. |
| `home.climate.name` | | Titre de la tuile. |
| `home.climate.temperatureSensor` | facultatif | Capteur à utiliser quand le thermostat ne donne pas la température de la pièce. |
| `home.gate.entity` | bloc facultatif | Entité `cover` du portail ou de la porte de garage. |
| `home.gate.name` | | Titre de la tuile. |
| `home.gate.alertAfterMinutes` | | Une alerte apparaît s'il reste ouvert plus longtemps. |
| `home.gates[]` | liste facultative | Une entrée par porte de garage ou portail : les deux premières sur l'accueil, toutes pour les alertes (remplace `home.gate`, qui marche toujours comme une entrée `garage`). Chacune a `name`, `type` (`garage` ou `portail`, pour l'icône), `command` (`cover`, `switch`, `script` ou `button` : ce qui l'ouvre ; un interrupteur envoie une impulsion), `alertAfterMinutes` ; facultatifs : `pedestrian`, `pedestrianSeconds`, `pedestrianSensor`, `hold`, `pedestrianHold`, `closesByItself` (voir [Portails et portes de garage](modules.md#portails-et-portes-de-garage)), `sensor` (`binary_sensor`, allumé = ouvert), `openSeconds` (sans volet ni capteur : combien de temps la tuile dit « ouvert » après un appui, 60 par défaut), `travelSeconds` (porte à un seul bouton pour ouvrir, arrêter et fermer, avec un `sensor` : le temps qu'elle met à s'ouvrir ou se fermer ; pendant ce temps après un appui, la tuile dit qu'elle bouge, et un appui l'arrête). |
| `home.actions[]` | facultatif | `{ entity, name, icon, detail?, code?, codeOn? }` : des boutons parmi les actions rapides de l'accueil (une prise, une scène, un script…), avant ceux du chauffage ; quatre actions rapides en tout. `switch`, `light`, `input_boolean`, `fan` s'allument et s'éteignent ; `script`, `scene`, `button` se lancent. `code` (4 à 8 chiffres) est demandé sur un clavier avant chaque appui, sur les écrans que `codeOn` nomme (`tablet`, `phone` ; les deux sans ce réglage). Il tient les enfants à distance, ce n'est pas une sécurité : tout compte connecté peut lire `paddock.yaml`. |
| `home.alerts.batteries` | obligatoire | Liste de capteurs de batterie (%). Peut être vide : `[]`. |
| `home.alerts.batteryLow` | obligatoire | Niveau (%) sous lequel une batterie est signalée. |
| `home.alerts.vigilance`, `nextRain` | facultatif | Capteurs Météo-France. |
| `home.alerts.people` | facultatif | Liste de capteurs de personne `{ name, sensor }` pour l'alerte « personne détectée ». Par défaut, ceux des caméras. |

### home.cinema — le mode cinéma (bloc facultatif)

| Réglage | | |
|---|---|---|
| `toggle` | obligatoire | `input_boolean` que vos propres automatisations surveillent pour lancer le mode cinéma. |
| `dimLights` | obligatoire | Identifiants (`id` de `lighting.lights`) des lumières qui doivent être éteintes. |
| `screen.down`, `screen.up` | obligatoire | Scripts qui déplacent l'écran de projection. |
| `projector.on`, `projector.off` | obligatoire | Scripts qui allument et éteignent le projecteur. |
| `amplifier` | obligatoire | Interrupteur (ou toute entité qui s'allume et s'éteint) de l'ampli. |
| `light` | facultatif | `id` (de `lighting.lights`) d'une lumière affichée sur la page cinéma. |
| `player` | facultatif | `{ name, media, remote }` : la télé de la pièce (lecteur et télécommande), pour la carte « en cours » et la télécommande. |

## lighting — l'éclairage

| Réglage | | |
|---|---|---|
| `lighting.lights[]` | obligatoire, peut être vide | `id` (court, unique), `entity`, `name`, `room`, `icon` ; facultatifs : `presence` (capteur de présence affiché sur la tuile) et `dimmable: false` (simple interrupteur, même pour une lampe qui pourrait varier). `entity` est une `light`, ou un `switch` / `input_boolean` pour une lampe sur un simple relais : la tuile est alors un interrupteur, sans pourcentage. Une `light` que Home Assistant ne sait qu'allumer et éteindre est reconnue toute seule. Sans lumière ni scène, l'écran Éclairage est masqué. |
| `lighting.scenes[]` | obligatoire, peut être vide | `id`, `entity` (`scene`), `name`, `icon`. |
| `lighting.rows[]` | obligatoire | Disposition de la page, de haut en bas : `{ type: room, room: <nom> }` pour une rangée de lumières, `{ type: scenes }` pour la rangée des scènes, absente quand il n'y a aucune scène. « Tout éteindre » est toujours dans une barre en haut, et une pièce d'au moins deux lumières a son propre bouton « Éteindre » sous son nom. |

## covers — les volets

`covers[]` : `id`, `entity` (`cover`), `name`, `group` (les volets d'un même groupe sont affichés et commandés ensemble). Facultatif : `window: true` pour une fenêtre qui s'ouvre (fenêtre de toit…) : elle n'est commandée que depuis sa propre tuile, jamais par « Tout ouvrir / Tout fermer » ni « Fermer les volets ».

## people, calendars, sidebar

| Réglage | | |
|---|---|---|
| `people[]` | obligatoire, peut être vide | `name`, `entity` (`person`) ; facultatif : `avatar`, `initials` (par défaut : l'initiale du prénom) ou `photo` (la photo de la personne dans Home Assistant si elle existe, sinon l'initiale). |
| `calendars[]` | obligatoire, peut être vide | `entity` (`calendar`), `name` ; facultatifs : `source` (par exemple « iCloud ») et `people` (initiales affichées sur chaque événement). |
| `sidebar.weather` | facultatif | Entité `weather`. |
| `sidebar.sun` | facultatif | En général `sun.sun`. |
| `sidebar.outdoorTemperature`, `outdoorHumidity` | facultatif | Capteurs qui remplacent les valeurs de l'entité météo. |
| `sidebar.indoor[]` | obligatoire, peut être vide | Jusqu'à deux pièces : `label`, `icon`, `tone` (`accent` ou `blue`), `temperature`, `humidity` facultatif. |
| `sidebar.pool` | facultatif | Capteur de température de la piscine. |

## cameras — les caméras (bloc facultatif)

| Réglage | | |
|---|---|---|
| `cameras.list[]` | obligatoire | `entity` (`camera`), `name` ; facultatifs : `person` (capteur binaire), `live: true` (image rafraîchie toutes les quelques secondes dans la grille) et `actions` : des boutons sous l'image en direct, chacun `{ entity, name, icon }` (un `cover` s'ouvre ou se ferme, un `light` / `switch` / `input_boolean` s'allume ou s'éteint, un `script` / `scene` / `button` se lance). Sans `actions`, pas de boutons. |
| `cameras.doorbell` | facultatif | `{ event, camera }` : l'entité `event` qui émet `ring`, et la caméra à afficher. |
| `cameras.security` | facultatif | Entités `select` avec les options `Home`, `Away`, `Disarmed`. La première est lue, toutes sont réglées ensemble. |
| `cameras.eventsRoot` | facultatif | Dossier de médias de Home Assistant où sont enregistrées les détections, par exemple `media-source://media_source/local/eufy_home_security` avec l'intégration Anker eufy Home Security. Sans lui, l'onglet *Événements* de l'écran Caméras reste vide. Forme attendue et dépannage : [modules.md](modules.md#les-cas-particuliers). |

## music — la musique (bloc facultatif), avec Music Assistant

| Réglage | | |
|---|---|---|
| `music.player` | obligatoire | Lecteur Music Assistant par défaut. |
| `music.speakers[]` | obligatoire | `entity`, `name` ; facultatifs : `members` (lecteurs groupés avec lui, par exemple la seconde enceinte d'une paire stéréo) et `icon` (son aspect : un nom [Material Symbols](https://fonts.google.com/icons) comme `speaker`, `speaker_group`, `tv`, ou ceux de Paddock, `round_speaker`, `round_speaker_pair`). |
| `music.playlist` | facultatif | Nom de la playlist affichée dans la file. |

## movies — les films (bloc facultatif), avec plex-info, voir modules.md

| Réglage | | |
|---|---|---|
| `movies.server` | obligatoire | Adresse du service plex-info, par exemple `http://192.168.1.20:8098`. |
| `movies.playScript` | obligatoire | Script qui ouvre un film sur une télé. |
| `movies.tvs[]` | obligatoire | `media`, `remote`, `name`, `plexKeyword` (mot présent dans le nom du lecteur Plex de cette télé), `where` (« au salon »), `remoteTitle`. |

## gaming — les jeux (bloc facultatif), avec l'intégration PlayStation Network

| Réglage | | |
|---|---|---|
| `gaming.name` | obligatoire | Titre de la colonne, par exemple `PS5`. |
| `gaming.console` | obligatoire | Le `media_player` de la console. |
| `gaming.account` | facultatif | Capteurs du compte : `status`, `lastOnline`, `nowPlaying`, `trophyLevel`, `onlineId`, `avatar` (image), `plus` (capteur binaire), `nextLevel`, `platinum`, `gold`, `silver`, `bronze`. |
| `gaming.power` | facultatif | Interrupteur : allumé = en marche, éteint = mode repos. |
| `gaming.rawgKey` | facultatif | Votre clé RAWG, sous la forme `!secret …`. Sans elle, seule la description Wikipédia est affichée. |
| `gaming.wikipedia` | facultatif | Langue de Wikipédia pour les descriptions (par défaut, `locale`). |
| `gaming.trailerSound` | facultatif | `{ player, volume, restore }` : volume de la tablette pendant une bande-annonce, puis après. |

## energy — l'énergie (bloc facultatif)

Tout est facultatif : `solar`, `grid`, `green`, `charge`, `discharge` (capteurs en kWh cumulés), `battery` (kWh),
`batteryCapacityKwh` (nombre ; à omettre pour une batterie virtuelle), `batteryNote` (texte affiché à la place),
`batteryScaleKwh` (sans capacité : les kWh pour lesquels la carte paraît pleine, son fond dessinant le niveau ; 100 par défaut),
`batteryState` (un capteur dont l'état vaut `charging`, `discharging` ou `idle` : avec lui, la carte de batterie montre dans quel sens va le courant : une bande de lumière parcourt la charge, verte quand elle se remplit, corail quand elle se vide, sur la tablette et dans l'app iPhone ; tout autre état est au repos, sans bande. Sans lui, le sens est déduit des deux dernières lectures de `battery`, et abandonné après 10 minutes sans nouvelle lecture),
`autonomy`, `selfConsumption` (capteurs en % instantanés), `power` (puissance instantanée tirée du réseau, en W, kW ou VA : la carte Réseau l'affiche au lieu de la moyenne de la dernière demi-heure), `gas` (capteur de gaz en kWh cumulés : le compteur remonte souvent ses relevés avec un ou deux jours de retard, la carte Gaz montre donc le dernier jour connu, avec sa date).
`consumers` (liste de `{ entity, name }`, capteurs en kWh cumulés : une pompe à chaleur, un ballon…) : une ligne de plus chacun sur le graphique du jour, trois au plus. Ils font déjà partie de la consommation totale : ce sont des détails de celle-ci, pas des ajouts. Chaque entrée de la légende du graphique affiche ou masque sa ligne d'un appui. Un quatrième consommateur n'est pas tracé (`pnpm config:check` prévient), ni un capteur listé deux fois. Ce que doit être un capteur de consommateur : voir [Consommateurs d'énergie](modules.md#consommateurs-dénergie).
Seuls les blocs configurés s'affichent, et la rangée du haut se partage entre eux : sans `solar`, `autonomy` ni `selfConsumption`, pas de jauges ;
sans `battery`, pas de batterie ; sans `solar`, le graphique ne trace que la consommation.

### energy.rate — le tarif du jour (bloc facultatif)

Pour un tarif dont le prix dépend de la couleur du jour (Tempo en France, par exemple). Une carte sur l'écran Énergie,
avec la couleur du jour et du lendemain et les jours restants, et des alertes sur l'accueil.

| Réglage | | |
|---|---|---|
| `energy.rate.name` | obligatoire | Titre de la carte, par exemple le nom de l'offre. |
| `energy.rate.today` | obligatoire | Capteur dont l'état est la couleur du jour. |
| `energy.rate.tomorrow` | facultatif | Même chose pour le lendemain (inconnu jusqu'à sa publication). |
| `energy.rate.colours[]` | obligatoire | Une entrée par couleur : `state` (l'état du capteur, par exemple `Rouge`), `name` (nom affiché), `tone` (`blue`, `white`, `red`, `green` ou `yellow`) ; facultatifs : `alert` (`day` : une alerte ce jour-là, `eve` : la veille, `both` : les deux), `left` (capteur des jours restants de cette couleur). |

Avec l'intégration RTE Tempo, les états sont `Bleu`, `Blanc` et `Rouge`.

## heating — le chauffage (bloc facultatif)

Un écran avec plusieurs pièces, un mode pour toute la maison et des boutons. La tuile du thermostat de l'accueil
(`home.climate`) reste indépendante.

| Réglage | | |
|---|---|---|
| `heating.zones[]` | obligatoire | Une tuile par pièce : `name`, `icon` ; facultatifs : `entity` (`climate`), `temperature` (capteur de la vraie température de la pièce, préféré à celle du thermostat), `humidity`, `setpoint` (capteur affiché comme consigne, par exemple une consigne calculée par vos automatisations), `readOnly` (`true` : ni − / +, ni bouton marche / arrêt), `modes` (modes proposés dans le panneau de la pièce, parmi ceux du thermostat : `off`, `heat`, `cool`, `auto`, `dry`, `fan_only`, `heat_cool` ; par défaut tous ; les préréglages que le thermostat annonce, comme `eco` ou `boost`, sont proposés dans le même panneau), `fanModes` (vitesses de ventilation proposées, dans cet ordre, avec leur nom affiché, par exemple `{ quiet: '1', low: '2' }` pour la puissance d'un poêle à granulés ; par défaut toutes, avec le nom du thermostat), `home` (`true` : aussi sur l'accueil, à la place du thermostat quand `home.climate` n'est pas réglé, en tuiles compactes dont un appui sur le nom ouvre le panneau ; 4 pièces au plus à côté de la porte, 6 sans elle, les premières si aucune n'a `home`). Une pièce sans `entity` n'affiche que sa température. |
| `heating.zones[].temperatures[]` | facultatif | Températures réglées dans le panneau de la pièce : `name`, `entity` (`number` ou `input_number`), `cooling` (celle utilisée quand la maison rafraîchit), `when` (valeur du capteur `profile` de la pièce quand celle-ci est en cours). La pièce peut aussi avoir `profile` et `coolingProfile` (capteurs qui nomment la température en cours), et `override` : `entity` (interrupteur allumé tant qu'une consigne est forcée à la main ; l'éteindre revient au programme), `remaining` (capteur du temps restant), `duration` (`number` ou `input_number` : sa durée). |
| `heating.machine` | facultatif | La machine qui chauffe toute la maison (pompe à chaleur, chaudière…), première tuile de la page : `name`, `icon`, `mode` (`select` ou `input_select`) ; facultatifs : `labels` (nom affiché de chaque option), `stop` (l'option qui l'arrête : elle devient le bouton marche/arrêt, avec confirmation ; entre guillemets si elle s'appelle `off`), `cooling` (l'option qui rafraîchit), `temperature` (capteur affiché en grand) et `temperatureName`, `readings[]` (`name`, `entity`), `error` (capteur de code d'erreur, affiché sauf s'il indique 0, none ou ok), `absence` (`entity`, et au choix `from`, `to` : `datetime` ou `input_datetime` ; `temperature`, `coolingTemperature` : `number` ou `input_number`). |
| `heating.mode` | facultatif | `entity` (`input_select` ou `select`), `name`, `labels` (nom affiché de chaque option, par exemple `{ eco: Éco }`). |
| `heating.actions[]` | obligatoire, peut être vide | `entity`, `name`, `icon` ; facultatifs : `detail`, `home` (`true` : aussi parmi les actions rapides de l'accueil, dans les places libres). Un `input_boolean`, `switch` ou `fan` s'allume et s'éteint ; un `script`, une `scene` ou un `button` se lance d'un appui et ne s'arrête jamais depuis le mur (arrêter un script en cours, par exemple un boost d'une heure, laisserait la maison au milieu de ce qu'il fait). |
| `heating.readings[]` | facultatif | `name`, `entity`, `icon` : des valeurs affichées en liste (température extérieure, consigne calculée…). |

Sur un téléphone, le chauffage partage l'onglet Énergie (le sélecteur du haut passe de l'un à l'autre) ; une maison avec chauffage et sans `energy` a un onglet Chauffage à la place.

Un appui sur le nom d'une pièce réglable ouvre son panneau (consigne, mode, ventilation) quand il y a plus à choisir que marche / arrêt.

Le bouton marche / arrêt n'apparaît que si le thermostat a un mode `off` ; « marche » le remet en chauffage (`heat`), pas dans son dernier mode (une clim pourrait refroidir).

Laissez en `readOnly` (ou avec `setpoint`) les pièces dont vos automatisations règlent déjà la consigne :
sinon une consigne changée au mur sera remplacée à leur prochain passage.
Les automatisations de Paddock (horaires et modes) ne peuvent pas agir sur les appareils de cet écran.

## outdoor — l'extérieur (bloc facultatif)

| Réglage | | |
|---|---|---|
| `outdoor.pool` | facultatif | Capteur de température de la piscine. |
| `outdoor.poolName` | facultatif | Nom de cette sonde sur la carte piscine (par défaut : « Eau »). |
| `outdoor.poolProbe` | facultatif | `{ entity, name }` : une seconde température d'eau, affichée en plus petit sur la carte piscine. |
| `outdoor.poolDevice` | facultatif | Grande tuile sous la piscine : `entity`, `name`, `icon`, `on` et `off` (textes d'état, par exemple « Filtration en cours » / « Arrêtée »). Facultatif : `mode`, un `select` ou `input_select` de deux à cinq options (par exemple Marche / Auto / Arrêt), affiché comme un bouton à plusieurs états à la place de l'interrupteur ; voir [modules.md](modules.md). |
| `outdoor.poolDevice.boost` | facultatif | Un `select` ou `input_select` avec une option `off` et des durées (`2h`, `4h`…) : − / + et un bouton **Boost**, puis **Arrêter le boost** pendant qu'il tourne. |
| `outdoor.poolDevice.program` | facultatif | Un `select` ou `input_select` qui choisit comment la pompe est programmée : une seconde rangée de choix. |
| `outdoor.poolDevice.remaining` | facultatif | Capteur des minutes de filtration restantes (des heures quand son unité est `h`), affichées sous le nom. |
| `outdoor.poolDevice.labels` | facultatif | Noms affichés des options de `mode` et `program`, par exemple `{ auto: Auto, schedule: Horaires }`. |
| `outdoor.poolDevices[]` | facultatif | D'autres tuiles dans la colonne piscine, sous la pompe (par exemple le projecteur de la piscine). Mêmes champs que `poolDevice` sauf les quatre ci-dessus, une tuile chacun. |
| `outdoor.devices[]` | obligatoire, peut être vide | Mêmes champs, une tuile chacun. |

## cleaning — le ménage (bloc facultatif)

`cleaning.robots[]` :

| Réglage | | |
|---|---|---|
| `entity`, `name`, `model` | obligatoire | Le `vacuum`, le titre du panneau, le modèle affiché dessous. |
| `battery`, `error` | facultatif | Capteurs. |
| `mode` | facultatif | Entité `select` des modes de nettoyage. |
| `modeLabels` | facultatif | Nom affiché de chaque option de `mode`, de `kinds`, et des vitesses de ventilation que le robot annonce (`quiet`, `Max+`…) : sans nom, Paddock affiche l'option telle que le robot la donne, traduite quand c'est une valeur courante. |
| `modes` | facultatif | Modes en grille « quoi × intensité » : `kinds[]` et `levels[]` (`id`, `label`, `icon` facultatif), `options` (`options.<kind>.<level>` = option du select), `default` facultatif. |
| `kinds` | facultatif | Entité `select` dont les options sont les types de nettoyage (aspirateur, serpillière, les deux), nommées avec `modeLabels`. Sans `modes`, le panneau affiche une rangée de types et une rangée d'intensités ; les intensités sont les vitesses de ventilation que le robot annonce. |
| `currentRoom` | facultatif | Capteur qui indique la pièce où se trouve le robot, affichée en texte. |
| `progress`, `cleanedArea` | facultatif | Capteurs lus pendant le nettoyage : la progression (%) et la surface nettoyée (m²). |
| `alerts` | facultatif | Capteurs d'attention (`binary_sensor` : bac plein, réservoir absent…). Leur nom s'affiche sur la ligne de statut tant qu'ils sont actifs. |
| `rooms[]` | facultatif | `{ area, name }` : pièces de Home Assistant que le robot peut nettoyer. |
| `zones[]` | facultatif | `{ id, name, icon, rooms }` : pièces regroupées en zones. |
