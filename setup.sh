#!/bin/bash
set -euo pipefail

# claude-skill-tscloc installer
# Installs dependencies and sets up the /tscloc skill for Claude Code

REPO_DIR="$(cd "$(dirname "$0")" && pwd)"
SKILL_SOURCE="$REPO_DIR/skills/tscloc"
SKILL_TARGET="$HOME/.claude/skills/tscloc"
SCRIPT_SOURCE="$REPO_DIR/scripts/transcribe.py"
SCRIPT_TARGET="$HOME/models/transcribe.py"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

info()    { echo -e "${BLUE}[INFO]${NC} $1"; }
success() { echo -e "${GREEN}[OK]${NC} $1"; }
warn()    { echo -e "${YELLOW}[WARN]${NC} $1"; }
error()   { echo -e "${RED}[ERROR]${NC} $1"; }

installed=()
skipped=()
failed=()

# Detect OS
detect_os() {
    case "$(uname -s)" in
        Darwin*) OS="macos" ;;
        Linux*)  OS="linux" ;;
        *)       error "Unsupported OS: $(uname -s)"; exit 1 ;;
    esac
    info "Detected OS: $OS"

    if [[ "$OS" == "macos" ]]; then
        local arch
        arch="$(uname -m)"
        if [[ "$arch" != "arm64" ]]; then
            warn "This skill is optimized for Apple Silicon (arm64). Detected: $arch"
            warn "mlx-whisper requires Apple Silicon."
        fi
    fi
}

# Check if a command exists
has() { command -v "$1" &>/dev/null; }

# Ask for confirmation
confirm() {
    local prompt="$1"
    echo -en "${YELLOW}$prompt [y/N]:${NC} "
    read -r response
    [[ "$response" =~ ^[Yy]$ ]]
}

# Install Homebrew (macOS only)
install_brew() {
    if [[ "$OS" != "macos" ]]; then return; fi
    if has brew; then
        skipped+=("Homebrew (already installed)")
        return
    fi
    info "Homebrew is required on macOS for installing dependencies."
    if confirm "Install Homebrew?"; then
        /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
        installed+=("Homebrew")
    else
        warn "Skipping Homebrew. You may need to install dependencies manually."
        failed+=("Homebrew (skipped by user)")
    fi
}

# Install Python 3
install_python() {
    if has python3; then
        skipped+=("Python $(python3 --version 2>/dev/null | awk '{print $2}')")
        return
    fi
    info "Python 3 is required for mlx-whisper and pyannote."
    if confirm "Install Python 3?"; then
        if [[ "$OS" == "macos" ]] && has brew; then
            brew install python@3.12
        elif [[ "$OS" == "linux" ]]; then
            if has apt; then
                sudo apt update && sudo apt install -y python3 python3-pip
            elif has dnf; then
                sudo dnf install -y python3 python3-pip
            fi
        fi
        installed+=("Python 3")
    else
        failed+=("Python 3 (skipped by user)")
    fi
}

# Install ffmpeg
install_ffmpeg() {
    if has ffmpeg && has ffprobe; then
        skipped+=("ffmpeg/ffprobe")
        return
    fi
    info "ffmpeg is required for audio conversion and metadata extraction."
    if confirm "Install ffmpeg?"; then
        if [[ "$OS" == "macos" ]] && has brew; then
            brew install ffmpeg
        elif [[ "$OS" == "linux" ]]; then
            if has apt; then
                sudo apt update && sudo apt install -y ffmpeg
            elif has dnf; then
                sudo dnf install -y ffmpeg
            elif has pacman; then
                sudo pacman -S --noconfirm ffmpeg
            else
                error "No supported package manager found. Install ffmpeg manually."
                failed+=("ffmpeg")
                return
            fi
        fi
        installed+=("ffmpeg")
    else
        failed+=("ffmpeg (skipped by user)")
    fi
}

# Install mlx-whisper
install_mlx_whisper() {
    if python3 -c "import mlx_whisper" &>/dev/null; then
        skipped+=("mlx-whisper")
        return
    fi
    info "mlx-whisper is required for speech-to-text on Apple Silicon."
    if confirm "Install mlx-whisper?"; then
        pip3 install mlx-whisper
        installed+=("mlx-whisper")
    else
        failed+=("mlx-whisper (skipped by user)")
    fi
}

# Install pyannote.audio
install_pyannote() {
    if python3 -c "import pyannote.audio" &>/dev/null; then
        skipped+=("pyannote.audio")
        return
    fi
    info "pyannote.audio is required for speaker diarization."
    info "Note: diarization is optional — you can transcribe without it."
    if confirm "Install pyannote.audio?"; then
        pip3 install pyannote.audio
        installed+=("pyannote.audio")
    else
        warn "pyannote.audio is optional — transcription will work without diarization."
        failed+=("pyannote.audio (skipped by user)")
    fi
}

# Check HuggingFace token
check_hf_token() {
    local token_file="$HOME/.cache/huggingface/token"
    if [[ -f "$token_file" ]] && [[ -s "$token_file" ]]; then
        skipped+=("HuggingFace token")
        return
    fi

    # Check env var
    if [[ -n "${HUGGING_FACE_HUB_TOKEN:-}" ]] || [[ -n "${HF_TOKEN:-}" ]]; then
        skipped+=("HuggingFace token (env var)")
        return
    fi

    warn "HuggingFace token not found."
    info "A token is required for pyannote speaker diarization models."
    info "Steps:"
    info "  1. Create account at https://huggingface.co"
    info "  2. Accept model terms at https://huggingface.co/pyannote/speaker-diarization-3.1"
    info "  3. Run: huggingface-cli login"
    echo ""
    if has huggingface-cli; then
        if confirm "Run 'huggingface-cli login' now?"; then
            huggingface-cli login
            installed+=("HuggingFace token")
        else
            failed+=("HuggingFace token (skipped)")
        fi
    else
        info "Install huggingface-cli: pip3 install huggingface_hub"
        failed+=("HuggingFace token (huggingface-cli not found)")
    fi
}

# Check whisper models
check_models() {
    local turbo="$HOME/models/whisper-large-v3-turbo-mlx"
    local distil="$HOME/models/distil-whisper-large-v3-mlx"

    if [[ -d "$turbo" ]]; then
        skipped+=("Whisper model: turbo ($(basename "$turbo"))")
    else
        warn "Whisper turbo model not found at: $turbo"
        info "Download: huggingface-cli download mlx-community/whisper-large-v3-turbo-mlx --local-dir $turbo"
        failed+=("Whisper turbo model")
    fi

    if [[ -d "$distil" ]]; then
        skipped+=("Whisper model: distil ($(basename "$distil"))")
    else
        warn "Whisper distil model not found at: $distil"
        info "Download: huggingface-cli download mlx-community/distil-whisper-large-v3 --local-dir $distil"
        failed+=("Whisper distil model (optional, EN-only)")
    fi
}

# Set up skill symlink
setup_skill_symlink() {
    info "Setting up skill symlink..."

    mkdir -p "$HOME/.claude/skills"

    if [[ -L "$SKILL_TARGET" ]]; then
        local current_target
        current_target="$(readlink "$SKILL_TARGET")"
        if [[ "$current_target" == "$SKILL_SOURCE" ]]; then
            skipped+=("Skill symlink (already correct)")
            return
        fi
        warn "Existing symlink points to: $current_target"
        if confirm "Update symlink to point to this repo?"; then
            rm "$SKILL_TARGET"
            ln -s "$SKILL_SOURCE" "$SKILL_TARGET"
            installed+=("Skill symlink updated")
        fi
    elif [[ -d "$SKILL_TARGET" ]]; then
        warn "Directory exists at $SKILL_TARGET (not a symlink)"
        if confirm "Replace with symlink to this repo?"; then
            rm -rf "$SKILL_TARGET"
            ln -s "$SKILL_SOURCE" "$SKILL_TARGET"
            installed+=("Skill symlink (replaced directory)")
        fi
    else
        ln -s "$SKILL_SOURCE" "$SKILL_TARGET"
        installed+=("Skill symlink created")
    fi
}

# Set up transcribe.py symlink
setup_script_symlink() {
    info "Setting up transcribe.py symlink..."

    mkdir -p "$(dirname "$SCRIPT_TARGET")"

    if [[ -L "$SCRIPT_TARGET" ]]; then
        local current_target
        current_target="$(readlink "$SCRIPT_TARGET")"
        if [[ "$current_target" == "$SCRIPT_SOURCE" ]]; then
            skipped+=("Script symlink (already correct)")
            return
        fi
        warn "Existing symlink points to: $current_target"
        if confirm "Update symlink to point to this repo?"; then
            rm "$SCRIPT_TARGET"
            ln -s "$SCRIPT_SOURCE" "$SCRIPT_TARGET"
            installed+=("Script symlink updated")
        fi
    elif [[ -f "$SCRIPT_TARGET" ]]; then
        warn "File exists at $SCRIPT_TARGET (not a symlink)"
        if confirm "Back up and replace with symlink?"; then
            mv "$SCRIPT_TARGET" "${SCRIPT_TARGET}.bak"
            info "Backup saved: ${SCRIPT_TARGET}.bak"
            ln -s "$SCRIPT_SOURCE" "$SCRIPT_TARGET"
            installed+=("Script symlink (replaced, backup saved)")
        fi
    else
        ln -s "$SCRIPT_SOURCE" "$SCRIPT_TARGET"
        installed+=("Script symlink created")
    fi
}

# Print summary
print_summary() {
    echo ""
    echo "============================================================"
    echo "  claude-skill-tscloc — Setup Summary"
    echo "============================================================"

    if [[ ${#installed[@]} -gt 0 ]]; then
        echo ""
        echo -e "${GREEN}Installed:${NC}"
        for item in "${installed[@]}"; do
            echo "  + $item"
        done
    fi

    if [[ ${#skipped[@]} -gt 0 ]]; then
        echo ""
        echo -e "${BLUE}Already installed:${NC}"
        for item in "${skipped[@]}"; do
            echo "  - $item"
        done
    fi

    if [[ ${#failed[@]} -gt 0 ]]; then
        echo ""
        echo -e "${YELLOW}Skipped/Failed:${NC}"
        for item in "${failed[@]}"; do
            echo "  ! $item"
        done
    fi

    echo ""
    echo "------------------------------------------------------------"

    # Verification
    local all_ok=true
    echo ""
    echo "Verification:"
    if has python3; then
        echo -e "  ${GREEN}✓${NC} python3 $(python3 --version 2>/dev/null | awk '{print $2}')"
    else
        echo -e "  ${RED}✗${NC} python3 not found"
        all_ok=false
    fi
    if has ffmpeg; then
        echo -e "  ${GREEN}✓${NC} ffmpeg installed"
    else
        echo -e "  ${RED}✗${NC} ffmpeg not found"
        all_ok=false
    fi
    if has ffprobe; then
        echo -e "  ${GREEN}✓${NC} ffprobe installed"
    else
        echo -e "  ${RED}✗${NC} ffprobe not found"
        all_ok=false
    fi
    if python3 -c "import mlx_whisper" &>/dev/null; then
        echo -e "  ${GREEN}✓${NC} mlx-whisper installed"
    else
        echo -e "  ${RED}✗${NC} mlx-whisper not installed"
        all_ok=false
    fi
    if python3 -c "import pyannote.audio" &>/dev/null; then
        echo -e "  ${GREEN}✓${NC} pyannote.audio installed"
    else
        echo -e "  ${YELLOW}~${NC} pyannote.audio not installed (optional, needed for diarization)"
    fi
    if [[ -d "$HOME/models/whisper-large-v3-turbo-mlx" ]]; then
        echo -e "  ${GREEN}✓${NC} Whisper turbo model"
    else
        echo -e "  ${RED}✗${NC} Whisper turbo model not found"
        all_ok=false
    fi
    if [[ -L "$SKILL_TARGET" ]]; then
        echo -e "  ${GREEN}✓${NC} Skill symlink: $(readlink "$SKILL_TARGET")"
    else
        echo -e "  ${RED}✗${NC} Skill symlink not set up"
        all_ok=false
    fi
    if [[ -L "$SCRIPT_TARGET" ]]; then
        echo -e "  ${GREEN}✓${NC} Script symlink: $(readlink "$SCRIPT_TARGET")"
    else
        echo -e "  ${YELLOW}~${NC} Script symlink not set up"
    fi

    echo ""
    if $all_ok; then
        echo -e "${GREEN}Setup complete! Use /tscloc <file> in Claude Code.${NC}"
    else
        echo -e "${YELLOW}Some components are missing. Check the output above.${NC}"
    fi
    echo "============================================================"
}

# Main
main() {
    echo ""
    echo "============================================================"
    echo "  claude-skill-tscloc — Setup"
    echo "  Local transcription with speaker diarization"
    echo "  (mlx-whisper + pyannote.audio on Apple Silicon)"
    echo "============================================================"
    echo ""

    detect_os
    echo ""

    install_brew
    install_python
    install_ffmpeg
    install_mlx_whisper
    install_pyannote
    check_hf_token
    check_models
    setup_skill_symlink
    setup_script_symlink
    print_summary
}

main
