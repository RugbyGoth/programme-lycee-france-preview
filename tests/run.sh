#!/usr/bin/env bash
# Contrôles d'invariants du dépôt programme-lycee-france-seconde (maths seconde).
# Sans réseau, sans écrire dans un profil Hermes : lecture seule + `bash -n`.
#
#   bash tests/run.sh        (depuis n'importe quel dossier)
#
# Une ligne OK/KO par contrôle ; code de sortie 1 dès qu'un contrôle échoue.
set -uo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_DIR" || exit 1

EXPECTED_PROFILES=2
EXPECTED_VERIFIED=2
KO=0
TMP="${TMPDIR:-/tmp}"
ok() { printf 'OK   %s\n' "$*"; }
ko() { printf 'KO   %s\n' "$*"; KO=$((KO + 1)); }
verdict() { if [ "$1" = 0 ]; then ok "$2"; else ko "$2"; fi; }

echo "== dépôt : $REPO_DIR"

# ---------------------------------------------------------------- a. syntaxe
echo "-- a. syntaxe bash"
err="$(mktemp "$TMP/tests-run.XXXXXX")" || exit 1
bash -n install.sh 2>"$err"
rc=$?
[ $rc -eq 0 ] || sed 's/^/     /' "$err"
rm -f "$err"
verdict $rc "install.sh : bash -n"

bash -n skill/scripts/fetch_programmes.sh
verdict $? "skill/scripts/fetch_programmes.sh : bash -n"

# ------------------------------------------------------- b. cohérence listes
echo "-- b. listes, fiches, README"

rows="$(grep -v '^[[:space:]]*#' subjects.txt | grep -v '^[[:space:]]*$')"
nb="$(printf '%s\n' "$rows" | wc -l | tr -d ' ')"
[ "$nb" = "$EXPECTED_PROFILES" ]
verdict $? "subjects.txt : $nb profil(s) attendu(s) $EXPECTED_PROFILES"

missing_readme=""
missing_fiche=""
nb_fiches=0
while IFS=$'\t' read -r slug label fiche rest; do
  : "$label" "$rest"
  slug="${slug%$'\r'}"; fiche="${fiche%$'\r'}"
  [ -n "$slug" ] || continue
  grep -qF "\`$slug\`" README.md || missing_readme="$missing_readme $slug"
  if [ -n "$fiche" ] && [ "$fiche" != "—" ]; then
    nb_fiches=$((nb_fiches + 1))
    [ -f "skill/references/matieres/$fiche" ] || missing_fiche="$missing_fiche $fiche"
  fi
done <<< "$rows"

if [ -n "$missing_readme" ]; then
  ko "slug(s) sans ligne dans README.md :$missing_readme"
else
  ok "README.md : chaque slug de subjects.txt a sa ligne"
fi
nreadme="$(grep -c '^| `lycee' README.md)"
[ "$nreadme" = "$EXPECTED_PROFILES" ]
verdict $? "README.md : $EXPECTED_PROFILES lignes de profils dans le tableau ($nreadme)"

if [ -n "$missing_fiche" ]; then
  ko "fiche(s) référencée(s) mais absente(s) :$missing_fiche"
else
  ok "skill/references/matieres : chaque fiche référencée existe ($nb_fiches)"
fi

# périmètre : deux slugs attendus, aucun profil non vérifié
slugs="$(awk -F'\t' '!/^[[:space:]]*#/ && NF >= 5 {print $1}' subjects.txt | tr -d '\r' | sort | tr '\n' ' ')"
[ "$slugs" = "lycee lycee-maths-seconde " ]
verdict $? "subjects.txt : exactement lycee et lycee-maths-seconde ($slugs)"
nb_nv="$(awk -F'\t' '!/^[[:space:]]*#/ && NF >= 5 && $5 == "non-verifie" {print $1}' subjects.txt | wc -l | tr -d ' ')"
[ "$nb_nv" = 0 ]
verdict $? "subjects.txt : aucun profil non vérifié ($nb_nv)"
grep -qF 'PROGRAMME NON VÉRIFIÉ' skill/references/matieres/maths-seconde.md
[ $? -ne 0 ]
verdict $? "maths-seconde.md : pas de bandeau « PROGRAMME NON VÉRIFIÉ »"

# exactement une fiche, aucune orpheline
nfiches="$(ls skill/references/matieres/*.md 2>/dev/null | wc -l | tr -d ' ')"
[ "$nfiches" = 1 ]
verdict $? "skill/references/matieres : une seule fiche ($nfiches)"
referenced="$(awk -F'\t' '!/^[[:space:]]*#/ && NF >= 3 {print $3}' subjects.txt | tr -d '\r' | sort -u)"
orphans=""
for f in skill/references/matieres/*.md; do
  [ -f "$f" ] || continue
  base="$(basename "$f")"
  printf '%s\n' "$referenced" | grep -qxF "$base" || orphans="$orphans $base"
done
if [ -n "$orphans" ]; then
  ko "fiche(s) jamais référencée(s) :$orphans"
else
  ok "skill/references/matieres : aucune fiche orpheline"
fi

# schéma : 5 colonnes, statut contrôlé
bad_cols="$(awk -F'\t' '!/^[[:space:]]*#/ && NF && NF != 5 {print FILENAME":"NR" ("NF" colonnes)"}' subjects.txt)"
if [ -n "$bad_cols" ]; then
  ko "subjects.txt hors schéma à 5 colonnes : $(printf '%s' "$bad_cols" | tr '\n' ' ')"
else
  ok "subjects.txt : 5 colonnes par ligne (statut inclus)"
fi
bad_statut="$(awk -F'\t' '!/^[[:space:]]*#/ && NF==5 && $5 != "verifie" && $5 != "non-verifie" {print $1}' subjects.txt)"
if [ -n "$bad_statut" ]; then
  ko "statut inconnu (attendu verifie|non-verifie) : $bad_statut"
else
  ok "subjects.txt : statut ∈ {verifie, non-verifie}"
fi

# convention de nommage : lycee-<matière>-<classe>, le tuteur excepté
bad_slug=""
while IFS=$'\t' read -r slug _rest; do
  slug="${slug%$'\r'}"
  case "$slug" in
    ''|'#'*|lycee) continue ;;
    *-seconde|*-1ere|*-terminale) ;;
    *) bad_slug="$bad_slug $slug" ;;
  esac
done < subjects.txt
if [ -n "$bad_slug" ]; then
  ko "slug(s) hors convention lycee-<matière>-<classe> :$bad_slug"
else
  ok "subjects.txt : tous les slugs suivent lycee-<matière>-<classe>"
fi

# ------------------------------- b2. documentation : périmètre maths seconde seule
echo "-- b2. documentation : périmètre maths seconde"
if grep -Eq 'arts\.md|svt\.md|nsi\.md|physique-chimie\.md' skill/SKILL.md README.md tests/run.sh; then
  ko "documentation : mention d'une fiche d'une autre matière"
else
  ok "documentation : aucune mention de fiche d'une autre matière"
fi
grep -qF 'maths de seconde' skill/SKILL.md
verdict $? "SKILL.md : décrit les mathématiques de seconde"
grep -qF 'MENE2602914A' skill/SKILL.md
verdict $? "SKILL.md : NOR MENE2602914A cité"
missing_ref=""
while read -r ref; do
  [ -n "$ref" ] || continue
  [ -f "skill/$ref" ] || missing_ref="$missing_ref $ref"
done < <(grep -rhoE 'references/[A-Za-z0-9_./-]+\.md' skill/SKILL.md README.md skill/references/*.md | sort -u)
if [ -n "$missing_ref" ]; then
  ko "référence(s) vers un fichier absent :$missing_ref"
else
  ok "documentation : toutes les références references/*.md existent"
fi

# --------------------------------------------- c. parité des options bash/ps1
echo "-- c. parité install.sh / install.ps1"
for pair in "--dry-run:-DryRun" "--skill-only:-SkillOnly" "--prune-skills:-PruneSkills" "--preset:-Preset" "--all:-All" "--subjects:-Subjects" "--programme-tle:-ProgrammeTle" "--years:-Years" "--annee:-Annee"; do
  b="${pair%%:*}"; p="${pair##*:}"
  if grep -qF -- "$b" install.sh && { grep -qF -- "$p" install.ps1 || grep -qF -- "\$${p#-}" install.ps1; }; then
    ok "option $b ↔ $p"
  else
    ko "option $b ↔ $p : absente d'un des deux installeurs"
  fi
done
grep -qE '^[[:space:]]*\[switch\]\$PruneSkills' install.ps1
verdict $? 'install.ps1 : [switch]$PruneSkills déclaré dans param()'
grep -qE '^[[:space:]]*--prune-skills\)' install.sh
verdict $? "install.sh : --prune-skills reconnu par le parseur d'arguments"
for pair in "All:-All" "Subjects:-Subjects" "Years:-Years" "Annee:-Annee"; do
  b="${pair%%:*}"; p="${pair##*:}"
  grep -qE "^[[:space:]]*\\[(switch|string)\\]\\\$${p#-}" install.ps1
  verdict $? "install.ps1 : $p déclaré dans param()"
done
grep -qE '^[[:space:]]*--all\)' install.sh
verdict $? "install.sh : --all reconnu par le parseur d'arguments"
grep -qE '^[[:space:]]*--subjects\)' install.sh
verdict $? "install.sh : --subjects reconnu par le parseur d'arguments"
grep -qF 'LYCEE_SELECT_INPUT' install.sh
verdict $? "install.sh : LYCEE_SELECT_INPUT lu par le menu"
grep -qF 'LYCEE_SELECT_INPUT' install.ps1
verdict $? "install.ps1 : LYCEE_SELECT_INPUT lu par le menu"

# --------------------------------------------------------------- d. fins de ligne
echo "-- d. fins de ligne (.gitattributes)"
if ! git rev-parse --git-dir >/dev/null 2>&1; then
  ko "git ls-files indisponible : pas un dépôt git"
else
  w="$(git ls-files --eol -- install.ps1 | awk '{print $2}')"
  [ "$w" = "w/crlf" ]; verdict $? "install.ps1 : working tree en CRLF ($w)"

  bad=""
  while read -r iw path; do
    [ -n "${path:-}" ] || continue
    [ "$iw" = "w/lf" ] || bad="$bad $path($iw)"
  done < <(git ls-files --eol -- '*.sh' '*.txt' | awk '{print $2, $NF}')
  if [ -n "$bad" ]; then
    ko "fichier(s) .sh/.txt pas en LF :$bad"
  else
    ok "*.sh et *.txt : working tree en LF"
  fi
fi

# ------------------------------------- e. épreuves anticipées : cohorte et source
echo "-- e. épreuves anticipées : cohorte et source"
if grep -rqi 'depuis la session 2027' skill/SKILL.md skill/references/epreuves-bac.md README.md; then
  ko "« depuis la session 2027 » réintroduit : datation à dire par cohorte (session 2028)"
else
  ok "épreuves anticipées : aucune datation « depuis la session 2027 »"
fi
grep -q 'session 2028' skill/references/epreuves-bac.md
verdict $? "epreuves-bac.md : cohorte rattachée à la session 2028"
grep -q 'MENE2622640N' skill/references/epreuves-bac.md
verdict $? "epreuves-bac.md : note MENE2622640N citée"

# ------------------------------------------- f. sélection, installation, idempotence
echo "-- f. sélection, installation, idempotence"
DRY_TMP="$(mktemp -d "$TMP/dry.XXXXXX")"
mkdir -p "$DRY_TMP/profiles"

out="$(HERMES_HOME="$DRY_TMP" bash install.sh --dry-run --subjects maths:seconde </dev/null 2>&1)"
printf '%s\n' "$out" | sed -n 's/^Sélection : //p' | grep -qxF 'lycee lycee-maths-seconde'
verdict $? "--subjects maths:seconde : sélection lycee + lycee-maths-seconde"
out="$(HERMES_HOME="$DRY_TMP" bash install.sh --dry-run --years seconde --subjects maths </dev/null 2>&1)"
printf '%s\n' "$out" | sed -n 's/^Sélection : //p' | grep -qxF 'lycee lycee-maths-seconde'
verdict $? "--years seconde --subjects maths : même sélection"
out="$(HERMES_HOME="$DRY_TMP" bash install.sh --dry-run --all </dev/null 2>&1)"
n="$(printf '%s\n' "$out" | sed -n 's/^Sélection : //p' | wc -w | tr -d ' ')"
[ "$n" = "$EXPECTED_VERIFIED" ]
verdict $? "--all : les $EXPECTED_VERIFIED profils vérifiés sont sélectionnés ($n)"
out="$(HERMES_HOME="$DRY_TMP" bash install.sh --dry-run </dev/null 2>&1)"
printf '%s\n' "$out" | grep -qF 'Sélection : lycee'
printf '%s\n' "$out" | sed -n 's/^Sélection : //p' | grep -qxF 'lycee'
verdict $? "sans terminal ni option : tuteur seul"
bash install.sh --dry-run --subjects inconnu </dev/null >/dev/null 2>&1
[ $? = 2 ]
verdict $? "--subjects inconnu : erreur code 2"
bash install.sh --dry-run --subjects maths </dev/null >/dev/null 2>&1
[ $? = 2 ]
verdict $? "--subjects maths sans --years (1ère absente du dépôt) : erreur code 2"

bash install.sh --dry-run --annee 2024-2025 --years seconde --subjects maths </dev/null >/dev/null 2>&1
[ $? = 0 ]
verdict $? "--annee 2024-2025 : acceptée"
bash install.sh --dry-run --annee 2026 --years seconde --subjects maths </dev/null >/dev/null 2>&1
[ $? = 2 ]
verdict $? "--annee mal formée : erreur code 2"

if command -v hermes >/dev/null 2>&1; then
  printf '1\nmaths\no\n' > "$TMP/selection-seconde.txt"
  out="$(LYCEE_SELECT_INPUT="$TMP/selection-seconde.txt" HERMES_HOME="$DRY_TMP" bash install.sh --dry-run 2>&1)"
  printf '%s\n' "$out" | grep -qF 'Profils à installer : lycee lycee-maths-seconde'
  verdict $? "menu (LYCEE_SELECT_INPUT) : seconde + maths → lycee lycee-maths-seconde"
  rm -f "$TMP/selection-seconde.txt"

  printf '\n\no\n' > "$TMP/selection-tuteur.txt"
  out="$(LYCEE_SELECT_INPUT="$TMP/selection-tuteur.txt" HERMES_HOME="$DRY_TMP" bash install.sh --dry-run 2>&1)"
  printf '%s\n' "$out" | grep -qF 'Profils à installer : lycee'
  verdict $? "menu : Entrée seule aux années → tuteur seul"
  rm -f "$TMP/selection-tuteur.txt"
else
  ok "menu : tests sautés (CLI hermes absent du PATH)"
fi
rm -rf "$DRY_TMP"

# installation réelle avec un hermes simulé : aucun profil réel n'est touché
STUBH="$(mktemp -d "$TMP/stubh.XXXXXX")"
cat > "$STUBH/hermes" <<'EOSTUBH'
#!/usr/bin/env bash
# stub : « profile create <nom> » crée le répertoire attendu par l'installeur
# et clone les skills du répertoire de données, comme le vrai `hermes profile create --clone`.
if [ "$1" = profile ] && [ "$2" = create ]; then
  d="${HERMES_HOME:-$HOME/.hermes}"
  p="$d/profiles/$3"
  mkdir -p "$p"
  [ -d "$d/skills" ] && cp -R "$d/skills" "$p/skills"
fi
exit 0
EOSTUBH
chmod +x "$STUBH/hermes"

INST_TMP="$(mktemp -d "$TMP/inst.XXXXXX")"
mkdir -p "$INST_TMP/profiles"
out="$(PATH="$STUBH:$PATH" HERMES_HOME="$INST_TMP" bash install.sh --subjects maths:seconde --annee 2024-2025 2>&1)"
[ -d "$INST_TMP/profiles/lycee-maths-seconde" ] && [ -d "$INST_TMP/profiles/lycee" ]
verdict $? "installation : lycee-maths-seconde et lycee créés (hermes simulé)"
printf '%s\n' "$out" | grep -qF 'hermes -p lycee-maths-seconde chat'
verdict $? "installation : le message final propose le profil lycee-maths-seconde"
printf '%s\n' "$out" | grep -qE 'lycee-maths-1ere|lycee-maths-terminale'
[ $? -ne 0 ]
verdict $? "installation : le message final ne propose aucun profil absent"
M="$INST_TMP/profiles/lycee-maths-seconde/memories/MEMORY.md"
grep -qF 'MATIÈRE : Mathématiques' "$M" && grep -qF 'maths-seconde.md' "$M" && grep -qF 'année scolaire 2024-2025' "$M"
verdict $? "mémoire élève : matière, fiche et année scolaire 2024-2025"
grep -qF 'année scolaire 2024-2025' "$INST_TMP/profiles/lycee-maths-seconde/SOUL.md"
verdict $? "SOUL élève : même année scolaire que la mémoire"
grep -qF 'classes installées : seconde' "$INST_TMP/profiles/lycee/memories/MEMORY.md"
verdict $? "mémoire tuteur : classes installées = seconde"
[ -f "$INST_TMP/profiles/lycee-maths-seconde/skills/programmes-lycee-france/references/matieres/maths-seconde.md" ]
verdict $? "skill copié dans le profil (fiche maths-seconde.md présente)"
badfiles="$(ls "$INST_TMP/profiles/lycee-maths-seconde/skills/programmes-lycee-france/references/matieres")"
[ "$badfiles" = "maths-seconde.md" ]
verdict $? "skill du profil : une seule fiche de matière"

S1="$(sha256sum "$INST_TMP/profiles/lycee-maths-seconde/SOUL.md" | cut -d' ' -f1)"
M1="$(sha256sum "$INST_TMP/profiles/lycee-maths-seconde/memories/MEMORY.md" | cut -d' ' -f1)"
out="$(PATH="$STUBH:$PATH" HERMES_HOME="$INST_TMP" bash install.sh --subjects maths:seconde --annee 2024-2025 2>&1)"
[ $? = 0 ]
verdict $? "seconde exécution : code 0"
printf '%s\n' "$out" | grep -qF '= lycee-maths-seconde (déjà présent'
verdict $? "idempotence : lycee-maths-seconde déjà présent"
printf '%s\n' "$out" | grep -qF '= lycee (déjà présent'
verdict $? "idempotence : tuteur déjà présent"
S2="$(sha256sum "$INST_TMP/profiles/lycee-maths-seconde/SOUL.md" | cut -d' ' -f1)"
M2="$(sha256sum "$INST_TMP/profiles/lycee-maths-seconde/memories/MEMORY.md" | cut -d' ' -f1)"
[ "$S1" = "$S2" ] && [ "$M1" = "$M2" ]
verdict $? "idempotence : SOUL et mémoire inchangés"
rm -rf "$INST_TMP" "$STUBH"

# Parité PowerShell : mêmes options, même comportement (toujours en -DryRun).
if command -v powershell >/dev/null 2>&1; then
  DRY_PS_TMP="$(mktemp -d "$TMP/dryps.XXXXXX")"
  mkdir -p "$DRY_PS_TMP/profiles"
  ps_home="$(cygpath -m "$DRY_PS_TMP" 2>/dev/null || printf '%s' "$DRY_PS_TMP")"
  ps1() { HERMES_HOME="$ps_home" powershell -NoProfile -ExecutionPolicy Bypass -File ./install.ps1 "$@" </dev/null 2>&1; }

  out="$(ps1 -DryRun -Subjects maths:seconde | tr -d '\000')"
  printf '%s\n' "$out" | sed -n 's/^Selection : //p' | tr -d '\r' | grep -qxF 'lycee lycee-maths-seconde'
  verdict $? "-Subjects maths:seconde : sélection lycee + lycee-maths-seconde"
  out="$(ps1 -DryRun -Years seconde -Subjects maths | tr -d '\000')"
  printf '%s\n' "$out" | sed -n 's/^Selection : //p' | tr -d '\r' | grep -qxF 'lycee lycee-maths-seconde'
  verdict $? "-Years seconde -Subjects maths : même sélection"
  out="$(ps1 -DryRun -All | tr -d '\000')"
  n="$(printf '%s\n' "$out" | sed -n 's/^Selection : //p' | tr -d '\r' | wc -w | tr -d ' ')"
  [ "$n" = "$EXPECTED_VERIFIED" ]
  verdict $? "-All : les $EXPECTED_VERIFIED profils vérifiés sont sélectionnés ($n)"
  out="$(ps1 -DryRun | tr -d '\000')"
  printf '%s\n' "$out" | sed -n 's/^Selection : //p' | tr -d '\r' | grep -qxF 'lycee'
  verdict $? "-DryRun sans option : tuteur seul"

  ps1 -DryRun -Subjects inconnu >/dev/null 2>&1
  [ $? = 2 ]
  verdict $? "-Subjects inconnu (PowerShell) : erreur code 2"
  ps1 -DryRun -Years 4 >/dev/null 2>&1
  [ $? = 2 ]
  verdict $? "-Years 4 (PowerShell) : erreur code 2"
  ps1 -DryRun -Annee 2024-2025 -Years seconde -Subjects maths >/dev/null 2>&1
  [ $? = 0 ]
  verdict $? "-Annee 2024-2025 (PowerShell) : acceptée"
  ps1 -DryRun -Annee 2026 >/dev/null 2>&1
  [ $? = 2 ]
  verdict $? "-Annee mal formée (PowerShell) : erreur code 2"

  winTmp="$(cygpath -w "$TMP" 2>/dev/null || printf '%s' "$TMP")"
  printf '1\nmaths\no\n' > "$TMP/ps-seconde.txt"
  out="$(HERMES_HOME="$ps_home" LYCEE_SELECT_INPUT="$winTmp\\ps-seconde.txt" powershell -NoProfile -ExecutionPolicy Bypass -File ./install.ps1 -DryRun 2>&1 | tr -d '\000')"
  printf '%s\n' "$out" | grep -qF 'Profils a installer : lycee lycee-maths-seconde'
  verdict $? "menu PowerShell : seconde + maths → lycee lycee-maths-seconde"
  rm -f "$TMP/ps-seconde.txt"

  out="$(ps1 -DryRun -Preset scientifique | tr -d '\000')"
  printf '%s\n' "$out" | grep -qF 'preset introuvable'
  verdict $? "-Preset scientifique : fichier absent, arrêt propre (preset introuvable)"
  rm -rf "$DRY_PS_TMP"
else
  ok "sélection PowerShell : tests sautés (powershell absent du PATH)"
fi

# ------------------------- g. defaults année scolaire et programme (inchangés)
echo "-- g. année scolaire et programme (défauts des installeurs)"
grep -qxF 'ANNEE_SCOLAIRE="2026-2027"' install.sh
verdict $? "install.sh : année scolaire par défaut = 2026-2027"
grep -qF "[string]\$Annee = '2026-2027'" install.ps1
verdict $? "install.ps1 : année scolaire par défaut = 2026-2027"
frozen="$(grep -n '2026-2027' install.sh install.ps1 | grep -v ':[0-9]*: *#' \
  | grep -vF 'ANNEE_SCOLAIRE="2026-2027"' | grep -vF "[string]\$Annee = '2026-2027'")"
[ -z "$frozen" ]
verdict $? "les installeurs n'écrivent plus une année scolaire figée"
[ -z "$frozen" ] || printf '%s\n' "$frozen"

# ------------------------------------------------- h. maths seconde : source et fiche
echo "-- h. maths seconde : fiche, sources, téléchargement"
grep -qF 'MENE2602914A' skill/references/matieres/maths-seconde.md
verdict $? "maths-seconde.md : NOR MENE2602914A cité"
grep -qF '515402.pdf' skill/references/matieres/maths-seconde.md
verdict $? "maths-seconde.md : PDF officiel de la 2de cité"
grep -qF 'MENE2602914A' skill/references/sources-officielles.md
verdict $? "sources-officielles.md : NOR MENE2602914A cité"
grep -qF '05c5403d' skill/references/sources-officielles.md
verdict $? "sources-officielles.md : SHA-256 de la 2de publiée"
grep -qF 'maths-seconde-2026.pdf' skill/scripts/fetch_programmes.sh
verdict $? "fetch_programmes.sh : maths seconde 2026 téléchargée"
grep -qF '05c5403d45bfc3631fa13b5c334822de09bcd68d850d0611044045cddba270de' skill/scripts/fetch_programmes.sh
verdict $? "fetch_programmes.sh : SHA-256 de la 2de épinglé"

# Intégrité hors réseau : un `curl` factice est mis en tête du PATH, rien n'est téléchargé.
FETCH_STUB="$(mktemp -d "$TMP/fetchstub.XXXXXX")"
cat > "$FETCH_STUB/curl" <<'EOSTUB'
#!/usr/bin/env bash
out=""
while [ $# -gt 0 ]; do case "$1" in -o) shift; out="$1" ;; esac; shift; done
if [ -n "${STUB_CONTENT:-}" ]; then printf '%s' "$STUB_CONTENT" > "$out"; exit 0; fi
exit 1
EOSTUB
chmod +x "$FETCH_STUB/curl"

D_BAD="$(mktemp -d "$TMP/fetchbad.XXXXXX")"
PATH="$FETCH_STUB:$PATH" STUB_CONTENT='%PDF-1.7 contenu factice' \
  bash skill/scripts/fetch_programmes.sh "$D_BAD/out" >"$D_BAD/log" 2>&1
[ $? -eq 1 ]
verdict $? "fetch : un PDF hors empreinte → code 1"
[ ! -f "$D_BAD/out/maths-seconde-2026.pdf" ]
verdict $? "fetch : le PDF non conforme ne reste pas sur le disque"
grep -qF 'ne correspondent pas' "$D_BAD/log"
verdict $? "fetch : l'écart d'empreinte est signalé à l'utilisateur"

D_NET="$(mktemp -d "$TMP/fetchnet.XXXXXX")"
PATH="$FETCH_STUB:$PATH" bash skill/scripts/fetch_programmes.sh "$D_NET/out" >"$D_NET/log" 2>&1
[ $? -eq 0 ]
verdict $? "fetch : une panne réseau ne fait pas échouer le script (code 0)"
rm -rf "$FETCH_STUB" "$D_BAD" "$D_NET"

# ------------------------------- i. fraîcheur : le programme 2026, pas celui de 2019
echo "-- i. fraîcheur : programme maths seconde 2026"
grep -qF 'rentrée 2026-2027' skill/SKILL.md
verdict $? "SKILL.md : programme 2026 applicable à la rentrée 2026-2027"
grep -qF '17-1-2019' skill/SKILL.md
verdict $? "SKILL.md : remplace bien l'arrêté du 17-1-2019"
grep -qF 'produit scalaire' skill/SKILL.md && grep -qF 'passés en 1ère' skill/SKILL.md
verdict $? "SKILL.md : signale les notions passées en 1ère (produit scalaire)"
grep -qF '2025-2026' README.md && grep -qF '2019' README.md
verdict $? "README : prévient que la fiche 2019 n'est pas fournie"
if grep -qE '517395|1ere-spe|maths-premiere' skill/scripts/fetch_programmes.sh; then
  ko "fetch_programmes.sh : référence à un PDF d'un autre niveau"
else
  ok "fetch_programmes.sh : aucun PDF d'un autre niveau"
fi
n_fetch="$(grep -c '^fetch "' skill/scripts/fetch_programmes.sh)"
[ "$n_fetch" = 1 ]
verdict $? "fetch_programmes.sh : un seul téléchargement (maths 2de 2026) ($n_fetch)"

# ------------------------------- j. non-régression : clone propre + --dry-run
echo "-- j. non-régression : clone propre"
CLONE_TMP="$(mktemp -d "$TMP/clone.XXXXXX")"
REPO_GIT="$(cygpath -m "$REPO_DIR" 2>/dev/null || printf '%s' "$REPO_DIR")"
CLONE_NATIVE="$(cygpath -m "$CLONE_TMP/repo" 2>/dev/null || printf '%s' "$CLONE_TMP/repo")"
if git clone -q "$REPO_GIT" "$CLONE_NATIVE" 2>"$CLONE_TMP/err"; then
  ok "git clone local du dépôt"
  cd "$CLONE_TMP/repo" || exit 1
  want="$(printf '%s\n' .gitattributes .gitignore LICENSE README.md install.ps1 install.sh \
    skill/SKILL.md skill/references/epreuves-bac.md skill/references/matieres/maths-seconde.md \
    skill/references/sources-officielles.md skill/scripts/fetch_programmes.sh subjects.txt tests/run.sh | sort)"
  have="$(git ls-files | sort)"
  [ "$want" = "$have" ]
  verdict $? "clone propre : exactement les 13 fichiers du périmètre (13 suivis)"
  mkdir -p "$CLONE_TMP/home/profiles"
  out="$(cd "$CLONE_TMP/repo" && HERMES_HOME="$CLONE_TMP/home" bash install.sh --dry-run --subjects maths:seconde </dev/null 2>&1)"
  printf '%s\n' "$out" | sed -n 's/^Sélection : //p' | grep -qxF 'lycee lycee-maths-seconde'
  verdict $? "clone propre : ./install.sh --dry-run --subjects maths:seconde passe"
  [ -z "$(git status --short)" ]
  verdict $? "clone propre : le --dry-run ne salit pas l'arbre"
  cd "$REPO_DIR" || exit 1
else
  ko "git clone local : $(tr '\n' ' ' < "$CLONE_TMP/err")"
  sed 's/^/     /' "$CLONE_TMP/err"
fi
rm -rf "$CLONE_TMP"

# ------------------------------------------------------------------ récapitulatif
echo
if [ "$KO" -eq 0 ]; then
  echo "OK — tous les contrôles passent"
  exit 0
fi
echo "KO — $KO contrôle(s) en échec"
exit 1
