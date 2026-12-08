#!/usr/bin/env bash
# Install local LaTeX environment (TeX Live + latexmk + poppler-utils),
# link `underleaf` into ~/.local/bin, and optionally install the Agent Skill.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BIN_DIR="${HOME}/.local/bin"
LINK_NAME="underleaf"
SKILL_NAME="underleaf"
SKILL_SRC="${SCRIPT_DIR}/skills/${SKILL_NAME}"

INSTALL_FULL=false
INSTALL_CJK=false
LINK_CLI=true
INSTALL_SKILL=false
SKILL_ONLY=false
DRY_RUN=false

usage() {
  cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Install TeX Live, latexmk, and poppler-utils for compiling Overleaf projects locally,
link build.sh as '${BIN_DIR}/${LINK_NAME}', and optionally install the Agent Skill.

Options:
  --full        Install full TeX Live (Ubuntu: texlive-full; macOS: mactex with GUI)
  --cjk         (Ubuntu) Also install XeLaTeX and CJK font support
  --skill       Also install the Agent Skill for Claude Code / Codex / Antigravity
  --skill-only  Skip LaTeX package installation; only link CLI and install the Agent Skill
  --no-link     Skip creating the '${BIN_DIR}/${LINK_NAME}' symlink
  --dry-run     Print commands without executing them
  -h, --help    Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --full)
      INSTALL_FULL=true
      shift
      ;;
    --cjk)
      INSTALL_CJK=true
      shift
      ;;
    --skill)
      INSTALL_SKILL=true
      shift
      ;;
    --skill-only)
      INSTALL_SKILL=true
      SKILL_ONLY=true
      shift
      ;;
    --no-link)
      LINK_CLI=false
      shift
      ;;
    --dry-run)
      DRY_RUN=true
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Error: unknown option '$1'" >&2
      echo >&2
      usage >&2
      exit 1
      ;;
  esac
done

run_cmd() {
  if [[ "$DRY_RUN" == true ]]; then
    printf '[dry-run]'
    printf ' %q' "$@"
    printf '\n'
  else
    "$@"
  fi
}

install_apt() {
  local sudo_prefix=()
  if [[ "$(id -u)" -ne 0 ]]; then
    if command -v sudo >/dev/null 2>&1; then
      sudo_prefix=(sudo)
    else
      echo "Error: root privileges or sudo are required to install apt packages." >&2
      exit 1
    fi
  fi

  local packages=()
  if [[ "$INSTALL_FULL" == true ]]; then
    packages+=(texlive-full latexmk poppler-utils)
  else
    packages+=(
      texlive-latex-extra
      texlive-fonts-recommended
      texlive-science
      texlive-bibtex-extra
      latexmk
      poppler-utils
    )
  fi

  if [[ "$INSTALL_CJK" == true && "$INSTALL_FULL" == false ]]; then
    packages+=(texlive-xetex texlive-lang-chinese fonts-noto-cjk)
  fi

  echo "==> Installing LaTeX packages via apt..."
  run_cmd ${sudo_prefix[@]+"${sudo_prefix[@]}"} apt-get update
  run_cmd ${sudo_prefix[@]+"${sudo_prefix[@]}"} apt-get install -y "${packages[@]}"
}

install_brew() {
  if ! command -v brew >/dev/null 2>&1; then
    echo "Error: Homebrew is not installed. Install it from https://brew.sh/ first." >&2
    exit 1
  fi

  echo "==> Installing LaTeX packages via Homebrew..."
  if [[ "$INSTALL_FULL" == true ]]; then
    run_cmd brew install --cask mactex
  else
    run_cmd brew install --cask mactex-no-gui
  fi
  run_cmd brew install poppler

  case ":${PATH}:" in
    *":/Library/TeX/texbin:"*) ;;
    *)
      echo
      echo "Note: On macOS, open a new terminal or add '/Library/TeX/texbin' to ~/.zshrc:"
      echo '  export PATH="/Library/TeX/texbin:$PATH"'
      ;;
  esac
}

link_cli() {
  local src="${SCRIPT_DIR}/build.sh"
  local dst="${BIN_DIR}/${LINK_NAME}"

  echo "==> Linking ${LINK_NAME} -> ${dst}"
  run_cmd chmod +x "$src"
  run_cmd mkdir -p "$BIN_DIR"
  run_cmd ln -sfn "$src" "$dst"

  case ":${PATH}:" in
    *":${BIN_DIR}:"*) ;;
    *)
      echo
      echo "Note: '${BIN_DIR}' is not in your PATH. Add this line to ~/.bashrc or ~/.zshrc:"
      echo "  export PATH=\"${BIN_DIR}:\$PATH\""
      ;;
  esac
}

install_skill() {
  if [[ ! -d "$SKILL_SRC" ]]; then
    echo "Error: skill directory '${SKILL_SRC}' not found." >&2
    exit 1
  fi

  local targets=("${HOME}/.agents/skills")
  if [[ -d "${HOME}/.claude" ]]; then
    targets+=("${HOME}/.claude/skills")
  fi
  if [[ -d "${HOME}/.codex" ]]; then
    targets+=("${HOME}/.codex/skills")
  fi

  echo "==> Installing Agent Skill (${SKILL_NAME})..."
  local dir
  for dir in "${targets[@]}"; do
    run_cmd mkdir -p "$dir"
    run_cmd ln -sfn "$SKILL_SRC" "${dir}/${SKILL_NAME}"
  done
}

verify_install() {
  if [[ "$DRY_RUN" == true ]]; then
    echo "==> Dry run complete. No changes were made."
    return
  fi

  # On macOS, MacTeX installs binaries under /Library/TeX/texbin which may not
  # be in PATH yet for the current shell session.
  if [[ -d "/Library/TeX/texbin" ]]; then
    export PATH="/Library/TeX/texbin:${PATH}"
  fi

  echo
  echo "==> Verifying installed tools..."
  for tool in latexmk pdflatex bibtex pdftotext; do
    if command -v "$tool" >/dev/null 2>&1; then
      printf "  [OK] %-10s %s\n" "$tool" "$(command -v "$tool")"
    else
      printf "  [MISSING] %s\n" "$tool"
    fi
  done

  if [[ "$LINK_CLI" == true ]]; then
    echo "  [OK] CLI linked at ${BIN_DIR}/${LINK_NAME}"
  fi
  if [[ "$INSTALL_SKILL" == true ]]; then
    echo "  [OK] Agent Skill linked from ${SKILL_SRC}"
  fi
  echo
  echo "Done! Try 'underleaf --help' or './build.sh --help'."
}

if [[ "$SKILL_ONLY" == false ]]; then
  OS_NAME="$(uname -s)"
  case "$OS_NAME" in
    Linux)
      if command -v apt-get >/dev/null 2>&1; then
        install_apt
      else
        echo "Error: automatic Linux installation currently supports Debian/Ubuntu (apt-get)." >&2
        echo "Please install TeX Live, latexmk, and poppler-utils with your distro's package manager," >&2
        echo "then re-run with --skill-only (or copy build.sh into your project)." >&2
        exit 1
      fi
      ;;
    Darwin)
      install_brew
      ;;
    *)
      echo "Error: unsupported OS '${OS_NAME}'." >&2
      exit 1
      ;;
  esac
fi

if [[ "$LINK_CLI" == true ]]; then
  link_cli
fi

if [[ "$INSTALL_SKILL" == true ]]; then
  install_skill
fi

verify_install
