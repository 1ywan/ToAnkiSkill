#!/bin/bash
# lookup-word.sh — Look up a word via configured dictionary APIs
# Usage: ./lookup-word.sh <word> [--api-index N] [--example "context sentence"]
# Output: JSON to stdout with {word, phonetic, audio, meanings: [{pos, definitions}], example?}

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
CONFIG_FILE="$PROJECT_DIR/config.json"

WORD="${1:-}"
API_INDEX=""
EXAMPLE=""

# Parse args
while [[ $# -gt 0 ]]; do
    case "$1" in
        --api-index) API_INDEX="${2:-}"; shift 2 ;;
        --example)   EXAMPLE="${2:-}"; shift 2 ;;
        --context)   EXAMPLE="${2:-}"; shift 2 ;;  # alias
        *) WORD="$1"; shift ;;
    esac
done

if [[ -z "$WORD" ]]; then
    echo '{"error": "No word provided"}' >&2
    exit 1
fi

if [[ ! -f "$CONFIG_FILE" ]]; then
    echo '{"error": "config.json not found"}' >&2
    exit 1
fi

# Build list of APIs to try
if [[ -n "$API_INDEX" ]]; then
    # Single API by index
    APIS=$(python3 -c "
import json
apis = json.load(open('$CONFIG_FILE'))['dictionaryApis']
print(json.dumps([apis[$API_INDEX]]))
" 2>/dev/null || echo "[]")
else
    # All APIs in order
    APIS=$(python3 -c "
import json
apis = json.load(open('$CONFIG_FILE'))['dictionaryApis']
print(json.dumps(apis))
" 2>/dev/null || echo "[]")
fi

# Try each API
LOOKUP_RESULT=""
for i in $(python3 -c "import json,sys; apis=json.loads('''$APIS'''); print(' '.join(str(j) for j in range(len(apis))))"); do
    API_INFO=$(python3 -c "
import json
apis = json.loads('''$APIS''')
print(json.dumps(apis[$i]))
")
    API_NAME=$(echo "$API_INFO" | python3 -c "import sys,json; print(json.load(sys.stdin)['name'])")
    API_URL=$(echo "$API_INFO" | python3 -c "import sys,json; print(json.load(sys.stdin)['url'])")
    API_URL="${API_URL//\{word\}/$WORD}"

    echo "Trying $API_NAME..." >&2

    RESPONSE=$(curl -s --max-time 10 "$API_URL" 2>/dev/null || echo "")

    if [[ -z "$RESPONSE" ]]; then
        echo "  No response from $API_NAME, trying next..." >&2
        continue
    fi

    # Parse FreeDictionary format
    PARSED=$(echo "$RESPONSE" | python3 -c "
import sys, json

try:
    data = json.load(sys.stdin)
except Exception:
    print('')
    sys.exit(0)

if not isinstance(data, list) or len(data) == 0:
    print('')
    sys.exit(0)

entry = data[0]
word = entry.get('word', '')

# Phonetics — prefer one with both text and audio
phonetics = entry.get('phonetics', [])
phonetic_text = ''
audio_url = ''
for p in phonetics:
    txt = p.get('text', '')
    aud = p.get('audio', '')
    if txt and not phonetic_text:
        phonetic_text = txt
    if aud and not audio_url:
        audio_url = aud
    if phonetic_text and audio_url:
        break

# Meanings
meanings = []
for m in entry.get('meanings', []):
    pos = m.get('partOfSpeech', '')
    defs = [d['definition'] for d in m.get('definitions', []) if d.get('definition')]
    if defs:
        meanings.append({'pos': pos, 'definitions': defs})

if not word:
    print('')
    sys.exit(0)

result = {
    'word': word,
    'phonetic': phonetic_text,
    'audio': audio_url,
    'meanings': meanings
}
print(json.dumps(result, indent=2))
")

    if [[ -n "$PARSED" ]]; then
        LOOKUP_RESULT="$PARSED"
        echo "  ✅ Found via $API_NAME" >&2
        break
    else
        echo "  No results from $API_NAME" >&2
    fi
done

if [[ -z "$LOOKUP_RESULT" ]]; then
    echo "{\"error\": \"Word '$WORD' not found in any dictionary\"}" >&2
    exit 1
fi

# Inject example into output if provided
if [[ -n "$EXAMPLE" ]]; then
    LOOKUP_RESULT=$(echo "$LOOKUP_RESULT" | EXAMPLE_VAR="$EXAMPLE" python3 -c "
import sys, json, os
data = json.load(sys.stdin)
data['example'] = os.environ['EXAMPLE_VAR']
print(json.dumps(data, indent=2))
")
fi

echo "$LOOKUP_RESULT"
