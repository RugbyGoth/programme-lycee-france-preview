# Sources officielles — mathématiques de seconde (lycée)

Règle : **le PDF officiel fait foi**, jamais un manuel ou un site de cours. Ces URL sont stables (education.gouv.fr / eduscol).

## Pages d'index (à consulter en premier : elles datent les versions en vigueur)

| Discipline | Page éduscol |
|---|---|
| Maths voie GT | https://eduscol.education.gouv.fr/5817/programmes-et-ressources-en-mathematiques-voie-gt |
| Baccalauréat général | https://eduscol.education.gouv.fr/4551/baccalaureat-general |

## PDF des programmes

### Maths 2de — version 2026 (rentrée 2026-2027)
https://www.education.gouv.fr/sites/default/files/document/Annexe%20%E2%80%93%20Programme%20d%26%23039%3Benseignement%20de%20math%C3%A9matiques%20de%20la%20classe%20de%20seconde%20g%C3%A9n%C3%A9rale%20et%20technologique-515402.pdf

Acte réglementaire : arrêté du 26-2-2026 (NOR **MENE2602914A**), BO n° 14 du 2 avril 2026,
https://www.education.gouv.fr/bo/2026/Hebdo14/MENE2602914A — applicable à la rentrée 2026-2027.
Cet arrêté remplace l'annexe de l'arrêté du 17-1-2019 : le programme de seconde de 2019 n'est plus en vigueur.

Empreinte du PDF, vérifiée le 13/12/2026 après téléchargement : SHA-256
`05c5403d45bfc3631fa13b5c334822de09bcd68d850d0611044045cddba270de` (334 862 octets).
`scripts/fetch_programmes.sh` compare cette empreinte et refuse le fichier si elle diffère.

## Comment vérifier qu'une version est encore en vigueur

1. Ouvrir la page éduscol de la discipline → section « Programmes en vigueur » : elle liste les PDF avec le BO de référence et la date de mise à jour de la page.
2. Croiser avec le BO de l'année : un arrêté précise toujours sa date d'entrée en application (souvent « à la rentrée scolaire suivante »).
3. Si un nouveau BO remplace l'annexe, l'ancien PDF reste en ligne : **c'est la date d'application qui tranche**, pas la disponibilité du PDF.

### Repères 2026

- 2 avril 2026, BO n° 14 : nouveaux programmes de **mathématiques** (2de, 1ère spé, maths intégrées à l'ES, techno) applicables à la **rentrée 2026-2027**. La seconde suit donc le programme 2026 en 2026-2027.

## Épreuves du baccalauréat (pour information : la seconde n'a pas d'épreuve terminale)

- Tableau officiel des coefficients, natures et durées : https://eduscol.education.gouv.fr/5706/les-epreuves-terminales-du-baccalaureat-general
- Épreuve anticipée de mathématiques : https://eduscol.education.gouv.fr/5688/epreuve-anticipee-de-mathematiques-aux-baccalaureats-general-et-technologique
- Note de service du 11 septembre 2026 (NOR MENE2622640N), BO spécial n° 4 du 17 septembre 2026 : https://www.education.gouv.fr/bo/2026/Special4/MENE2622640N
- Base réglementaire de l'épreuve anticipée de maths : décret n° 2025-513 et arrêté du 10 juin 2025 (JO du 12 juin 2025).
- Contrôle continu (40 %) : https://eduscol.education.gouv.fr/5676/le-controle-continu-des-candidats-scolaires-au-baccalaureat-general-ou-technologique

Le tableau de référence interne est `references/epreuves-bac.md` : chaque spécialité vaut **16** (deux spés = 32), le grand oral 8, l'anticipée de maths 2.
