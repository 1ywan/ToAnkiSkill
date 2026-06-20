# Lookup Skill — Word Lookup → Anki Card

Look up an English word via a dictionary API and create an Anki flashcard with pronunciation audio and context.

## Usage

```
/lookup <word>                          # Use default deck, no example
/lookup <word> --deck <D>               # Use a specific deck
/lookup <word> --example "<sentence>"  # Provide context example
```

## Instructions

When the user invokes this skill, follow these steps:

### Step 1: Capture context

Before running the lookup, think about what the user was just discussing. The word appeared in some context — a conversation, a question, a paragraph. **Capture the sentence or phrase where the word was used** as the example.

If the user didn't provide explicit context and the word was just mentioned in isolation, ask:
> "Can you give me the sentence or context where you saw this word?"

### Step 2: Look up the word

Run the lookup script from the project directory:

```bash
PROJECT_DIR=$(cd "$(dirname "$0")/../.." && pwd)  # or know the path
$PROJECT_DIR/src/lookup-word.sh <word>
```

Parse the JSON output:

```json
{
  "word": "eloquence",
  "phonetic": "/ˈɛləkwəns/",
  "audio": "https://...mp3",
  "meanings": [
    { "pos": "noun", "definitions": ["Fluent or persuasive speaking or writing."] }
  ]
}
```

If the script exits non-zero or returns `{"error": "..."}`, tell the user the word was not found and suggest checking the spelling or trying a different dictionary.

### Step 3: Match meaning to context

This is the critical step. Look at the meanings returned by the dictionary. Compare them to the **context** where the word appeared (the example sentence).

- If one definition clearly fits the context, **put it first** and highlight it as the primary meaning.
- If multiple are relevant, include them but note which one matches the context.
- If none of the dictionary definitions match well, keep them all and let the user decide.

### Step 4: Show the result

Display the lookup results to the user:

> **eloquence** /ˈɛləkwəns/ 🎵
> 📝 *"I was struck by her eloquence during the debate."*
> - *(noun)* ⭐ Fluent or persuasive speaking or writing. ← context match
> - *(noun)* The quality of being articulate and expressive.
>
> 💡 Using context-relevant definition.

### Step 5: Determine the deck

- If the user provided `--deck <name>`, use that deck.
- Otherwise, read `defaultDeck` from `config.json`.
- Briefly confirm with the user:
  > "Save to **English**? (y/n, or type a different deck name)"

### Step 6: Create the card

Pipe the lookup JSON to add-card.sh, with the example and the preferred meaning:

```bash
echo '<lookup-json>' | $PROJECT_DIR/src/add-card.sh \
    --deck "<deck-name>" \
    --example "<the context sentence>" \
    --meaning "<the context-relevant definition>"
```

**Important:** For `--meaning`, pass ONLY the most relevant definition (the one matching the context), not all of them. This keeps the card focused on what the user actually needs to remember.

If there's no clear context, omit `--meaning` and the script will format all definitions.

This script will:
- Verify Anki is running
- Install the Vocabulary note type if it doesn't exist (with 4 fields including Example)
- Add the Example field to the existing model if it's missing (auto-upgrade from v3 to v4)
- Create the note with audio attached to the Vocabulary field
- Report success with the Note ID

### Step 7: Confirm

Tell the user the card was created, showing:
- The word and pronunciation
- The example (context)
- The chosen meaning
- Which deck it was saved to
- Whether audio was attached

## Edge Cases

| Situation | Handling |
|---|---|
| Word not found | Suggest checking spelling or trying a different API (`--api-index`) |
| No context available | Ask user for a sentence; if they decline, create card without example |
| Anki not running | Tell user to start Anki and retry |
| Deck doesn't exist | AnkiConnect creates it automatically |
| Vocabulary model missing | `add-card.sh` installs it from `templates/vocabulary.json` |
| Old 3-field Vocabulary model | `add-card.sh` auto-adds the Example field via `updateModelFields` |
| No audio available | Card is still created; note this to the user |
| Multiple meanings, none match | Show all; let user pick which one to use as primary |

## Dependencies

- `src/lookup-word.sh` — dictionary API lookup
- `src/add-card.sh` — AnkiConnect card creation (supports `--example`, `--meaning`)
- `templates/vocabulary.json` — Vocabulary note type template (4 fields: Vocabulary, Pronunciation, Meaning, Example)
- `src/install-template.sh` — model installer (called by add-card.sh if needed)
- `config.json` — default deck + API configuration
