#!/bin/bash
# install-template.sh — Install an Anki note-type template into a local Anki instance
# Usage: ./install-template.sh <template.json> [--name "Custom Name"]
# Requires: Anki running with AnkiConnect on localhost:8765

set -euo pipefail

TEMPLATE_FILE="${1:-}"
CUSTOM_NAME=""
if [[ "${2:-}" == "--name" ]]; then
    CUSTOM_NAME="${3:-}"
fi

if [[ -z "$TEMPLATE_FILE" ]]; then
    echo "Usage: install-template.sh <template.json> [--name \"Custom Name\"]"
    exit 1
fi

if [[ ! -f "$TEMPLATE_FILE" ]]; then
    echo "Error: template file not found: $TEMPLATE_FILE"
    exit 1
fi

ANKI_URL="http://localhost:8765"

# Extract model name from template
MODEL_NAME=$(python3 -c "import json; print(json.load(open('$TEMPLATE_FILE'))['modelName'])")
if [[ -n "$CUSTOM_NAME" ]]; then
    MODEL_NAME="$CUSTOM_NAME"
fi

# Step 1: Check if model already exists
echo "Checking if model '$MODEL_NAME' already exists..."
EXISTING=$(curl -s "$ANKI_URL" -X POST \
    -d "{\"action\": \"modelNames\", \"version\": 6}" | \
    python3 -c "import sys,json; names=json.load(sys.stdin)['result']; print('yes' if '$MODEL_NAME' in names else 'no')")

if [[ "$EXISTING" == "yes" ]]; then
    echo "⚠️  Model '$MODEL_NAME' already exists in Anki."
    echo "Run this script with a custom name:"
    echo "  ./install-template.sh $TEMPLATE_FILE --name \"My Custom Name\""
    exit 2
fi

# Step 2: Create the model
echo "Creating model '$MODEL_NAME'..."
PAYLOAD=$(python3 -c "
import json
with open('$TEMPLATE_FILE') as f:
    data = json.load(f)
data['modelName'] = '$MODEL_NAME'
print(json.dumps({'action': 'createModel', 'version': 6, 'params': data}))
")

RESULT=$(curl -s "$ANKI_URL" -X POST -d "$PAYLOAD")
echo "$RESULT" | python3 -c "import sys,json; r=json.load(sys.stdin); print('✅ Model created successfully!' if r.get('error') is None else f'❌ Error: {r[\"error\"]}')"

# Step 3: Verify
echo "Verifying..."
VERIFY=$(curl -s "$ANKI_URL" -X POST \
    -d "{\"action\": \"modelFieldNames\", \"version\": 6, \"params\": {\"modelName\": \"$MODEL_NAME\"}}")
echo "$VERIFY" | python3 -c "import sys,json; fields=json.load(sys.stdin)['result']; print(f'  Fields: {fields}')"
