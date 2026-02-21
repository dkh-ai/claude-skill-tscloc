---
name: tscloc
description: "Use when transcribing local audio/video files with speaker diarization using mlx-whisper and pyannote on Apple Silicon, producing structured transcript with AI analysis"
---

# tscloc — Transcribe Local Audio/Video

## Overview

Transcribe local audio/video files using mlx-whisper (Apple Silicon) with optional speaker diarization via pyannote.audio. Produces structured folder with metadata (`about.md`), formatted transcript (`transcript_source.md`), raw JSON (`transcript.json`), and optional AI analysis (`transcript_output.md`).

**Requires:** python3, ffmpeg, mlx-whisper, pyannote.audio (for diarization), HuggingFace token (for diarization)

## Invocation

```
/tscloc [file_path]
```

If file path not provided as argument, ask via AskUserQuestion.

## Implementation Protocol

```dot
digraph tscloc {
  rankdir=TB;
  node [shape=box];

  start [label="File path provided?" shape=diamond];
  ask [label="AskUserQuestion:\nFile path"];
  validate [label="Validate file:\nexists, extension, ffprobe metadata"];
  options [label="AskUserQuestion:\nLanguage, Diarization, Analysis"];
  mkdir [label="Create folder:\n~/tscloc/YYYYMMDD-filename/"];
  transcribe [label="Run transcribe.py\nmlx-whisper + pyannote"];
  save [label="Write about.md\ntranscript_source.md"];
  analyze [label="Task subagent:\nAI analysis → transcript_output.md"];
  final [label="Show final report"];

  start -> ask [label="no"];
  start -> validate [label="yes"];
  ask -> validate;
  validate -> options -> mkdir -> transcribe -> save;
  save -> analyze [label="analysis requested"];
  save -> final [label="no analysis"];
  analyze -> final;
}
```

### Phase 1: SETUP

1. If no file path argument — ask via AskUserQuestion (header: "File")
2. Resolve path: expand `~`, resolve relative paths to absolute
3. Validate file exists — if not, HALT with error
4. Validate extension is one of: `mp4`, `mp3`, `wav`, `m4a`, `mov`, `webm`, `ogg`, `flac`
   - If not, HALT: "Unsupported format. Supported: mp4, mp3, wav, m4a, mov, webm, ogg, flac"
5. Get metadata via ffprobe:
   ```bash
   ffprobe -v quiet -print_format json -show_format -show_streams "<file_path>"
   ```
   Extract: duration, format_name, size, audio codec, sample_rate, channels
6. Ask user all options in ONE AskUserQuestion (3 questions):

   **Question 1** — header: "Language"
   - "Auto-detect (Recommended)" — "Whisper автоматически определит язык"
   - "ru" — "Русский"
   - "en" — "English"
   (multiSelect: false)

   **Question 2** — header: "Diarization"
   - "Yes (Recommended)" — "Разделение по спикерам через pyannote (требует HF token)"
   - "No" — "Без разделения, все сегменты → SPEAKER_00"
   (multiSelect: false)

   **Question 3** — header: "Analysis"
   - "Yes (Recommended)" — "AI-анализ: TLDR, темы, action items"
   - "No" — "Только транскрипт без анализа"
   (multiSelect: false)

7. Build output folder: `~/tscloc/YYYYMMDD-sanitized_filename/`
   - Take filename without extension
   - Lowercase, replace spaces and underscores with hyphens
   - Remove special characters (keep only `a-z`, `0-9`, `-`)
   - Max 50 characters
   - Prefix with date: `YYYYMMDD-`
   - Example: `20260220-team-meeting-recording`
8. Create folder `~/tscloc/<folder>/`
9. If folder already exists — AskUserQuestion:
   - "Overwrite" — "Удалить содержимое и перезаписать"
   - "Add suffix" — "Добавить суффикс -2, -3, и т.д."

### Phase 2: TRANSCRIBE + DIARIZE

1. Determine model path:
   - If language is "en" → `~/models/distil-whisper-large-v3-mlx` (EN-only, faster)
   - Otherwise → `~/models/whisper-large-v3-turbo-mlx` (multilingual)
   - If selected model dir does not exist, fall back to the other one
   - If neither exists, HALT: "Whisper model not found. Download from HuggingFace."

2. Build command:
   ```bash
   python3 /Users/khrupov/projects/claude-skill-tscloc/scripts/transcribe.py \
     "<file_path>" \
     --model "<model_path>" \
     --output "$HOME/tscloc/<folder>/transcript.json" \
     --language <lang>          # omit for auto
     --num-speakers <N>         # omit for auto detection
     --no-diarize               # only if diarization=No
   ```

3. Run with Bash tool, timeout: 600000ms (10 minutes)

4. If script not found, HALT: "transcribe.py not found. Run setup.sh first."

5. If script fails:
   - Check stderr for "HF token" / "HUGGING_FACE_HUB_TOKEN" → HALT: "HuggingFace token required for diarization. Set: huggingface-cli login"
   - Check for "model not found" → HALT with model path info
   - Other error → show stderr, HALT

6. Read the output JSON to verify it was created:
   ```
   ~/tscloc/<folder>/transcript.json
   ```

### Phase 3: SAVE

Read the `transcript.json` and create formatted output files using Write tool.

**1. about.md:**

```markdown
# <filename>

| Field | Value |
|-------|-------|
| Source | <absolute file path> |
| Duration | <MM:SS or H:MM:SS> |
| Format | <format_name> |
| File Size | <human readable size> |
| Audio | <codec>, <sample_rate>Hz, <channels>ch |
| Transcribed | <YYYY-MM-DD HH:MM> |
| Model | <model name from path> |
| Language | <detected language from JSON> |
| Speakers | <unique speaker count from JSON> |
| Diarization | pyannote 3.1 / disabled |
```

**2. transcript_source.md:**

```markdown
# Transcript: <filename>

| Field | Value |
|-------|-------|
| Source | <absolute file path> |
| Duration | <MM:SS> |
| Model | <model name> |
| Language | <detected> |
| Speakers | <count> |

---

[SPEAKER_00]
  [0:00] First phrase of this speaker...
  [0:15] Next phrase from same speaker...

[SPEAKER_01]
  [0:10] Response from another speaker...
  [0:25] Continuation...

[SPEAKER_00]
  [0:30] Back to first speaker...
```

Format rules:
- Group consecutive segments by same speaker
- Show speaker label in brackets when speaker changes: `[SPEAKER_XX]`
- Each segment indented with 2 spaces, timecode in brackets: `  [M:SS] text`
- Empty line between speaker blocks
- Skip empty text segments

**3. transcript.json** — already created by the script, no action needed.

### Phase 4: ANALYZE (optional)

Only if user selected "Yes" for analysis.

1. Read `transcript_source.md` content
2. Launch Task tool (subagent_type: "general-purpose") with prompt:

```
Проанализируй транскрипт аудио/видео файла.

Напиши анализ на РУССКОМ ЯЗЫКЕ в следующем формате:

## TLDR
2-3 предложения: о чём запись и кто участвует.

## Основные темы
Пронумерованный список (3-7 пунктов) — ключевые темы обсуждения.

## Ключевые решения
Если есть конкретные решения или договорённости — перечислить.
Если нет — написать "Явных решений не зафиксировано."

## Action Items
Конкретные задачи и действия, если упоминались. Формат:
- [SPEAKER_XX] Описание задачи
Если нет — написать "Не выявлены."

## Инсайты
Что интересного/неочевидного можно вынести из записи. 2-4 пункта.

Транскрипт:
<transcript_source.md content>
```

3. Write subagent result to `transcript_output.md` using Write tool.
   Prepend with header:
   ```markdown
   # Analysis: <filename>

   > Auto-generated by Claude from transcript

   <subagent output>
   ```

### Final Output

```
============================================================
TRANSCRIPTION COMPLETE
============================================================
Source:      <file path>
Duration:    <duration>
Language:    <detected>
Speakers:    <count>
Folder:      ~/tscloc/<folder>/

Files:
  about.md               — metadata
  transcript_source.md   — formatted transcript
  transcript.json        — raw JSON (<size>)
  transcript_output.md   — AI analysis (if requested)
============================================================
```

## Error Handling

| Error | Action |
|-------|--------|
| File not found | HALT: "File not found: <path>" |
| Unsupported format | HALT: list supported extensions |
| ffprobe not installed | HALT: "Install ffmpeg: `brew install ffmpeg`" |
| python3 not installed | HALT: "Install Python 3: `brew install python@3.12`" |
| mlx-whisper not installed | HALT: "Install: `pip3 install mlx-whisper`" |
| pyannote not installed (diarization requested) | HALT: "Install: `pip3 install pyannote.audio`" |
| Whisper model not found | HALT: "Model not found at <path>. Download from HuggingFace." |
| HuggingFace token missing (diarization) | HALT: "HF token required. Run: `huggingface-cli login`" |
| Transcription timeout (>10 min) | Warn user, suggest --no-diarize or shorter file |
| Diarization fails but transcription works | Warn, fall back to no-diarize mode, continue |
