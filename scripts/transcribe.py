#!/usr/bin/env python3
"""
Transcription with speaker diarization.
Uses mlx-whisper (Apple Silicon) + pyannote.audio.

Usage:
    python3 transcribe.py audio.mp4
    python3 transcribe.py audio.mp4 --language ru
    python3 transcribe.py audio.mp4 --language ru --num-speakers 3
    python3 transcribe.py audio.mp4 --no-diarize
    python3 transcribe.py audio.mp4 --model ~/models/distil-whisper-large-v3-mlx
"""

import argparse
import json
import os
import sys
import tempfile
import subprocess

import mlx_whisper


DEFAULT_MODEL = os.path.expanduser("~/models/whisper-large-v3-turbo-mlx")
DIARIZATION_MODEL = "pyannote/speaker-diarization-3.1"


def convert_to_wav(input_path: str) -> str:
    """Convert any audio/video to 16kHz mono WAV for pyannote."""
    wav_path = tempfile.mktemp(suffix=".wav")
    subprocess.run(
        ["ffmpeg", "-y", "-i", input_path, "-ar", "16000", "-ac", "1", wav_path],
        capture_output=True,
    )
    return wav_path


def transcribe_only(audio_path: str, model_path: str, language: str = None):
    """Transcribe without diarization — all segments assigned to SPEAKER_00."""
    print(f"[1/1] Transcribing with mlx-whisper (no diarization)...")
    kwargs = {"path_or_hf_repo": model_path}
    if language:
        kwargs["language"] = language

    result = mlx_whisper.transcribe(audio_path, **kwargs)
    segments = result["segments"]
    detected_lang = result.get("language", "?")
    print(f"       Language: {detected_lang}, segments: {len(segments)}")

    merged = []
    for seg in segments:
        merged.append({
            "start": seg["start"],
            "end": seg["end"],
            "speaker": "SPEAKER_00",
            "text": seg["text"].strip(),
        })

    return merged, detected_lang


def transcribe_with_speakers(
    audio_path: str,
    model_path: str,
    language: str = None,
    num_speakers: int = None,
):
    from pyannote.audio import Pipeline

    print(f"[1/3] Transcribing with mlx-whisper...")
    kwargs = {"path_or_hf_repo": model_path}
    if language:
        kwargs["language"] = language

    result = mlx_whisper.transcribe(audio_path, **kwargs)
    segments = result["segments"]
    detected_lang = result.get("language", "?")
    print(f"       Language: {detected_lang}, segments: {len(segments)}")

    print(f"[2/3] Running speaker diarization with pyannote...")
    wav_path = convert_to_wav(audio_path)
    pipeline = Pipeline.from_pretrained(DIARIZATION_MODEL)

    diarize_kwargs = {}
    if num_speakers:
        diarize_kwargs["num_speakers"] = num_speakers

    diarize_result = pipeline(wav_path, **diarize_kwargs)

    # Clean up temp file
    os.unlink(wav_path)

    print(f"[3/3] Merging transcription with speaker labels...")

    # pyannote v4: annotation is in .speaker_diarization
    annotation = getattr(diarize_result, "speaker_diarization", diarize_result)

    # Build speaker timeline
    speaker_segments = []
    for turn, _, speaker in annotation.itertracks(yield_label=True):
        speaker_segments.append({
            "start": turn.start,
            "end": turn.end,
            "speaker": speaker,
        })

    # Assign speaker to each whisper segment
    def find_speaker(seg_start, seg_end):
        """Find the speaker with most overlap for a given segment."""
        best_speaker = "UNKNOWN"
        best_overlap = 0
        for sp in speaker_segments:
            overlap_start = max(seg_start, sp["start"])
            overlap_end = min(seg_end, sp["end"])
            overlap = max(0, overlap_end - overlap_start)
            if overlap > best_overlap:
                best_overlap = overlap
                best_speaker = sp["speaker"]
        return best_speaker

    merged = []
    for seg in segments:
        speaker = find_speaker(seg["start"], seg["end"])
        merged.append({
            "start": seg["start"],
            "end": seg["end"],
            "speaker": speaker,
            "text": seg["text"].strip(),
        })

    return merged, detected_lang


def format_time(seconds: float) -> str:
    m, s = divmod(int(seconds), 60)
    h, m = divmod(m, 60)
    if h > 0:
        return f"{h}:{m:02d}:{s:02d}"
    return f"{m}:{s:02d}"


def print_transcript(merged):
    current_speaker = None
    for seg in merged:
        if not seg["text"]:
            continue
        if seg["speaker"] != current_speaker:
            current_speaker = seg["speaker"]
            print(f"\n[{current_speaker}]")
        time_str = format_time(seg["start"])
        print(f"  [{time_str}] {seg['text']}")


def save_transcript(merged, output_path, lang):
    # Create parent directories if needed
    os.makedirs(os.path.dirname(os.path.abspath(output_path)), exist_ok=True)

    data = {"language": lang, "segments": merged}
    with open(output_path, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)
    print(f"\nSaved JSON: {output_path}")


def main():
    parser = argparse.ArgumentParser(description="Transcribe with speaker diarization")
    parser.add_argument("audio", help="Path to audio/video file")
    parser.add_argument("--language", "-l", help="Language code (e.g., ru, en)")
    parser.add_argument("--num-speakers", "-n", type=int, help="Expected number of speakers")
    parser.add_argument("--output", "-o", help="Output JSON file path")
    parser.add_argument(
        "--model", "-m",
        default=DEFAULT_MODEL,
        help=f"Path to mlx-whisper model (default: {DEFAULT_MODEL})",
    )
    parser.add_argument(
        "--no-diarize",
        action="store_true",
        help="Skip speaker diarization (all segments → SPEAKER_00)",
    )
    args = parser.parse_args()

    if not os.path.exists(args.audio):
        print(f"Error: file not found: {args.audio}")
        sys.exit(1)

    model_path = os.path.expanduser(args.model)
    if not os.path.exists(model_path):
        print(f"Error: model not found: {model_path}")
        sys.exit(1)

    if args.no_diarize:
        merged, lang = transcribe_only(
            args.audio,
            model_path=model_path,
            language=args.language,
        )
    else:
        merged, lang = transcribe_with_speakers(
            args.audio,
            model_path=model_path,
            language=args.language,
            num_speakers=args.num_speakers,
        )

    print_transcript(merged)

    output = args.output or os.path.splitext(args.audio)[0] + "_transcript.json"
    save_transcript(merged, output, lang)


if __name__ == "__main__":
    main()
