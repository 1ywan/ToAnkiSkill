# ToAnkiSkill

A batch of agent skills for creating Anki flashcards via terminal — powered by [AnkiConnect](https://github.com/FooSoft/anki-connect).

## Quick Start

```bash
# 1. Make sure Anki is running with AnkiConnect installed (add-on code: 2055492159)
# 2. Look up a word
./src/lookup-word.sh serenity

# 3. Create a card (no example)
./src/lookup-word.sh serenity | ./src/add-card.sh --deck "English"

# 4. Create a card with context
./src/lookup-word.sh eloquent --example "Her speech was eloquent." \
  | ./src/add-card.sh --deck "English" --meaning "Fluent and persuasive."
```

## How It Works

```
Word → lookup-word.sh → JSON → add-card.sh → AnkiConnect → Anki
         (dictionary)    (structured)   (card creation)   (your deck)
```

- **lookup-word.sh**: Queries dictionary APIs (FreeDictionary by default), returns word + phonetics + definitions + audio URL
- **add-card.sh**: Takes JSON, creates an Anki note via AnkiConnect with audio attachment
- **install-template.sh**: Installs the Vocabulary note type into a fresh Anki environment

## Project Structure

```
├── config.json                 # Your settings (default deck, API sources)
├── templates/
│   └── vocabulary.json         # Portable Vocabulary note-type template
├── src/
│   ├── install-template.sh     # Install note type into Anki
│   ├── lookup-word.sh          # Word lookup → structured JSON
│   └── add-card.sh             # JSON → Anki card via AnkiConnect
└── skills/
    └── lookup.md               # Claude Code skill (/lookup <word>)
```

## Note Types

| Model | Fields | Use Case |
|---|---|---|
| **Vocabulary** | Vocabulary, Pronunciation, Meaning | Cards without context |
| **Vocabulary+** | Vocabulary, Pronunciation, Meaning, Example | Cards with context sentences |

Both models auto-install on first use. `Vocabulary+` is selected automatically when you provide an `--example`.

## Configuration

Edit `config.json`:

```json
{
  "defaultDeck": "Default",
  "dictionaryApis": [
    {
      "name": "FreeDictionary",
      "url": "https://api.dictionaryapi.dev/api/v2/entries/en/{word}"
    }
  ]
}
```

Add your own dictionary APIs — the `{word}` placeholder is replaced at runtime.

## Requirements

- [Anki](https://apps.ankiweb.net/) running with [AnkiConnect](https://ankiweb.net/shared/info/2055492159) installed
- `curl`, `python3`, `bash`
- Works on macOS, Linux, Windows (WSL)

## License

MIT
