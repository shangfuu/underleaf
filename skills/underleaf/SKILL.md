---
name: underleaf
description: Co-author a local Overleaf LaTeX paper alongside the user with underleaf (watch/build/check/pack/doctor). Handles first-time CLI and LaTeX setup, keeps edits surgical, protects academic integrity, respects the user's own edits and live PDF preview, verifies compiled output (errors, refs, pages, layout), and exports clean files or GitHub commits back to Overleaf. Use when installing underleaf, or when editing, reviewing, compiling, checking, or syncing a local LaTeX/Overleaf project.
---

# Co-authoring a Local Overleaf Paper

Treat this project as a **shared live workspace**: the user is actively reading the PDF, editing `.tex` files themselves, and prompting you to collaborate. Optimize for smooth back-and-forth without stepping on each other's edits.

`<SKILL_DIR>` below means the absolute directory containing this `SKILL.md` file (always quote it in shell commands).

## 0. First-time setup & environment check

Include `~/.local/bin` and `/Library/TeX/texbin` on `PATH` when checking tools so non-login shells don't miss an existing install:

```bash
export PATH="$HOME/.local/bin:/Library/TeX/texbin:$PATH"
for t in underleaf latexmk pdflatex pdftotext; do
  command -v "$t" >/dev/null 2>&1 && echo "[OK] $t" || echo "[MISSING] $t"
done
```

(Once `underleaf` is available, `underleaf doctor` runs the full check in one command.)

- **If `underleaf` CLI is missing**: install the bundled script into `~/.local/bin/underleaf` (no `sudo` required):
  ```bash
  bash "<SKILL_DIR>/scripts/install.sh" --cli-only
  ```
  (You can also run `bash "<SKILL_DIR>/scripts/build.sh"` directly if `~/.local/bin` is not yet on `PATH`.)
- **If `latexmk`, `pdflatex`, or `pdftotext` is missing**: explain what `"<SKILL_DIR>/scripts/install.sh"` installs (Ubuntu/Debian: lightweight TeX Live + `biber` + `latexmk` + `poppler-utils`; macOS: Homebrew `mactex-no-gui` + `poppler`, skipping MacTeX if TeX is already installed), ask whether the user needs `--cjk` or `--full`, and run it after confirmation:
  ```bash
  bash "<SKILL_DIR>/scripts/install.sh"
  ```
  If the terminal is non-interactive and `sudo` prompts for a password, print that exact command for the user to run in their shell.

## 1. Sync with the project and user before editing

1. **Detect the real main file and engine**: don't assume `main.tex` + `pdflatex`. Check for `\documentclass` and `% !TEX program = ...` (or `.latexmkrc`), and pass `-f <file>` / `-e <engine>` to `underleaf` when needed.
2. **Pull / check incoming Overleaf changes**: if the repo uses Overleaf GitHub Sync, check `git status -s` (and `git fetch` if appropriate) before editing so you don't conflict with remote Overleaf edits.
3. **Always re-read a file from disk right before editing it**: the user may have just modified and saved it. If an edit patch fails to match, re-read the file instead of forcing an overwrite.
4. **Take a quick baseline**: run `underleaf check` (read-only) before making edits so you know the starting page count and any pre-existing warnings.
5. **Make surgical, scoped edits**: edit small regions; never rewrite a whole file, silently reformat untouched paragraphs, delete user comments/TODOs, or alter macros/styles the user chose.
6. **Protect academic integrity**: **never** invent citations, BibTeX entries, numbers, or experimental results. Only add BibTeX entries from a verified source; otherwise insert a visible `% TODO: verify citation` comment and flag it to the user.
7. **For major rewrites** (restructuring a section, cutting a paragraph/table, or changing claims), briefly align on the direction first unless the user explicitly asked you to proceed.
8. **Never commit, push, or stash** the user's Git changes unless asked.

## 2. Work smoothly with the user's live PDF preview (`watch`)

The user typically keeps `underleaf watch` running in their own terminal so their PDF viewer refreshes on every save. Do **not** start `underleaf watch` inside a blocking agent command.

Check status first (read-only and always safe):

```bash
underleaf check
```

- **If `Watch status: running`**:
  - Do **NOT** run `latexmk`, `pdflatex`, `underleaf build --force`, or `underleaf clean` in the same directory — concurrent builds or cleaning `.aux` files will interrupt the user's live preview.
  - Edit the `.tex` / `.bib` files directly, then run `underleaf check --wait` so `underleaf` waits until the rebuild finishes and verifies the fresh log.
- **If `Watch status: not running`**:
  - Run `underleaf build` (passing `-f` / `-e` if non-default) after editing so the PDF is up to date.
- **Never hand back a broken build**: `underleaf check` reports `LaTeX errors` and exits nonzero on `^!` errors, stale logs, or undefined refs/citations. Fix any error you introduced before replying.

## 3. Verify the rendered PDF before reporting done

1. **Errors, citations, references, and page count**:
   ```bash
   underleaf check --wait
   ```
   Confirm `Build freshness: up to date`, `LaTeX errors: 0`, `Undefined references: 0`, and `Undefined citations: 0`. If the user gave a page limit (e.g., an 8-page main body), confirm it still fits; otherwise note any page-count shift from your baseline.
2. **Exact page number & widow lines** (find the real PDF page rather than guessing):
   ```bash
   pdftotext -layout main.pdf - | awk -v RS='\f' '/<unique phrase from your edit>/ {print "Page " NR}'
   pdftotext -f <page> -l <page> -layout main.pdf -
   ```
3. **Visual layout check** (when changing figures, tables, or dense formatting):
   ```bash
   pdftoppm -png -r 150 -f <page> -l <page> main.pdf /tmp/underleaf_preview
   ```
   Inspect the rendered PNG(s) and keep temporary preview images outside the Overleaf folder (e.g., `/tmp`).

## 4. Report changes & sync back to Overleaf

- State **which file(s) and section** you edited, and the **verified PDF page number** to look at.
- Summarize what changed and flag any side effects (page-count shift, figure pushed to next page, or `% TODO` items needing user verification).
- If the user accidentally saved an unsaved editor buffer over your edit, re-read the file from disk and merge your changes back in without discarding theirs.
- **Syncing back to Overleaf**:
  - **Overleaf GitHub Sync**: summarize the changes and propose a commit message (wait for approval before committing/pushing).
  - **Free Overleaf (`underleaf pack`)**: run `underleaf pack` (uncommitted changes), `underleaf pack --since <ref>` (committed changes since a tag/commit, e.g. `git tag -f overleaf-sync`), or `underleaf pack --full` (clean full-project ZIP for *New Project → Upload Project*). Remind the user of any deleted files printed by `pack`.
