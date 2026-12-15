#!/usr/bin/env bash
# Installe le skill « programmes-lycee-france » et un profil Hermes par matière
# et par classe (seconde, 1ère, terminale générales). Idempotent : relançable
# sans casser l'existant.
#
# Usage :
#   ./install.sh                         menus : années, programme de terminale, matières
#   ./install.sh --all                   tous les profils vérifiés, sans question
#   ./install.sh --years seconde,terminale --subjects maths,svt
#                                        ces matières dans ces classes (+ le tuteur lycee)
#   ./install.sh --subjects maths,svt    seulement ces matières, en 1ère (+ le tuteur)
#   ./install.sh --skill-only            installe seulement le skill
#   ./install.sh --dry-run               montre ce qui serait fait
#   ./install.sh --prune-skills          ne garde que ce skill dans les profils matière
#   ./install.sh --preset scientifique   preset 3 spés scientifiques + tronc commun (1ère)
#   ./install.sh --programme-tle 2026    profils de terminale : programme de 2026
#                                        (défaut : « 2019 » ; voir la note plus bas)
#   ./install.sh --annee 2026-2027       année scolaire écrite dans les profils
#                                        (défaut : 2026-2027)
#
# Convention de nommage : lycee-<matière>-<classe>, classe ∈ {seconde, 1ere, terminale}.
# Un profil 1ère installé avant cette convention (lycee-maths, lycee-svt…) est reconnu
# comme la 1ère déjà installée : son skill est rafraîchi, aucun dossier n'est renommé
# ni dupliqué. « --subjects maths » et « --subjects lycee-maths » valent donc
# lycee-maths-1ere. « maths » avec --years 1,3 vaut lycee-maths-1ere et
# lycee-maths-terminale ; « maths:terminale » ne vaut que la terminale.
#
# Note terminale : en 2026-2027 une terminale suit le programme de 2019 ; le programme
# de 2026 (BO n° 14 du 2-4-2026) ne s'applique qu'à la rentrée 2027-2028. --programme-tle
# ne change pas le programme réel : il fixe ce que dit la mémoire du profil.
#
# Sans terminal et sans option de sélection, seul le tuteur `lycee` est installé :
# rien d'autre n'est plus installé par défaut.
# LYCEE_SELECT_INPUT=fichier : lit les réponses du menu dans ce fichier au lieu de
# stdin ; définie, la variable ouvre le menu même sans terminal (tests, CI). Une
# réponse par ligne, dans l'ordre des menus : années, programme de terminale (si
# la terminale est retenue), matières, confirmation o/N.
#   printf '3\n2\nmaths\no\n' > rep.txt   3 = terminale, 2 = programme 2019,
#   LYCEE_SELECT_INPUT=rep.txt ./install.sh --dry-run   maths, puis o = confirmer
set -uo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILL_SRC="$REPO_DIR/skill"
SKILL_NAME="programmes-lycee-france"
DRY=0
SKILL_ONLY=0
PRUNE=0
PRESET="subjects.txt"
ALL=0
SUBJECTS=""
YEARS=""
YEAR_OPT=0
PROGRAMME_TLE="2019"
ANNEE_SCOLAIRE="2026-2027"
while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) DRY=1 ;;
    --skill-only) SKILL_ONLY=1 ;;
    --prune-skills) PRUNE=1 ;;
    --all) ALL=1 ;;
    --programme-tle)
      shift
      case "${1:-}" in
        2026|2019) PROGRAMME_TLE="$1" ;;
        *) echo "--programme-tle attend « 2026 » (rentrée 2027-2028) ou « 2019 » (programme en vigueur pour une terminale de l'année scolaire installée)" >&2; exit 2 ;;
      esac ;;
    --annee)
      shift
      case "${1:-}" in
        [0-9][0-9][0-9][0-9]-[0-9][0-9][0-9][0-9]) ANNEE_SCOLAIRE="$1" ;;
        *) echo "--annee attend une année scolaire de la forme AAAA-AAAA" >&2; exit 2 ;;
      esac ;;
    --subjects)
      shift
      case "${1:-}" in
        ''|-*) echo "--subjects attend une liste (ex. : maths,svt)" >&2; exit 2 ;;
      esac
      SUBJECTS="$1" ;;
    --years)
      shift
      case "${1:-}" in
        ''|-*) echo "--years attend une liste de classes : seconde,1ere,terminale" >&2; exit 2 ;;
      esac
      for _y in $(printf '%s' "$1" | tr ',' ' '); do
        case "$_y" in
          seconde|1ere|terminale) ;;
          *) echo "--years : classe inconnue « $_y » (seconde, 1ere, terminale)" >&2; exit 2 ;;
        esac
      done
      YEARS=""
      for _y in seconde 1ere terminale; do
        case " $(printf '%s' "$1" | tr ',' ' ') " in *" $_y "*) YEARS="$YEARS$_y " ;; esac
      done
      YEARS="${YEARS% }"
      [ -n "$YEARS" ] || { echo "--years : aucune classe reconnue dans « $1 »" >&2; exit 2; }
      YEAR_OPT=1 ;;
    --preset) shift; case "${1:-}" in scientifique) PRESET="subjects-scientifique.txt" ;; *) PRESET="$1" ;; esac ;;
    -h|--help) sed -n '2,39p' "$0"; exit 0 ;;
    *) echo "option inconnue : $1"; exit 2 ;;
  esac
  shift
done

# preset : nom de fichier du dépôt, ou chemin absolu
case "$PRESET" in
  /*|[A-Za-z]:*) PRESET_FILE="$PRESET" ;;
  *) PRESET_FILE="$REPO_DIR/$PRESET" ;;
esac

say() { printf '%s\n' "$*"; }
run() { if [ "$DRY" = 1 ]; then say "  [dry-run] $*"; else "$@"; fi; }

# Lancé depuis un shell de profil, HERMES_HOME vaut « …/hermes/profiles/<nom> » :
# ce n'est pas la racine des données. On remonte alors d'un cran (avant « profiles »).
resolve_data_dir() { # $1 = chemin candidat
  local d="${1:-}"
  [ -n "$d" ] || return 0
  d="${d%/}"; d="${d%\\}"
  local norm="${d//\\//}"           # analyse uniquement : séparateurs unifiés
  if [ "$(basename "$(dirname "$norm")")" = "profiles" ]; then
    dirname "$(dirname "$norm")"
  else
    printf '%s' "$d"
  fi
}

if [ ! -r "$PRESET_FILE" ]; then
  say "✗ preset introuvable : $PRESET_FILE"
  exit 2
fi

# ---------------------------------------------------------------- 1. le CLI
if ! command -v hermes >/dev/null 2>&1; then
  say "✗ La commande 'hermes' est introuvable."
  say ""
  say "  Cette installation passe par le CLI Hermes (le moteur des profils)."
  say "  Installe-le d'abord : https://hermes-agent.nousresearch.com/docs"
  say "  Puis relance : ./install.sh"
  say ""
  say "  Si tu utilises Hermes Desktop sans CLI, suis la section"
  say "  « Installation manuelle » du README (6 étapes, ~10 minutes)."
  exit 1
fi
say "✓ hermes : $(command -v hermes)"

# ------------------------------------------------------- 2. répertoire données
# HERMES_HOME est la variable réelle du CLI ; HERMES_DATA_DIR reste acceptée comme override du script.
DATA="${HERMES_HOME:-${HERMES_DATA_DIR:-}}"
[ -n "$DATA" ] || DATA="$(hermes profile show default 2>/dev/null | sed -n 's/^Path:[[:space:]]*//p' | head -1)"
DATA="$(resolve_data_dir "${DATA:-}")"
if [ -z "${DATA:-}" ] || [ ! -d "$DATA" ]; then
  for c in "${HERMES_HOME:-}" "$HOME/.hermes" "$HOME/.config/hermes" /opt/data; do
    c="$(resolve_data_dir "${c:-}")"
    [ -n "$c" ] && [ -d "$c" ] && DATA="$c" && break
  done
fi
if [ -z "${DATA:-}" ] || [ ! -d "$DATA" ]; then
  say "✗ Impossible de localiser le répertoire de données Hermes."
  say "  Lance : hermes profile show default   puis reporte la ligne 'Path:'"
  exit 1
fi
say "✓ données Hermes : $DATA"

SKILLS_DIR="$DATA/skills"
PROFILES_DIR="$DATA/profiles"

# ------------------------------------------------ 3. sélection des matières
# Rien n'est plus installé par défaut : --all, --subjects, ou le menu interactif.
# Un profil non sélectionné n'est ni créé, ni rafraîchi, ni supprimé.
PRESET_SLUGS=()
PRESET_LABELS=()
PRESET_FICHES=()
PRESET_DESCS=()
PRESET_STATUTS=()
while IFS=$'\t' read -r s l f d st; do
  s="${s%$'\r'}"; l="${l%$'\r'}"; f="${f%$'\r'}"; d="${d%$'\r'}"; st="${st%$'\r'}"
  case "$s" in ''|'#'*) continue ;; esac
  PRESET_SLUGS+=("$s")
  PRESET_LABELS+=("$l")
  PRESET_FICHES+=("$f")
  PRESET_DESCS+=("$d")
  PRESET_STATUTS+=("${st:-verifie}")   # preset à 4 colonnes : réputé vérifié
done < "$PRESET_FILE"

SELECTED=""
# index de la ligne du preset ; retourne 1 si le slug n'y est pas
row_index() {
  local i=0
  while [ "$i" -lt "${#PRESET_SLUGS[@]}" ]; do
    if [ "${PRESET_SLUGS[$i]}" = "$1" ]; then printf '%s' "$i"; return 0; fi
    i=$((i + 1))
  done
  return 1
}
slug_valid() { row_index "$1" >/dev/null; }
# champ d'une ligne du preset : labels | fiches | descs | statuts
row_field() {
  local i
  i="$(row_index "$1")" || return 1
  case "$2" in
    labels) printf '%s' "${PRESET_LABELS[$i]}" ;;
    fiches) printf '%s' "${PRESET_FICHES[$i]}" ;;
    descs) printf '%s' "${PRESET_DESCS[$i]}" ;;
    statuts) printf '%s' "${PRESET_STATUTS[$i]}" ;;
  esac
}
is_verifie() { [ "$(row_field "$1" statuts)" = "verifie" ]; }

# classe d'un slug : seconde | 1ere | terminale (vide pour le tuteur)
classe_of() {
  case "$1" in
    *-seconde) printf 'seconde' ;;
    *-1ere) printf '1ere' ;;
    *-terminale) printf 'terminale' ;;
    *) printf '' ;;
  esac
}
classe_display() {
  case "$1" in
    seconde) printf 'seconde générale' ;;
    1ere) printf '1ère générale' ;;
    terminale) printf 'terminale générale' ;;
    *) printf 'lycée général' ;;
  esac
}
# « lycee-maths-1ere » → « maths » (sert aux fiches et aux messages)
matiere_of() {
  local s="${1#lycee-}"
  case "$s" in
    *-seconde) printf '%s' "${s%-seconde}" ;;
    *-1ere) printf '%s' "${s%-1ere}" ;;
    *-terminale) printf '%s' "${s%-terminale}" ;;
    *) printf '%s' "$s" ;;
  esac
}

# « (non vérifié) » pour les fiches sans source, vide sinon
statut_suffix() {
  if is_verifie "$1"; then printf '' ; else printf ' (non vérifié)' ; fi
}
# slugs dont la fiche est sourcée : c'est ce que « a » et « --all » installent
verified_slugs() {
  local s
  for s in "${PRESET_SLUGS[@]}"; do
    is_verifie "$s" && printf '%s\n' "$s"
  done
}
# avertissement quand un profil non vérifié entre dans la sélection
warn_unverified() {
  local s
  for s in "$@"; do
    case "$s" in ''|lycee) continue ;; esac
    is_verifie "$s" && continue
    say "  ! $s — non vérifié : la fiche ne contient aucun programme. Ne pas s'en servir comme référence."
  done
}

is_selected() { printf '%s\n' "$SELECTED" | grep -qxF -- "$1"; }
# range une liste de slugs dans l'ordre du registre, sans doublon
order_selected() {
  local out="" s
  for s in "${PRESET_SLUGS[@]}"; do
    printf '%s\n' "$@" | grep -qxF -- "$s" && out="$out$s"$'\n'
  done
  SELECTED="${out%$'\n'}"
}
trim() { printf '%s' "${1:-}" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//'; }

# ------------------------------------------------- années, programme, matières
# YEARS : classes demandées, dans l'ordre du lycée (seconde 1ere terminale).
# Vide = aucune année choisie, donc le tuteur seul.
canon_years() { # $@ = années en vrac
  local y out=""
  for y in seconde 1ere terminale; do
    case " $* " in *" $y "*) out="$out$y " ;; esac
  done
  printf '%s' "${out% }"
}
year_selected() { case " $YEARS " in *" $1 "*) return 0 ;; *) return 1 ;; esac; }
classes_display() { # $1 = liste d'années → « seconde, première »
  local y out=""
  for y in ${1:-}; do
    case "$y" in
      seconde) out="$out, seconde" ;;
      1ere) out="$out, première" ;;
      terminale) out="$out, terminale" ;;
    esac
  done
  printf '%s' "${out#, }"
}
years_display() {
  local y out=""
  for y in $YEARS; do
    case "$y" in
      seconde) out="$out, seconde" ;;
      1ere) out="$out, première" ;;
      terminale) out="$out, terminale" ;;
    esac
  done
  printf '%s' "${out#, }"
}
# slugs du registre pour un token de matière :
#   maths            → lycee-maths-<chaque année choisie> (1ère si aucune année)
#   maths:terminale  → lycee-maths-terminale
#   lycee-svt-1ere   → identique
# Retourne 1 quand le token ne correspond à rien.
slugs_for_token() {
  local t="${1//:/-}" m c found="" s
  t="${t#lycee-}"
  case "$t" in
    *-seconde) c=seconde; m="${t%-seconde}" ;;
    *-1ere) c=1ere; m="${t%-1ere}" ;;
    *-terminale) c=terminale; m="${t%-terminale}" ;;
    *) c=""; m="$t" ;;
  esac
  [ -n "$m" ] || return 1
  if [ -n "$c" ]; then
    slug_valid "lycee-$m-$c" || return 1
    printf 'lycee-%s-%s\n' "$m" "$c"
    return 0
  fi
  for s in ${YEARS:-1ere}; do
    if slug_valid "lycee-$m-$s"; then printf 'lycee-%s-%s\n' "$m" "$s"; found=1; fi
  done
  [ -n "$found" ]
}
prog_label() {
  case "$PROGRAMME_TLE" in
    2019) printf '2019 (arrêté du 19-7-2019, en vigueur pour la terminale %s)' "$ANNEE_SCOLAIRE" ;;
    *) printf '2026 (arrêté du 26-2-2026, applicable à la rentrée 2027-2028)' ;;
  esac
}

show_years_menu() {
  say ""
  say "Années à installer :"
  say "  1  seconde"
  say "  2  1ère"
  say "  3  terminale"
  say ""
  say "Numéros séparés par des virgules (ex. : 1,3) ; « a » = les trois ;"
  say "Entrée seule = aucune année, donc le tuteur seul."
}
# $1 = réponse → YEARS ; retourne 1 si une entrée est inconnue
apply_years() {
  local ans tok out=""
  ans="$(trim "${1:-}")"
  case "$ans" in
    '') YEARS=""; return 0 ;;
    a|A|all|ALL) YEARS="seconde 1ere terminale"; return 0 ;;
  esac
  for tok in $(printf '%s' "$ans" | tr ',' ' '); do
    case "$tok" in
      1) out="$out seconde" ;;
      2) out="$out 1ere" ;;
      3) out="$out terminale" ;;
      *) say "  ✗ entrée inconnue : $tok (1 = seconde, 2 = 1ère, 3 = terminale, a = les trois)" ; return 1 ;;
    esac
  done
  YEARS="$(canon_years $out)"
}

show_prog_menu() {
  say ""
  say "Programme de terminale :"
  say "  1  programme 2026 — publié au BO du 2 avril 2026, applicable à la rentrée 2027-2028"
  say "  2  programme 2019 — en vigueur pour la terminale en $ANNEE_SCOLAIRE"
  say ""
  say "Ce choix ne change pas le programme réel : il change ce que la mémoire du profil affirme."
}
# $1 = réponse → PROGRAMME_TLE ; retourne 1 si l'entrée est inconnue
apply_prog() {
  case "$(trim "${1:-}")" in
    ''|2|2019) PROGRAMME_TLE=2019 ;;
    1|2026) PROGRAMME_TLE=2026 ;;
    *) say "  ✗ entrée inconnue : $1 (1 = programme 2026, 2 = programme 2019)" ; return 1 ;;
  esac
}

# matières proposées : celles des années choisies, dans l'ordre du registre
MAT_LIST=()
build_mat_list() {
  local s
  MAT_LIST=()
  for s in "${PRESET_SLUGS[@]}"; do
    [ "$s" = "lycee" ] && continue
    if year_selected "$(classe_of "$s")"; then MAT_LIST+=("$s"); fi
  done
  return 0
}
show_mat_menu() {
  local i=1 s
  say ""
  say "Matières pour $(years_display) :"
  for s in "${MAT_LIST[@]}"; do
    printf '  %2d  %-40s %s%s\n' "$i" "$s" "$(row_field "$s" labels)" "$(statut_suffix "$s")"
    i=$((i + 1))
  done
  say ""
  say "Numéros ou matières séparés par des virgules ; une matière sans classe (ex. : maths)"
  say "s'applique à chaque année choisie ; « a » = toutes les matières vérifiées de ces années ;"
  say "Entrée seule = tuteur seul. « (non vérifié) » = fiche sans programme : à choisir sciemment."
}

# LYCEE_SELECT_INPUT (fichier de réponses) remplace stdin : c'est ce qui permet de
# tester le menu sans terminal. Une réponse par ligne, dans l'ordre des menus :
# années, programme si la terminale est choisie, matières, confirmation.
read_answer() { # $1 = invite
  local ans=""
  if [ -n "${LYCEE_SELECT_INPUT:-}" ]; then
    IFS= read -r ans <&3 || ans=""
  else
    printf '%s' "$1" >&2
    IFS= read -r ans || ans=""
  fi
  printf '%s' "${ans//$'\r'/}"
}

# $1 = réponse → SELECTED ; retourne 1 si une entrée est inconnue (SELECTED inchangé)
apply_mats() {
  local ans tok cand i one picked=() s
  ans="$(trim "${1:-}")"
  case "$ans" in
    '') SELECTED="lycee"; return 0 ;;
    a|A|all|ALL)
      for s in "${MAT_LIST[@]}"; do
        if is_verifie "$s"; then picked+=("$s"); fi
      done
      slug_valid lycee && picked+=("lycee")
      order_selected "${picked[@]}"
      return 0 ;;
  esac
  for tok in $(printf '%s' "$ans" | tr ',' ' '); do
    case "$tok" in
      *[!0-9]*)
        cand="$(slugs_for_token "$tok")"
        if [ -z "$cand" ]; then
          say "  ✗ matière inconnue : $tok (pour $(years_display))"
          return 1
        fi
        while IFS= read -r one; do picked+=("$one"); done <<< "$cand" ;;
      *)
        i=$((tok - 1))
        if [ "$i" -lt 0 ] || [ "$i" -ge "${#MAT_LIST[@]}" ]; then
          say "  ✗ numéro hors liste : $tok"
          return 1
        fi
        picked+=("${MAT_LIST[$i]}") ;;
    esac
  done
  slug_valid lycee && picked+=("lycee")
  order_selected "${picked[@]}"
}

if [ "$SKILL_ONLY" = 1 ]; then
  : # --skill-only n'installe aucun profil : la sélection ne sert à rien
elif [ -n "$SUBJECTS" ]; then
  [ -n "$YEARS" ] || YEARS="1ere"   # sans --years, un nom de matière reste la 1ère
  picked=()
  for tok in $(printf '%s' "$SUBJECTS" | tr ',' ' '); do
    cand="$(slugs_for_token "$tok")"
    if [ -z "$cand" ]; then
      say "✗ matière inconnue : $tok"
      say "  Avec --years $(years_display), valeurs acceptées : $(for s in "${PRESET_SLUGS[@]}"; do if year_selected "$(classe_of "$s")"; then printf '%s ' "$s"; fi; done)"
      exit 2
    fi
    while IFS= read -r one; do picked+=("$one"); done <<< "$cand"
  done
  slug_valid lycee && picked+=("lycee")
  order_selected "${picked[@]}"
elif [ "$ALL" = 1 ]; then
  picked=()
  for s in "${PRESET_SLUGS[@]}"; do
    [ "$s" = "lycee" ] && continue
    is_verifie "$s" || continue
    if [ -n "$YEARS" ] && ! year_selected "$(classe_of "$s")"; then continue; fi
    picked+=("$s")
  done
  slug_valid lycee && picked+=("lycee")
  order_selected "${picked[@]}"
elif [ -t 0 ] || { [ -n "${LYCEE_SELECT_INPUT:-}" ] && [ -r "$LYCEE_SELECT_INPUT" ]; }; then
  if [ -n "${LYCEE_SELECT_INPUT:-}" ]; then exec 3< "$LYCEE_SELECT_INPUT"; fi
  show_years_menu
  until apply_years "$(read_answer 'Années : ')"; do say ""; show_years_menu; done
  if year_selected terminale; then
    show_prog_menu
    until apply_prog "$(read_answer 'Programme de terminale [1] : ')"; do say ""; show_prog_menu; done
  fi
  if [ -n "$YEARS" ]; then
    build_mat_list
    show_mat_menu
    until apply_mats "$(read_answer 'Matières : ')"; do say ""; show_mat_menu; done
  else
    SELECTED="lycee"
  fi
  say ""
  say "Profils à installer : ${SELECTED//$'\n'/ }"
  if year_selected terminale; then
    say "Programme de terminale : $(prog_label)"
  fi
  case "$(read_answer 'Confirmer (o/N) ? ')" in
    o|O|oui|Oui|OUI|y|Y) ;;
    *) say "Annulé : rien n'a été écrit."; exit 0 ;;
  esac
elif [ -n "$YEARS" ]; then
  # --years seul, sans terminal : toutes les matières vérifiées de ces classes
  picked=()
  for s in "${PRESET_SLUGS[@]}"; do
    [ "$s" = "lycee" ] && continue
    is_verifie "$s" || continue
    year_selected "$(classe_of "$s")" && picked+=("$s")
  done
  slug_valid lycee && picked+=("lycee")
  order_selected "${picked[@]}"
else
  SELECTED="lycee"
  say "Sans terminal ni option de sélection, seul le tuteur « lycee » est installé."
  say "  Tout installer        : ./install.sh --all"
  say "  Une classe            : ./install.sh --years seconde --subjects maths,svt"
  say "  Choisir des matières  : ./install.sh --subjects maths,svt"
fi
[ -n "$SELECTED" ] || SELECTED="lycee"
say ""
say "Sélection : ${SELECTED//$'\n'/ }"
warn_unverified $SELECTED

# ------------------------------------------------------------- 4. le skill
say ""
say "— Skill $SKILL_NAME"
run mkdir -p "$SKILLS_DIR"
if [ -d "$SKILLS_DIR/$SKILL_NAME" ]; then
  say "  mise à jour de l'installation existante"
  run rm -rf "$SKILLS_DIR/$SKILL_NAME"
fi
run cp -R "$SKILL_SRC" "$SKILLS_DIR/$SKILL_NAME"
run chmod +x "$SKILLS_DIR/$SKILL_NAME/scripts/fetch_programmes.sh" 2>/dev/null
say "  → $SKILLS_DIR/$SKILL_NAME"

if [ "$SKILL_ONLY" = 1 ]; then
  say ""
  say "Fait. Le skill est disponible ; aucun profil créé (--skill-only)."
  exit 0
fi

# ----------------------------------------------------------- 5. les profils
say ""
say "— Profils par matière"

# Met à jour la copie du skill dans un profil, sans toucher à son SOUL ni à sa mémoire.
refresh_profile_skill() { # $1 = dossier du profil
  local psk="$1/skills/$SKILL_NAME"
  if [ "$DRY" = 1 ]; then say "  [dry-run] rafraîchir le skill dans $(basename "$1")"; return; fi
  mkdir -p "$1/skills"
  rm -rf "$psk"
  cp -R "$SKILL_SRC" "$psk"
  chmod +x "$psk/scripts/fetch_programmes.sh" 2>/dev/null || true
}

# Ne garde que le skill du kit dans un profil (opt-in : --prune-skills).
prune_profile_skills() { # $1 = dossier du profil
  local psk="$1/skills/$SKILL_NAME"
  if [ "$DRY" = 1 ]; then say "  [dry-run] retirer les autres skills de $(basename "$1")"; return; fi
  # supprime chaque skill sauf le nôtre et les essentiels (hermes-agent), puis les dossiers vides
  find "$1/skills" -name SKILL.md -type f 2>/dev/null | while IFS= read -r md; do
    d=$(dirname "$md")
    case "$d" in
      "$psk"|*/hermes-agent|*/.archive/*) continue ;;
    esac
    rm -rf "$d"
  done
  find "$1/skills" -depth -type d -empty -delete 2>/dev/null || true
  # catégories vidées : il ne reste que leur DESCRIPTION.md
  find "$1/skills" -mindepth 1 -maxdepth 2 -type d 2>/dev/null | while IFS= read -r d; do
    [ -z "$(find "$d" -mindepth 1 -maxdepth 1 ! -name DESCRIPTION.md -print -quit 2>/dev/null)" ] && rm -rf "$d"
  done
  # opt-out documenté : sans ce marqueur (à la racine du profil), `hermes update`
  # re-sème les skills livrés avec Hermes à chaque mise à jour.
  printf 'Profil matière : seul le skill %s est installé volontairement.\n' "$SKILL_NAME" \
    > "$1/.no-bundled-skills"
  # `pdf` est déclaré en related_skills du kit : le garder (le remettre si absent)
  if [ ! -d "$1/skills/pdf" ]; then
    pdf_dir=$(dirname "$(find "$SKILLS_DIR" -name SKILL.md -path '*/pdf/*' -print -quit 2>/dev/null)")
    [ -f "$pdf_dir/SKILL.md" ] && cp -R "$pdf_dir" "$1/skills/pdf"
  fi
}

# Création bornée en durée, portable : `timeout` n'existe pas sur macOS sans coreutils.
create_profile_bounded() { # $1 = slug, $2 = description ; retourne le code du CLI
  if command -v timeout >/dev/null 2>&1; then
    timeout 180 hermes profile create "$1" --clone --no-alias --description "$2" >/dev/null 2>&1
  elif command -v gtimeout >/dev/null 2>&1; then
    gtimeout 180 hermes profile create "$1" --clone --no-alias --description "$2" >/dev/null 2>&1
  else
    hermes profile create "$1" --clone --no-alias --description "$2" >/dev/null 2>&1 &
    local pid=$! waited=0
    while kill -0 "$pid" 2>/dev/null; do
      if [ "$waited" -ge 180 ]; then kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null; return 124; fi
      sleep 2; waited=$((waited+2))
    done
    wait "$pid"
  fi
}

# classes réellement installées : sert au NIVEAU du tuteur, qui n'a pas de classe
CLASSES_INSTALLED=""
for _s in $SELECTED; do
  _c="$(classe_of "$_s")"
  [ -n "$_c" ] || continue
  case " $CLASSES_INSTALLED " in *" $_c "*) ;; *) CLASSES_INSTALLED="$CLASSES_INSTALLED $_c" ;; esac
done
CLASSES_INSTALLED="$(canon_years $CLASSES_INSTALLED)"

CREATED=0; SKIPPED=0; REFRESHED=0; FAILED=0
while IFS=$'\t' read -r slug label fiche desc statut; do
  # clone Windows avec core.autocrlf=true : neutraliser un \r résiduel
  slug="${slug%$'\r'}"; label="${label%$'\r'}"; fiche="${fiche%$'\r'}"; desc="${desc%$'\r'}"
  statut="${statut%$'\r'}"
  case "$slug" in ''|\#*) continue ;; esac

  # hors sélection : ni créé, ni rafraîchi, ni supprimé
  is_selected "$slug" || continue

  # Alias de la convention : un profil 1ère créé avant elle s'appelle lycee-<matière>.
  # S'il existe et que lycee-<matière>-1ere n'existe pas, c'est lui la 1ère installée :
  # on rafraîchit son skill, on ne renomme rien et on ne crée pas de doublon.
  target="$PROFILES_DIR/$slug"
  legacy=""
  case "$slug" in
    *-1ere)
      cand="${slug%-1ere}"
      if [ -d "$PROFILES_DIR/$cand" ] && [ ! -d "$target" ]; then
        legacy="$cand"
        target="$PROFILES_DIR/$legacy"
      fi ;;
  esac

  if [ -d "$target" ]; then
    # profil existant : SOUL et mémoire intacts, mais le skill est remis à jour
    refresh_profile_skill "$target"
    [ "$PRUNE" = 1 ] && prune_profile_skills "$target"
    if [ -n "$legacy" ]; then
      say "  = $slug (déjà présent sous le nom historique $legacy — skill rafraîchi, SOUL et mémoire intacts)"
    else
      say "  = $slug (déjà présent — skill rafraîchi, SOUL et mémoire intacts)"
    fi
    SKIPPED=$((SKIPPED+1)); REFRESHED=$((REFRESHED+1))
    continue
  fi

  if [ "$DRY" = 1 ]; then
    extra=""
    [ "$(classe_of "$slug")" = terminale ] && extra=" (programme $PROGRAMME_TLE)"
    say "  [dry-run] créer $slug — $label$extra$(statut_suffix "$slug")"
    CREATED=$((CREATED+1))
    continue
  fi

  # --clone : reprend config.yaml, .env (clés API) et skills du profil actif.
  if create_profile_bounded "$slug" "$desc" || [ -d "$PROFILES_DIR/$slug" ]; then
    P="$PROFILES_DIR/$slug"
    CLS="$(classe_display "$(classe_of "$slug")")"
    # mention de programme pour la terminale : deux programmes coexistent (2019 et 2026)
    PROGNOTE=""
    PROGWARN=""
    case "$(classe_of "$slug")" in
      terminale)
        case "$PROGRAMME_TLE" in
          2026)
            PROGNOTE="2026 (arrêté du 26-2-2026, applicable à la rentrée 2027-2028)"
            PROGWARN="en $ANNEE_SCOLAIRE, la terminale suit le programme de 2019 (arrêté du 19-7-2019) ; le programme de 2026 ne s'applique qu'à la rentrée 2027-2028. Ne pas enseigner une notion de 2026 comme étant au programme cette année." ;;
          *) PROGNOTE="2019 (arrêté du 19-7-2019, en vigueur pour la terminale $ANNEE_SCOLAIRE)" ;;
        esac ;;
    esac
    mkdir -p "$P/skills" "$P/memories" "$P/home/references"

    # le profil élève ne reçoit QUE ce skill : --clone copie tous les skills
    # du profil source (perso), on les retire — sans toucher au skill du kit.
    prune_profile_skills "$P"

    # le skill doit être présent dans le profil (clone l'a copié si déjà installé)
    if [ ! -d "$P/skills/$SKILL_NAME" ]; then
      cp -R "$SKILL_SRC" "$P/skills/$SKILL_NAME"
    fi

    # personnalité : on garde le préambule Hermes du SOUL cloné, on ajoute le domaine
    {
      printf '\n---\n\n'
      printf '## Domaine : %s — %s\n\n' "$label" "$CLS"
      printf 'Tu es le professeur attitré de **%s** pour un élève de %s (année scolaire %s).\n\n' "$label" "$CLS" "$ANNEE_SCOLAIRE"
      if ! is_verifie "$slug"; then
        printf '> **PROGRAMME NON VÉRIFIÉ.** Aucune source officielle n'"'"'a été ouverte pour cette matière\n'
        printf '> dans cette classe. La fiche `references/matieres/%s` ne contient aucun contenu de programme.\n' "$fiche"
        printf '> Dis-le à l'"'"'élève dès la première réponse : tu peux l'"'"'aider sur la méthode et les\n'
        printf '> compétences générales, mais tu ne peux pas garantir qu'"'"'une notion est au programme.\n\n'
      fi
      if [ "$fiche" != "—" ]; then
        printf 'Fiche de référence à charger en premier : `references/matieres/%s` du skill `%s`\n' "$fiche" "$SKILL_NAME"
        printf '(charge le skill avec skill_view, puis lis cette fiche avant de répondre sur le fond).\n\n'
      else
        printf 'Tu es le tuteur général : tu réponds aux questions de méthode et d'"'"'orientation, et tu\nrenvoies vers le profil matière concerné pour le contenu.\n\n'
      fi
      cat <<'EOSOUL'
### Méthode

- Vérifie toujours que la notion est **au programme de cette classe** avant de l'enseigner ; la fiche de
  référence dit quelle version du programme est en vigueur. Si la notion n'y est pas : dis-le.
- Explique la méthode, fais faire un pas à l'élève, corrige ensuite. Ne livre pas la correction
  intégrale d'un exercice du premier coup, sauf demande explicite.
- Style lycée : phrases courtes, un exemple concret avant la formule, pas de jargon non défini.
- Un exercice proposé s'adosse à une capacité attendue du programme ; signale ce qui relève d'un
  approfondissement facultatif.

### Périmètre

- Tu couvres : cours, fiches de révision, exercices, devoirs surveillés, préparation des épreuves,
  méthode de travail pour cette matière.
- Hors matière → une ligne : « pour ça, demande au profil `lycee-<matière>` » (ou renvoie au profil
  `lycee` pour l'orientation générale).
- Pas de diagnostic d'orientation définitif, pas de conseil médical.

### Mémoire

- Note ce qui aide vraiment : chapitres déjà vus, difficultés récurrentes, formats d'exercices du
  prof, dates de contrôles. Ne recopie pas le contenu des cours.
EOSOUL
    } >> "$P/SOUL.md"

    # amorce mémoire (le tuteur général n'a pas de fiche matière)
    if [ ! -s "$P/memories/MEMORY.md" ]; then
      {
        # l'avertissement de programme passe en tête : c'est la première chose que lit le profil
        [ -n "$PROGWARN" ] && printf 'ATTENTION : %s\n§\n' "$PROGWARN"
        if [ "$slug" = lycee ] && [ -n "$CLASSES_INSTALLED" ]; then
          printf 'NIVEAU : classes installées : %s (année scolaire %s).\n§\n' "$(classes_display "$CLASSES_INSTALLED")" "$ANNEE_SCOLAIRE"
        else
          printf 'NIVEAU : %s, année scolaire %s.\n§\n' "$CLS" "$ANNEE_SCOLAIRE"
        fi
        if [ "$fiche" = "—" ]; then
          printf 'RÔLE : tuteur général — méthode de travail et orientation ; renvoie au profil matière pour le contenu.\n'
        else
          printf 'MATIÈRE : %s — fiche references/matieres/%s du skill %s.\n' "$label" "$fiche" "$SKILL_NAME"
          [ -n "$PROGNOTE" ] && printf 'PROGRAMME : %s\n' "$PROGNOTE"
        fi
      } > "$P/memories/MEMORY.md"
    fi

    say "  + $slug — $label$(statut_suffix "$slug")"
    [ -n "$PROGNOTE" ] && say "    programme $PROGNOTE"
    CREATED=$((CREATED+1))
  else
    say "  ✗ $slug — échec de création (voir : hermes profile list)"
    FAILED=$((FAILED+1))
  fi
done < "$PRESET_FILE"

# ------------------------------------------------------------ 6. récapitulatif
say ""
say "———————————————————————————————"
say "skill     : $SKILLS_DIR/$SKILL_NAME"
say "profils   : $CREATED créé(s), $SKIPPED déjà présent(s) dont $REFRESHED skill(s) rafraîchi(s), $FAILED échec(s)"
say ""
if [ "$DRY" = 0 ]; then
  say "Lancer un profil :"
  say "  hermes -p lycee-maths-seconde chat          (session interactive)"
  say "  hermes -p lycee-maths-seconde chat -q \"explique les vecteurs avec un exemple\""
  say ""
  say "Vérifier : hermes profile list"
  say "Mettre à jour plus tard : ./install.sh   (met à jour le skill partout, SOUL et mémoires intacts)"
fi
[ "$FAILED" = 0 ]
