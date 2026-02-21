# claude-skill-tscloc

A [Claude Code](https://docs.anthropic.com/en/docs/claude-code) skill for local transcription of audio/video files with speaker diarization on Apple Silicon.

**macOS (Apple Silicon)** | **MIT License**

## What It Does

`/tscloc` transcribes a local audio or video file using mlx-whisper, optionally separates speakers via pyannote.audio, and produces a structured folder with metadata, formatted transcript, and AI analysis.

**Output example:**

```
============================================================
TRANSCRIPTION COMPLETE
============================================================
Source:      ~/recordings/team-meeting.m4a
Duration:    12:45
Language:    ru
Speakers:    3
Folder:      ~/tscloc/20260220-team-meeting/

Files:
  about.md               — metadata
  transcript_source.md   — formatted transcript
  transcript.json        — raw JSON (24KB)
  transcript_output.md   — AI analysis
============================================================
```

## Prerequisites

| Tool | Required | Purpose | Install |
|------|----------|---------|---------|
| [Claude Code](https://docs.anthropic.com/en/docs/claude-code) | yes | AI assistant that runs the skill | `npm install -g @anthropic-ai/claude-code` |
| [Python 3.10+](https://python.org) | yes | Runtime for whisper and pyannote | `brew install python@3.12` |
| [ffmpeg](https://ffmpeg.org) | yes | Audio conversion and metadata | `brew install ffmpeg` |
| [mlx-whisper](https://github.com/ml-explore/mlx-examples) | yes | Speech-to-text on Apple Silicon | `pip3 install mlx-whisper` |
| [pyannote.audio](https://github.com/pyannote/pyannote-audio) | for diarization | Speaker separation | `pip3 install pyannote.audio` |
| [HuggingFace token](https://huggingface.co/settings/tokens) | for diarization | Access pyannote models | `huggingface-cli login` |

**Whisper models** must be downloaded to `~/models/`:

```bash
# Multilingual (default)
huggingface-cli download mlx-community/whisper-large-v3-turbo-mlx \
  --local-dir ~/models/whisper-large-v3-turbo-mlx

# English-only (faster, optional)
huggingface-cli download mlx-community/distil-whisper-large-v3 \
  --local-dir ~/models/distil-whisper-large-v3-mlx
```

## Quick Setup

Clone the repo and run the installer:

```bash
git clone https://github.com/dkh-ai/claude-skill-tscloc.git
cd claude-skill-tscloc
chmod +x setup.sh
./setup.sh
```

The installer will:
1. Check each dependency and offer to install missing ones
2. Verify HuggingFace token for pyannote
3. Check whisper model directories
4. Create symlinks for the skill and helper script

## Usage

In Claude Code, type:

```
/tscloc ~/recordings/meeting.m4a
```

Or just type `/tscloc` and Claude will ask for the file path.

### Workflow

1. **Setup** — validates the file, gets metadata via ffprobe, asks for options
2. **Transcribe** — runs mlx-whisper with optional pyannote diarization
3. **Save** — creates `about.md` and `transcript_source.md` from JSON
4. **Analyze** (optional) — AI analysis: TLDR, topics, decisions, action items

### Options

Claude asks before transcription:

| Option | Choices | Default |
|--------|---------|---------|
| Language | auto / ru / en / other | auto |
| Diarization | yes / no | yes |
| AI analysis | yes / no | yes |

## Supported Formats

`mp4`, `mp3`, `wav`, `m4a`, `mov`, `webm`, `ogg`, `flac`

## Output Structure

```
~/tscloc/20260220-team-meeting/
├── about.md               # File metadata table
├── transcript_source.md   # Formatted transcript with speakers
├── transcript.json        # Raw JSON data
└── transcript_output.md   # AI analysis (if requested)
```

## Troubleshooting

### HuggingFace token error

```
pyannote requires authentication token
```

Fix:
```bash
# 1. Create account at huggingface.co
# 2. Accept model terms at https://huggingface.co/pyannote/speaker-diarization-3.1
# 3. Login:
huggingface-cli login
```

### Model not found

```bash
# Download the multilingual model:
huggingface-cli download mlx-community/whisper-large-v3-turbo-mlx \
  --local-dir ~/models/whisper-large-v3-turbo-mlx
```

### Transcription takes too long

For files longer than 10 minutes, try:
- Use `--no-diarize` (diarization is the slow part)
- Use the English-only distil model (faster)

## License

MIT — see [LICENSE](LICENSE).
