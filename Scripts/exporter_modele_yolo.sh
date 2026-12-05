#!/usr/bin/env bash
# Exporte le modèle YOLOv8n en Core ML et le place dans RevisionConcentree/ModelesML/.
#
# Usage : ./Scripts/exporter_modele_yolo.sh
#
# Le script crée un environnement Python temporaire, installe ultralytics et
# coremltools, exporte yolov8n.mlpackage (NMS activé, image 640 px), puis le
# déplace dans le dossier des modèles du projet. Le dossier temporaire est
# supprimé à la sortie, même en cas d'erreur.

set -euo pipefail

# Racine du projet : dossier parent de ce script. Les chemins sont entre
# guillemets car le chemin du projet contient des espaces.
RACINE_PROJET="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DOSSIER_MODELES="$RACINE_PROJET/RevisionConcentree/ModelesML"
NOM_MODELE="yolov8n.mlpackage"

# Dossier de travail temporaire, supprimé automatiquement à la sortie.
DOSSIER_TEMP="$(mktemp -d)"
nettoyer() {
  rm -rf "$DOSSIER_TEMP"
}
trap nettoyer EXIT

echo "==> Dossier de travail temporaire : $DOSSIER_TEMP"

# Environnement Python isolé dans le dossier temporaire.
echo "==> Création de l'environnement Python"
python3 -m venv "$DOSSIER_TEMP/venv"
"$DOSSIER_TEMP/venv/bin/pip" install --quiet --upgrade pip
"$DOSSIER_TEMP/venv/bin/pip" install --quiet ultralytics coremltools

# Export de yolov8n en Core ML, exécuté dans le dossier temporaire.
echo "==> Export de yolov8n en Core ML (cela peut prendre plusieurs minutes)"
(
  cd "$DOSSIER_TEMP"
  "$DOSSIER_TEMP/venv/bin/yolo" export model=yolov8n.pt format=coreml nms=True imgsz=640
)

if [ ! -d "$DOSSIER_TEMP/$NOM_MODELE" ]; then
  echo "Erreur : $NOM_MODELE n'a pas été généré." >&2
  exit 1
fi

# Remplace l'ancien modèle s'il existe, puis déplace le nouveau.
echo "==> Installation du modèle dans $DOSSIER_MODELES"
mkdir -p "$DOSSIER_MODELES"
rm -rf "$DOSSIER_MODELES/$NOM_MODELE"
mv "$DOSSIER_TEMP/$NOM_MODELE" "$DOSSIER_MODELES/$NOM_MODELE"

# Régénère le projet Xcode si XcodeGen est installé.
if command -v xcodegen >/dev/null 2>&1; then
  echo "==> Régénération du projet Xcode avec xcodegen"
  (cd "$RACINE_PROJET" && xcodegen generate)
else
  echo "==> xcodegen introuvable : ignoré (brew install xcodegen)"
fi

echo ""
echo "Modèle installé : $DOSSIER_MODELES/$NOM_MODELE"
echo "Prochaines étapes :"
echo "  1. Si xcodegen n'a pas été lancé, exécutez : cd \"$RACINE_PROJET\" && xcodegen generate"
echo "  2. Ouvrez RevisionConcentree.xcodeproj et lancez l'app (Cmd+R)."
