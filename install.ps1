# Installe le skill « programmes-lycee-france » et un profil Hermes par matière
# et par classe (seconde, 1ère, terminale générales), sur Windows.
# Idempotent : relançable sans casser l'existant.
#
#   powershell -ExecutionPolicy Bypass -File .\install.ps1
#   powershell -ExecutionPolicy Bypass -File .\install.ps1              demande quelles matieres
#   powershell -ExecutionPolicy Bypass -File .\install.ps1 -All         les 21 profils, sans question
#   powershell -ExecutionPolicy Bypass -File .\install.ps1 -Years seconde,terminale -Subjects maths,svt
#       ces matieres dans ces classes (+ le tuteur « lycee »)
#   powershell -ExecutionPolicy Bypass -File .\install.ps1 -Subjects maths,svt
#   powershell -ExecutionPolicy Bypass -File .\install.ps1 -SkillOnly
#   powershell -ExecutionPolicy Bypass -File .\install.ps1 -DryRun
#   powershell -ExecutionPolicy Bypass -File .\install.ps1 -PruneSkills
#   powershell -ExecutionPolicy Bypass -File .\install.ps1 -Preset scientifique
#   powershell -ExecutionPolicy Bypass -File .\install.ps1 -ProgrammeTle 2026
#       profils de terminale : programme de 2026 (defaut : 2019 ; voir la note plus bas)
#   powershell -ExecutionPolicy Bypass -File .\install.ps1 -Annee 2026-2027
#       annee scolaire ecrite dans les profils (defaut : 2026-2027)
#
# Note terminale : en 2026-2027 une terminale suit le programme de 2019 ; le programme
# de 2026 (BO n° 14 du 2-4-2026) ne s'applique qu'a la rentree 2027-2028. -ProgrammeTle
# ne change pas le programme reel : il fixe ce que dit la memoire du profil.
#
# Sans terminal et sans option de selection, seul le tuteur « lycee » est installe :
# rien d'autre n'est plus installe par defaut.
# LYCEE_SELECT_INPUT=fichier : lit les reponses du menu dans ce fichier au lieu de
# la console ; definie, la variable ouvre le menu meme sans terminal (tests, CI).
param(
    [switch]$SkillOnly,
    [switch]$DryRun,
    [switch]$PruneSkills,
    [switch]$All,
    [string]$Subjects = '',
    [string]$Years = '',
    [string]$Preset = 'subjects.txt',
    [string]$ProgrammeTle = '2019',
    [string]$Annee = '2026-2027'
)

if ($ProgrammeTle -ne '2026' -and $ProgrammeTle -ne '2019') {
    Write-Host 'X -ProgrammeTle attend « 2026 » (rentree 2027-2028) ou « 2019 » (programme en vigueur pour une terminale de l''annee scolaire installee)'
    exit 2
}
if ($Annee -notmatch '^\d{4}-\d{4}$') {
    Write-Host 'X -Annee attend une annee scolaire de la forme AAAA-AAAA'
    exit 2
}

$ErrorActionPreference = 'Stop'
$RepoDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$SkillSrc = Join-Path $RepoDir 'skill'
$SkillName = 'programmes-lycee-france'
$Utf8 = New-Object System.Text.UTF8Encoding($false)

function Say($m) { Write-Host $m }

# Lance depuis un shell de profil, HERMES_HOME vaut "...\\hermes\\profiles\\<nom>" :
# ce n'est pas la racine des donnees. On remonte alors d'un cran (avant "profiles").
function Resolve-DataDir($path) {
    if (-not $path) { return $path }
    $p = $path.TrimEnd('\', '/')
    if ($p -match '^[A-Za-z]:$') { return $p }
    $parent = Split-Path -Parent $p
    if ($parent -and (Split-Path -Leaf $parent) -eq 'profiles') { return (Split-Path -Parent $parent) }
    return $p
}

# ---------------------------------------------------------------- 1. le CLI
$hermes = Get-Command hermes -ErrorAction SilentlyContinue
if (-not $hermes) {
    Say "X La commande 'hermes' est introuvable dans le PATH."
    Say ""
    Say "  Cette installation passe par le CLI Hermes (le moteur des profils)."
    Say "  Installe Hermes d'abord : https://hermes-agent.nousresearch.com/docs"
    Say "  Ou suis la section « Installation manuelle » du README."
    exit 1
}
Say "OK hermes : $($hermes.Source)"

# ------------------------------------------------------- 2. répertoire données
# HERMES_HOME est la variable réelle du CLI ; HERMES_DATA_DIR reste acceptée comme override du script.
$data = if ($env:HERMES_HOME) { $env:HERMES_HOME } else { $env:HERMES_DATA_DIR }
if (-not $data) {
    $line = (& hermes profile show default 2>$null | Select-String -Pattern '^Path:\s*(.+)$' | Select-Object -First 1)
    if ($line) { $data = $line.Matches[0].Groups[1].Value.Trim() }
}
$data = Resolve-DataDir $data
if (-not $data) {
    foreach ($c in @("$env:USERPROFILE\.hermes", "$env:LOCALAPPDATA\hermes", "$env:APPDATA\hermes")) {
        $c = Resolve-DataDir $c
        if (Test-Path $c) { $data = $c; break }
    }
}
if (-not $data -or -not (Test-Path $data)) {
    Say "X Impossible de localiser le répertoire de données Hermes."
    Say "  Lance : hermes profile show default  puis reporte la ligne 'Path:'"
    exit 1
}
Say "OK donnees Hermes : $data"

$SkillsDir   = Join-Path $data 'skills'
$ProfilesDir = Join-Path $data 'profiles'

# ------------------------------------------- 3. preset et selection des matieres
# Rien n'est plus installe par defaut : -All, -Subjects, ou le menu interactif.
# Classe deduite du suffixe du slug (vide pour le tuteur).
function Get-Classe($slug) {
    if ($slug -like '*-seconde') { return 'seconde' }
    if ($slug -like '*-1ere') { return '1ere' }
    if ($slug -like '*-terminale') { return 'terminale' }
    return ''
}
function Get-ClasseLibelle($classe) {
    switch ($classe) {
        'seconde' { return 'seconde générale' }
        '1ere' { return '1ère générale' }
        'terminale' { return 'terminale générale' }
        default { return 'lycée général' }
    }
}
# Mention de programme pour la terminale : deux programmes coexistent (2019 en vigueur,
# 2026 a partir de la rentree 2027-2028).
function Get-ProgNote($slug) {
    if ((Get-Classe $slug) -ne 'terminale') { return '' }
    if ($ProgrammeTle -eq '2026') { return '2026 (arrêté du 26-2-2026, applicable à la rentrée 2027-2028)' }
    return "2019 (arrêté du 19-7-2019, en vigueur pour la terminale $Annee)"
}
function Get-ProgWarn($slug) {
    if ((Get-Classe $slug) -ne 'terminale') { return '' }
    if ($ProgrammeTle -ne '2026') { return '' }
    return "en $Annee, la terminale suit le programme de 2019 (arrêté du 19-7-2019) ; le programme de 2026 ne s'applique qu'à la rentrée 2027-2028. Ne pas enseigner une notion de 2026 comme étant au programme cette année."
}

# Un profil non selectionne n'est ni cree, ni rafraichi, ni supprime.
# preset : mot-cle du depot (« scientifique ») ou chemin ; meme repli que install.sh
# (toute autre valeur est traitee comme un chemin).
$PresetName = if ($Preset -eq 'scientifique') { 'subjects-scientifique.txt' } else { $Preset }
$PresetPath = if ([System.IO.Path]::IsPathRooted($PresetName)) { $PresetName } else { Join-Path $RepoDir $PresetName }
if (-not (Test-Path $PresetPath)) { Say "X preset introuvable : $PresetPath"; exit 2 }
$rows = Get-Content $PresetPath -Encoding UTF8 |
        Where-Object { $_ -and -not $_.StartsWith('#') }

$PresetSlugs = @(); $PresetLabels = @(); $PresetStatuts = @()
foreach ($row in $rows) {
    $f = $row.TrimEnd("`r") -split "`t"
    if ($f.Count -lt 2 -or -not $f[0]) { continue }
    $PresetSlugs += $f[0]; $PresetLabels += $f[1]
    $st = 'verifie'
    if ($f.Count -ge 5 -and $f[4]) { $st = $f[4] }
    $PresetStatuts += $st
}

$Selected = @()
function Test-InPreset($slug) { return ($PresetSlugs -contains $slug) }
# ordonne selon le registre et dedoublonne
function Set-Selection($picked) { $script:Selected = @($PresetSlugs | Where-Object { $picked -contains $_ }) }
# fiche sourcee (verifie) ou emplacement reserve (non-verifie)
function Test-Verifie($slug) {
    $i = [array]::IndexOf($PresetSlugs, $slug)
    if ($i -lt 0) { return $true }
    return ($PresetStatuts[$i] -eq 'verifie')
}
function Get-StatutSuffix($slug) { if (Test-Verifie $slug) { return '' } else { return ' (non vérifié)' } }
# « a » et -All installent les fiches sourcees seulement
function Get-VerifiedSlugs { return @($PresetSlugs | Where-Object { Test-Verifie $_ }) }
function Get-ClassesDisplay($years) {
    $out = @()
    foreach ($y in $years) {
        switch ($y) {
            'seconde' { $out += 'seconde' }
            '1ere' { $out += 'première' }
            'terminale' { $out += 'terminale' }
        }
    }
    return ($out -join ', ')
}
function Show-UnverifiedWarning($slugs) {
    foreach ($s in $slugs) {
        if (-not $s -or $s -eq 'lycee') { continue }
        if (Test-Verifie $s) { continue }
        Say "  ! $s - non verifie : la fiche ne contient aucun programme. Ne pas s'en servir comme reference."
    }
}
# ------------------------------------------------- annees, programme, matieres
# $Years : classes demandees, dans l'ordre du lycee (seconde, 1ere, terminale).
# Vide = aucune annee choisie, donc le tuteur seul.
# le param s'appelle -Years (§ variable $Years, typée [string]) : l'état de sélection
# vit dans $script:SelYears, sinon PowerShell reconvertirait le tableau en chaîne.
$script:SelYears = @()
if ($Years) {
    $YearsList = @($Years -split '[,;\s]+' | Where-Object { $_ })
    foreach ($y in $YearsList) {
        if ($y -notin @('seconde', '1ere', 'terminale')) {
            Say "X -Years : classe inconnue « $y » (seconde, 1ere, terminale)"
            exit 2
        }
    }
    $script:SelYears = @('seconde', '1ere', 'terminale') | Where-Object { $YearsList -contains $_ }
    if ($YearsList.Count -gt 0 -and $script:SelYears.Count -eq 0) {
        Say "X -Years : aucune classe reconnue dans « $Years »"
        exit 2
    }
}
function Test-Year($y) { return ($script:SelYears -contains $y) }
function Get-YearsDisplay {
    $out = @()
    foreach ($y in $script:SelYears) {
        switch ($y) {
            'seconde' { $out += 'seconde' }
            '1ere' { $out += 'première' }
            'terminale' { $out += 'terminale' }
        }
    }
    return ($out -join ', ')
}
# « maths », « maths:terminale », « lycee-maths-seconde » -> slugs du registre.
# Un nom sans classe s'applique a chaque annee choisie (1ere si aucune).
function Get-SlugsForToken($tok) {
    $t = ($tok + '').Replace(':', '-')
    if ($t -like 'lycee-*') { $t = $t.Substring(6) }
    $c = ''
    foreach ($suf in @('seconde', '1ere', 'terminale')) {
        if ($t -like "*-$suf") {
            $c = $suf
            $t = $t.Substring(0, $t.Length - $suf.Length - 1)
            break
        }
    }
    if (-not $t) { return @() }
    if ($c) {
        if (Test-InPreset "lycee-$t-$c") { return @("lycee-$t-$c") }
        return @()
    }
    $ys = if ($script:SelYears.Count -gt 0) { $script:SelYears } else { @('1ere') }
    return @($ys | ForEach-Object { "lycee-$t-$_" } | Where-Object { Test-InPreset $_ })
}
function Get-ProgLabel {
    if ($script:ProgrammeTle -eq '2019') { return "2019 (arrêté du 19-7-2019, en vigueur pour la terminale $Annee)" }
    return '2026 (arrêté du 26-2-2026, applicable à la rentrée 2027-2028)'
}

function Show-YearsMenu {
    Say ""
    Say "Annees a installer :"
    Say "  1  seconde"
    Say "  2  1ère"
    Say "  3  terminale"
    Say ""
    Say "Numeros separes par des virgules (ex. : 1,3) ; « a » = les trois ;"
    Say "Entree seule = aucune annee, donc le tuteur seul."
}
function Apply-Years($ans) {
    $a = ($ans + '').Trim()
    if ($a -eq '') { $script:SelYears = @(); return $true }
    if ($a -match '^(?i)(a|all)$') { $script:SelYears = @('seconde', '1ere', 'terminale'); return $true }
    $out = @()
    foreach ($tok in ($a -split '[,;\s]+' | Where-Object { $_ })) {
        switch ($tok) {
            '1' { $out += 'seconde' }
            '2' { $out += '1ere' }
            '3' { $out += 'terminale' }
            default { Say "  X entree inconnue : $tok (1 = seconde, 2 = 1ere, 3 = terminale, a = les trois)"; return $false }
        }
    }
    $script:SelYears = @('seconde', '1ere', 'terminale') | Where-Object { $out -contains $_ }
    return $true
}

function Show-ProgMenu {
    Say ""
    Say "Programme de terminale :"
    Say "  1  programme 2026 - publie au BO du 2 avril 2026, applicable a la rentree 2027-2028"
    Say "  2  programme 2019 - en vigueur pour la terminale en $Annee"
    Say ""
    Say "Ce choix ne change pas le programme reel : il change ce que la memoire du profil affirme."
}
function Apply-Prog($ans) {
    switch (($ans + '').Trim()) {
        '' { $script:ProgrammeTle = '2019'; return $true }
        '1' { $script:ProgrammeTle = '2026'; return $true }
        '2026' { $script:ProgrammeTle = '2026'; return $true }
        '2' { $script:ProgrammeTle = '2019'; return $true }
        '2019' { $script:ProgrammeTle = '2019'; return $true }
        default { Say "  X entree inconnue : $ans (1 = programme 2026, 2 = programme 2019)"; return $false }
    }
}

# matieres proposees : celles des annees choisies, dans l'ordre du registre
$script:MatList = @()
function Build-MatList { $script:MatList = @($PresetSlugs | Where-Object { $_ -ne 'lycee' -and (Test-Year (Get-Classe $_)) }) }
function Show-MatMenu {
    Say ""
    Say ("Matieres pour " + (Get-YearsDisplay) + " :")
    $i = 1
    foreach ($s in $script:MatList) {
        $j = [array]::IndexOf($PresetSlugs, $s)
        Say ("  {0,2}  {1,-40} {2}{3}" -f $i, $s, $PresetLabels[$j], (Get-StatutSuffix $s))
        $i++
    }
    Say ""
    Say "Numeros ou matieres separes par des virgules ; une matiere sans classe (ex. : maths)"
    Say "s'applique a chaque annee choisie ; « a » = toutes les matieres verifiees de ces annees ;"
    Say "Entree seule = tuteur seul. « (non verifie) » = fiche sans programme : a choisir sciemment."
}
# reponse -> $Selected ; $false si une entree est inconnue (selection inchangee)
function Apply-Mats($ans) {
    $a = ($ans + '').Trim()
    if ($a -eq '') { $script:Selected = @('lycee'); return $true }
    if ($a -match '^(?i)(a|all)$') {
        $picked = @($script:MatList | Where-Object { Test-Verifie $_ })
        if (Test-InPreset 'lycee') { $picked += 'lycee' }
        Set-Selection $picked
        return $true
    }
    $picked = @()
    foreach ($tok in ($a -split '[,;\s]+' | Where-Object { $_ })) {
        if ($tok -match '^\d+$') {
            $i = [int]$tok - 1
            if ($i -lt 0 -or $i -ge $script:MatList.Count) { Say "  X numero hors liste : $tok"; return $false }
            $picked += $script:MatList[$i]
        } else {
            $cands = @(Get-SlugsForToken $tok)
            if ($cands.Count -eq 0) { Say "  X matiere inconnue : $tok (pour $(Get-YearsDisplay))"; return $false }
            $picked += $cands
        }
    }
    if (Test-InPreset 'lycee') { $picked += 'lycee' }
    Set-Selection $picked
    return $true
}

# LYCEE_SELECT_INPUT (fichier de reponses) remplace Read-Host : c'est ce qui permet
# de tester le menu sans console interactive. Une reponse par ligne, dans l'ordre des
# menus : annees, programme si la terminale est choisie, matieres, confirmation.
$SelectInput = $env:LYCEE_SELECT_INPUT
$AnswerFromFile = [bool]($SelectInput -and (Test-Path $SelectInput))
$AnswerQueue = @(); $AnswerIndex = 0
if ($AnswerFromFile) { $AnswerQueue = @(Get-Content $SelectInput -Encoding UTF8) }

function Read-Answer($prompt) {
    if ($AnswerFromFile) {
        $a = if ($AnswerIndex -lt $AnswerQueue.Count) { $AnswerQueue[$AnswerIndex] } else { '' }
        $script:AnswerIndex++
        return ($a + '').Trim()
    }
    return ((Read-Host $prompt) + '').Trim()
}

if ($SkillOnly) {
    # -SkillOnly n'installe aucun profil : rien a selectionner
} elseif ($Subjects) {
    if ($script:SelYears.Count -eq 0) { $script:SelYears = @('1ere') }   # sans -Years, un nom de matiere reste la 1ere
    $picked = @()
    foreach ($tok in ($Subjects -split '[,;\s]+' | Where-Object { $_ })) {
        $cands = @(Get-SlugsForToken $tok)
        if ($cands.Count -eq 0) {
            Say "X matiere inconnue : $tok"
            Say ("  Avec -Years " + (Get-YearsDisplay) + ", valeurs acceptees : " + ((@($PresetSlugs) | Where-Object { Test-Year (Get-Classe $_) }) -join ' '))
            exit 2
        }
        $picked += $cands
    }
    if (Test-InPreset 'lycee') { $picked += 'lycee' }
    Set-Selection $picked
} elseif ($All) {
    $picked = @($PresetSlugs | Where-Object {
        $_ -ne 'lycee' -and (Test-Verifie $_) -and ($script:SelYears.Count -eq 0 -or (Test-Year (Get-Classe $_)))
    })
    if (Test-InPreset 'lycee') { $picked += 'lycee' }
    Set-Selection $picked
} elseif ($AnswerFromFile -or (-not [Console]::IsInputRedirected)) {
    Show-YearsMenu
    while (-not (Apply-Years (Read-Answer 'Annees : '))) { Say ""; Show-YearsMenu }
    if (Test-Year 'terminale') {
        Show-ProgMenu
        while (-not (Apply-Prog (Read-Answer 'Programme de terminale [1] : '))) { Say ""; Show-ProgMenu }
    }
    if ($script:SelYears.Count -gt 0) {
        Build-MatList
        Show-MatMenu
        while (-not (Apply-Mats (Read-Answer 'Matieres : '))) { Say ""; Show-MatMenu }
    } else {
        $script:Selected = @('lycee')
    }
    Say ""
    Say ("Profils a installer : " + ($Selected -join ' '))
    if (Test-Year 'terminale') { Say ("Programme de terminale : " + (Get-ProgLabel)) }
    if ((Read-Answer 'Confirmer (o/N) ? ') -notmatch '^(?i)(o|oui|y)$') {
        Say "Annule : rien n'a ete ecrit."
        exit 0
    }
} elseif ($script:SelYears.Count -gt 0) {
    # -Years seul, sans console : toutes les matieres verifiees de ces classes
    $picked = @($PresetSlugs | Where-Object { $_ -ne 'lycee' -and (Test-Verifie $_) -and (Test-Year (Get-Classe $_)) })
    if (Test-InPreset 'lycee') { $picked += 'lycee' }
    Set-Selection $picked
} else {
    $script:Selected = @('lycee')
    Say "Sans terminal ni option de selection, seul le tuteur « lycee » est installe."
    Say "  Tout installer        : .\install.ps1 -All"
    Say "  Une classe            : .\install.ps1 -Years seconde -Subjects maths,svt"
    Say "  Choisir des matieres  : .\install.ps1 -Subjects maths,svt"
}
if (-not $Selected -or $Selected.Count -eq 0) { $script:Selected = @('lycee') }
Say ""
Say ("Selection : " + ($Selected -join ' '))
Show-UnverifiedWarning $Selected

# Ne garde que le skill du kit dans un profil : toujours a la creation,
# seulement avec -PruneSkills sur un profil existant (meme regle que install.sh).
function Remove-OtherSkills($profilePath) {
    $slug = Split-Path -Leaf $profilePath
    if ($DryRun) { Say "   [dry-run] retirer les autres skills de $slug"; return }
    $skillsPath = Join-Path $profilePath 'skills'
    New-Item -ItemType Directory -Force -Path $skillsPath | Out-Null
    # retire chaque skill sauf le notre et les essentiels, .archive preserve
    $keep = @($SkillName, 'hermes-agent')
    Get-ChildItem $skillsPath -Recurse -Filter 'SKILL.md' -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Directory.Name -notin $keep -and $_.FullName -notmatch '\\\.archive\\' } |
        ForEach-Object { Remove-Item -Recurse -Force $_.Directory.FullName }
    # deux passes : supprimer une categorie vide peut vider son parent
    Get-ChildItem $skillsPath -Directory -Recurse -ErrorAction SilentlyContinue |
        Sort-Object { $_.FullName.Length } -Descending |
        Where-Object { -not (Get-ChildItem $_.FullName -Force) } |
        Remove-Item -Force -ErrorAction SilentlyContinue
    Get-ChildItem $skillsPath -Directory -Recurse -ErrorAction SilentlyContinue |
        Sort-Object { $_.FullName.Length } -Descending |
        Where-Object { -not (Get-ChildItem $_.FullName -Force) } |
        Remove-Item -Force -ErrorAction SilentlyContinue
    # categorie videe : il ne reste que son DESCRIPTION.md
    Get-ChildItem $skillsPath -Directory -ErrorAction SilentlyContinue |
        Where-Object {
            $items = @(Get-ChildItem $_.FullName -Force -ErrorAction SilentlyContinue)
            ($items.Count -eq 0) -or ($items.Count -eq 1 -and $items[0].Name -eq 'DESCRIPTION.md')
        } |
        Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
    # opt-out documente : sans ce marqueur (a la racine du profil), `hermes update`
    # re-seme les skills livres avec Hermes a chaque mise a jour.
    [System.IO.File]::WriteAllText((Join-Path $profilePath '.no-bundled-skills'),
        "Profil matiere : seul le skill $SkillName est installe volontairement.`n", $Utf8)
    # `pdf` est declare en related_skills du kit : le garder (le remettre si absent)
    if (-not (Test-Path (Join-Path $skillsPath 'pdf'))) {
        $pdfMd = Get-ChildItem $SkillsDir -Recurse -Filter 'SKILL.md' -File -ErrorAction SilentlyContinue |
                 Where-Object { $_.Directory.Name -eq 'pdf' } | Select-Object -First 1
        if ($pdfMd) { Copy-Item -Recurse -Force $pdfMd.Directory.FullName (Join-Path $skillsPath 'pdf') }
    }
}

# ------------------------------------------------------------- 4. le skill
Say ""
Say "-- Skill $SkillName"
$target = Join-Path $SkillsDir $SkillName
if (-not $DryRun) {
    New-Item -ItemType Directory -Force -Path $SkillsDir | Out-Null
    if (Test-Path $target) { Remove-Item -Recurse -Force $target }
    Copy-Item -Recurse -Force $SkillSrc $target
}
Say "   -> $target"

if ($SkillOnly) { Say ""; Say "Fait (skill seul)."; exit 0 }

# ----------------------------------------------------------- 5. les profils
# classes reellement installees : sert au NIVEAU du tuteur, qui n'a pas de classe
$ClassesInstalled = @('seconde', '1ere', 'terminale') | Where-Object { (($Selected | ForEach-Object { Get-Classe $_ }) -contains $_) }

Say ""
Say "-- Profils par matiere"
$created = 0; $skipped = 0; $refreshed = 0; $failed = 0

foreach ($row in $rows) {
    $f = $row.TrimEnd("`r") -split "`t"
    if ($f.Count -lt 4) { continue }
    $slug = $f[0]; $label = $f[1]; $fiche = $f[2]; $desc = $f[3]
    $statut = if ($f.Count -ge 5) { $f[4] } else { 'verifie' }
    $p = Join-Path $ProfilesDir $slug

    # hors selection : ni cree, ni rafraichi, ni supprime
    if (-not ($Selected -contains $slug)) { continue }

    # Alias de la convention : un profil 1ere cree avant elle s'appelle lycee-<matiere>.
    # S'il existe et que lycee-<matiere>-1ere n'existe pas, c'est lui la 1ere installee :
    # skill rafraichi, aucun renommage, aucun doublon.
    $legacy = ''
    if ($slug -like '*-1ere') {
        $cand = $slug -replace '-1ere$', ''
        if ((Test-Path (Join-Path $ProfilesDir $cand)) -and -not (Test-Path $p)) {
            $legacy = $cand
            $p = Join-Path $ProfilesDir $legacy
        }
    }

    if (Test-Path $p) {
        # profil existant : SOUL et memoire intacts, mais le skill est remis a jour
        if ($DryRun) {
            Say "   [dry-run] rafraichir le skill dans $slug"
        } else {
            $psk0 = Join-Path $p "skills\$SkillName"
            New-Item -ItemType Directory -Force -Path (Join-Path $p 'skills') | Out-Null
            if (Test-Path $psk0) { Remove-Item -Recurse -Force $psk0 }
            Copy-Item -Recurse -Force $SkillSrc $psk0
        }
        if ($PruneSkills) { Remove-OtherSkills $p }
        if ($legacy) {
            Say "   = $slug (deja present sous le nom historique $legacy - skill rafraichi, SOUL et memoire intacts)"
        } else {
            Say "   = $slug (deja present - skill rafraichi, SOUL et memoire intacts)"
        }
        $skipped++; $refreshed++; continue
    }
    if ($DryRun) {
        $extra = ''
        if ((Get-Classe $slug) -eq 'terminale') { $extra = " (programme $ProgrammeTle)" }
        Say "   [dry-run] creer $slug - $label$extra$(Get-StatutSuffix $slug)"
        $created++
        continue
    }

    & hermes profile create $slug --clone --no-alias --description $desc 2>&1 | Out-Null
    if (-not (Test-Path $p)) { Say "   X $slug - echec de creation"; $failed++; continue }

    New-Item -ItemType Directory -Force -Path (Join-Path $p 'skills'),
        (Join-Path $p 'memories'), (Join-Path $p 'home\references') | Out-Null

    # le profil eleve ne recoit QUE ce skill : --clone copie tous les skills du
    # profil source (perso), on les retire - sans toucher au skill du kit ni a hermes-agent.
    Remove-OtherSkills $p

    $psk = Join-Path $p "skills\$SkillName"
    if (-not (Test-Path $psk)) { Copy-Item -Recurse -Force $SkillSrc $psk }

    $soul = @"

---

## Domaine : $label — $(Get-ClasseLibelle (Get-Classe $slug))

Tu es le professeur attitré de **$label** pour un élève de $(Get-ClasseLibelle (Get-Classe $slug)) (année scolaire $Annee).

"@
    if (-not (Test-Verifie $slug)) {
        $soul += "> **PROGRAMME NON VÉRIFIÉ.** Aucune source officielle n'a été ouverte pour cette matière`n"
        $soul += "> dans cette classe. La fiche ``references/matieres/$fiche`` ne contient aucun contenu de programme.`n"
        $soul += "> Dis-le à l'élève dès la première réponse : tu peux l'aider sur la méthode et les`n"
        $soul += "> compétences générales, mais tu ne peux pas garantir qu'une notion est au programme.`n`n"
    }
    if ($fiche -ne '—') {
        $soul += "Fiche de référence à charger en premier : ``references/matieres/$fiche`` du skill ``$SkillName`` (charge le skill avec skill_view, puis lis cette fiche avant de répondre sur le fond).`n`n"
    } else {
        $soul += "Tu es le tuteur général : tu réponds aux questions de méthode et d'orientation, et tu renvoies vers le profil matière concerné pour le contenu.`n`n"
    }
    $soul += @"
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
- Hors matière → une ligne : « pour ça, demande au profil ``lycee-<matière>`` » (ou ``lycee`` pour
  l'orientation générale).
- Pas de diagnostic d'orientation définitif, pas de conseil médical.

### Mémoire

- Note ce qui aide vraiment : chapitres déjà vus, difficultés récurrentes, formats d'exercices du
  prof, dates de contrôles. Ne recopie pas le contenu des cours.

"@
    [System.IO.File]::AppendAllText((Join-Path $p 'SOUL.md'), $soul, $Utf8)

    $mem = Join-Path $p 'memories\MEMORY.md'
    if (-not (Test-Path $mem) -or (Get-Item $mem).Length -eq 0) {
        # le tuteur general n'a pas de fiche matiere
        if ($fiche -eq '—') {
            $niveau = if ($ClassesInstalled) { "classes installées : $(Get-ClassesDisplay $ClassesInstalled) (année scolaire $Annee)" } else { "lycée général, année scolaire $Annee" }
            $txt = "NIVEAU : $niveau.`n§`nRÔLE : tuteur général — méthode de travail et orientation ; renvoie au profil matière pour le contenu.`n"
        } else {
            $txt = "NIVEAU : $(Get-ClasseLibelle (Get-Classe $slug)), année scolaire $Annee.`n§`nMATIÈRE : $label — fiche references/matieres/$fiche du skill $SkillName.`n"
            $prog = Get-ProgNote $slug
            if ($prog) { $txt += "PROGRAMME : $prog`n" }
            $warn = Get-ProgWarn $slug
            if ($warn) { $txt = "ATTENTION : $warn`n§`n" + $txt }
        }
        [System.IO.File]::WriteAllText($mem, $txt, $Utf8)
    }

    Say "   + $slug - $label$(Get-StatutSuffix $slug)"
    if (Get-ProgNote $slug) { Say "     programme $(Get-ProgNote $slug)" }
    $created++
}

# ------------------------------------------------------------ 6. récapitulatif
Say ""
Say "-----------------------------------------------"
Say "skill   : $target"
Say "profils : $created cree(s), $skipped deja present(s) dont $refreshed skill(s) rafraichi(s), $failed echec(s)"
Say ""
if (-not $DryRun) {
    Say "Lancer un profil :"
    Say '  hermes -p lycee-maths chat'
    Say '  hermes -p lycee-maths-seconde chat -q "explique les vecteurs avec un exemple"'
    Say ""
    Say "Verifier : hermes profile list"
}
if ($failed -gt 0) { exit 1 }
