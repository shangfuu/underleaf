#!/usr/bin/env bash
# Install local LaTeX environment (TeX Live + latexmk + biber + poppler-utils),
# install `underleaf` into ~/.local/bin, and optionally install the Agent Skill.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILL_SRC="$(cd "${SCRIPT_DIR}/.." && pwd)"
SHARE_DIR="${HOME}/.local/share/underleaf"
BIN_DIR="${HOME}/.local/bin"
LINK_NAME="underleaf"
SKILL_NAME="underleaf"

INSTALL_FULL=false
INSTALL_CJK=false
LINK_CLI=true
INSTALL_SKILL=false
SKIP_PACKAGES=false
DRY_RUN=false
SKILL_WARNED=false

usage() {
  cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Install TeX Live, latexmk, biber, and poppler-utils for compiling Overleaf projects locally,
install build.sh as '${BIN_DIR}/${LINK_NAME}', and optionally install the Agent Skill.

Options:
  --full        Install full TeX Live (Ubuntu: texlive-full; macOS: mactex with GUI)
  --cjk         (Ubuntu) Also install XeLaTeX and CJK font support
  --skill       Also install the Agent Skill for Claude Code / Codex / Antigravity
  --skill-only  Skip LaTeX package installation; only install CLI and Agent Skill
  --cli-only    Skip LaTeX packages and skill links; only install '${BIN_DIR}/${LINK_NAME}'
  --no-link     Skip installing '${BIN_DIR}/${LINK_NAME}'
  --dry-run     Print commands without executing them
  -h, --help    Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --full) INSTALL_FULL=true; shift ;;
    --cjk) INSTALL_CJK=true; shift ;;
    --skill) INSTALL_SKILL=true; shift ;;
    --skill-only) INSTALL_SKILL=true; SKIP_PACKAGES=true; shift ;;
    --cli-only) INSTALL_SKILL=false; SKIP_PACKAGES=true; LINK_CLI=true; shift ;;
    --no-link) LINK_CLI=false; shift ;;
    --dry-run) DRY_RUN=true; shift ;;
    -h|--help) usage; exit 0 ;;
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
    packages+=(texlive-full latexmk biber poppler-utils)
  else
    packages+=(
      texlive-latex-extra
      texlive-fonts-recommended
      texlive-science
      texlive-bibtex-extra
      biber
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

  if [[ -d "/Library/TeX/texbin" ]]; then
    export PATH="/Library/TeX/texbin:${PATH}"
  fi

  if [[ "$INSTALL_FULL" == true ]]; then
    echo "==> Installing full MacTeX via Homebrew..."
    run_cmd brew install --cask mactex
  elif command -v latexmk >/dev/null 2>&1 && command -v pdflatex >/dev/null 2>&1; then
    echo "==> Existing TeX installation detected (latexmk + pdflatex); skipping 4 GB mactex-no-gui download."
    echo "    (Pass --full if you want to install full MacTeX.)"
  else
    echo "==> Installing mactex-no-gui via Homebrew..."
    run_cmd brew install --cask mactex-no-gui
  fi

  if command -v pdftotext >/dev/null 2>&1 && command -v pdfinfo >/dev/null 2>&1; then
    echo "==> poppler already installed; skipping brew install poppler."
  else
    run_cmd brew install poppler
  fi

  case ":${PATH}:" in
    *":/Library/TeX/texbin:"*) ;;
    *)
      if [[ -d "/Library/TeX/texbin" || "$DRY_RUN" == true ]]; then
        echo
        echo "Note: On macOS, open a new terminal or add '/Library/TeX/texbin' to ~/.zshrc:"
        echo '  export PATH="/Library/TeX/texbin:$PATH"'
      fi
      ;;
  esac
}

install_cli() {
  local src="${SCRIPT_DIR}/build.sh"
  local stable_copy="${SHARE_DIR}/build.sh"
  local tmp_copy="${SHARE_DIR}/build.sh.tmp.$$"
  local dst="${BIN_DIR}/${LINK_NAME}"

  # Guard against clobbering an unrelated file or unrelated live symlink at ~/.local/bin/underleaf
  if [[ -e "$dst" ]]; then
    if ! grep -q "underleaf: local Overleaf" "$dst" 2>/dev/null; then
      echo "Error: '${dst}' already exists and is not an underleaf script. Remove or move it first." >&2
      exit 1
    fi
  fi

  # Copy atomically via temp file + mv so upgrading does not disrupt a running watch process.
  echo "==> Installing ${LINK_NAME} -> ${dst}"
  run_cmd mkdir -p "$SHARE_DIR" "$BIN_DIR"
  run_cmd cp "$src" "$tmp_copy"
  run_cmd chmod +x "$tmp_copy"
  run_cmd mv -f "$tmp_copy" "$stable_copy"
  run_cmd ln -sfn "$stable_copy" "$dst"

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

  local src_real link_source
  src_real="$(cd "$SKILL_SRC" && pwd -P)"
  link_source="$SKILL_SRC"

  # If run from a versioned plugin cache, stage a stable copy in ~/.local/share/underleaf/skill
  # so future plugin version bumps do not leave dangling skill symlinks.
  case "$src_real" in
    */plugins/cache/*)
      local stable_skill="${SHARE_DIR}/skill"
      echo "==> Staging stable skill copy -> ${stable_skill}"
      run_cmd mkdir -p "$SHARE_DIR"
      if [[ "$DRY_RUN" == false ]]; then
        rm -rf "${stable_skill}.tmp.$$"
        cp -R "$SKILL_SRC" "${stable_skill}.tmp.$$"
        rm -rf "$stable_skill"
        mv "${stable_skill}.tmp.$$" "$stable_skill"
      else
        echo "[dry-run] cp -R ${SKILL_SRC} ${stable_skill}"
      fi
      link_source="$stable_skill"
      src_real="$stable_skill"
      ;;
  esac

  local targets=("${HOME}/.agents/skills")
  if [[ -d "${HOME}/.claude" ]]; then
    targets+=("${HOME}/.claude/skills")
  fi
  if [[ -d "${HOME}/.codex" ]]; then
    targets+=("${HOME}/.codex/skills")
  fi

  echo "==> Installing Agent Skill (${SKILL_NAME})..."
  local dir dst dst_real
  for dir in "${targets[@]}"; do
    dst="${dir}/${SKILL_NAME}"
    if [[ -L "$dst" ]]; then
      dst_real="$(cd "$dst" 2>/dev/null && pwd -P || true)"
      if [[ -n "$dst_real" && "$dst_real" == "$src_real" ]]; then
        echo "  [SKIP] ${dst} already points to ${src_real}"
        continue
      fi
      run_cmd ln -sfn "$link_source" "$dst"
    elif [[ -d "$dst" ]]; then
      dst_real="$(cd "$dst" 2>/dev/null && pwd -P || true)"
      if [[ -n "$dst_real" && "$dst_real" == "$src_real" ]]; then
        echo "  [SKIP] ${dst} is already the active skill directory"
        continue
      fi
      echo "  [WARN] ${dst} is an existing real directory (not a symlink). Skipping to avoid nesting; remove or back it up to replace." >&2
      SKILL_WARNED=true
    else
      run_cmd mkdir -p "$dir"
      run_cmd ln -sfn "$link_source" "$dst"
    fi
  done
}

verify_install() {
  if [[ "$DRY_RUN" == true ]]; then
    echo "==> Dry run complete. No changes were made."
    return 0
  fi

  for extra_bin in "${BIN_DIR}" "/Library/TeX/texbin"; do
    if [[ -d "$extra_bin" ]]; then
      export PATH="${extra_bin}:${PATH}"
    fi
  done

  echo
  echo "==> Verifying installed tools..."
  local missing_core=0
  local tool
  for tool in latexmk pdflatex bibtex biber pdftotext; do
    if command -v "$tool" >/dev/null 2>&1; then
      printf "  [OK]       %-10s %s\n" "$tool" "$(command -v "$tool")"
    else
      printf "  [MISSING]  %s\n" "$tool"
      case "$tool" in
        latexmk|pdflatex|pdftotext)
          [[ "$SKIP_PACKAGES" == false ]] && missing_core=1
          ;;
      esac
    fi
  done

  if [[ "$LINK_CLI" == true ]]; then
    if [[ -x "${BIN_DIR}/${LINK_NAME}" ]]; then
      echo "  [OK]       CLI installed at ${BIN_DIR}/${LINK_NAME}"
    else
      echo "  [MISSING]  CLI at ${BIN_DIR}/${LINK_NAME}"
      missing_core=1
    fi
  fi
  if [[ "$INSTALL_SKILL" == true ]]; then
    if [[ "$SKILL_WARNED" == true ]]; then
      echo "  [WARN]     One or more existing skill directories were left untouched (see warnings above)"
    else
      echo "  [OK]       Agent Skill linked from ${SKILL_SRC}"
    fi
  fi

  if [[ "$missing_core" -ne 0 ]]; then
    echo
    echo "Install finished with missing core tools above." >&2
    return 1
  fi
  echo
  echo "Done! Try 'underleaf doctor' or 'underleaf --help'."
}

if [[ "$SKIP_PACKAGES" == false ]]; then
  OS_NAME="$(uname -s)"
  case "$OS_NAME" in
    Linux)
      if command -v apt-get >/dev/null 2>&1; then
        install_apt
      else
        echo "Error: automatic Linux installation currently supports Debian/Ubuntu (apt-get)." >&2
        echo "Please install TeX Live, latexmk, biber, and poppler-utils with your distro's package manager," >&2
        echo "then re-run with --cli-only (or --skill-only)." >&2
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
  install_cli
fi

if [[ "$INSTALL_SKILL" == true ]]; then
  install_skill
fi

verify_install
