#!/bin/bash
# add-card.sh — Create an Anki card from word data via AnkiConnect
# Usage:
#   echo '{"word":"...","phonetic":"...","audio":"...","meanings":[...]}' | ./add-card.sh --deck "English" --example "He spoke with eloquence."
#   echo '...' | ./add-card.sh --deck "English" --example "..." --meaning "Override meaning text"
# Reads config.json for default deck

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
CONFIG_FILE="$PROJECT_DIR/config.json"
ANKI_URL="http://localhost:8765"
TEMPLATE_FILE="$PROJECT_DIR/templates/vocabulary.json"
INSTALL_SCRIPT="$SCRIPT_DIR/install-template.sh"

DECK=""
EXAMPLE=""
MEANING_OVERRIDE=""

# Parse args
while [[ $# -gt 0 ]]; do
    case "$1" in
        --deck)     DECK="${2:-}"; shift 2 ;;
        --example)  EXAMPLE="${2:-}"; shift 2 ;;
        --context)  EXAMPLE="${2:-}"; shift 2 ;;  # alias for --example
        --meaning)  MEANING_OVERRIDE="${2:-}"; shift 2 ;;
        *) shift ;;
    esac
done

# Read default deck from config if not specified
if [[ -z "$DECK" ]]; then
    DECK=$(python3 -c "import json; print(json.load(open('$CONFIG_FILE'))['defaultDeck'])" 2>/dev/null || echo "Default")
fi

# Read input JSON
INPUT=$(cat)
WORD=$(echo "$INPUT" | python3 -c "import sys,json; print(json.load(sys.stdin)['word'])")
PHONETIC=$(echo "$INPUT" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('phonetic',''))")
AUDIO=$(echo "$INPUT" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('audio',''))")
JSON_EXAMPLE=$(echo "$INPUT" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('example',''))")

# Use JSON example as fallback if --example not provided
if [[ -z "$EXAMPLE" ]] && [[ -n "$JSON_EXAMPLE" ]]; then
    EXAMPLE="$JSON_EXAMPLE"
fi

# Build meaning — use override if given, otherwise format from lookup
if [[ -n "$MEANING_OVERRIDE" ]]; then
    MEANING="$MEANING_OVERRIDE"
else
    MEANING=$(echo "$INPUT" | python3 -c "
import sys, json
data = json.load(sys.stdin)
lines = []
for m in data.get('meanings', []):
    pos = m['pos']
    defs = '; '.join(m['definitions'][:3])
    lines.append(f'({pos}) {defs}')
print(' | '.join(lines))
")
fi

# Escape for embedding in JSON strings
escape_json() {
    python3 -c "import json; print(json.dumps('''$1'''))" | sed 's/^"//;s/"$//'
}

# Check Anki is reachable
if ! curl -s --max-time 2 "$ANKI_URL" > /dev/null 2>&1; then
    echo "❌ Cannot reach Anki. Is it running?" >&2
    exit 1
fi

# Pick model: use Vocabulary+ (4 fields) when example is provided, otherwise Vocabulary (3 fields)
if [[ -n "$EXAMPLE" ]]; then
    MODEL_NAME="Vocabulary+"
    MODEL_EXISTS=$(curl -s "$ANKI_URL" -X POST \
        -d "{\"action\": \"modelNames\", \"version\": 6}" | \
        python3 -c "import sys,json; names=json.load(sys.stdin)['result']; print('yes' if '$MODEL_NAME' in names else 'no')")
    if [[ "$MODEL_EXISTS" == "no" ]]; then
        echo "Vocabulary+ model not found, installing..." >&2
        "$INSTALL_SCRIPT" "$TEMPLATE_FILE" --name "Vocabulary+" 2>&1 || {
            echo "❌ Failed to install Vocabulary+ model" >&2
            exit 1
        }
    fi
else
    MODEL_NAME="Vocabulary"
    MODEL_EXISTS=$(curl -s "$ANKI_URL" -X POST \
        -d "{\"action\": \"modelNames\", \"version\": 6}" | \
        python3 -c "import sys,json; names=json.load(sys.stdin)['result']; print('yes' if '$MODEL_NAME' in names else 'no')")
    if [[ "$MODEL_EXISTS" == "no" ]]; then
        echo "Vocabulary model not found, installing..." >&2
        "$INSTALL_SCRIPT" "$TEMPLATE_FILE" 2>&1 || {
            echo "❌ Failed to install Vocabulary model" >&2
            exit 1
        }
    fi
fi

echo "📋 Model: $MODEL_NAME | Deck: $DECK" >&2

# Build the addNote payload
WORD_ESC=$(escape_json "$WORD")
PHONETIC_ESC=$(escape_json "$PHONETIC")
AUDIO_ESC=$(escape_json "$AUDIO")
MEANING_ESC=$(escape_json "$MEANING")
EXAMPLE_ESC=$(escape_json "$EXAMPLE")
DECK_ESC=$(escape_json "$DECK")

MODEL_ESC=$(escape_json "$MODEL_NAME")

NOTE_ID=$(python3 -c "
import json, sys, hashlib

word = '''$WORD'''
phonetic = r'''$PHONETIC'''
audio = r'''$AUDIO'''
meaning = r'''$MEANING'''
example = r'''$EXAMPLE'''
deck = r'''$DECK'''
model = r'''$MODEL_NAME'''

fields = {
    'Vocabulary': word,
    'Pronunciation': phonetic,
    'Meaning': meaning
}
if example:
    fields['Example'] = example

note = {
    'deckName': deck,
    'modelName': model,
    'fields': fields,
    'tags': ['toanki']
}

# Attach audio if we have a URL
if audio:
    ext = '.mp3'
    if audio.endswith('.ogg'):
        ext = '.ogg'
    elif audio.endswith('.wav'):
        ext = '.wav'
    safe_word = word.replace(' ', '_').replace('/', '_')
    filename = f'toanki_{safe_word}{ext}'
    note['audio'] = {
        'url': audio,
        'filename': filename,
        'fields': ['Vocabulary']
    }

payload = {
    'action': 'addNote',
    'version': 6,
    'params': {'note': note}
}
print(json.dumps(payload))
")

RESULT=$(curl -s "$ANKI_URL" -X POST -d "$NOTE_ID")
NOTE_ID_VAL=$(echo "$RESULT" | python3 -c "
import sys, json
r = json.load(sys.stdin)
err = r.get('error')
if err is None:
    print(r.get('result', ''))
else:
    print(f'ERROR: {err}', file=sys.stderr)
    sys.exit(1)
")

if [[ -n "$NOTE_ID_VAL" ]] && [[ "$NOTE_ID_VAL" != "null" ]]; then
    echo "✅ Card created! Note ID: $NOTE_ID_VAL"
    echo "   Word: $WORD"
    echo "   Deck: $DECK"
    if [[ -n "$AUDIO" ]]; then
        echo "   🎵 Audio attached"
    fi
    if [[ -n "$EXAMPLE" ]]; then
        echo "   📝 Example: $EXAMPLE"
    fi
else
    echo "❌ Failed to create card" >&2
    echo "$RESULT" >&2
    exit 1
fi
