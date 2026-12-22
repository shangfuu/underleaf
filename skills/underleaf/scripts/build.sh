#!/usr/bin/env bash
# underleaf: local Overleaf / LaTeX build, auto-watch, check, and pack helper.
#
# Can be used either:
#   1. Globally (installed as `underleaf` via install.sh)
#   2. Standalone copied into any Overleaf project directory as `./build.sh`
set -euo pipefail

VERSION="1.1.0"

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
SHELL_ESCAPE=false
PACK_FULL=false
PACK_SINCE=""
PACK_OUTPUT=""
CHECK_WAIT=0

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
  check      Read-only check: watch status, LaTeX/BibTeX errors, refs/cites, freshness, page count
  pack       Export clean source files to a .zip for Overleaf (changed files by default in Git repos)
  doctor     Check local LaTeX, poppler, and CLI environment
  init DIR   Copy standalone build.sh into an Overleaf project directory

Target (optional):
  A project directory (defaults to main.tex inside it) or a specific .tex file.
  When omitted, uses the current directory (or the script's directory if run as
  path/to/project/build.sh).

Options:
  -f, --file FILE       Main .tex filename (default: main.tex)
  -e, --engine ENGINE   LaTeX engine: pdflatex | xelatex | lualatex (default: pdflatex)
  --view                In watch mode, open the default PDF viewer (default: no viewer)
  --force               Override watch guard for build, or clear a stale/other-host lock for watch
  --shell-escape        Enable -shell-escape for packages such as minted or svg (opt-in)
  --wait [SECONDS]      (check) Wait up to SECONDS (default: 15) for watch to finish rebuilding
  --full                (pack) Export the entire clean project (for Overleaf Upload Project)
  --since REF           (pack) Export files changed since Git REF (e.g. HEAD~1, overleaf-sync)
  -o, --output FILE     (pack) Custom output .zip path (must end with .zip)
  -V, --version         Show underleaf version
  -h, --help            Show this help message

Examples:
  ${prog}                        # compile main.tex once
  ${prog} watch                  # auto-recompile main.pdf on save
  ${prog} watch ./my_paper       # watch a specific project folder
  ${prog} build -f paper.tex     # compile paper.tex once
  ${prog} watch -e xelatex       # watch using XeLaTeX (e.g. for CJK fonts)
  ${prog} check --wait           # wait for watch rebuild, then verify errors/refs/pages
  ${prog} pack                   # list & zip changed source files (Git repos)
  ${prog} pack --since HEAD~2    # zip files changed since 2 commits ago
  ${prog} pack --full            # zip full clean project for Overleaf Upload Project
  ${prog} doctor                 # verify local TeX Live, poppler, and CLI setup
  ${prog} clean                  # clean aux/log files, keep main.pdf
  ${prog} init ./my_paper        # copy standalone build.sh into ./my_paper
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    build|watch|clean|cleanall|check|pack|init|doctor)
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
    --shell-escape)
      SHELL_ESCAPE=true
      shift
      ;;
    --wait)
      if [[ $# -ge 2 && "$2" =~ ^[0-9]+$ ]]; then
        CHECK_WAIT="$2"
        shift 2
      else
        CHECK_WAIT=15
        shift
      fi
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
    -V|--version)
      echo "underleaf ${VERSION}"
      exit 0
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

# Ensure common user/TeX binary paths are searchable in non-login shells.
for extra_bin in "${HOME}/.local/bin" "/Library/TeX/texbin"; do
  if [[ -d "$extra_bin" ]]; then
    case ":${PATH}:" in
      *":${extra_bin}:"*) ;;
      *) export PATH="${extra_bin}:${PATH}" ;;
    esac
  fi
done

run_doctor() {
  echo "==> underleaf ${VERSION} environment check"
  local missing_core=0
  local tool
  for tool in underleaf latexmk pdflatex bibtex pdfinfo pdftotext pdftoppm; do
    if command -v "$tool" >/dev/null 2>&1; then
      printf "  [OK]       %-10s %s\n" "$tool" "$(command -v "$tool")"
    else
      printf "  [MISSING]  %-10s\n" "$tool"
      case "$tool" in
        latexmk|pdflatex|pdftotext) missing_core=1 ;;
      esac
    fi
  done
  for tool in xelatex biber git zip python3; do
    if command -v "$tool" >/dev/null 2>&1; then
      printf "  [OK]       %-10s %s (optional)\n" "$tool" "$(command -v "$tool")"
    else
      printf "  [OPTIONAL] %-10s not installed\n" "$tool"
    fi
  done
  if [[ "$missing_core" -ne 0 ]]; then
    echo
    echo "Missing core TeX/poppler tools. Run install.sh to set up your environment."
    return 1
  fi
  echo
  echo "Environment ready."
}

if [[ "$CMD" == "doctor" ]]; then
  run_doctor
  exit $?
fi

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
  if [[ -e "$DEST_FILE" ]] && ! grep -q "underleaf: local Overleaf" "$DEST_FILE" 2>/dev/null; then
    echo "Error: '${DEST_FILE}' already exists and is not an underleaf script. Remove or rename it first." >&2
    exit 1
  fi
  cp "$SELF_PATH" "$DEST_FILE"
  chmod +x "$DEST_FILE"
  echo "Copied standalone build.sh (v${VERSION}) to ${DEST_FILE}"
  echo "Run: cd ${DEST_DIR} && ./build.sh watch"
  exit 0
fi

# Resolve working directory and main .tex filename (shared across build/watch/clean/check/pack).
resolve_target() {
  local require_tex="$1"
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
    if [[ "$TEX_FILE" == */* ]]; then
      local tex_dir
      tex_dir="$(dirname "$TEX_FILE")"
      if [[ -d "$tex_dir" ]]; then
        WORKDIR="$(cd "$tex_dir" && pwd)"
        TEX_FILE="$(basename "$TEX_FILE")"
      elif [[ -d "${INVOKED_DIR}/${tex_dir}" ]]; then
        WORKDIR="$(cd "${INVOKED_DIR}/${tex_dir}" && pwd)"
        TEX_FILE="$(basename "$TEX_FILE")"
      else
        echo "Error: directory '${tex_dir}' not found." >&2
        exit 1
      fi
    elif [[ -f "${PWD}/${TEX_FILE}" ]]; then
      WORKDIR="$PWD"
    elif [[ -f "${INVOKED_DIR}/${TEX_FILE}" && "$(basename "${BASH_SOURCE[0]}")" == "build.sh" ]]; then
      WORKDIR="$INVOKED_DIR"
    elif [[ "$require_tex" == "false" ]]; then
      WORKDIR="$PWD"
    else
      echo "Error: '${TEX_FILE}' not found in '${PWD}'." >&2
      echo "Specify a directory or file, e.g.: $(basename "$0") ${CMD} path/to/main.tex" >&2
      exit 1
    fi
  fi

  if [[ "$TEX_FILE" == */* ]]; then
    local sub_dir
    sub_dir="$(dirname "$TEX_FILE")"
    if [[ -d "${WORKDIR}/${sub_dir}" ]]; then
      WORKDIR="$(cd "${WORKDIR}/${sub_dir}" && pwd)"
      TEX_FILE="$(basename "$TEX_FILE")"
    else
      echo "Error: '${WORKDIR}/${TEX_FILE}' not found." >&2
      exit 1
    fi
  fi

  cd "$WORKDIR"

  if [[ "$require_tex" == "true" && ! -f "$TEX_FILE" ]]; then
    echo "Error: '${TEX_FILE}' not found in '${WORKDIR}'." >&2
    exit 1
  fi

  STEM="${TEX_FILE%.tex}"
  resolve_latexmk_dirs
}

# Detect $out_dir and $aux_dir from project .latexmkrc / latexmkrc if present.
OUT_DIR="."
AUX_DIR="."
resolve_latexmk_dirs() {
  OUT_DIR="."
  AUX_DIR="."
  local rc_file=""
  if [[ -f ".latexmkrc" ]]; then
    rc_file=".latexmkrc"
  elif [[ -f "latexmkrc" ]]; then
    rc_file="latexmkrc"
  fi
  [[ -n "$rc_file" ]] || return 0

  local parsed_out="" parsed_aux=""
  if command -v python3 >/dev/null 2>&1; then
    local res
    res="$(python3 -c '
import re, sys
out_d = ""
aux_d = ""
for raw in open(sys.argv[1], errors="ignore"):
    line = raw.split("#", 1)[0]
    m1 = re.search(r"\$out_dir\s*=\s*[\x27\"]([^\x27\"]+)[\x27\"]", line)
    if m1: out_d = m1.group(1)
    m2 = re.search(r"\$aux_dir\s*=\s*[\x27\"]([^\x27\"]+)[\x27\"]", line)
    if m2: aux_d = m2.group(1)
print(out_d)
print(aux_d)
' "$rc_file" 2>/dev/null || true)"
    parsed_out="$(printf '%s\n' "$res" | sed -n '1p')"
    parsed_aux="$(printf '%s\n' "$res" | sed -n '2p')"
  else
    parsed_out="$(sed -nE "s/^[^#]*\\\$out_dir[[:space:]]*=[[:space:]]*['\"]([^'\"]+)['\"].*/\1/p" "$rc_file" | tail -n 1 || true)"
    parsed_aux="$(sed -nE "s/^[^#]*\\\$aux_dir[[:space:]]*=[[:space:]]*['\"]([^'\"]+)['\"].*/\1/p" "$rc_file" | tail -n 1 || true)"
  fi

  if [[ -n "$parsed_out" ]]; then
    OUT_DIR="${parsed_out%/}"
    OUT_DIR="${OUT_DIR#./}"
    [[ -n "$OUT_DIR" ]] || OUT_DIR="."
  fi
  if [[ -n "$parsed_aux" ]]; then
    AUX_DIR="${parsed_aux%/}"
    AUX_DIR="${AUX_DIR#./}"
    [[ -n "$AUX_DIR" ]] || AUX_DIR="."
  else
    AUX_DIR="$OUT_DIR"
  fi
}

join_dir() {
  local dir="$1" file="$2"
  if [[ "$dir" == "." || -z "$dir" ]]; then
    printf '%s\n' "$file"
  else
    printf '%s/%s\n' "$dir" "$file"
  fi
}

has_bib_files() {
  local found
  found="$(find . -maxdepth 4 -not -path './.git/*' -name '*.bib' -print -quit 2>/dev/null || true)"
  [[ -n "$found" ]]
}

# Pack helpers (fast pure-bash matching without spawning basename per file)
is_excluded_pack_file() {
  local rel="$1"
  local drop_bbl="$2"
  rel="${rel#./}"
  local base="${rel##*/}"

  case "$rel" in
    .git/*|.vscode/*|.idea/*|.claude/*|.codex/*|.agents/*|.opencode/*|__pycache__/*|*/__pycache__/*)
      return 0
      ;;
  esac

  if [[ "$OUT_DIR" != "." && "$rel" == "${OUT_DIR}"/* ]]; then
    return 0
  fi
  if [[ "$AUX_DIR" != "." && "$rel" == "${AUX_DIR}"/* ]]; then
    return 0
  fi

  case "$base" in
    .env|.env.*|build.sh|.underleaf.watch.pid|.DS_Store|Thumbs.db|overleaf_patch_*.zip|overleaf_full_*.zip)
      return 0
      ;;
    *.aux|*.bcf|*.blg|*.brf|*.dvi|*.fdb_latexmk|*.fls|*.idx|*.ilg|*.ind|*.lof|*.log|*.lot|*.nav|*.out|*.run.xml|*.snm|*.synctex.gz|*.synctex\(busy\)|*.toc|*.xdv|*.bak|*~|*.swp)
      return 0
      ;;
  esac

  if [[ "$drop_bbl" == "true" && "$base" == *.bbl ]]; then
    return 0
  fi

  # Exclude compiled PDFs at the project root that correspond to a sibling .tex file
  # (e.g. main.pdf, paper.pdf), while preserving all subfolder PDFs (including standalone TikZ figures).
  if [[ "$rel" != */* && "$rel" == *.pdf && -f "${rel%.pdf}.tex" ]]; then
    return 0
  fi

  return 1
}

is_source_or_figure_like() {
  local rel="$1"
  local base="${rel##*/}"
  case "$base" in
    *.tex|*.bib|*.sty|*.cls|*.bst|*.png|*.jpg|*.jpeg|*.eps|*.svg) return 0 ;;
    *.pdf)
      # Subfolder PDFs are typically vector figures
      [[ "$rel" == */* ]] && return 0
      return 1
      ;;
    *) return 1 ;;
  esac
}

run_pack() {
  local orig_pwd="$PWD"
  resolve_target "false"

  local drop_bbl="false"
  if has_bib_files; then
    drop_bbl="true"
  fi

  local out_zip="$PACK_OUTPUT"
  local ts
  ts="$(date +%Y%m%d_%H%M%S)"
  local in_git=false
  if command -v git >/dev/null 2>&1 && git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    in_git=true
  fi

  if [[ -n "$PACK_SINCE" && "$in_git" == false ]]; then
    echo "Error: '--since' requires a Git repository." >&2
    exit 1
  fi

  local mode="patch"
  if [[ "$PACK_FULL" == true ]]; then
    mode="full"
  elif [[ "$in_git" == false ]]; then
    mode="full"
    echo "Note: '${WORKDIR}' is not a Git repository; packing the full clean project (--full)."
  fi

  if [[ -z "$out_zip" ]]; then
    if [[ "$mode" == "full" ]]; then
      out_zip="${WORKDIR}/overleaf_full_${ts}.zip"
    else
      out_zip="${WORKDIR}/overleaf_patch_${ts}.zip"
    fi
  else
    case "$out_zip" in
      *.zip) ;;
      *)
        echo "Error: output path '${out_zip}' must end with '.zip'." >&2
        exit 1
        ;;
    esac
    if [[ "$out_zip" != /* ]]; then
      out_zip="${orig_pwd}/${out_zip}"
    fi
    if [[ -e "$out_zip" ]]; then
      if command -v python3 >/dev/null 2>&1; then
        if ! python3 -c 'import sys, zipfile; sys.exit(0 if zipfile.is_zipfile(sys.argv[1]) else 1)' "$out_zip" 2>/dev/null; then
          echo "Error: refusing to overwrite existing non-ZIP file '${out_zip}'." >&2
          exit 1
        fi
      fi
    fi
  fi

  local out_rel=""
  case "$out_zip" in
    "${WORKDIR}/"*) out_rel="${out_zip#${WORKDIR}/}" ;;
  esac

  local raw_files=()
  local deleted=()
  local skipped_ignored=()
  local rel

  if [[ "$mode" == "full" ]]; then
    if [[ "$in_git" == true ]]; then
      while IFS= read -r -d '' rel; do
        rel="${rel#./}"
        [[ -n "$rel" && -f "$rel" ]] || continue
        [[ -n "$out_rel" && "$rel" == "$out_rel" ]] && continue
        # Exclude untracked project-root .zip archives (e.g. previous -o a.zip exports)
        if [[ "$rel" != */* && "$rel" == *.zip ]] && ! git ls-files --error-unmatch -- "$rel" >/dev/null 2>&1; then
          continue
        fi
        is_excluded_pack_file "$rel" "$drop_bbl" && continue
        raw_files+=("$rel")
      done < <(git ls-files -z -co --exclude-standard -- .)

      # Fallback if paper lives inside a gitignored parent directory
      if [[ ${#raw_files[@]} -eq 0 ]]; then
        echo "Note: Git listed no files in '${WORKDIR}' (possibly inside a gitignored folder); scanning directory directly."
        while IFS= read -r -d '' rel; do
          rel="${rel#./}"
          [[ -n "$rel" && -f "$rel" ]] || continue
          [[ -n "$out_rel" && "$rel" == "$out_rel" ]] && continue
          [[ "$rel" != */* && "$rel" == *.zip ]] && continue
          is_excluded_pack_file "$rel" "$drop_bbl" && continue
          raw_files+=("$rel")
        done < <(find . -type f -print0)
      fi
    else
      while IFS= read -r -d '' rel; do
        rel="${rel#./}"
        [[ -n "$rel" && -f "$rel" ]] || continue
        [[ -n "$out_rel" && "$rel" == "$out_rel" ]] && continue
        [[ "$rel" != */* && "$rel" == *.zip ]] && continue
        is_excluded_pack_file "$rel" "$drop_bbl" && continue
        raw_files+=("$rel")
      done < <(find . -type f -print0)
    fi
  else
    local base_ref=""
    if [[ -n "$PACK_SINCE" ]]; then
      if ! git rev-parse --verify "$PACK_SINCE" >/dev/null 2>&1; then
        echo "Error: Git ref '${PACK_SINCE}' not found." >&2
        exit 1
      fi
      base_ref="$PACK_SINCE"
    elif git rev-parse --verify HEAD >/dev/null 2>&1; then
      base_ref="HEAD"
    fi

    if [[ -n "$base_ref" ]]; then
      while IFS= read -r -d '' rel; do
        rel="${rel#./}"
        [[ -n "$rel" && -f "$rel" ]] || continue
        [[ -n "$out_rel" && "$rel" == "$out_rel" ]] && continue
        is_excluded_pack_file "$rel" "$drop_bbl" && continue
        raw_files+=("$rel")
      done < <(git diff -z --relative --name-only --diff-filter=ACMRT "$base_ref" -- .)

      while IFS= read -r -d '' rel; do
        rel="${rel#./}"
        [[ -n "$rel" ]] || continue
        is_excluded_pack_file "$rel" "$drop_bbl" && continue
        deleted+=("$rel")
      done < <(git diff -z --relative --name-only --no-renames --diff-filter=D "$base_ref" -- .)
    else
      while IFS= read -r -d '' rel; do
        rel="${rel#./}"
        [[ -n "$rel" && -f "$rel" ]] || continue
        [[ -n "$out_rel" && "$rel" == "$out_rel" ]] && continue
        is_excluded_pack_file "$rel" "$drop_bbl" && continue
        raw_files+=("$rel")
      done < <(git diff -z --cached --relative --name-only --diff-filter=ACMRT -- .)
    fi

    while IFS= read -r -d '' rel; do
      rel="${rel#./}"
      [[ -n "$rel" && -f "$rel" ]] || continue
      [[ -n "$out_rel" && "$rel" == "$out_rel" ]] && continue
      [[ "$rel" != */* && "$rel" == *.zip ]] && continue
      is_excluded_pack_file "$rel" "$drop_bbl" && continue
      raw_files+=("$rel")
    done < <(git ls-files -z --others --exclude-standard -- .)
  fi

  # Check for gitignored source/figure files so users are warned (e.g. *.pdf in .gitignore hiding figures/new.pdf)
  if [[ "$in_git" == true ]]; then
    while IFS= read -r -d '' rel; do
      rel="${rel#./}"
      [[ -n "$rel" && -f "$rel" ]] || continue
      is_excluded_pack_file "$rel" "$drop_bbl" && continue
      if is_source_or_figure_like "$rel"; then
        skipped_ignored+=("$rel")
      fi
    done < <(git ls-files -z --others --ignored --exclude-standard -- .)
  fi

  # Deduplicate & sort once (fast even on 1,500+ files)
  local files=()
  if [[ ${#raw_files[@]} -gt 0 ]]; then
    if command -v python3 >/dev/null 2>&1; then
      while IFS= read -r -d '' rel; do
        files+=("$rel")
      done < <(printf '%s\0' "${raw_files[@]}" | python3 -c '
import sys
items = sorted(set(p for p in sys.stdin.buffer.read().split(b"\0") if p))
sys.stdout.buffer.write(b"\0".join(items) + (b"\0" if items else b""))
')
    else
      while IFS= read -r rel; do
        [[ -n "$rel" ]] && files+=("$rel")
      done < <(printf '%s\n' "${raw_files[@]}" | LC_ALL=C sort -u)
    fi
  fi

  if [[ ${#files[@]} -eq 0 ]]; then
    if [[ ${#deleted[@]} -gt 0 ]]; then
      echo "No added/modified source files to zip in ${WORKDIR}."
      echo "Delete in Overleaf (removed locally):"
      for rel in "${deleted[@]}"; do
        echo "  - ${rel}"
      done
    elif [[ "$mode" == "patch" && -z "$PACK_SINCE" ]]; then
      echo "No uncommitted source changes found in ${WORKDIR}."
      echo "Tip: pass '--since <ref>' (e.g. '$(basename "$0") pack --since overleaf-sync') to export committed changes, or '--full' for the entire clean project."
    else
      echo "No source files matched for export in ${WORKDIR}."
    fi
    if [[ ${#skipped_ignored[@]} -gt 0 ]]; then
      echo
      echo "Skipped (gitignored — check .gitignore if needed):"
      for rel in "${skipped_ignored[@]}"; do
        echo "  ! ${rel}"
      done
    fi
    exit 0
  fi

  mkdir -p "$(dirname "$out_zip")"
  rm -f "$out_zip"

  if command -v python3 >/dev/null 2>&1; then
    printf '%s\0' "${files[@]}" | python3 -c '
import sys, zipfile
out = sys.argv[1]
data = sys.stdin.buffer.read().split(b"\0")
with zipfile.ZipFile(out, "w", compression=zipfile.ZIP_DEFLATED) as zf:
    for item in [p.decode("utf-8", "surrogateescape") for p in data if p]:
        zf.write(item, item)
' "$out_zip"
  elif command -v zip >/dev/null 2>&1; then
    printf '%s\n' "${files[@]}" | zip -q -@ "$out_zip"
  else
    echo "Error: neither 'python3' nor 'zip' is installed." >&2
    exit 1
  fi

  echo "==> Packed ${#files[@]} file(s) (${mode} mode) -> ${out_zip}"
  for rel in "${files[@]}"; do
    echo "  + ${rel}"
  done
  if [[ ${#deleted[@]} -gt 0 ]]; then
    echo
    echo "Delete in Overleaf (removed locally):"
    for rel in "${deleted[@]}"; do
      echo "  - ${rel}"
    done
  fi
  if [[ ${#skipped_ignored[@]} -gt 0 ]]; then
    echo
    echo "Skipped (gitignored — check .gitignore if these belong in Overleaf):"
    for rel in "${skipped_ignored[@]}"; do
      echo "  ! ${rel}"
    done
  fi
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

# Watch PID tracking (strictly read-only inspection; sandbox-safe for EPERM / blocked ps).
CURRENT_HOST="$(hostname -s 2>/dev/null || hostname 2>/dev/null || echo unknown)"
WATCH_STATE="none"
WATCH_PID_REPORT=""
WATCH_HOST_REPORT=""
WATCH_MAIN_REPORT=""

pid_matches_underleaf() {
  local pid="$1"
  local kind="$2" # latexmk | wrapper
  [[ -n "$pid" && "$pid" =~ ^[0-9]+$ ]] || return 1

  local kill_err="" kill_rc=0
  kill_err="$(kill -0 "$pid" 2>&1)" || kill_rc=$?
  if [[ "$kill_rc" -ne 0 ]]; then
    # In sandboxes (e.g. Codex), kill -0 on a live host process returns EPERM ("Operation not permitted").
    case "$kill_err" in
      *[Nn]ot\ permitted*|*EPERM*) return 0 ;;
      *) return 1 ;;
    esac
  fi

  local cmdline=""
  cmdline="$(ps -p "$pid" -o args= 2>/dev/null || true)"
  # If ps is blocked/unavailable inside a sandbox while kill -0 succeeded, assume alive to avoid colliding.
  if [[ -z "$cmdline" ]]; then
    return 0
  fi

  if [[ "$kind" == "latexmk" ]]; then
    case "$cmdline" in
      *latexmk*) return 0 ;;
      *) return 1 ;;
    esac
  else
    case "$cmdline" in
      *underleaf*watch*|*build.sh*watch*) return 0 ;;
      *) return 1 ;;
    esac
  fi
}

inspect_watch_state() {
  WATCH_STATE="none"
  WATCH_PID_REPORT=""
  WATCH_HOST_REPORT=""
  WATCH_MAIN_REPORT=""

  [[ -f "$WATCH_PID_FILE" ]] || return 1

  local host="" wpid="" lpid="" mfile="" line=""
  while IFS= read -r line; do
    case "$line" in
      host=*) host="${line#host=}" ;;
      wrapper_pid=*) wpid="${line#wrapper_pid=}" ;;
      latexmk_pid=*) lpid="${line#latexmk_pid=}" ;;
      main_file=*) mfile="${line#main_file=}" ;;
      *)
        if [[ -z "$wpid" && "$line" =~ ^[0-9]+$ ]]; then
          wpid="$line"
        fi
        ;;
    esac
  done < "$WATCH_PID_FILE"

  WATCH_HOST_REPORT="${host:-$CURRENT_HOST}"
  WATCH_MAIN_REPORT="${mfile:-}"

  if [[ -n "$host" && "$host" != "$CURRENT_HOST" ]]; then
    WATCH_STATE="other_host"
    WATCH_PID_REPORT="${lpid:-$wpid}"
    return 0
  fi

  if [[ -n "$lpid" ]] && pid_matches_underleaf "$lpid" "latexmk"; then
    WATCH_STATE="running"
    WATCH_PID_REPORT="$lpid"
    return 0
  fi
  if [[ -n "$wpid" ]] && pid_matches_underleaf "$wpid" "wrapper"; then
    WATCH_STATE="running"
    WATCH_PID_REPORT="$wpid"
    return 0
  fi

  WATCH_STATE="stale"
  WATCH_PID_REPORT="${lpid:-$wpid}"
  return 1
}

# Content-based build freshness check using latexmk's .fdb_latexmk MD5 hashes
# (catches .bib edits and sub-second edits, and ignores no-op `touch` / `git checkout`).
STALE_FILES=""
is_build_stale() {
  local log_file="$1"
  local fdb_file
  fdb_file="$(join_dir "$AUX_DIR" "${STEM}.fdb_latexmk")"
  STALE_FILES=""

  [[ -f "$log_file" ]] || { STALE_FILES="(no log)"; return 0; }

  if [[ -f "$fdb_file" ]] && command -v python3 >/dev/null 2>&1; then
    local result
    result="$(python3 -c '
import hashlib, os, re, sys
fdb, out_dir, aux_dir = sys.argv[1], sys.argv[2], sys.argv[3]
stale = []
checked = 0
gen_re = re.compile(r"\.(aux|bbl|bcf|blg|out|toc|lof|lot|nav|snm|run\.xml|log|xdv|fls|fdb_latexmk|synctex\.gz)$")
for line in open(fdb, errors="surrogateescape"):
    m = re.match(r"\s+\"([^\"]+)\" [\d.]+ (-?\d+) ([0-9a-f]{32}) \"([^\"]*)\"", line)
    if not m:
        continue
    path, _, recorded_md5, gen_rule = m.group(1), m.group(2), m.group(3), m.group(4)
    if os.path.isabs(path) or gen_rule:
        continue
    rel = path[2:] if path.startswith("./") else path
    if out_dir not in ("", ".") and rel.startswith(out_dir + "/"):
        continue
    if aux_dir not in ("", ".") and rel.startswith(aux_dir + "/"):
        continue
    if gen_re.search(rel):
        continue
    if "/" not in rel and rel.endswith(".pdf") and os.path.isfile(rel[:-4] + ".tex"):
        continue
    checked += 1
    try:
        with open(rel, "rb") as fh:
            h = hashlib.md5(fh.read()).hexdigest()
    except OSError:
        h = None
    if h != recorded_md5 and rel not in stale:
        stale.append(rel)
if checked == 0:
    print("FALLBACK")
elif stale:
    print("STALE " + ", ".join(stale[:5]))
else:
    print("FRESH")
' "$fdb_file" "$OUT_DIR" "$AUX_DIR" 2>/dev/null || echo "ERROR")"
    case "$result" in
      FRESH) return 1 ;;
      STALE\ *)
        STALE_FILES="${result#STALE }"
        return 0
        ;;
    esac
  fi

  # Fallback to mtime check if .fdb_latexmk or python3 is unavailable
  local fls_file
  fls_file="$(join_dir "$AUX_DIR" "${STEM}.fls")"
  if [[ "$TEX_FILE" -nt "$log_file" ]]; then
    STALE_FILES="$TEX_FILE"
    return 0
  fi
  if [[ -f "$fls_file" ]]; then
    local line path
    while IFS= read -r line; do
      case "$line" in
        "INPUT "*)
          path="${line#INPUT }"
          case "$path" in
            /*) continue ;;
            *.aux|*.bbl|*.bcf|*.blg|*.out|*.toc|*.lof|*.lot|*.nav|*.snm|*.fls|*.fdb_latexmk|*.run.xml) continue ;;
          esac
          if [[ -f "$path" && "$path" -nt "$log_file" ]]; then
            STALE_FILES="$path"
            return 0
          fi
          ;;
      esac
    done < "$fls_file"
  fi
  return 1
}

run_check() {
  resolve_target "true"
  local log_file pdf_file blg_file busy_file
  log_file="$(join_dir "$AUX_DIR" "${STEM}.log")"
  blg_file="$(join_dir "$AUX_DIR" "${STEM}.blg")"
  pdf_file="$(join_dir "$OUT_DIR" "${STEM}.pdf")"
  busy_file="$(join_dir "$OUT_DIR" "${STEM}.synctex(busy)")"

  inspect_watch_state || true

  if [[ "$CHECK_WAIT" -gt 0 ]]; then
    # Don't waste 15s waiting if no watch is running on this file.
    if [[ "$WATCH_STATE" == "running" || "$WATCH_STATE" == "other_host" ]]; then
      if [[ -z "$WATCH_MAIN_REPORT" || "$WATCH_MAIN_REPORT" == "$TEX_FILE" ]]; then
        local waited=0
        local max_ticks=$((CHECK_WAIT * 2))
        while [[ "$waited" -lt "$max_ticks" ]]; do
          if [[ -f "$log_file" ]] && ! is_build_stale "$log_file"; then
            if [[ ! -f "$busy_file" ]]; then
              if [[ ! -f "$pdf_file" ]] || pdfinfo "$pdf_file" >/dev/null 2>&1 || grep -qE '^!|^[^ :]+\.[A-Za-z0-9]+:[0-9]+: ' "$log_file" 2>/dev/null; then
                break
              fi
            fi
          fi
          sleep 0.5
          waited=$((waited + 1))
        done
      fi
    fi
  fi

  echo "==> Checking ${WORKDIR}/${STEM}"
  inspect_watch_state || true
  case "$WATCH_STATE" in
    running)
      if [[ -n "$WATCH_MAIN_REPORT" && "$WATCH_MAIN_REPORT" != "$TEX_FILE" ]]; then
        echo "  Watch status         : running on ${WATCH_MAIN_REPORT} (PID ${WATCH_PID_REPORT})"
      else
        echo "  Watch status         : running (PID ${WATCH_PID_REPORT})"
      fi
      ;;
    other_host)
      echo "  Watch status         : active on another host (${WATCH_HOST_REPORT}, PID ${WATCH_PID_REPORT})"
      ;;
    stale)
      echo "  Watch status         : not running (stale PID file from PID ${WATCH_PID_REPORT})"
      ;;
    *)
      echo "  Watch status         : not running"
      ;;
  esac

  local exit_code=0

  if [[ -f "$log_file" ]]; then
    if is_build_stale "$log_file"; then
      if [[ -n "$STALE_FILES" ]]; then
        echo "  Build freshness      : STALE (changed: ${STALE_FILES})"
      else
        echo "  Build freshness      : STALE (source modified since last build)"
      fi
      exit_code=1
    else
      echo "  Build freshness      : up to date"
    fi

    local latex_errs bib_errs undef_refs undef_cites mult_labels rerun_warn
    latex_errs="$(grep -cE '^!|^[^ :]+\.[A-Za-z0-9]+:[0-9]+: ' "$log_file" || true)"
    bib_errs=0
    if [[ -f "$blg_file" ]]; then
      bib_errs="$(grep -cE 'error message|ERROR -' "$blg_file" || true)"
    fi
    undef_refs="$(grep -cE 'Reference .* undefined' "$log_file" || true)"
    undef_cites="$(grep -cE 'Citation .* undefined' "$log_file" || true)"
    mult_labels="$(grep -cE 'multiply defined' "$log_file" || true)"
    rerun_warn="$(grep -cE 'Rerun to get|Please \(re\)run|Please rerun' "$log_file" || true)"

    echo "  LaTeX errors         : ${latex_errs}"
    echo "  BibTeX/Biber errors  : ${bib_errs}"
    echo "  Undefined references : ${undef_refs}"
    echo "  Undefined citations  : ${undef_cites}"
    echo "  Duplicate labels     : ${mult_labels}"
    echo "  Rerun warnings       : ${rerun_warn}"

    if [[ "$latex_errs" -gt 0 ]]; then
      exit_code=1
      echo
      echo "LaTeX errors (first 5):"
      grep -n -A 1 -E '^!|^[^ :]+\.[A-Za-z0-9]+:[0-9]+: ' "$log_file" | head -n 15 || true
    fi
    if [[ "$bib_errs" -gt 0 ]]; then
      exit_code=1
      echo
      echo "BibTeX/Biber errors (${blg_file}):"
      grep -n -B 1 -E 'error message|ERROR -' "$blg_file" | head -n 15 || true
    fi
    if [[ "$undef_refs" -gt 0 || "$undef_cites" -gt 0 ]]; then
      exit_code=1
      echo
      grep -E '(Reference|Citation) .* undefined' "$log_file" | head -n 20 || true
    fi
    if [[ "$mult_labels" -gt 0 ]]; then
      echo
      grep -E 'multiply defined' "$log_file" | head -n 10 || true
    fi
  else
    echo "  Log file not found (${log_file}). Run build first."
    exit_code=1
  fi

  if [[ -f "$pdf_file" ]]; then
    if command -v pdfinfo >/dev/null 2>&1; then
      local pages
      pages="$(pdfinfo "$pdf_file" 2>/dev/null | awk '/^Pages:/ {print $2}' || true)"
      if [[ -n "$pages" ]]; then
        echo "  PDF pages            : ${pages}"
      else
        echo "  PDF pages            : (unavailable — PDF may still be rebuilding)"
      fi
    else
      echo "  PDF exists           : ${pdf_file}"
    fi
  else
    echo "  PDF not found        : ${pdf_file}"
    exit_code=1
  fi

  return "$exit_code"
}

if [[ "$CMD" == "check" ]]; then
  run_check
  exit $?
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

if ! command -v latexmk >/dev/null 2>&1; then
  echo "Error: 'latexmk' is not installed. Run install.sh first." >&2
  exit 1
fi

resolve_target "true"

# Prevent TeX from wrapping long reference/citation keys at 79 chars in .log files.
export max_print_line=10000

EXTRA_LATEXMK_FLAGS=()
if [[ "$SHELL_ESCAPE" == true ]]; then
  EXTRA_LATEXMK_FLAGS+=("-shell-escape")
fi

PDF_OUT="$(join_dir "$OUT_DIR" "${STEM}.pdf")"

case "$CMD" in
  build)
    if inspect_watch_state; then
      if [[ "$FORCE" != true ]]; then
        if [[ "$WATCH_STATE" == "other_host" ]]; then
          echo "Note: watch appears active on host '${WATCH_HOST_REPORT}' (PID ${WATCH_PID_REPORT}; lock: ${WORKDIR}/${WATCH_PID_FILE})."
          echo "Skipping manual build. Pass --force if that host is no longer running (or remove ${WATCH_PID_FILE})."
          exit 0
        elif [[ -n "$WATCH_MAIN_REPORT" && "$WATCH_MAIN_REPORT" != "$TEX_FILE" ]]; then
          echo "Error: watch is running on '${WATCH_MAIN_REPORT}' (PID ${WATCH_PID_REPORT}), not '${TEX_FILE}'." >&2
          echo "Stop that watch or pass --force to build '${TEX_FILE}'." >&2
          exit 1
        else
          echo "Note: watch is already running in ${WORKDIR} (PID ${WATCH_PID_REPORT}) and recompiles automatically on save."
          echo "Skipping manual build to avoid colliding with watch. Run '$(basename "$0") check --wait' instead (or pass --force)."
          exit 0
        fi
      fi
    fi
    echo "==> Building ${WORKDIR}/${TEX_FILE} (${ENGINE})..."
    latexmk "$ENGINE_FLAG" ${EXTRA_LATEXMK_FLAGS[@]+"${EXTRA_LATEXMK_FLAGS[@]}"} -recorder -synctex=1 -interaction=nonstopmode -halt-on-error "$TEX_FILE"
    echo "==> Done: ${WORKDIR}/${PDF_OUT}"
    ;;
  watch)
    if inspect_watch_state; then
      if [[ "$FORCE" == true ]]; then
        echo "Note: overriding existing lock (${WATCH_PID_FILE}) due to --force."
        rm -f "$WATCH_PID_FILE"
      elif [[ "$WATCH_STATE" == "other_host" ]]; then
        echo "Error: watch lock belongs to another host (${WATCH_HOST_REPORT}, PID ${WATCH_PID_REPORT}; file: ${WORKDIR}/${WATCH_PID_FILE})." >&2
        echo "If that host/hostname is no longer active, run '$(basename "$0") watch --force' or remove ${WATCH_PID_FILE}." >&2
        exit 1
      else
        echo "Error: watch is already running in ${WORKDIR} (PID ${WATCH_PID_REPORT})." >&2
        exit 1
      fi
    elif [[ "$WATCH_STATE" == "stale" ]]; then
      rm -f "$WATCH_PID_FILE"
    fi

    # Atomic lock claim via hard-link of a complete temp file (prevents empty-lock race).
    tmp_lock=".underleaf.watch.pid.tmp.$$"
    printf 'host=%s\nwrapper_pid=%s\nmain_file=%s\n' "$CURRENT_HOST" "$$" "$TEX_FILE" > "$tmp_lock"
    if ! ln "$tmp_lock" "$WATCH_PID_FILE" 2>/dev/null; then
      rm -f "$tmp_lock"
      echo "Error: another watch process just started in ${WORKDIR}." >&2
      exit 1
    fi
    rm -f "$tmp_lock"

    VIEW_FLAG="-view=none"
    if [[ "$OPEN_VIEWER" == true ]]; then
      VIEW_FLAG="-view=default"
    fi
    LATEXMK_PID=""
    cleanup_watch() {
      if [[ -n "$LATEXMK_PID" ]] && kill -0 "$LATEXMK_PID" 2>/dev/null; then
        kill "$LATEXMK_PID" 2>/dev/null || true
        wait "$LATEXMK_PID" 2>/dev/null || true
      fi
      if [[ -f "$WATCH_PID_FILE" ]] && grep -q "^wrapper_pid=$$\$" "$WATCH_PID_FILE" 2>/dev/null; then
        rm -f "$WATCH_PID_FILE"
      fi
    }
    trap cleanup_watch EXIT INT TERM HUP
    echo "==> Watching ${WORKDIR}/${TEX_FILE} (${ENGINE}). Press Ctrl+C to stop."
    latexmk "$ENGINE_FLAG" ${EXTRA_LATEXMK_FLAGS[@]+"${EXTRA_LATEXMK_FLAGS[@]}"} -recorder -pvc "$VIEW_FLAG" -synctex=1 -interaction=nonstopmode "$TEX_FILE" &
    LATEXMK_PID=$!
    tmp_upd=".underleaf.watch.pid.upd.$$"
    printf 'host=%s\nwrapper_pid=%s\nlatexmk_pid=%s\nmain_file=%s\n' "$CURRENT_HOST" "$$" "$LATEXMK_PID" "$TEX_FILE" > "$tmp_upd"
    mv -f "$tmp_upd" "$WATCH_PID_FILE"
    wait "$LATEXMK_PID"
    ;;
  clean)
    if inspect_watch_state; then
      echo "Error: watch is currently running in ${WORKDIR} (PID ${WATCH_PID_REPORT}; lock: ${WATCH_PID_FILE})." >&2
      echo "Stop watch (Ctrl+C) before cleaning intermediate files to avoid breaking live builds." >&2
      exit 1
    fi
    echo "==> Cleaning intermediate files in ${WORKDIR} (keeping ${PDF_OUT})..."
    latexmk -c "$TEX_FILE"
    rm -f "$(join_dir "$AUX_DIR" "${STEM}.brf")" "$(join_dir "$AUX_DIR" "${STEM}.run.xml")" "$(join_dir "$OUT_DIR" "${STEM}.synctex.gz")"
    if has_bib_files; then
      rm -f "$(join_dir "$AUX_DIR" "${STEM}.bbl")"
    fi
    ;;
  cleanall)
    if inspect_watch_state; then
      echo "Error: watch is currently running in ${WORKDIR} (PID ${WATCH_PID_REPORT}; lock: ${WATCH_PID_FILE})." >&2
      echo "Stop watch (Ctrl+C) before running cleanall." >&2
      exit 1
    fi
    echo "==> Cleaning all build outputs including ${PDF_OUT} in ${WORKDIR}..."
    latexmk -C "$TEX_FILE"
    rm -f "$(join_dir "$AUX_DIR" "${STEM}.brf")" "$(join_dir "$AUX_DIR" "${STEM}.run.xml")" "$(join_dir "$OUT_DIR" "${STEM}.synctex.gz")"
    if has_bib_files; then
      rm -f "$(join_dir "$AUX_DIR" "${STEM}.bbl")"
    fi
    ;;
esac
