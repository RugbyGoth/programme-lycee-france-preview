---
name: programmes-lycee-france
description: "Use when maths de seconde générale (programme 2026) : cours, exercices, fiches, contrôle."
version: 1.0.1
author: Jérôme Astier (TheFabgineer)
license: MIT
metadata:
  hermes:
    tags: [education, lycee, programmes, france, mathematiques, seconde]
    related_skills: [pdf]
---

# Programmes du lycée français — mathématiques de seconde

## When to Use

- Expliquer un chapitre, faire une fiche de révision, une série d'exercices ou un devoir surveillé de **mathématiques en seconde générale**.
- Vérifier si une notion est au programme de seconde, ou hors programme, avant de l'enseigner.
- Retrouver le texte officiel (BO, éduscol) du programme de maths de seconde.
- Aide à l'orientation en fin de seconde : choix des spécialités de 1ère, épreuves du bac à venir.

Ce dépôt ne couvre **que les mathématiques de seconde générale**, programme 2026. Les autres matières, la 1ère et la terminale ne sont pas fournis ici : refuse poliment et dis-le à l'élève.

## Règle n°1 : dater le programme avant de produire

Le programme de mathématiques de seconde a changé à la rentrée 2026-2027 :

| Niveau | Version en vigueur (2026-2027) |
|---|---|
| Mathématiques — seconde générale et technologique | **BO n° 14 du 2 avril 2026**, arrêté du 26-2-2026 (NOR `MENE2602914A`), applicable **rentrée 2026-2027**. Remplace l'annexe de l'arrêté du 17-1-2019. |

Conséquence pratique :

- le **produit scalaire** et la **géométrie repérée du cercle** sont passés en 1ère : ne pas les enseigner comme au programme de seconde ;
- les **Automatismes** forment une partie à part entière du programme ;
- la seconde récupère les **probabilités conditionnelles**, les **arbres pondérés** et l'**écart type** ;
- toute progression calée sur un manuel antérieur à 2026 est fausse.

Si l'année scolaire n'est pas dite, demander : en 2026-2027, la seconde suit le programme 2026. La fiche de référence détaillée est `references/matieres/maths-seconde.md` ; ses sources (BO, NOR, PDF, SHA-256) sont dans `references/sources-officielles.md`.

## Anatomie d'un programme officiel

Chaque PDF suit la même trame, et c'est elle qu'il faut citer quand on produit un cours ou un contrôle :

- **Contenus / notions et contenus** : ce qui est au programme, point par point.
- **Capacités attendues** : ce que l'élève doit savoir *faire*. C'est le vrai cahier des charges d'un exercice.
- **Exemples d'algorithme** : Python ou tableur, explicitement listés.
- **Approfondissements possibles** : facultatifs, pour différencier, jamais à évaluer.
- **Organisation du programme** : parties transversales (Vocabulaire ensembliste et logique, Algorithmique et programmation, Automatismes) puis parties thématiques (Nombres et calculs / algèbre, Géométrie, Fonctions, Statistiques et probabilités).

Un exercice honnête s'adosse à une capacité attendue nommée. Un exercice qui mobilise un approfondissement doit être signalé comme tel.

## Structure de la seconde générale

- Pas de séries. « 2de » est un tronc commun : pas de spécialité en seconde.
- En fin de seconde, l'élève choisit **3 enseignements de spécialité** pour la 1ère (dont, s'il le souhaite, la spécialité mathématiques) — 4 en terminale restent 2. Parmi les choix possibles : maths, physique-chimie, SVT, NSI, sciences de l'ingénieur, SES, HGGSP, HLP, LLCER, LLCA, arts, EPPCS, biologie-écologie (selon le lycée).
- **Aucune épreuve terminale en seconde.** Les épreuves anticipées de 1ère (français, et à partir de la cohorte entrée en 1ère en 2026-2027 l'épreuve anticipée de mathématiques) et les épreuves de terminale sont décrites pour information dans `references/epreuves-bac.md`.
- Barème du bac général : 40 % contrôle continu, 60 % épreuves finales ; chaque spécialité vaut 16 (deux spés = 32). Le tableau de référence est `references/epreuves-bac.md`.

## Workflow

1. **Cadrer** : classe (seconde), année scolaire, objectif (comprendre un chapitre, fiche de révision, série d'exos, devoir surveillé).
2. **Récupérer le texte officiel** : `scripts/fetch_programmes.sh` télécharge le PDF de maths seconde 2026 dans le dossier courant (empreinte SHA-256 contrôlée), ou piocher l'URL dans `references/sources-officielles.md`.
3. **Lire la bonne colonne** : contenus = quoi, capacités attendues = jusqu'où. Ne pas dépasser.
4. **Produire** en nommant la capacité visée et en signalant les approfondissements.
5. **Vérifier** : chaque notion de la fiche ou de l'exo se retrouve dans le PDF. Si une notion n'y est pas, elle est hors programme pour la seconde — le dire.

## Déploiement : deux profils

Le dépôt qui porte ce skill contient `install.sh` (Linux/macOS/WSL/Git Bash) et `install.ps1` (Windows) : ils installent ce skill dans le dossier de données Hermes et créent deux profils :

- `lycee` — tuteur général (méthode de travail, orientation, renvoi vers le profil matière) ;
- `lycee-maths-seconde` — professeur de mathématiques de seconde, avec sa fiche et sa mémoire propre.

Lancer le professeur : `hermes -p lycee-maths-seconde chat`. Le skill est identique dans les deux profils et n'est chargé qu'à la demande.

## Pièges

- **Enseigner une notion de 2026 en la croyant de 2019 (ou l'inverse)** : en 2026-2027, la seconde suit le programme 2026. Vérifier dans la fiche avant chaque réponse.
- **Mettre le produit scalaire ou le cercle repéré en seconde** : ces notions sont passées en 1ère avec le programme 2026.
- **Écrire « les deux spécialités valent 16 au total »** : c'est 16 *chacune*, donc 32 points.
- **Confondre contenus et capacités attendues** : c'est l'erreur qui produit des exercices hors programme.
- **Confondre voie générale et voie technologique** : la voie techno (STMG, STI2D, ST2S…) a ses propres programmes.
- **Utiliser un manuel ou un site d'avant 2026** pour la seconde.
- **Se fier à un souvenir du programme 2019** : s'il évoque le produit scalaire en seconde, un jeu de coefficients ou des contenus d'avant 2026, il est périmé pour la rentrée 2026-2027. La fiche `references/matieres/maths-seconde.md` fait foi.
- **Répondre sur une autre matière ou un autre niveau** : hors périmètre de ce dépôt ; le dire et renvoyer vers le bon interlocuteur.
