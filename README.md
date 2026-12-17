# Survive

Jeu mobile (Android) de survie post-apocalyptique en vue isométrique, inspiré de
Project Zomboid en plus simple. Moteur : **Godot 4.7.2**, langage : **GDScript**.

> État : **version 0.7**. Les graphismes sont générés par le code (textures
> procédurales, aucun fichier d'image), faciles à remplacer par de vrais assets plus tard.

![Départ](docs/captures/1_depart.png)
![Zombies](docs/captures/2_zombies.png)
![Ville](docs/captures/14_ville.png)
![Base de nuit](docs/captures/7_base_nuit.png)
![En voiture](docs/captures/18_voiture.png)
![Camp de survivants](docs/captures/20_camp.png)
![Menu](docs/captures/0_menu.png)

## Ce que contient le prototype

| Système | Détail |
|---|---|
| Vue isométrique | Cases 64x32, tri en profondeur automatique, murs transparents quand ils cachent le joueur |
| Contrôles mobiles | Joystick flottant au pouce gauche, bouton **Frapper** (maintenir = frappes répétées, visée automatique façon MOBA), bouton **Sac**, tap sur un objet du décor = le joueur y va et l'utilise |
| Jauges | Santé, faim, soif, énergie (fatigue). Faim ou soif à zéro = perte de santé ; régénération si bien nourri |
| Inventaire en cases | 20 cases, piles, armes avec durabilité, consommer / équiper / jeter |
| Loot | Caisses, frigos, épaves de voiture ; contenu tiré au sort selon la qualité de la zone (meilleur loin du départ) |
| Bois | Frapper ou toucher un arbre donne du bois ; l'arbre tombe au 3e coup et reste coupé |
| Zombies | Contournent les murs pour vous atteindre (recherche de chemin A*) ; s'il n'y a aucun passage, ils cassent. Rôdeur, Coureur (rapide), Colosse (costaud, casse les murs) et boss **Mastodonte**. Les zones riches (loin du départ) sont gardées par les plus dangereux. Ils cassent les constructions qui les bloquent, viennent voir les bruits et lâchent parfois du butin |
| Craft et déblocages | Bouton **Craft** : onglets Objets / Constructions. Chaque plan demande un niveau ; les plus avancés coûtent des points de déblocage (1 par niveau, façon ARK). Certains demandent d'être à côté d'un **établi** |
| Constructions | Coffre, récupérateur d'eau, feu de camp (lumière, cuisson, on peut dormir à côté), mur en bois, mur renforcé, porte (tap pour ouvrir/fermer), barricade à pointes (blesse qui la frappe), lit (point de réapparition), établi, tourelle (tap pour la charger en balles 9mm, tire seule). Mode construction : fantôme vert/rouge, toucher le sol pour le déplacer, **Poser** / **Annuler** |
| Armes | Mêlée : poings, couteau, batte, lance, hache (2 bois par coup). À feu : pistolet (balles 9mm) et fusil à pompe (cartouches, touche plusieurs cibles). Visée automatique, munitions, usure, et le bruit attire les zombies |
| Événements | **Hordes** certaines nuits dès le jour 2 (plus grosses chaque jour, arrivent d'une direction annoncée) ; **pillards** armés en journée ; **inconnus** qui demandent à vous suivre : ils vous aident... et la plupart finissent par vous trahir (ils volent un objet et vous tirent dessus) |
| Jour / nuit | 1 h de jeu = 40 s. La nuit : plus sombre, lampe autour du joueur, zombies plus nombreux, rapides et attentifs |
| Sommeil | Toucher un lit pour dormir (le temps s'accélère), impossible si des zombies sont proches |
| Mort | Réapparition au lit le plus proche ; **tout ce que vous portiez est perdu**. Rangez vos affaires dans des coffres |
| Coffres et base | Coffre de 20 cases (construction). Comme dans Palworld, tout ce qui est dans les coffres à moins de ~10 cases compte pour fabriquer et construire, sans le porter sur soi |
| Météo | Beau temps, pluie, brouillard, orage (éclairs). Pluie et brouillard réduisent la vue des zombies ; être mouillé fatigue plus vite. Le **récupérateur d'eau** se remplit quand il pleut |
| Chasse et cuisine | Lapins et cerfs s'enfuient quand on approche ; ils donnent de la viande crue (risque d'être malade) à griller au **feu de camp** |
| Villes | Villes procédurales avec un nom (Saint-Aubin près du départ, puis Montclair, Valbonne...) : rues, trottoirs, maisons, magasins, immeubles, pharmacies, commissariats (armes), garages, parcs et parkings. Plus de zombies et meilleur loot qu'en campagne |
| Sons | Tous fabriqués par le code : tirs, coups, haches, gémissements de zombies, blessures, craft, construction, porte, montée de niveau, cor de horde, pluie, tonnerre, vent la nuit. **Son : activé/coupé** dans le menu pause (réglage gardé) |
| Lieux faits main | **Supermarché** (rayons de nourriture), **Hôpital Saint-Jean** (pharmacie), **Base militaire** (casiers d'armes et de munitions, zone la plus dangereuse), **Station-service** (pompes à essence, boutique, une voiture), **Ferme des Peupliers** (grange, bottes de foin, champs, un pick-up), **Prison de Valmont** (cellules, armurerie, infirmerie, très dangereuse). Leur nom s'affiche en entrant |
| Véhicules | Voiture et pick-up. Toucher le véhicule pour monter, le retoucher pour descendre ; on conduit au joystick. Consomme de l'essence (jerricans dans les pompes, garages, pillards) : toucher le véhicule avec un jerrican fait le plein. Renverse les zombies, protège (dégâts réduits), mais le moteur fait du bruit. Position et essence sauvegardées, synchronisées en coop |
| Camps de survivants | Palissade en bois, tentes, feu de camp (cuisine, sommeil). Les habitants défendent le camp contre les zombies. Le **marchand** propose 4 échanges (ferraille contre balles, tissu contre bandage...). Un habitant peut vous rejoindre : c'est un **compagnon fidèle**, il ne trahit jamais. Le Camp de l'Espoir est juste au nord-ouest du départ ; d'autres sont dispersés dans le monde |
| Camps de pillards | Repaires gardés par 4 ou 5 pillards armés qui ne s'éloignent pas trop de chez eux, avec des caisses de butin. Les pillards tués ne reviennent pas |
| Compagnons | Toucher un compagnon : « Suis-moi » ou « Garde cet endroit » (il reste en poste et tire sur les zombies), « Nos routes se séparent ». Ils se soignent avec le temps et sont sauvegardés. Les inconnus croisés en route, eux, peuvent encore être des traîtres |
| Largage | Certains jours vers 13 h, un avion largue une caisse militaire au loin (munitions, soins, armes, essence) ; une flèche orange indique sa direction. Des zombies rôdent autour |
| Carte | Monde en chunks de 16x16 cases, chargés autour du joueur et déchargés au loin : la carte est virtuellement infinie. Maison de départ faite main + forêts, routes et maisons procédurales |
| XP | Gagnée en tuant, en fouillant, en coupant du bois ; un point de déblocage par niveau (pour le futur arbre de craft façon ARK) |
| Graphismes | Textures de sol (herbe, terre, route, trottoir, parquet), murs en pierre / brique / bois / métal, trois sortes d'arbres, personnages détaillés (vêtements, cheveux, sac, arme), ombres et vignette, le tout généré par le code |
| Menu principal | **3 emplacements de sauvegarde** : Jouer (jour, niveau, date), Nouvelle (confirmation si occupé), Effacer. **Rejoindre un ami (coop)**, **Quitter** |
| Coop (réseau local) | Pause > **Coop : inviter des amis** ouvre la partie (jusqu'à 4 joueurs) et affiche l'adresse du téléphone. Les amis sur le même Wi-Fi font **Rejoindre un ami** et tapent cette adresse. Monde partagé : zombies, gibier, pillards, hordes, heure et météo viennent de l'hôte ; arbres coupés, constructions, portes, coffres et butins sont synchronisés. Chacun garde son personnage (sac, niveau) chez lui, par monde. L'hôte sauvegarde le monde |
| Sauvegarde | Position, jauges, inventaire, heure, XP, arbres coupés, contenu des conteneurs, cadavres. Automatique toutes les minutes, au réveil, quand on quitte ou qu'on met l'appli en arrière-plan ; manuelle depuis le menu pause |
| Menu pause | Bouton **II** en haut à droite (ou Échap, ou bouton retour Android) : Reprendre, Sauvegarder, Son, Coop, Menu principal. En coop, le jeu ne se met pas en pause |

## Ouvrir le projet (Windows, dossier `D:\The forest`)

1. Installer **Git** si besoin, puis dans un terminal :
   ```
   cd "D:\The forest"
   git clone https://github.com/AuguiMaxime/Survive.git
   cd Survive
   ```
   Pour récupérer les mises à jour plus tard : `git pull` dans ce dossier.
2. Lancer **Godot 4.7.2**, cliquer sur **Importer**, choisir
   `D:\The forest\Survive\project.godot`, puis **Importer et modifier**.
3. Appuyer sur **F5** (ou le bouton ▶) pour jouer sur PC.

### Contrôles sur PC (pour tester)

- **ZQSD** ou flèches : se déplacer (ou cliquer-glisser dans la moitié gauche : joystick)
- **Espace** ou clic maintenu sur **Frapper** : attaquer
- **I** / **Tab** ou bouton **Sac** : inventaire
- **C** ou bouton **Craft** : fabrication / construction
- **E** ou **Entrée** : poser la construction
- **Échap** : menu pause
- **Clic** sur une caisse, un frigo, un arbre, un lit : y aller et l'utiliser

## Tester sur un téléphone Android

À faire une seule fois :

1. Installer **OpenJDK 17** (par ex. Eclipse Temurin 17) et **Android Studio**
   (il installe le SDK Android : SDK Platform-Tools, Build-Tools, et une
   plateforme Android récente).
2. Dans Godot : **Éditeur > Paramètres de l'éditeur > Export > Android**, renseigner
   *Java SDK Path* (dossier du JDK 17) et *Android SDK Path*
   (souvent `C:\Users\<vous>\AppData\Local\Android\Sdk`). Godot crée tout seul
   un keystore de debug.
3. **Éditeur > Gérer les modèles d'export > Télécharger et installer**
   (modèles 4.7.2).
4. Sur le téléphone : activer les **Options pour les développeurs** (taper 7 fois
   sur « Numéro de build »), puis le **Débogage USB**. Brancher le téléphone en USB
   et accepter l'autorisation.

Ensuite :

- **Déploiement en un clic** : l'icône Android apparaît en haut à droite de
  l'éditeur, cliquer dessus installe et lance le jeu sur le téléphone.
- Ou **Projet > Exporter... > Android > Exporter le projet** pour produire
  `build/Survive.apk`, à copier et installer sur le téléphone.

Le préréglage d'export Android est déjà dans `export_presets.cfg`
(paquet `com.auguimaxime.survive`, arm64, plein écran, paysage).

## Tests automatiques

```
godot --headless --path . res://tests/smoke_test.tscn
```
Lance le jeu sans écran et vérifie 100 points (génération, fouille, combat,
usure des armes, bois, jour/nuit, mort et réapparition, streaming des chunks,
craft et déblocages, constructions, tourelle, types de zombies, armes à feu,
hordes, pillards, faux alliés, coffres de base, météo, chasse, cuisine, lieux, villes, sons,
pause, sauvegarde puis rechargement). Le test utilise son propre fichier et ne
touche pas à votre sauvegarde.
Code de sortie 0 = tout est bon.

Test du coop (deux instances sur la même machine) :
```
godot --headless --path . res://tests/net_test.tscn -- host &
godot --headless --path . res://tests/net_test.tscn -- client
```
Vérifie la connexion, l'envoi du monde, les zombies de l'hôte qui blessent le
client, un zombie tué par le client, l'XP reçue, un mur posé et un arbre coupé
par le client qui arrivent chez l'hôte.

`tests/screenshot.tscn` produit les captures de `docs/captures`.

## Architecture

```
scripts/
  game.gd               scène de jeu : assemble monde, joueur, interface ; taps ; mort/réapparition
  autoload/             singletons globaux
    item_db.gd          objets et tables de loot (ajouter un objet = une entrée)
    game_time.gd        horloge jour/nuit
    weather.gd          météo et ses effets
    sfx.gd              sons synthétisés et ambiances
    world_state.gd      ce qui a changé dans le monde (base des sauvegardes et du multi)
    net.gd              coop en réseau local (ENet) : connexion, synchro du monde et des entités
    save_manager.gd     sauvegarde JSON (user://saves/partie.json), sauvegarde auto, changement de scène
    progression.gd      XP, niveaux et plans débloqués
    recipes.gd          plans de fabrication et de construction (coûts, niveaux, points)
    events.gd           bus de signaux gameplay -> interface
    input_setup.gd      actions d'entrée
  world/                iso.gd (maths isométriques), world_gen.gd (génération, villes, plans faits main),
                        chunk*.gd (chunks et leur chargement)
  entities/             player, zombie (types), survivor (pillards, alliés, traîtres), animal (gibier),
                        inventory, survival_stats
  objects/              mur, arbre, lit, conteneur, structure (constructions du joueur)
  systems/              zombie_director (apparitions), event_director (hordes, pillards, inconnus),
                        build_controller (mode construction), weather_overlay (pluie, brouillard),
                        player_controller (entrées -> joueur)
  ui/                   menu principal, hud (pause, dialogues), craft_panel, joystick tactile, boutons, inventaire
```

Choix qui préparent la suite :

- **Monde géant** : rien n'est stocké tant qu'on n'y touche pas ; un chunk se
  régénère à l'identique depuis la graine, puis `WorldState` applique les
  modifications (arbres coupés, conteneurs fouillés). Une sauvegarde ne contient
  donc que ces différences + le joueur : elle reste petite même sur une carte immense.
- **Fait main + procédural** : un chunk peut être dessiné à la main en ASCII
  dans `WorldGen.HANDMADE` (villes, lieux importants), le reste est généré.
- **Coop plus tard** : le `Player` ne lit jamais le clavier/l'écran ; un
  `PlayerController` lui donne des ordres. Les zombies ciblent n'importe quel
  nœud du groupe `players`. Un joueur réseau = un autre contrôleur.
- **Contenu en données** : objets, tables de loot et types de zombies sont des
  dictionnaires, pour ajouter coureurs, tanks, boss sans nouveau code de base.

## Prochaines étapes possibles

Plus de lieux, plus d'événements (convois, otages, attaques de camps), donner de l'équipement aux compagnons, vrais dessins (pack d'assets libre type Kenney ou
graphiste), coop par Internet (aujourd'hui : même Wi-Fi seulement).
