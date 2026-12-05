# Révision Concentrée

Application macOS (SwiftUI, macOS 14+) qui organise vos révisions à partir d'une **roadmap** importée en JSON. Chaque section de votre cours alterne une phase de **révision** et une phase de **précis** (restitution de mémoire), séparées par une **pause**. La caméra vérifie que vous restez concentré : pendant les phases de travail, si vous vous déconcentrez, le minuteur se met en pause automatiquement.

## 1. Présentation

### Fonctionnalités

- **Roadmap de révision** importée depuis un fichier `roadmap.json` : sections successives, chacune en deux phases.
  - **RÉVISION** : le document s'ouvre automatiquement aux pages de la section.
  - **PRÉCIS** : le document est flouté et vous restituez le contenu de mémoire, dans l'onglet Précis, selon la consigne donnée.
  - **PAUSE** : une pause (`pause_entre_sections_min`) avant la section suivante. La détection de concentration est désactivée pendant les pauses.
- **Passage automatique** d'une phase à la suivante, jusqu'à la fin de la roadmap.
- **Pause automatique** pendant les phases de travail si :
  - aucun visage n'est détecté pendant plus de 3 secondes ;
  - un téléphone est visible pendant plus de 2 secondes ;
  - la tête est fortement baissée pendant plus de 2 secondes (option désactivable).
- **Reprise automatique** après 2 secondes de concentration retrouvée.
- **Alertes** :
  - notification au début de chaque phase ;
  - compte à rebours géant de 10 à 1, avec un bip par seconde et un bip long à zéro.
- **Bandeau de session** : matière, « Section 2/6 : titre », badge de phase (RÉVISION bleu, PRÉCIS violet, PAUSE vert), temps accordé et restant, progression globale. Le bandeau clignote en orange pendant les 10 dernières secondes d'une phase.
- **Notes et précis** sauvegardés automatiquement, un fichier Markdown par matière.
- **Export de la fiche de révision** (tous les précis) en Markdown ou en PDF.
- **Récapitulatif** en fin de roadmap.
- **Enregistrement vidéo** optionnel au format `.mov`, dans le dossier de votre choix.

### Confidentialité

Tout le traitement est **local** : Vision, Core ML, AVFoundation, PDFKit et les notifications système tournent sur votre Mac. **Aucune image et aucune vidéo ne sont envoyées en ligne.**

## 2. Format de la roadmap (`roadmap.json`)

Le fichier est validé à l'import. En cas d'erreur, l'application indique **le champ fautif** et le message correspondant ; les avertissements (document introuvable, durée totale incohérente) n'empêchent pas l'import.

### Clés du fichier

| Clé | Type | Obligatoire | Règle de validation |
|---|---|---|---|
| `matiere` | texte | oui | Non vide. |
| `duree_totale_min` | entier | oui | Au moins 1 minute. Un avertissement s'affiche si l'écart avec la durée calculée dépasse 10 %. |
| `pause_entre_sections_min` | entier | oui | Zéro ou plus (0 = pas de pause). Une pause est prévue entre deux sections, pas après la dernière. |
| `sections` | liste | oui | Non vide. |
| `ordre` | entier | oui | Unique dans la roadmap. |
| `titre` | texte | oui | Non vide. |
| `document` | texte | oui | Nom de fichier relatif au dossier du `roadmap.json`, ou chemin absolu. Extension parmi : `pdf`, `png`, `jpg`, `jpeg`, `heic`, `tiff`, `gif`, `txt`, `md`. Un avertissement s'affiche si le document est introuvable. |
| `pages` | liste d'entiers | oui | `[début, fin]` ou `[page]`, avec début ≤ fin. |
| `difficulte` | texte | oui | `facile`, `moyenne` ou `difficile`. |
| `duree_revision_min` | entier | oui | Au moins 1 minute. |
| `duree_precis_min` | entier | oui | Au moins 1 minute. |
| `objectifs` | liste de textes | oui | Un avertissement s'affiche si la liste est vide. |
| `consigne_precis` | texte | oui | Non vide. |

La durée calculée d'une roadmap est la somme des phases RÉVISION et PRÉCIS de toutes les sections, plus `pause_entre_sections_min` pour chaque pause entre deux sections.

### Exemple court

```json
{
  "matiere": "Comptabilité générale",
  "duree_totale_min": 20,
  "pause_entre_sections_min": 5,
  "sections": [
    {
      "ordre": 1,
      "titre": "Les principes comptables",
      "document": "cours_compta.pdf",
      "pages": [1, 12],
      "difficulte": "facile",
      "duree_revision_min": 15,
      "duree_precis_min": 5,
      "objectifs": [
        "Définir l'objet de la comptabilité générale"
      ],
      "consigne_precis": "Sans regarder le cours, écrivez en 5 à 8 lignes les principes comptables fondamentaux."
    }
  ]
}
```

Un fichier complet est fourni dans `Exemples/roadmap_exemple.json` : cinq sections, dont une qui pointe vers une image (`schema_bilan.png`) et une qui pointe vers un `.txt` (`lexique_compta.txt`). Sa durée totale annoncée (`duree_totale_min` = 139) correspond à la durée calculée. Le fichier `Exemples/lexique_compta.txt` est le document utilisé par la section « Lexique comptable » de cet exemple.

> **Conseil :** placez les documents (PDF, images, `.txt`) **dans le même dossier que le `roadmap.json`**. Les noms relatifs seront alors résolus sans intervention, et l'application n'aura pas à vous demander d'autorisation d'accès.

## 3. Déroulement d'une session

1. **Importer** : ouvrez le fichier `roadmap.json` avec **Cmd+O**. L'application valide le fichier et affiche les erreurs ou avertissements éventuels.
2. **Démarrer** : appuyez sur **Espace** ou sur le bouton Démarrer. La première phase RÉVISION commence, le document s'ouvre à la première page de la section.
3. **Phases** : la session enchaîne RÉVISION, PRÉCIS puis PAUSE pour chaque section. Une notification marque le début de chaque phase. Pendant les 10 dernières secondes, le compte à rebours et les bips vous préviennent.
4. **Section suivante** : vous pouvez passer à la section suivante à tout moment.
5. **Documents inaccessibles** : si l'application ne peut pas lire les documents (sandbox), elle vous demande d'autoriser le dossier du `roadmap.json`. Cette autorisation n'est demandée qu'une fois, puis mémorisée.
6. **Récapitulatif** : à la fin de la dernière section, un écran récapitulatif présente la session.
7. **Export de la fiche** : exportez tous les précis en un seul document, en Markdown ou en PDF (voir section 10, « Export de la fiche de révision »).

## 4. Arborescence

```
project.yml
README.md
.gitignore
Exemples/
├── roadmap_exemple.json             # Roadmap complète d'exemple (comptabilité)
└── lexique_compta.txt               # Document d'exemple pour la section « Lexique »
Scripts/
└── exporter_modele_yolo.sh          # Exporte yolov8n en modèle Core ML
RevisionConcentree/
├── App/
│   ├── RevisionConcentreeApp.swift  # Point d'entrée, menus et raccourcis
│   └── Constantes.swift             # Délais, seuils, alertes et clés de préférences
├── Modeles/
│   ├── EtatConcentration.swift       # Types d'état, raisons et résultat d'analyse
│   ├── MachineEtatConcentration.swift # Logique des délais anti-faux-positifs
│   └── Roadmap.swift                 # Roadmap, sections, difficultés et phases
├── Services/
│   ├── CameraManager.swift           # Capture caméra et enregistrement .mov
│   ├── DetecteurConcentration.swift  # Visage, inclinaison de tête et téléphone (Vision)
│   ├── DetecteurTelephone.swift      # Chargement et exécution du modèle Core ML
│   ├── ValidateurRoadmap.swift       # Validation du JSON, erreurs et avertissements
│   ├── GestionnaireDocument.swift    # Accès aux documents et autorisation du dossier
│   ├── GestionnaireNotes.swift       # Notes et précis, sauvegarde et export
│   └── GestionnaireAlertes.swift     # Notifications, bips et son de déconcentration
├── ViewModels/
│   ├── MinuteurPhase.swift           # Décompte de la phase en cours
│   ├── GestionnaireRoadmap.swift     # Import, sections et progression
│   └── CoordinateurRevision.swift    # Chef d'orchestre : phases, concentration, alertes
├── Vues/
│   ├── ContentView.swift             # Fenêtre principale à trois zones
│   ├── EcranAccueilView.swift        # Écran d'accueil et import de la roadmap
│   ├── SuperpositionPauseView.swift  # Message « Veuillez vous reconcentrer »
│   ├── Bandeau/
│   │   └── BandeauSectionView.swift  # Bandeau supérieur : matière, section, phase, temps
│   ├── Superpositions/
│   │   ├── CompteAReboursView.swift  # Compte à rebours géant de 10 à 1
│   │   └── RecapitulatifView.swift   # Récapitulatif de fin de roadmap
│   ├── VoletCamera/
│   │   ├── VoletCameraView.swift         # Volet gauche : caméra, timer et commandes
│   │   ├── ApercuCameraView.swift        # Aperçu vidéo en cercle coloré
│   │   ├── ControlesSessionView.swift    # Démarrer/pause, section suivante, réinitialiser
│   │   ├── StatistiquesSessionView.swift # Temps de concentration, sections terminées
│   │   └── CameraIndisponibleView.swift  # Message si la caméra est inaccessible
│   └── VoletRevision/
│       ├── VoletRevisionView.swift       # Volet droit : document, notes et précis
│       ├── ListeSectionsView.swift       # Liste des sections repliable, avec coches
│       ├── VisionneuseDocumentView.swift # Affichage des images et fichiers texte
│       ├── VisionneusePDFView.swift      # Affichage des PDF (PDFKit)
│       └── EditeurNotesView.swift        # Éditeur de notes et précis en Markdown
├── Ressources/
│   ├── Info.plist                    # Métadonnées et description d'usage de la caméra
│   ├── RevisionConcentree.entitlements # Sandbox, caméra et accès aux fichiers
│   └── Assets.xcassets/              # Icône de l'app et couleur d'accent
└── ModelesML/
    ├── LISEZMOI.md                   # Explication du dossier des modèles
    └── yolov8n.mlpackage             # À ajouter (voir section 6)
RevisionConcentreeTests/
├── MachineEtatConcentrationTests.swift # Délais anti-faux-positifs, reprise et priorités
├── MinuteurPhaseTests.swift            # Décompte, compte à rebours, déconcentration et reprise de phase
├── ValidateurRoadmapTests.swift        # Erreurs bloquantes, avertissements et fichier d'exemple
└── GestionnaireRoadmapTests.swift      # Enchaînement RÉVISION → PRÉCIS → PAUSE, statistiques et progression
```

## 5. Architecture

L'application suit le modèle **MVVM**, avec un coordinateur qui relie les services aux vues :

- **`CameraManager`** gère la session de capture. Il transmet **1 image sur 4** à l'analyse (réglage `intervalleAnalyseImages`) pour économiser le processeur. Il assure aussi l'enregistrement `.mov`, sans audio.
- **`DetecteurConcentration`** analyse les images avec Vision (présence d'un visage, inclinaison de la tête) et s'appuie sur **`DetecteurTelephone`** pour la détection de téléphone.
- **`MachineEtatConcentration`** applique les délais anti-faux-positifs (clignement, mouvement rapide). Elle ne dépend d'aucune interface, ce qui la rend testable seule.
- **`ValidateurRoadmap`** contrôle le fichier `roadmap.json` et produit les erreurs et avertissements.
- **`GestionnaireRoadmap`** importe la roadmap et suit la progression entre sections.
- **`MinuteurPhase`** décompte la phase en cours.
- **`GestionnaireDocument`** ouvre les documents et gère l'autorisation du dossier.
- **`GestionnaireNotes`** sauvegarde les notes et précis, et prépare les exports.
- **`GestionnaireAlertes`** joue les bips et le son de déconcentration, et envoie les notifications.
- **`CoordinateurRevision`** décide des transitions entre phases et relie la concentration, le minuteur et les alertes.

### Flux de données

```
CameraManager --(1 image sur 4)--> DetecteurConcentration --> MachineEtatConcentration
                                                                       |
                                                                       v
GestionnaireRoadmap <--> MinuteurPhase <--> CoordinateurRevision <--> GestionnaireDocument
                                                  |   |   |
                                                  |   |   +--> GestionnaireAlertes
                                                  |   +------> GestionnaireNotes
                                                  v
                          Vues (Bandeau, VoletCamera, VoletRevision, Superpositions)
```

## 6. Intégrer le modèle Core ML de détection de téléphone

La détection de téléphone repose sur un modèle **YOLOv8n** converti en Core ML. Le modèle n'est pas versionné : il faut le générer une fois.

### Prérequis

- Python 3.9 ou plus récent.

### Méthode rapide

```bash
./Scripts/exporter_modele_yolo.sh
```

Le script crée un environnement Python temporaire, exporte le modèle, le place dans `RevisionConcentree/ModelesML/`, puis relance `xcodegen generate` si l'outil est installé.

### Méthode manuelle

```bash
python3 -m venv .venv-yolo
source .venv-yolo/bin/activate
pip install ultralytics coremltools
yolo export model=yolov8n.pt format=coreml nms=True imgsz=640
```

Puis :

1. Copiez `yolov8n.mlpackage` dans `RevisionConcentree/ModelesML/`.
2. Relancez `xcodegen generate` : le modèle est compilé automatiquement en `yolov8n.mlmodelc` et intégré au bundle.

### Points importants

- Le nom du fichier doit correspondre à `Constantes.nomModeleTelephone`, soit **`yolov8n`**.
- L'app utilise la classe COCO **« cell phone »** (index **67**, `Constantes.indexClasseTelephoneCOCO`).
- Les exports **avec** ou **sans** NMS (`nms=True` ou non) sont tous deux gérés.
- Le seuil de confiance se règle avec `Constantes.seuilConfianceTelephone` (valeur par défaut : 0,5).
- Pour une détection plus précise, vous pouvez utiliser **yolov8s** à la place. Le modèle est plus lourd et consomme davantage de CPU.
- **Sans modèle**, l'application fonctionne normalement, mais la détection de téléphone est désactivée. Un message l'indique dans le volet gauche.

> **Licence :** les poids YOLOv8 d'Ultralytics sont distribués sous licence **AGPL-3.0**. Vérifiez que cette licence convient à votre usage avant toute distribution.

## 7. Compiler et lancer

### Prérequis

- macOS 14 ou plus récent.
- Xcode 15 ou plus récent.
- XcodeGen :

```bash
brew install xcodegen
```

### Générer le projet et lancer l'app

```bash
cd "/Users/macbookprom5/dev-project/revison cam detect"
xcodegen generate
open RevisionConcentree.xcodeproj
```

Dans Xcode, appuyez sur **Cmd+R**.

### En ligne de commande

Compilation dans un dossier local `build/` :

```bash
xcodebuild -project RevisionConcentree.xcodeproj -scheme RevisionConcentree \
  -configuration Debug -destination 'platform=macOS' \
  -derivedDataPath build build
```

Lancer l'application compilée :

```bash
open build/Build/Products/Debug/RevisionConcentree.app
```

Pour retrouver le dossier de produits généré dans DerivedData, utilisez :

```bash
xcodebuild -project RevisionConcentree.xcodeproj -scheme RevisionConcentree -showBuildSettings | grep BUILT_PRODUCTS_DIR
```

### Tests

```bash
xcodebuild test -project RevisionConcentree.xcodeproj -scheme RevisionConcentree \
  -configuration Debug -destination 'platform=macOS' -derivedDataPath build
```

Les tests couvrent la machine d'états (`MachineEtatConcentrationTests`), le décompte de phase (`MinuteurPhaseTests`), la validation du JSON (`ValidateurRoadmapTests`) et la progression dans la roadmap (`GestionnaireRoadmapTests`). Ils n'utilisent pas la caméra.

### Signature

Le projet utilise une **signature ad hoc** (`-`), suffisante pour un usage local. Pour distribuer l'app, choisissez une équipe de développement dans les réglages de signature de Xcode.

## 8. Autorisation caméra

- L'application demande l'accès à la caméra **au premier lancement**.
- En cas de refus, un bouton **« Ouvrir les Réglages »** vous emmène dans Réglages Système, section Confidentialité.
- Pour que la demande s'affiche de nouveau, réinitialisez l'autorisation :

```bash
tccutil reset Camera com.revisionconcentree.RevisionConcentree
```

## 9. Réglages fins

Les réglages se trouvent dans `RevisionConcentree/App/Constantes.swift`. Modifiez les valeurs puis recompilez.

### Détection de concentration

| Constante | Valeur par défaut | Effet |
|---|---|---|
| `delaiAbsenceVisage` | 3 s | Durée sans visage avant la pause. Augmenter pour tolérer les absences courtes. |
| `delaiTelephoneDetecte` | 2 s | Durée de visibilité d'un téléphone avant la pause. |
| `delaiTeteBaissee` | 2 s | Durée de tête baissée avant la pause. |
| `delaiReprise` | 2 s | Durée de concentration nécessaire pour reprendre le minuteur. |
| `seuilPitchTeteBaissee` | 0,35 rad (≈ 20°) | Angle au-delà duquel la tête est considérée baissée. **Augmenter** pour réduire les faux positifs. |
| `intervalleAnalyseImages` | 4 | Une image analysée sur N. Augmenter pour économiser le CPU. |
| `seuilConfianceTelephone` | 0,5 | Confiance minimale pour retenir une détection de téléphone. |

### Roadmap, phases et alertes (V2)

| Constante | Valeur par défaut | Effet |
|---|---|---|
| `secondesCompteARebours` | 10 s | Durée du compte à rebours et des bips avant la fin d'une phase. |
| `frequenceBipHz` | 880 Hz | Fréquence des bips. |
| `dureeBipCourt` | 0,12 s | Durée d'un bip par seconde. |
| `dureeBipLong` | 0,6 s | Durée du bip joué à zéro. |
| `volumeBip` | 0,25 | Volume des bips, de 0 à 1. |
| `rayonFlouPrecis` | 28 | Intensité du flou appliqué au document pendant la phase PRÉCIS. |
| `ecartToleranceDureeTotale` | 0,10 (10 %) | Écart toléré entre `duree_totale_min` et la durée calculée avant un avertissement. |

Les clés `dureesSessionMinutes` et `dureeParDefautMinutes` ne servent plus en V2 : les durées sont fournies par la roadmap. Elles sont conservées pour compatibilité.

> **Tête baissée jamais détectée, ou détectée à l'envers ?** La convention de signe du pitch peut varier selon la version de Vision. Si c'est le cas, inversez la comparaison sur le pitch dans la méthode de `RevisionConcentree/Services/DetecteurConcentration.swift` qui utilise `Constantes.seuilPitchTeteBaissee`.

## 10. Raccourcis clavier

| Raccourci | Action |
|---|---|
| Raccourci | Action | Où il est déclaré |
|---|---|---|
| **Cmd+O** | Importer une roadmap (`roadmap.json`). | Menu Fichier |
| **Espace** | Démarrer ou mettre en pause (bouton principal du volet gauche). | Bouton « Démarrer » / « Pause » |
| **Cmd+Retour** | Démarrer / Pause. | Menu Session |
| **Cmd+→** | Section suivante. | Menu Session |
| **Cmd+R** | Réinitialiser toute la roadmap, après confirmation. | Bouton « Réinitialiser » du volet gauche |
| **Cmd+S** | Enregistrer les notes immédiatement. | Éditeur de notes (volet droit) |
| **Cmd+E** | Exporter la fiche de révision en Markdown. | Menu Fichier |
| **Cmd+Shift+E** | Exporter la fiche de révision en PDF. | Menu Fichier |

Le menu Session propose aussi « Réinitialiser », sans raccourci.

### Export de la fiche de révision

- **Markdown** (Cmd+E) : fichier proposé `Fiche de révision - <matière>.md`.
- **PDF** (Cmd+Shift+E) : fichier proposé `Fiche de révision - <matière>.pdf`, au format A4.

Les deux formats contiennent le même contenu :

- un titre « Fiche de révision : <matière> » et la date d'export ;
- pour chaque section, dans l'ordre : le titre « N. titre », une ligne de rappel (difficulté · pages · document), la liste des **Objectifs**, la **consigne** du précis, puis le précis rédigé ou la mention « Précis non rédigé » ;
- un séparateur entre deux sections.

Dans le PDF, la mise en forme est reproduite (titres en gras, consigne en italique), mais le texte des précis est repris tel quel : les symboles Markdown éventuels y restent visibles.

## 11. Où sont stockées les notes

Les notes et précis sont enregistrés dans le conteneur sandbox de l'application, **un fichier par matière** :

```
~/Library/Containers/com.revisionconcentree.RevisionConcentree/Data/Library/Application Support/RevisionConcentree/Notes/<matiere-normalisee>.md
```

### Nom du fichier

Le nom est la matière normalisée : minuscules, accents retirés, caractères non alphanumériques remplacés par un tiret (les tirets consécutifs sont fusionnés, ceux du début et de la fin sont supprimés). Exemple : « Comptabilité générale » devient `comptabilite-generale.md`. Si le résultat est vide, le fichier s'appelle `matiere.md`.

### Structure du fichier

Le fichier commence par un titre et une ligne de mise à jour, puis contient **une rubrique par section**, dans l'ordre de la roadmap :

```markdown
# Comptabilité générale — Notes de révision

> Fichier mis à jour automatiquement par Révision Concentrée le … 

## Section 1 : Les principes comptables

### Notes
<!-- notes:1:debut -->
Mes notes de cours…
<!-- notes:1:fin -->

### Précis
<!-- precis:1:debut -->
Résumé écrit de mémoire…
<!-- precis:1:fin -->
```

- Chaque section a deux sous-titres, **Notes** et **Précis**, suivis de leur texte.
- Les marqueurs sont **exactement** de la forme `<!-- notes:N:debut -->`, `<!-- notes:N:fin -->`, `<!-- precis:N:debut -->` et `<!-- precis:N:fin -->`, où `N` est le numéro de la section.
- Si une section a été retirée de la roadmap, ses textes ne sont pas perdus : ils sont regroupés sous « Sections retirées de la roadmap », dans une rubrique « Ancienne section N ».
- Le fichier n'est créé qu'une fois qu'il contient du texte.

> **Ne supprimez pas ces marqueurs.** L'application relit les notes uniquement grâce à eux. Sans eux, le texte d'une section ne peut plus être rattaché à celle-ci. Vous pouvez en revanche écrire librement des titres Markdown (`#`, `##`…) dans vos notes : ils n'interfèrent pas avec la lecture.

## 12. Dépannage

- **Caméra noire ou aperçu absent**
  - Vérifiez l'autorisation dans Réglages Système → Confidentialité et sécurité → Caméra.
  - Fermez les autres applications qui utilisent la caméra.
  - Réinitialisez l'autorisation avec `tccutil reset Camera com.revisionconcentree.RevisionConcentree`.
- **Roadmap refusée à l'import**
  - Lisez le message d'erreur : il indique le champ fautif.
  - Vérifiez que toutes les clés du tableau de la section 2 sont présentes, et que les nombres et les pages respectent les règles.
- **Document introuvable (avertissement)**
  - Placez le document dans le même dossier que le `roadmap.json`, ou corrigez le chemin.
  - Vérifiez que l'extension figure dans la liste autorisée.
- **Documents inaccessibles (sandbox)**
  - Autorisez le dossier du `roadmap.json` lorsque l'application le demande. Cette autorisation n'est demandée qu'une fois.
- **Modèle non trouvé (« détection de téléphone désactivée »)**
  - Vérifiez que `yolov8n.mlpackage` est bien dans `RevisionConcentree/ModelesML/`.
  - Relancez `xcodegen generate`, puis recompilez.
  - Vérifiez que le nom correspond à `Constantes.nomModeleTelephone`.
- **Faux positifs (pauses intempestives)**
  - Augmentez `delaiAbsenceVisage`, `delaiTelephoneDetecte` ou `delaiTeteBaissee`.
  - Augmentez `seuilPitchTeteBaissee` pour la tête baissée.
  - Augmentez `seuilConfianceTelephone` pour le téléphone.
