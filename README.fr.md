[English](README.md) | Français

# MilvagoOS, un bureau Debian immuable pour travailler dans le navigateur et avec l'IA

> **Bêta.** Tout MilvagoOS est en bêta : il fonctionne dans nos tests (machines virtuelles), il n'est pas
> prêt pour un parc en production et il aura des défauts. Voir [État et limites connues](#état-et-limites-connues).

Système d'exploitation de poste de travail **immuable, orienté navigateur, IA et sécurité**, basé sur
Debian 13 (trixie).
Un bureau Wayland minimal, à l'aspect de verre dépoli, où les assistants IA (Claude, ChatGPT, Gemini, Mistral Vibe)
sont des citoyens de première classe, et où tout ce qui n'est pas indispensable est absent ou optionnel.
Comptes locaux ou comptes d'entreprise Microsoft Entra ID.

![Bureau MilvagoOS](docs/desktop.png)

## Principes

- **Surface d'attaque minimale** : pas de serveur X, pas de `sudo`, pas de SSH ; pas de gestionnaire
  d'affichage hors comptes d'entreprise (greetd). Impression, Bluetooth, VPN, bureautique et
  messageries ne sont pas dans la base : ce sont des options d'installation. Chaque paquet de la base est justifié dans
  [`config/package-lists/milvagoos.list.chroot`](config/package-lists/milvagoos.list.chroot).
- **Ni navigateur ni assistant dans l'ISO** : l'installateur les télécharge chez leur éditeur,
  depuis des dépôts signés dont les clés sont vérifiées contre des empreintes épinglées au moment du
  build, sauf chez Mistral : Vibe n'a pas de dépôt (son paquet est vérifié contre le SHA-512 du flux
  de mises à jour de Mistral) et Vibe CLI vient de PyPI. Les rares composants tiers embarqués (rtk, Himmelblau, l'écran de connexion d'entreprise)
  sont épinglés par empreinte SHA-256 ou par commit, et construits hors de l'image.
- **Système scellé** : image système en lecture seule vérifiée par dm-verity, deux emplacements A/B
  pour des mises à jour atomiques avec retour automatique en arrière.
- **Données chiffrées** : en poste personnel, la partition de données est chiffrée par le mot de
  passe de session ; en poste sans mémoire, rien n'est gardé entre deux démarrages, sauf les
  réglages que l'utilisateur choisit de garder.
- **Pare-feu fermé en entrée** : rien ne peut se connecter à la machine ; en option, toute sortie
  forcée à travers une passerelle HTTP.

## Fonctionnalités

| Domaine | Ce qui est fourni |
|---|---|
| Bureau | Wayfire (Wayland), barre de menu en haut de l'écran (menu du symbole Milvago ; réseau Wi-Fi, un clic en choisit un autre), dock (maison, [`dock/`](dock/), masquage automatique en option ; les assistants y attendent, aucun ne s'ouvre tout seul ; les fenêtres réduites attendent à droite d'un séparateur, un clic les fait revenir), widgets (horloge, calendrier, système, sécurité), thèmes clair et sombre |
| Verre | Plugin Wayfire maison : le flou de Debian + réfraction et reflet sur les bords ([`glass/`](glass/)) |
| Graphisme | Carte 3D si elle est là, sinon rendu par le processeur (VM sans 3D, carte trop récente, VMware sans accélération) : le bureau démarre quand même |
| Assistants | Claude Desktop, ChatGPT (avec Codex) et Mistral Vibe (applications des éditeurs), Gemini (fenêtre Chrome dédiée), au choix à l'installation |
| Assistant rapide | `Super+Espace` : palette flottante sur la sélection ou le presse-papiers, moteur au choix (application connectée, Ollama local ou clé API). La clé API est gardée par un service à part (`milvagoos-ai`) : les programmes de la session peuvent faire faire des requêtes, jamais lire la clé |
| Essai sans installer | Entrée de démarrage « Try MilvagoOS » : le bureau directement depuis le support, rien d'installé, rien de gardé |
| Agents de code | rtk dans chaque installation : il raccourcit la sortie des commandes avant que le modèle la lise (Claude Code, Codex) |
| Mises à jour | Chaque jour, dans l'emplacement inactif ; « Mise à jour prête » dans la barre de menu, historique de ce qui a changé, retour à l'image précédente (mot de passe administrateur), qui suspend les mises à jour 7 jours |
| Administrateur | Mot de passe root choisi à l'installation : il valide les actions système (retour arrière) et ouvre une console texte de secours sur `Ctrl+Alt+F2` ; pas de `sudo` |
| Connexion | Écran unique connexion + verrouillage, clés de sécurité FIDO2/U2F (YubiKey…) à la place ou en plus du mot de passe |
| Comptes d'entreprise | Connexion avec une adresse professionnelle Microsoft Entra ID (Himmelblau), enregistrement de la machine scellé par la puce TPM 2.0 |
| Poste sans mémoire | « Garder ces réglages » : langue, clavier et apparence, plus au choix le moteur de l'assistant rapide (jamais sa clé API), les imprimantes, les réseaux Wi-Fi et les profils VPN |
| Confidentialité | Témoin micro / caméra / partage d'écran dans la barre de menu |
| Clés USB et disques | Clés USB, cartes mémoire, CD et DVD apparaissent dans le gestionnaire de fichiers et s'ouvrent d'un clic, en lecture et écriture ; le disque de la machine reste caché. Pas de gravure |
| Messageries | Telegram et Signal, chacune en option à l'installation, décochée par défaut ; leurs messages s'affichent en bulles, à l'aspect du bureau |
| Langues | Anglais, français, espagnol, portugais ; claviers avec variante (`fr:bepo`, `us:intl`…) et écran de test |

![Menu du symbole](docs/menu.png)

### Options à l'installation

Cases à cocher dans l'installateur graphique, ou options de `milvagoos-install`. Dans l'installateur
graphique, impression, Bluetooth, VPN et ONLYOFFICE sont cochés par défaut.

| Option | Contenu |
|---|---|
| `--printing` | Impression et numérisation (appareils réseau et USB sans pilote) |
| `--office` | ONLYOFFICE Desktop Editors |
| `--telegram` | Telegram Desktop, depuis les rétroportages signés de Debian (plus ancienne que celle de Telegram) |
| `--signal` | Signal Desktop, depuis le dépôt signé de Signal ; il se lie à l'application Signal d'un téléphone |
| `--remote` | Bureau à distance Windows et RemoteApp (FreeRDP), sans partage de presse-papiers ni de dossiers |
| `--vpn` | WireGuard, OpenVPN, openconnect (Fortinet, Cisco AnyConnect, GlobalProtect, Ivanti) |
| `--screenshare` | Partage d'écran en visioconférence |
| `--bluetooth` | Périphériques Bluetooth (sinon le pilote est bloqué) |
| `--developer` | Mode développeur : un Terminal, git et les outils choisis, dans une boîte isolée (`milvagoos-box`) qui ne voit que `~/Dev` ; le dock reçoit Terminal et VS Code. Dans l'installateur graphique, cocher la case ouvre l'écran « Outils de développement ». Voir [Outils du mode développeur](#outils-du-mode-développeur) |
| `--dev-tools LISTE` | Avec `--developer` : ces outils seulement, séparés par des virgules (`""` : aucun). Sans cette option : tous, sauf `docker` et `k3s` |
| `--nvidia` | Avec `--developer` : pilote NVIDIA pour Ollama en CUDA (automatique si une carte est détectée et qu'Ollama fait partie des outils) |
| `--identity entra:DOMAINE` | Comptes d'entreprise Microsoft Entra ID : chacun se connecte avec une adresse du domaine, aucun compte local. Poste sans mémoire, TPM 2.0 obligatoire, Internet à la première connexion de chaque personne. Pas encore compatible avec `--developer`. Voir [Comptes d'entreprise](#comptes-dentreprise-microsoft-entra-id) |
| `--soft-keys` | Avec `--identity`, pour une puce TPM qui ne peut pas garder les clés de connexion (souvent celle d'une VM) : gardées sur le disque, chiffrées par un secret que seule cette puce ouvre |
| `--name NOM` | Nom de la machine sur le réseau (par défaut `milvagoos`) |
| `--proxy http://HÔTE:PORT`, `--no-proxy LISTE` | Proxy HTTP du site, pour les téléchargements de l'installation et pour le système installé (annoncé aux programmes, pas imposé) |
| `--network` | Reprend les réglages réseau du support (adresse fixe, DNS ; Wi-Fi seulement en poste personnel, où il est chiffré) |

Réservé à l'installation avancée (ligne de commande, entrée de démarrage « Advanced install ») :
partitions personnalisées, `--ssh-key` (serveur SSH par clé uniquement) et `--gateway IP:PORT`
(tout le trafic forcé par un proxy, le pare-feu bloque le reste). Aide complète :
`milvagoos-install --help`.

Avec `--telegram` ou `--signal`, les nouveaux messages s'affichent en bulles en haut à droite pendant
8 secondes environ, jamais sur l'écran verrouillé. Les autres applications peuvent s'en servir aussi. Chaque messagerie
prend environ 400 Mo.

![Bulles de messages, messages d'essai](docs/messages.png)

![Installateur](docs/installer.png)

### Outils du mode développeur

Sur l'écran « Outils de développement » tout est coché sauf k3s : on décoche ce qui ne sert pas, et
on choisit le moteur de conteneurs dans une liste (Podman, Docker ou aucun). Les noms de la première
colonne sont ceux que prend `--dev-tools`.

| Nom | Contenu | Source |
|---|---|---|
| `code`, `vim`, `neovim` | Visual Studio Code, Vim, Neovim | Dépôt signé de Microsoft ; Debian |
| `c`, `python`, `go`, `rust`, `java` | gcc, gdb et cmake ; venv, pip et pipx ; Go ; rustc et cargo ; OpenJDK 21 | Debian |
| `node`, `dotnet` | Node.js 24 avec npm ; SDK .NET 10 | Dépôts signés de NodeSource et de Microsoft |
| `podman` ou `docker` | Le moteur de conteneurs, un seul des deux : Podman, avec les commandes `docker` et compose, ou le moteur de Docker sans droits root (rootless), avec compose et buildx. Pas Docker Desktop | Debian |
| `kubectl`, `helm`, `k9s` | Clients Kubernetes | Dépôts signés de Kubernetes et de Helm ; k9s : fichier de sa publication GitHub et sa somme SHA-256 |
| `k3s` | Un Kubernetes local, service du système. Décoché par défaut | Fichier de sa publication GitHub et sa somme SHA-256 |
| `opentofu`, `ansible`, `aws`, `azure`, `gcloud`, `gh` | OpenTofu, Ansible, AWS CLI, Azure CLI, Google Cloud CLI, GitHub CLI | Dépôts signés d'OpenTofu et de Google ; Debian pour les autres |
| `db` | Clients psql, mariadb, redis-cli, sqlite3 | Debian |
| `shell` | tmux, ripgrep, fd, fzf, jq, htop, make | Debian |
| `aicli` | Claude Code, Codex, Vibe CLI : ceux des assistants choisis | Dépôt signé d'Anthropic ; paquet ChatGPT d'OpenAI ; PyPI pour Vibe CLI (aucune signature) |
| `ollama` | Modèles locaux | Archive de sa publication GitHub et sa somme SHA-256 |

- **Sources** : la clé de chaque dépôt signé est figée par son empreinte à la construction de
  l'image, et seuls les paquets nommés ici en sont pris. Une somme SHA-256 publiée à côté d'un
  fichier détecte un téléchargement abîmé, pas une publication trafiquée.
- **Conteneurs** : ni service système ni administrateur, le moteur tourne dans une boîte à lui. Un
  conteneur ne reçoit que ce que la boîte a déjà (`~/Dev`). Les ports publiés écoutent sur la
  machine, le pare-feu garde le réseau dehors. Pas de groupes de contrôle dans la boîte : pas de
  limite de mémoire ou de processeur par conteneur, et pas de Kubernetes dans des conteneurs (kind).
  En poste sans mémoire, images et conteneurs disparaissent au démarrage suivant, comme le reste.
- **k3s** : le seul outil hors de la boîte, il tourne en root. La boîte reçoit les identifiants de
  l'administrateur du cluster : avec k3s, qui utilise la boîte administre la machine. En poste
  personnel ses données sont chiffrées avec les fichiers et il démarre à l'ouverture de session ; en
  poste sans mémoire il vit en mémoire (1 Go environ) et repart vide à chaque démarrage. Refusé avec
  `--gateway`.
- **Mises à jour** : avec l'image du système, comme tout le reste.

## Comptes d'entreprise (Microsoft Entra ID)

Choisis dans l'installateur (« Comptes de ce poste », puis le domaine de l'entreprise) ou avec
`--identity entra:DOMAINE`. Le compte local reste le choix par défaut : les comptes d'entreprise
sont une option.

- **Qui se connecte** : toute personne qui a une adresse dans le tenant Entra ID de l'entreprise,
  sur l'écran de connexion propre à MilvagoOS (greetd). Un tel poste n'a aucun compte local, et pas
  encore de filtrage par groupe.
- **Comment** : [Himmelblau](https://himmelblau-idm.org) (client Entra ID libre) vérifie le mot de
  passe, le code d'authentification multifacteur ou le PIN auprès d'Entra ID. L'écran de
  verrouillage demande le même PIN ou mot de passe. La première connexion de chaque personne
  demande Internet ; ensuite, le cache permet de se connecter hors ligne.
- **Le poste** : enregistré dans le tenant, ses clés gardées par la puce TPM 2.0. L'enregistrement
  et le cache de connexion vivent sur une petite partition (256 Mo), ouverte par un secret que
  seule cette puce sait ouvrir : un disque déplacé sur une autre machine, ou une puce réinitialisée,
  impose une nouvelle installation.
- **Fichiers** : le poste est sans mémoire. Rien de ce que fait une personne n'est gardé entre deux
  démarrages ; les fichiers de travail vont dans le stockage en ligne de l'entreprise. Les clés API
  de l'assistant rapide sont effacées à la déconnexion.
- **Administration** : les actions système (retour arrière) et la console de secours demandent le
  mot de passe administrateur choisi à l'installation.
- **Machines virtuelles** : si la puce TPM ne peut pas garder les clés de Himmelblau (TPM virtuel de
  VMware), l'installateur le signale et propose `--soft-keys` : les clés sont gardées sur le disque,
  chiffrées par un secret scellé par la puce. Sans aucune puce TPM, les comptes d'entreprise sont
  refusés.
- **Pas encore pris en charge** : mode développeur, connexion limitée à certains groupes, Okta,
  Google Workspace ou autres fournisseurs OpenID Connect, gestion du parc (Intune ne gère qu'Ubuntu
  et RHEL). La connexion automatique aux sites Microsoft dans Chrome (SSO) est écartée volontairement.

## Captures d'écran

| | |
|---|---|
| ![Écran de connexion](docs/login.png) | ![Écran d'accueil et dock](docs/welcome.png) |
| Connexion | Première session : accueil, widgets, dock |
| ![Fenêtres réduites dans le dock](docs/dock-minimized.png) | ![Assistant rapide](docs/quick-assistant.png) |
| Les fenêtres réduites attendent à droite du séparateur | Assistant rapide (Super+Espace) |
| ![Thème clair](docs/light.png) | ![Connexion avec un compte d'entreprise](docs/work-signin.png) |
| Thème clair | Connexion avec une adresse professionnelle (Entra ID) |
| ![Installateur : comptes](docs/accounts.png) | ![Installateur : domaine Entra ID](docs/entra.png) |
| Installateur : compte local ou comptes d'entreprise | Installateur : domaine de l'entreprise et nom de la machine |

## Configuration requise

| | Minimum | Remarque |
|---|---|---|
| **Disque** | **25 Go** | **48 Go en mode développeur**, avec ou sans pilote NVIDIA. L'installateur refuse un disque plus petit. Il prend 16 Go pour le système (36 Go en mode développeur : l'image y dépasse 4 Go avec tous les outils, et trois images cohabitent pendant une mise à jour), le reste devient la partition de données chiffrée : prévoir plus pour garder des fichiers, et nettement plus pour des modèles Ollama. Avec les comptes d'entreprise, pas de partition de données mais une partition de 256 Mo pour l'enregistrement de la machine |
| Processeur | x86-64 (amd64) | Pas d'ARM |
| Mémoire | 4 Go | Valeur testée en VM ; 8 Go conseillés pour le navigateur et les assistants ouverts ensemble |
| Démarrage | BIOS ou UEFI | Secure Boot pris en charge (chargeur signé de Debian) |
| Carte graphique | Aucune exigée | Rendu par le processeur sans 3D, plus lent |
| TPM | 2.0, pour les comptes d'entreprise | Inutile sinon |
| Réseau | Connexion Internet à l'installation | Chrome et les assistants sont téléchargés chez leurs éditeurs ; un proxy HTTP est accepté |
| Support | Clé USB de 1 Go | L'ISO fait environ 800 Mo |

## Construire l'ISO

Prérequis : Docker (Linux, ou Docker Desktop sous Windows), conteneurs privilégiés autorisés
(live-build monte des systèmes de fichiers et fait des `chroot`), et Internet (paquets Debian,
sources de Himmelblau et outils Rust, release de rtk).

```powershell
.\build.ps1
```

Sous Linux, l'équivalent :

```bash
mkdir -p out
docker run --rm --privileged -v "$PWD:/src:ro" -v "$PWD/out:/out" -v milvagoos-work:/work debian:trixie bash /src/build.sh
```

Résultat : `out/milvagoos.iso` (ISO hybride, clé USB ou DVD, BIOS et UEFI avec Secure Boot),
`out/milvagoos-source.iso` (sources des paquets Debian de l'image, noyau compris, plusieurs Go, ce qui allonge le
build), `out/gtkgreet-milvagoos-source.tar.xz` et `out/himmelblau-source.tar.xz` (sources des deux
programmes GPL compilés hors de Debian) et `out/SHA256SUMS`.

Le volume Docker `milvagoos-work` garde entre deux builds le cache de paquets et ce qui est compilé
hors de l'image : le plugin glass, le dock, l'écran de connexion d'entreprise et Himmelblau. Le premier build
compile Himmelblau (programme Rust) : compter un quart d'heure de plus ; les suivants le reprennent
tant que sa recette ne change pas.

La langue, le clavier, le fuseau horaire, les assistants, les comptes et le disque se choisissent
dans l'installateur : rien à configurer avant le build.

## Tester dans une VM

[`vm.ps1`](vm.ps1) pilote une machine virtuelle KVM (QEMU dans un conteneur `milvagoos-vm`) qui reste
allumée entre deux appels. Les captures d'écran arrivent dans `out/`.

```powershell
.\vm.ps1 newdisk boot:iso wait:60 shot:installer
```

```powershell
.\vm.ps1 click:720x560 wait:2 shot:next
```

```powershell
.\vm.ps1 boot:disk wait:40 shot:installed
```

```powershell
.\vm.ps1 -Remove
```

Sources de démarrage disponibles : `iso`, `uefi-iso`, `installer`, `advanced`, `disk`, `uefi`,
`secure` (Secure Boot avec les clés Microsoft). Avant un démarrage, `tpm` ajoute une puce TPM 2.0
logicielle (pour tester les comptes d'entreprise) et `card:DEVICE` remplace la carte graphique.
Liste complète des étapes en tête de [`vm.sh`](vm.sh). KVM doit être disponible pour Docker (Linux,
ou WSL2 avec virtualisation imbriquée).

## Arborescence

```
build.ps1 / build.sh        build de l'ISO dans un conteneur debian:trixie (live-build)
vm.ps1 / vm.sh              banc de test QEMU/KVM
glass/                      plugin de verre : patch du plugin blur de Wayfire
dock/                       le dock (C, GTK 3, gtk-layer-shell), compilé hors de l'image
identity/                   comptes d'entreprise : écran de connexion (patch de gtkgreet) et Himmelblau
config/
  package-lists/            paquets de la base
  hooks/normal/             finition de l'image (clés épinglées, rtk, menu de démarrage)
  includes.chroot/          fichiers copiés tels quels dans l'image
    usr/local/sbin/         installateur, provisionnement, mises à jour A/B, déverrouillage,
                            réglages gardés, identité d'entreprise
    usr/local/bin/          session, compositeur, écran de connexion, réglages, thème, widgets,
                            boîte développeur
    usr/share/milvagoos/    thème, palette, chaînes traduites, menu GRUB, marque,
                            liste des outils du mode développeur (devtools.sh)
    etc/                    pare-feu nftables, durcissement sysctl, PAM, polkit, politiques Chrome,
                            réglages gérés de Claude Code
docs/                       captures d'écran du README
```

## Fonctionnement en bref

1. **Démarrage du support** : le menu lance l'installateur graphique après 5 s
   (`milvagoos-installer`), le bureau à essayer sans installer (`milvagoos-live`), ou une console
   root pour l'installation avancée.
2. **Installation** (`milvagoos-install`) : disque en GPT (BIOS boot, EFI, système 16 Gio avec deux
   emplacements d'image, 36 Gio en mode développeur, puis données chiffrées, ou partition d'identité
   avec les comptes d'entreprise), puis `milvagoos-provision` installe Chrome, les assistants
   choisis et les outils du mode développeur depuis les dépôts des éditeurs.
3. **Session, compte local** (`milvagoos-session`) : Wayfire démarre depuis la console
   (`milvagoos-compositor`), `milvagoos-setup` affiche l'écran de connexion ; le mot de passe passe
   par le service `milvagoos-unlock`, seul point d'entrée root accessible à l'utilisateur, qui ouvre
   aussi la partition chiffrée.
4. **Session, compte d'entreprise** : greetd affiche l'écran de connexion (`milvagoos-greeter`) ;
   Himmelblau vérifie l'adresse, le mot de passe, le code ou le PIN auprès d'Entra ID, puis greetd
   ouvre la session. L'enregistrement de la machine et le cache de connexion sont rouverts à chaque
   démarrage depuis leur partition (`milvagoos-identity`).
5. **Mises à jour** (`milvagoos-update`, timer systemd) : l'image à jour est construite dans
   l'emplacement inactif et essayée au démarrage suivant ; si la session ne confirme pas, GRUB
   revient à l'emplacement connu comme sain.

## État et limites connues

**MilvagoOS est en bêta.** Ce n'est pas un produit de conformité : il ne certifie rien et ne
remplace pas les décisions d'une organisation sur les outils d'IA qu'elle autorise.

- **Les postes installés avec la beta 1 ou la beta 2 ne reçoivent aucune mise à jour du système** : un
  défaut réparé depuis, mais que la réparation ne peut pas atteindre à distance. Il faut les
  réinstaller avec la beta 3 ou une version suivante ; l'installation efface le disque.
- Testé en machine virtuelle uniquement : Wi-Fi, clés de sécurité, imprimantes et carte NVIDIA
  restent à valider sur du vrai matériel.
- Mode développeur : vérifié en machine virtuelle (QEMU/KVM) avec Podman, Docker et k3s. Pas
  essayé : le pilote NVIDIA sur une vraie carte, une mise à jour du système avec tous les outils
  installés (la taille de la partition système vient d'un calcul), le pare-feu avec k3s vu depuis
  une autre machine.
- Messageries : vérifiées en machine virtuelle jusqu'au code que chaque application fait scanner par
  un téléphone, et avec des notifications d'essai ; aucun vrai compte connecté, aucun message ni appel
  essayé. Sur un poste sans mémoire, il faut réassocier le téléphone à chaque démarrage. Pas encore de
  mode « Ne pas déranger » : une bulle peut s'afficher pendant un partage d'écran.
- L'empreinte de l'image scellée vit sur le même disque tant qu'il n'existe pas de chaîne de
  démarrage signée par une clé MilvagoOS.
- Comptes d'entreprise : l'enregistrement de la machine est scellé à la puce TPM, pas à l'état du
  démarrage (pas de PCR). Qui a la machine entière et y démarre un autre système peut utiliser
  l'enregistrement, pas les mots de passe. Pas encore compatible avec le mode développeur.
- Le plugin glass est compilé pour la version de Wayfire de Debian : reconstruire l'ISO quand Debian
  en change. `off` dans `/etc/milvagoos/glass` rend toutes les surfaces opaques.
- Les fichiers propres à MilvagoOS, rtk et Himmelblau ne changent qu'avec un nouveau support
  d'installation (pas encore de paquet apt signé).
- Mistral Vibe : le paquet est vérifié contre le SHA-512 du flux d'où il vient, ce qui détecte un
  téléchargement abîmé, pas une version falsifiée ; Vibe CLI, venu de PyPI, n'est vérifié que par TLS.
- Assistant rapide : un programme de la session ne peut pas emporter la clé API, mais il peut faire
  faire des requêtes sur le compte de la personne (et facturées).
- Les décisions volontairement reportées sont signalées dans le code par des commentaires
  `ponytail:`.

## Licence

Le code de MilvagoOS est sous [licence Apache 2.0](LICENSE), © 2026 Milvago AI, LLC.
Exceptions et composants tiers dans [NOTICE](NOTICE) : le patch glass est sous MIT
([`glass/LICENSE`](glass/LICENSE)), le patch de l'écran de connexion d'entreprise et Himmelblau
sous GPL-3.0, rtk sous Apache 2.0, la police Inter sous SIL OFL.

Les noms **Milvago** et **MilvagoOS** et leurs logos ne sont pas couverts par la licence : les
règles d'usage et la marche à suivre pour un dérivé sont dans [TRADEMARKS.fr.md](TRADEMARKS.fr.md).

L'ISO regroupe des paquets Debian qui gardent chacun leur licence. Le build produit aussi leurs
sources, `milvagoos-source.iso`, et celles des deux programmes GPL compilés ici plutôt que par
Debian : `gtkgreet-milvagoos-source.tar.xz` (paquet source gtkgreet de Debian, le patch et sa
recette) et `himmelblau-source.tar.xz` (la release épinglée, toutes les crates Rust dont elle est
construite, et sa recette). Publier les trois avec `milvagoos.iso` (obligation de la GPL).
