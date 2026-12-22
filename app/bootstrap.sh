#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_NAME="${1:-}"
TARGET_DIR="${2:-}"
ORG="${ORG:-com.example}"
TEMPLATE_NAME="app_template"

if [[ -z "$APP_NAME" || "$APP_NAME" == "-h" || "$APP_NAME" == "--help" ]]; then
  cat <<'EOF'
Usage: ./bootstrap.sh <app_name> [target_dir]

Creates a new Flutter app from this template.
  app_name    snake_case Dart package name (e.g. my_app)
  target_dir  destination directory (default: ./<app_name>)
  ORG         organization for Android/iOS bundle ids (default: com.example)

Examples:
  ./bootstrap.sh my_app
  ORG=com.acme ./bootstrap.sh my_app ../my_app
EOF
  exit 0
fi

if [[ ! "$APP_NAME" =~ ^[a-z][a-z0-9_]*$ ]]; then
  echo "Error: app_name must match ^[a-z][a-z0-9_]*$ (got '$APP_NAME')." >&2
  exit 1
fi

if [[ -z "$TARGET_DIR" ]]; then
  TARGET_DIR="./$APP_NAME"
fi

if [[ -e "$TARGET_DIR" && -n "$(ls -A "$TARGET_DIR" 2>/dev/null || true)" ]]; then
  echo "Error: '$TARGET_DIR' already exists and is not empty." >&2
  exit 1
fi

if ! command -v flutter >/dev/null 2>&1; then
  echo "Error: flutter is not on PATH." >&2
  exit 1
fi

echo "==> Creating Flutter project '$APP_NAME' in '$TARGET_DIR'"
flutter create \
  --org "$ORG" \
  --project-name "$APP_NAME" \
  --platforms=android,ios \
  --no-pub \
  "$TARGET_DIR" >/dev/null

echo "==> Copying template files"
rm -rf "$TARGET_DIR/lib" "$TARGET_DIR/test"
cp -R "$SCRIPT_DIR/lib" "$TARGET_DIR/lib"
cp -R "$SCRIPT_DIR/test" "$TARGET_DIR/test"
cp "$SCRIPT_DIR/pubspec.yaml" "$TARGET_DIR/pubspec.yaml"
cp "$SCRIPT_DIR/l10n.yaml" "$TARGET_DIR/l10n.yaml"
cp "$SCRIPT_DIR/analysis_options.yaml" "$TARGET_DIR/analysis_options.yaml"
cp "$SCRIPT_DIR/Makefile" "$TARGET_DIR/Makefile"
cp "$SCRIPT_DIR/README.app.md" "$TARGET_DIR/README.md"
rm -f "$TARGET_DIR/README.app.md"

echo "==> Replacing '$TEMPLATE_NAME' with '$APP_NAME'"
find "$TARGET_DIR/lib" "$TARGET_DIR/test" -type f \
  \( -name '*.dart' -o -name '*.arb' \) -print0 |
  xargs -0 perl -pi -e "s/${TEMPLATE_NAME}/${APP_NAME}/g"
perl -pi -e "s/${TEMPLATE_NAME}/${APP_NAME}/g" \
  "$TARGET_DIR/pubspec.yaml" \
  "$TARGET_DIR/l10n.yaml" \
  "$TARGET_DIR/README.md"

echo "==> Fetching dependencies"
(cd "$TARGET_DIR" && flutter pub get)

echo "==> Generating localizations"
(cd "$TARGET_DIR" && flutter gen-l10n)

echo
echo "Done. Your app is in '$TARGET_DIR'."
echo "Next steps:"
echo "  cd $TARGET_DIR"
echo "  flutter run"
