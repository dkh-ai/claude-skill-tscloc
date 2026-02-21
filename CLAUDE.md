# claude-skill-tscloc — Technical Context

## Overview

Claude Code skill for local transcription of audio/video files using mlx-whisper (Apple Silicon) with optional speaker diarization via pyannote.audio. Produces structured folder with metadata, formatted transcript, raw JSON, and optional AI analysis.

This is **not an application** but a skill for Claude Code — a set of instructions in SKILL.md format that Claude executes when invoking `/tscloc`.

## Tech Stack

**Type:** Claude Code Skill (markdown instructions + python helper script)

**External Dependencies:**

| Tool | Purpose | Required |
|------|---------|----------|
| python3 | Runtime for mlx-whisper and pyannote | yes |
| ffmpeg/ffprobe | Audio conversion, metadata extraction | yes |
| mlx-whisper | Speech-to-text on Apple Silicon (MLX) | yes |
| pyannote.audio | Speaker diarization | for diarization |
| HuggingFace token | Access pyannote models | for diarization |

**Whisper Models (local, in `~/models/`):**

| Model | Path | Use Case |
|-------|------|----------|
| whisper-large-v3-turbo-mlx | `~/models/whisper-large-v3-turbo-mlx` | Multilingual (default) |
| distil-whisper-large-v3-mlx | `~/models/distil-whisper-large-v3-mlx` | English-only (faster) |

**Installer:** `setup.sh` — bash script

## Architecture

**Project type:** "skill-as-a-package" — repo delivers SKILL.md + helper script + setup.sh.

```
claude-skill-tscloc/
├── skills/tscloc/
│   └── SKILL.md              # Instructions for Claude (core skill file)
├── scripts/
│   └── transcribe.py         # Python helper (mlx-whisper + pyannote)
├── setup.sh                  # Installer + symlinks
├── CLAUDE.md                 # This file
├── README.md                 # Documentation
├── LICENSE                   # MIT
└── .gitignore
```

**How it works:**
1. `setup.sh` creates symlink: `~/.claude/skills/tscloc` -> `<repo>/skills/tscloc`
2. `setup.sh` creates symlink: `~/models/transcribe.py` -> `<repo>/scripts/transcribe.py`
3. Claude Code discovers skill via YAML frontmatter in SKILL.md
4. On `/tscloc` invocation, Claude reads SKILL.md and follows instructions
5. Claude runs `transcribe.py` via Bash tool for heavy lifting
6. Results saved to `~/tscloc/YYYYMMDD-filename/`

## Key Components

### SKILL.md (`skills/tscloc/SKILL.md`)

Main skill file. Contains:

- **YAML frontmatter** — name and description for Claude Code discovery
- **Graphviz diagram** — visual execution flow
- **4 phases** — SETUP -> TRANSCRIBE+DIARIZE -> SAVE -> ANALYZE
- **Error handling table** — 10 scenarios with actions
- **File templates** — about.md, transcript_source.md, transcript_output.md

Execution phases:
1. **SETUP** — validate file, get metadata via ffprobe, ask options, create folder
2. **TRANSCRIBE+DIARIZE** — run transcribe.py (mlx-whisper + pyannote)
3. **SAVE** — write about.md, transcript_source.md from JSON
4. **ANALYZE** (optional) — AI analysis via Task subagent

### transcribe.py (`scripts/transcribe.py`)

Python helper script. Key features:

- `transcribe_with_speakers()` — mlx-whisper + pyannote diarization
- `transcribe_only()` — mlx-whisper without diarization (--no-diarize)
- `convert_to_wav()` — ffmpeg conversion to 16kHz mono WAV
- `save_transcript()` — JSON output with auto-created parent dirs
- CLI flags: `--model`, `--language`, `--num-speakers`, `--output`, `--no-diarize`

### setup.sh

Interactive installer. Key functions:

- `detect_os()` — macOS/Linux detection + Apple Silicon check
- `install_brew/python/ffmpeg/mlx_whisper/pyannote()` — dependency installation
- `check_hf_token()` — HuggingFace token verification
- `check_models()` — whisper model directory verification
- `setup_skill_symlink()` — skill symlink in `~/.claude/skills/`
- `setup_script_symlink()` — script symlink in `~/models/`
- `print_summary()` — verification report

## Output Files

When `/tscloc` runs, it creates:

```
~/tscloc/YYYYMMDD-filename/
├── about.md               # Metadata table
├── transcript_source.md   # Formatted transcript with speaker labels
├── transcript.json        # Raw JSON (from transcribe.py)
└── transcript_output.md   # AI analysis (optional)
```

Folder name format: `YYYYMMDD-sanitized-filename` (max 50 chars in filename part).

## Configuration

No config files. All parameters are in SKILL.md:

| Parameter | Value | Location |
|-----------|-------|----------|
| Output directory | `~/tscloc/` | SKILL.md, Phase 1 |
| Default model | whisper-large-v3-turbo-mlx | SKILL.md, Phase 2 |
| EN-only model | distil-whisper-large-v3-mlx | SKILL.md, Phase 2 |
| Transcription timeout | 600000ms (10 min) | SKILL.md, Phase 2 |
| Diarization model | pyannote/speaker-diarization-3.1 | transcribe.py |
| Analysis language | Russian | SKILL.md, Phase 4 prompt |

## Known Limitations

- **Apple Silicon only** — mlx-whisper requires M1/M2/M3/M4
- **HuggingFace token** — required for pyannote diarization models
- **Model download** — whisper models must be pre-downloaded to `~/models/`
- **Analysis language** — AI analysis prompt is hardcoded in Russian
- **No Windows** — setup.sh supports macOS and Linux only
