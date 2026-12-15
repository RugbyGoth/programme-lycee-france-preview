#!/usr/bin/env bash
# Télécharge le programme officiel de mathématiques de seconde générale (2026) en PDF.
# Usage : ./fetch_programmes.sh [dossier]   (défaut : ./programmes-lycee)
#
# Le PDF est contrôlé après téléchargement : empreinte SHA-256 (maths 2de, version
# 2026, BO n° 14 du 2 avril 2026). Un écart d'empreinte supprime le fichier et fait
# sortir en code 1 : c'est le signal qu'un PDF officiel a changé.
# Une panne réseau, elle, est signalée sans faire échouer le script.
set -euo pipefail

DEST="${1:-./programmes-lycee}"
mkdir -p "$DEST"
cd "$DEST"

GOUV="https://www.education.gouv.fr/sites/default/files/document"

# empreinte vérifiée le 13/12/2026 depuis l'URL ci-dessous
SHA_MATHS_2DE_2026="05c5403d45bfc3631fa13b5c334822de09bcd68d850d0611044045cddba270de"

INTEGRITE=0

sha256() { # $1 = fichier
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | cut -d' ' -f1
  else
    shasum -a 256 "$1" | cut -d' ' -f1
  fi
}

# verifie fichier [sha_attendu] — taille/entête contrôlés, SHA-256 si connu.
verifie() {
  local f="$1" sha="${2:-}" t got
  if [ ! -s "$f" ]; then
    echo "  ✗ $f : fichier absent ou vide"
    return 1
  fi
  t="$(wc -c < "$f" | tr -d ' ')"
  case "$(head -c 4 "$f")" in
    '%PDF') ;;
    *) echo "  ✗ $f : pas un PDF (en-tête « $(head -c 4 "$f") »)" ; return 1 ;;
  esac
  if [ -n "$sha" ]; then
    got="$(sha256 "$f")"
    if [ "$got" != "$sha" ]; then
      echo "  ✗ $f : SHA-256 $got"
      echo "             attendu $sha"
      return 1
    fi
    echo "  ✓ $f ($t octets, SHA-256 vérifié)"
    return 0
  fi
  echo "  ✓ $f ($t octets, en-tête PDF vérifié)"
}

# fetch fichier url [sha_attendu]
# Un écart d'empreinte est fatal (code 1 en fin de script) ; une panne réseau non.
fetch() {
  local f="$1" url="$2" sha="${3:-}"
  if [ -s "$f" ]; then
    if verifie "$f" "$sha"; then
      echo "= $f (déjà présent)"
      return 0
    fi
    echo "  ! $f non conforme : retéléchargement"
    rm -f "$f"
  fi
  echo "+ $f"
  if ! curl -fsSL --max-time 120 -o "$f" "$url"; then
    echo "  ! échec du téléchargement : $url"
    rm -f "$f"
    return 1
  fi
  if verifie "$f" "$sha"; then
    return 0
  fi
  rm -f "$f"
  echo "  ✗ $f supprimé : le PDF officiel a changé, l'empreinte de référence est à revoir"
  INTEGRITE=$((INTEGRITE + 1))
  return 1
}

# --- Seconde 2026 (BO n° 14 du 2 avril 2026, NOR MENE2602914A, rentrée 2026-2027)
fetch "maths-seconde-2026.pdf" \
  "$GOUV/Annexe%20%E2%80%93%20Programme%20d%26%23039%3Benseignement%20de%20math%C3%A9matiques%20de%20la%20classe%20de%20seconde%20g%C3%A9n%C3%A9rale%20et%20technologique-515402.pdf" \
  "$SHA_MATHS_2DE_2026" || true

echo
if [ "$INTEGRITE" -gt 0 ]; then
  echo "✗ $INTEGRITE fichier(s) ne correspondent pas à l'empreinte de référence."
  echo "  Vérifier la source dans skill/references/sources-officielles.md avant de"
  echo "  réutiliser le PDF : un texte officiel a peut-être été remplacé."
  exit 1
fi
echo "PDF dans : $(pwd)"
ls -lh *.pdf 2>/dev/null | awk '{print "  " $9 " (" $5 ")"}' || true
echo
echo "Texte extractible avec : pdftotext fichier.pdf - | less   (paquet poppler-utils)"
