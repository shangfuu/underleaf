#!/usr/bin/env bash
# underleaf: local Overleaf / LaTeX build and auto-watch helper.
#
# Can be used either:
#   1. Globally (installed as `underleaf` via install.sh)
#   2. Standalone copied into any Overleaf project directory as `./build.sh`
set -euo pipefail

resolve_self() {
  local src="${BASH_SOURCE[0]}"
  while [[ -L "$src" ]]; do
    local dir
    dir="$(cd -P "$(dirname "$src")" && pwd)"
    src="$(readlink "$src")"
    [[ "$src" != /* ]] && src="${dir}/${src}"
  done
  cd -P "$(dirname "$src")" && printf '%s/%s\n' "$(pwd)" "$(basename "$src")"
}

SELF_PATH="$(resolve_self)"
INVOKED_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WATCH_PID_FILE=".underleaf.watch.pid"

CMD=""
TARGET=""
TEX_FILE=""
ENGINE="pdflatex"
OPEN_VIEWER=false
FORCE=false
PACK_FULL=false
PACK_SINCE=""
PACK_OUTPUT=""

usage() {
  local prog
  prog="$(basename "$0")"
  cat <<EOF
Usage: ${prog} [COMMAND] [TARGET] [OPTIONS]

Commands:
  build      Compile once and produce PDF (default)
  watch      Watch files and recompile PDF automatically on every save (Ctrl+C to stop)
  clean      Remove intermediate build files, keep the compiled PDF
  cleanall   Remove intermediate build files and the compiled PDF
  check      Check watch status, undefined references/citations, and PDF page count (read-only)
  pack       Export clean source files to a .zip for Overleaf (changed files by default in Git repos)
  init DIR   Copy standalone build.sh into an Overleaf project directory

Target (optional):
  A project directory (defaults to main.tex inside it) or a specific .tex file.
  When omitted, uses the current directory (or the script's directory if run as
  path/to/project/build.sh).

Options:
  -f, --file FILE       Main .tex filename (default: main.tex)
  -e, --engine ENGINE   LaTeX engine: pdflatex | xelatex | lualatex (default: pdflatex)
  --view                In watch mode, open the default PDF viewer (default: no viewer)
  --force               Override the running-watch guard for build
  --full                (pack) Export the entire clean project (for Overleaf Upload Project)
  --since REF           (pack) Export files changed since Git REF (e.g. HEAD~1, origin/main)
  -o, --output FILE     (pack) Custom output .zip path
  -h, --help            Show this help message

Examples:
  ${prog}                        # compile main.tex once
  ${prog} watch                  # auto-recompile main.pdf on save
  ${prog} watch ./my_paper       # watch a specific project folder
  ${prog} build -f paper.tex     # compile paper.tex once
  ${prog} watch -e xelatex       # watch using XeLaTeX (e.g. for CJK fonts)
  ${prog} check                  # read-only check (safe while watch is running)
  ${prog} pack                   # list & zip changed source files (Git repos)
  ${prog} pack --since HEAD~2    # zip files changed since 2 commits ago
  ${prog} pack --full            # zip full clean project for Overleaf Upload Project
  ${prog} clean                  # clean aux/log/bbl files, keep main.pdf
  ${prog} init ./my_paper        # copy build.sh into ./my_paper
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    build|watch|clean|cleanall|check|pack|init)
      if [[ -z "$CMD" ]]; then
        CMD="$1"
      elif [[ -z "$TARGET" ]]; then
        TARGET="$1"
      else
        echo "Error: unexpected argument '$1'" >&2
        exit 1
      fi
      shift
      ;;
    -f|--file)
      [[ $# -ge 2 ]] || { echo "Error: $1 requires a filename" >&2; exit 1; }
      TEX_FILE="$2"
      shift 2
      ;;
    -e|--engine)
      [[ $# -ge 2 ]] || { echo "Error: $1 requires an engine name" >&2; exit 1; }
      ENGINE="$2"
      shift 2
      ;;
    --view)
      OPEN_VIEWER=true
      shift
      ;;
    --force)
      FORCE=true
      shift
      ;;
    --full)
      PACK_FULL=true
      shift
      ;;
    --since)
      [[ $# -ge 2 ]] || { echo "Error: $1 requires a Git ref" >&2; exit 1; }
      PACK_SINCE="$2"
      shift 2
      ;;
    -o|--output)
      [[ $# -ge 2 ]] || { echo "Error: $1 requires an output path" >&2; exit 1; }
      PACK_OUTPUT="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    -*)
      echo "Error: unknown option '$1'" >&2
      echo >&2
      usage >&2
      exit 1
      ;;
    *)
      if [[ -z "$TARGET" ]]; then
        TARGET="$1"
      else
        echo "Error: unexpected argument '$1'" >&2
        exit 1
      fi
      shift
      ;;
  esac
done

CMD="${CMD:-build}"

if [[ "$CMD" == "init" ]]; then
  DEST_DIR="${TARGET:-.}"
  if [[ ! -d "$DEST_DIR" ]]; then
    echo "Error: directory '${DEST_DIR}' does not exist." >&2
    exit 1
  fi
  DEST_FILE="${DEST_DIR%/}/build.sh"
  if [[ "$(cd "$DEST_DIR" && pwd)/build.sh" == "$SELF_PATH" ]]; then
    echo "Error: destination is the source build.sh itself." >&2
    exit 1
  fi
  cp "$SELF_PATH" "$DEST_FILE"
  chmod +x "$DEST_FILE"
  echo "Copied standalone build.sh to ${DEST_FILE}"
  echo "Run: cd ${DEST_DIR} && ./build.sh watch"
  exit 0
fi

# Pack does not require latexmk and works on any project directory.
is_excluded_pack_file() {
  local rel="$1"
  rel="${rel#./}"
  local base
  base="$(basename "$rel")"

  case "$rel" in
    .git/*|.vscode/*|.idea/*|__pycache__/*|*/__pycache__/*|.hyperframes/*|brag-output/*)
      return 0
      ;;
  esac

  case "$base" in
    build.sh|.underleaf.watch.pid|.DS_Store|Thumbs.db|overleaf_patch_*.zip|overleaf_full_*.zip)
      return 0
      ;;
    *.aux|*.bbl|*.bcf|*.blg|*.brf|*.dvi|*.fdb_latexmk|*.fls|*.idx|*.ilg|*.ind|*.lof|*.log|*.lot|*.nav|*.out|*.run.xml|*.snm|*.synctex.gz|*.toc|*.xdv|*.bak|*~|*.swp)
      return 0
      ;;
  esac

  # Exclude compiled PDFs that correspond to a .tex file (e.g. main.pdf next to main.tex),
  # while keeping vector figure PDFs such as figures/arch.pdf.
  if [[ "$rel" == *.pdf && -f "${rel%.pdf}.tex" ]]; then
    return 0
  fi

  return 1
}

run_pack() {
  local workdir=""
  if [[ -n "$TARGET" ]]; then
    if [[ -f "$TARGET" ]]; then
      workdir="$(cd "$(dirname "$TARGET")" && pwd)"
    elif [[ -d "$TARGET" ]]; then
      workdir="$(cd "$TARGET" && pwd)"
    else
      echo "Error: target '${TARGET}' does not exist." >&2
      exit 1
    fi
  else
    workdir="$PWD"
  fi

  local out_zip="$PACK_OUTPUT"
  local ts
  ts="$(date +%Y%m%d_%H%M%S)"
  local in_git=false
  if command -v git >/dev/null 2>&1 && (cd "$workdir" && git rev-parse --is-inside-work-tree >/dev/null 2>&1); then
    in_git=true
  fi

  local mode="patch"
  if [[ "$PACK_FULL" == true ]]; then
    mode="full"
  elif [[ "$in_git" == false ]]; then
    mode="full"
    echo "Note: '${workdir}' is not a Git repository; packing the full clean project (--full)."
  fi

  if [[ -z "$out_zip" ]]; then
    if [[ "$mode" == "full" ]]; then
      out_zip="${workdir}/overleaf_full_${ts}.zip"
    else
      out_zip="${workdir}/overleaf_patch_${ts}.zip"
    fi
  elif [[ "$out_zip" != /* ]]; then
    out_zip="${PWD}/${out_zip}"
  fi

  cd "$workdir"

  local raw_list=""
  if [[ "$mode" == "full" ]]; then
    raw_list="$(find . -type f | sed 's|^\./||' | LC_ALL=C sort)"
  else
    local git_files=""
    if [[ -n "$PACK_SINCE" ]]; then
      if ! git rev-parse --verify "$PACK_SINCE" >/dev/null 2>&1; then
        echo "Error: Git ref '${PACK_SINCE}' not found." >&2
        exit 1
      fi
      git_files+="$(git diff --name-only --diff-filter=ACMR "$PACK_SINCE" -- .)"$'\n'
    elif git rev-parse --verify HEAD >/dev/null 2>&1; then
      git_files+="$(git diff --name-only --diff-filter=ACMR HEAD -- .)"$'\n'
    else
      git_files+="$(git diff --cached --name-only --diff-filter=ACMR -- .)"$'\n'
    fi
    git_files+="$(git ls-files --others --exclude-standard -- .)"$'\n'
    raw_list="$(printf '%s' "$git_files" | awk 'NF' | LC_ALL=C sort -u)"
  fi

  local files=()
  local out_rel=""
  case "$out_zip" in
    "${workdir}/"*) out_rel="${out_zip#${workdir}/}" ;;
  esac

  local rel
  while IFS= read -r rel; do
    [[ -n "$rel" ]] || continue
    [[ -f "$rel" ]] || continue
    [[ -n "$out_rel" && "$rel" == "$out_rel" ]] && continue
    if is_excluded_pack_file "$rel"; then
      continue
    fi
    files+=("$rel")
  done <<< "$raw_list"

  if [[ ${#files[@]} -eq 0 ]]; then
    if [[ "$mode" == "patch" && -z "$PACK_SINCE" ]]; then
      echo "No uncommitted source changes found in ${workdir}."
      echo "Tip: pass '--since <ref>' (e.g. '$(basename "$0") pack --since HEAD~1') to export committed changes, or '--full' for the entire clean project."
    else
      echo "No source files matched for export in ${workdir}."
    fi
    exit 0
  fi

  mkdir -p "$(dirname "$out_zip")"
  rm -f "$out_zip"

  if command -v zip >/dev/null 2>&1; then
    printf '%s\n' "${files[@]}" | zip -q -@ "$out_zip"
  elif command -v python3 >/dev/null 2>&1; then
    printf '%s\n' "${files[@]}" | python3 -c '
import sys, zipfile
out = sys.argv[1]
with zipfile.ZipFile(out, "w", compression=zipfile.ZIP_DEFLATED) as zf:
    for line in sys.stdin:
        p = line.rstrip("\r\n")
        if p:
            zf.write(p, p)
' "$out_zip"
  else
    echo "Error: neither 'zip' nor 'python3' is installed." >&2
    exit 1
  fi

  echo "==> Packed ${#files[@]} file(s) (${mode} mode) -> ${out_zip}"
  for rel in "${files[@]}"; do
    echo "  + ${rel}"
  done
  echo
  if [[ "$mode" == "full" ]]; then
    echo "Next step: In Overleaf, click New Project -> Upload Project and select this .zip."
  else
    echo "Next step: Overleaf does not auto-extract a .zip dragged into an existing project."
    echo "Upload the listed files into their matching folders in Overleaf (or use '--full' for New Project -> Upload Project)."
  fi
}

if [[ "$CMD" == "pack" ]]; then
  run_pack
  exit 0
fi

case "$ENGINE" in
  pdflatex) ENGINE_FLAG="-pdf" ;;
  xelatex)  ENGINE_FLAG="-xelatex" ;;
  lualatex) ENGINE_FLAG="-lualatex" ;;
  *)
    echo "Error: unsupported engine '${ENGINE}'. Choose pdflatex, xelatex, or lualatex." >&2
    exit 1
    ;;
esac

if [[ -d "/Library/TeX/texbin" ]]; then
  case ":${PATH}:" in
    *":/Library/TeX/texbin:"*) ;;
    *) export PATH="/Library/TeX/texbin:${PATH}" ;;
  esac
fi

if ! command -v latexmk >/dev/null 2>&1; then
  echo "Error: 'latexmk' is not installed. Run ./install.sh first." >&2
  exit 1
fi

# Resolve working directory and main .tex filename
WORKDIR=""
if [[ -n "$TARGET" ]]; then
  if [[ -f "$TARGET" ]]; then
    WORKDIR="$(cd "$(dirname "$TARGET")" && pwd)"
    TEX_FILE="$(basename "$TARGET")"
  elif [[ -d "$TARGET" ]]; then
    WORKDIR="$(cd "$TARGET" && pwd)"
    TEX_FILE="${TEX_FILE:-main.tex}"
  else
    echo "Error: target '${TARGET}' does not exist." >&2
    exit 1
  fi
else
  TEX_FILE="${TEX_FILE:-main.tex}"
  if [[ -f "${PWD}/${TEX_FILE}" ]]; then
    WORKDIR="$PWD"
  elif [[ -f "${INVOKED_DIR}/${TEX_FILE}" ]]; then
    WORKDIR="$INVOKED_DIR"
  else
    echo "Error: '${TEX_FILE}' not found in '${PWD}'." >&2
    echo "Specify a directory or file, e.g.: $(basename "$0") ${CMD} path/to/main.tex" >&2
    exit 1
  fi
fi

cd "$WORKDIR"

if [[ ! -f "$TEX_FILE" ]]; then
  echo "Error: '${TEX_FILE}' not found in '${WORKDIR}'." >&2
  exit 1
fi

STEM="${TEX_FILE%.tex}"

# Return active watch PID if running in WORKDIR; clean up stale PID file otherwise.
get_running_watch_pid() {
  if [[ -f "$WATCH_PID_FILE" ]]; then
    local pid
    pid="$(cat "$WATCH_PID_FILE" 2>/dev/null || true)"
    if [[ -n "$pid" && "$pid" =~ ^[0-9]+$ ]] && kill -0 "$pid" 2>/dev/null; then
      printf '%s\n' "$pid"
      return 0
    fi
    rm -f "$WATCH_PID_FILE"
  fi
  return 1
}

case "$CMD" in
  build)
    if watch_pid="$(get_running_watch_pid)"; then
      if [[ "$FORCE" != true ]]; then
        echo "Note: watch is already running in ${WORKDIR} (PID ${watch_pid}) and recompiles automatically on save."
        echo "Skipping manual build to avoid colliding with watch. Wait 1-2s and run '$(basename "$0") check' instead (or pass --force)."
        exit 0
      fi
    fi
    echo "==> Building ${WORKDIR}/${TEX_FILE} (${ENGINE})..."
    latexmk "$ENGINE_FLAG" -synctex=1 -interaction=nonstopmode -halt-on-error "$TEX_FILE"
    echo "==> Done: ${WORKDIR}/${STEM}.pdf"
    ;;
  watch)
    if watch_pid="$(get_running_watch_pid)"; then
      echo "Error: watch is already running in ${WORKDIR} (PID ${watch_pid})." >&2
      exit 1
    fi
    VIEW_FLAG="-view=none"
    if [[ "$OPEN_VIEWER" == true ]]; then
      VIEW_FLAG="-view=default"
    fi
    echo "$$" > "$WATCH_PID_FILE"
    LATEXMK_PID=""
    cleanup_watch() {
      if [[ -n "$LATEXMK_PID" ]] && kill -0 "$LATEXMK_PID" 2>/dev/null; then
        kill "$LATEXMK_PID" 2>/dev/null || true
        wait "$LATEXMK_PID" 2>/dev/null || true
      fi
      if [[ -f "$WATCH_PID_FILE" ]] && [[ "$(cat "$WATCH_PID_FILE" 2>/dev/null || true)" == "$$" ]]; then
        rm -f "$WATCH_PID_FILE"
      fi
    }
    trap cleanup_watch EXIT INT TERM
    echo "==> Watching ${WORKDIR}/${TEX_FILE} (${ENGINE}). Press Ctrl+C to stop."
    latexmk "$ENGINE_FLAG" -pvc "$VIEW_FLAG" -synctex=1 -interaction=nonstopmode "$TEX_FILE" &
    LATEXMK_PID=$!
    wait "$LATEXMK_PID"
    ;;
  clean)
    if watch_pid="$(get_running_watch_pid)"; then
      echo "Error: watch is currently running in ${WORKDIR} (PID ${watch_pid})." >&2
      echo "Stop watch (Ctrl+C) before cleaning intermediate files to avoid breaking live builds." >&2
      exit 1
    fi
    echo "==> Cleaning intermediate files in ${WORKDIR} (keeping ${STEM}.pdf)..."
    latexmk -c "$TEX_FILE"
    rm -f "${STEM}.bbl" "${STEM}.brf" "${STEM}.run.xml" "${STEM}.synctex.gz"
    ;;
  cleanall)
    if watch_pid="$(get_running_watch_pid)"; then
      echo "Error: watch is currently running in ${WORKDIR} (PID ${watch_pid})." >&2
      echo "Stop watch (Ctrl+C) before running cleanall." >&2
      exit 1
    fi
    echo "==> Cleaning all build outputs including ${STEM}.pdf in ${WORKDIR}..."
    latexmk -C "$TEX_FILE"
    rm -f "${STEM}.bbl" "${STEM}.brf" "${STEM}.run.xml" "${STEM}.synctex.gz"
    ;;
  check)
    LOG_FILE="${STEM}.log"
    PDF_FILE="${STEM}.pdf"
    echo "==> Checking ${WORKDIR}/${STEM}"
    if watch_pid="$(get_running_watch_pid)"; then
      echo "  Watch status         : running (PID ${watch_pid})"
    else
      echo "  Watch status         : not running"
    fi
    if [[ -f "$LOG_FILE" ]]; then
      undef_refs="$(grep -cE "Reference .* undefined" "$LOG_FILE" || true)"
      undef_cites="$(grep -cE "Citation .* undefined" "$LOG_FILE" || true)"
      rerun_warn="$(grep -c "Rerun to get" "$LOG_FILE" || true)"
      echo "  Undefined references : ${undef_refs}"
      echo "  Undefined citations  : ${undef_cites}"
      echo "  Rerun warnings       : ${rerun_warn}"
      if [[ "$undef_refs" -gt 0 || "$undef_cites" -gt 0 ]]; then
        echo
        grep -E "(Reference|Citation) .* undefined" "$LOG_FILE" || true
      fi
    else
      echo "  Log file not found (${LOG_FILE}). Run build first."
    fi
    if [[ -f "$PDF_FILE" ]]; then
      if command -v pdfinfo >/dev/null 2>&1; then
        pages="$(pdfinfo "$PDF_FILE" | awk '/^Pages:/ {print $2}')"
        echo "  PDF pages            : ${pages}"
      else
        echo "  PDF exists           : ${PDF_FILE}"
      fi
    else
      echo "  PDF not found        : ${PDF_FILE}"
    fi
    ;;
esac
