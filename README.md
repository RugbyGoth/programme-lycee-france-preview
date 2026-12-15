# programme-lycee-france-seconde — un professeur Hermes de maths pour la seconde

Kit pour faire tourner un agent Hermes comme **professeur particulier de mathématiques en seconde générale** : le skill `programmes-lycee-france` (fiche du programme officiel de maths de seconde, version 2026) et deux profils Hermes — le tuteur `lycee` et le professeur `lycee-maths-seconde`.

Extrait du dépôt [RugbyGoth/programme-lycee-france](https://github.com/RugbyGoth/programme-lycee-france) (licence MIT, © 2026 Jérôme Astier), réduit au seul périmètre **mathématiques de seconde** : une seule fiche de matière, deux profils.

## Ce que ça donne

```bash
hermes -p lycee-maths-seconde chat -q "explique les vecteurs, avec un exemple puis un exercice"
hermes -p lycee chat -q "quelles spécialités choisir en 1ère quand on aime les maths ?"
```

Dans Hermes Desktop, choisir le profil `lycee-maths-seconde` (ou le tuteur `lycee`).

## Le point qui compte : le programme 2026

Le programme de mathématiques de seconde change à la rentrée 2026-2027 (arrêté du 26-2-2026, BO n° 14 du 2 avril 2026, NOR `MENE2602914A`) et **remplace** celui de 2019 :

- le produit scalaire et la géométrie repérée du cercle passent en 1ère ;
- les « Automatismes » deviennent une partie à part entière ;
- la seconde récupère les probabilités conditionnelles, les arbres pondérés et l'écart type.

Toute progression calée sur un manuel antérieur à 2026 est donc fausse. La fiche `skill/references/matieres/maths-seconde.md` détaille le texte en vigueur et cite ses sources.

## Ce qu'il y a dedans

```
install.sh, install.ps1        installeurs (bash et PowerShell, mêmes options)
subjects.txt                   les 2 profils installables
skill/SKILL.md                 le skill « programmes-lycee-france »
skill/references/matieres/maths-seconde.md   fiche du programme de maths 2de (2026)
skill/references/epreuves-bac.md             repères sur les épreuves du bac général
skill/references/sources-officielles.md      PDF officiels, BO, SHA-256
skill/scripts/fetch_programmes.sh            télécharge le PDF de maths 2de 2026
tests/run.sh                   contrôles d'invariants du dépôt
```

## Les profils

Convention de nommage héritée du dépôt d'origine : `lycee-<matière>-<classe>`. Ici une seule matière et une seule classe, `lycee-maths-seconde`, plus le tuteur sans classe `lycee`.

| Profil | Matière | Classe | Fiche | Statut |
|---|---|---|---|---|
| `lycee` | Professeur particulier | — | — | vérifié |
| `lycee-maths-seconde` | Mathématiques | seconde | `maths-seconde.md` | vérifié |

La fiche de référence est sourcée (BO, NOR, SHA-256 du PDF). Aucun autre profil, aucune autre classe n'est fourni par ce dépôt.

## Prérequis

- **Hermes Agent** en ligne de commande (`hermes` dans le `PATH`) pour `install.sh` / `install.ps1` : https://hermes-agent.nousresearch.com/docs
- `bash` (Linux, macOS, WSL, Git Bash sous Windows) ou PowerShell 5.1+ sous Windows
- une clé API pour le modèle, configurée dans Hermes

## Installation

```bash
git clone https://github.com/RugbyGoth/<nom-du-depot>.git
cd <nom-du-depot>
./install.sh
```

Remplacer `<nom-du-depot>` par le nom du dépôt publié. Sans option et sans terminal interactif, seul le tuteur `lycee` est installé. Le menu demande les années (ici : `seconde`) puis les matières (ici : `maths`), et récapitule avant de créer quoi que ce soit.

Options utiles :

- `./install.sh --subjects maths:seconde` — installe `lycee-maths-seconde` et le tuteur ;
- `./install.sh --all` — installe les deux profils vérifiés ;
- `./install.sh --skill-only` — copie seulement le skill, aucun profil ;
- `./install.sh --dry-run` — affiche ce qui serait fait, sans rien écrire ;
- `./install.sh --prune-skills` — ne garde que le skill du kit dans les profils créés/rafraîchis ;
- `./install.sh --annee 2026-2027` — année scolaire écrite dans les profils (défaut : 2026-2027).

Sous Windows, mêmes options en PowerShell :

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1
powershell -ExecutionPolicy Bypass -File .\install.ps1 -Subjects maths:seconde
powershell -ExecutionPolicy Bypass -File .\install.ps1 -All -DryRun
powershell -ExecutionPolicy Bypass -File .\install.ps1 -Annee 2026-2027
```

L'installeur est idempotent : relancé, il rafraîchit le skill dans les profils existants sans toucher à leur `SOUL.md` ni à leur mémoire.

Options héritées de l'installeur d'origine qui ne concernent pas ce dépôt réduit : `--years terminale` et `--programme-tle` (aucun profil de terminale ici : la sélection est vide ou sans effet), `--preset scientifique` (le fichier `subjects-scientifique.txt` n'existe pas : le script s'arrête proprement en code 2). L'option `--years` reste utile sous sa forme `--years seconde --subjects maths`.

## Installation à la main (sans installeur)

1. Copier `skill/` vers `<dossier de données Hermes>/skills/programmes-lycee-france` (sous Windows `%USERPROFILE%\.hermes`, sous macOS/Linux `~/.hermes` ou `~/.config/hermes`).
2. Créer les profils avec le CLI : `hermes profile create lycee --clone --no-alias --description "Professeur particulier"` puis `hermes profile create lycee-maths-seconde --clone --no-alias --description "Mathématiques"`.
3. Ajouter dans leur `SOUL.md` l'identité correspondante (tuteur général pour `lycee`, professeur de maths de seconde pour `lycee-maths-seconde`, année scolaire 2026-2027) et, dans leur `memories/MEMORY.md`, la ligne `MATIÈRE : Mathématiques — fiche references/matieres/maths-seconde.md du skill programmes-lycee-france.`
4. Chaque profil a sa propre mémoire Hermes ; si un profil réclame une clé de modèle, la configurer dans son `.env` (copiée depuis le profil principal).

## Récupérer les PDF officiels

```bash
./skill/scripts/fetch_programmes.sh
```

Le script télécharge le PDF du programme de maths de seconde 2026, vérifie son en-tête `%PDF` et son empreinte SHA-256 (`05c5403d…a270de`), et supprime le fichier si l'empreinte diffère — signe qu'un texte officiel a changé. Une panne réseau est signalée sans faire échouer le script. Les PDF ne sont pas stockés dans le dépôt (ils restent la propriété de l'État).

## Vérifier le dépôt

```bash
bash tests/run.sh
```

Contrôles hors réseau : syntaxe de `install.sh`, cohérence `subjects.txt` ↔ fiches ↔ README, parité des options `install.sh` / `install.ps1`, fins de ligne (`.gitattributes`), sélection des profils en `--dry-run`, idempotence de l'installation, intégrité du téléchargement.

## Mise à jour et désinstallation

- Mise à jour : `git pull` puis `./install.sh` (les profils existants reçoivent le skill rafraîchi, leur mémoire est conservée).
- Désinstallation : supprimer les profils `lycee-maths-seconde` et `lycee` (et le dossier du skill) avec les outils Hermes, puis ce dossier.

## Limites connues

- Une seule matière, une seule classe : maths de seconde générale. Pas de 1ère, pas de terminale, pas de voie technologique.
- La fiche suit le programme 2026 ; pour l'année 2025-2026, le programme de 2019 s'appliquait encore et ce dépôt n'en fournit pas la fiche.
- Les épreuves du baccalauréat sont documentées pour situer l'élève, pas pour préparer une épreuve de terminale.

## Licence

MIT — voir `LICENSE`. Contenu repris de `RugbyGoth/programme-lycee-france`, © 2026 Jérôme Astier (TheFabgineer).
