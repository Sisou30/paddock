# L'alarme

L'onglet **Automatisations** a une section **Alarme** : une alarme pour la maison, qu'on arme en partant et
qui surveille les capteurs choisis.

> **Pour l'instant c'est un essai silencieux.** L'alarme passe par tous ses états, demande le code et tient son
> historique, mais ne fait aucun bruit et ne prévient aucun téléphone. C'est le moment de voir ce qui l'aurait
> déclenchée (un chat, une caméra trop sensible) avant d'y brancher une sirène. Le son et les notifications
> viennent ensuite.

Ce n'est pas une alarme certifiée : elle dépend de Home Assistant et du réseau, et n'a pas de batterie de secours.

## Les réglages

Bouton **Réglages** de la section. Ils ne se changent que quand l'alarme est désarmée.

| Réglage | Ce qu'il fait |
|---|---|
| **Capteurs qui la déclenchent** | Parmi ceux que `paddock.yaml` nomme, les mêmes que pour les automatisations : `automations.sensors`, les détecteurs de présence des lumières, les capteurs « personne » des caméras (voir [automations.md](automations.md#les-capteurs)). |
| **Délai de sortie** | Le temps de quitter la maison après « Armer » : pendant ce délai, rien ne la déclenche. De *Aucun* à 10 minutes. |
| **Délai d'entrée** | Le temps de taper le code après une détection, avant que l'alarme se déclenche. De *Aucun* à 1 minute. |
| **Durée de l'alarme** | Une fois déclenchée, elle le reste ce temps-là, puis se réarme toute seule. |
| **Armement** | *Toute seule quand tout le monde est parti* : elle s'arme quand la dernière personne de `people` quitte la maison. Elle ne se désarme jamais toute seule. |
| **Code de désarmement** | 4 à 8 chiffres. Sans code, un appui suffit pour désarmer. |

## Au quotidien

1. **Armer** : le compte à rebours du délai de sortie s'affiche (« Active dans 0:42 »), puis « Armée ».
2. **Un capteur détecte quelque chose** : tous les écrans sortent de la veille et affichent qui a détecté, le
   temps restant et le clavier. Le bon code désarme.
3. **Personne ne tape le code** : l'alarme est « Déclenchée » pour la durée réglée, puis se réarme.

On désarme aussi à tout moment depuis la section (« Désarmer », ou « Annuler » pendant le délai de sortie).
Après cinq codes faux de suite, le clavier refuse tout pendant une minute.

L'**historique**, dans les réglages, garde les quarante dernières lignes : armée, détection et par quel capteur,
déclenchée, désarmée, code incorrect.

## Bon à savoir

- L'alarme est gardée et exécutée par l'intégration Paddock, dans Home Assistant : elle fonctionne tablette
  éteinte, reste armée après un redémarrage de Home Assistant, et tous les écrans montrent le même état.
- Seule l'empreinte du code est gardée, jamais le code ; aucun écran ne peut le lire.
- Un capteur qui ne répond plus puis revient n'a rien détecté. Un capteur déjà en train de détecter au moment
  où l'alarme s'arme ne la déclenche pas : il faut une nouvelle détection.
- À chaque changement d'état, l'intégration émet l'événement `paddock_alarm` (`state`, `before`, `sensor`,
  `silent`). Une automatisation de Home Assistant peut s'en servir, par exemple pour envoyer une notification.
- Elle suit le réglage `automations.enabled` : sans les automatisations, pas d'alarme.
- Il faut la version 0.9.0 ou plus de l'intégration (redémarrez Home Assistant après la mise à jour).
