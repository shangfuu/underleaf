---
name: underleaf
description: Co-author a local Overleaf LaTeX paper alongside the user with underleaf (watch/build/check/pack/doctor). Handles first-time CLI and LaTeX setup, keeps edits surgical, protects academic integrity, respects the user's own edits and live PDF preview, verifies compiled output (errors, refs, pages, layout), and exports clean files or GitHub commits back to Overleaf. Use when installing underleaf, or when editing, reviewing, compiling, checking, or syncing a local LaTeX/Overleaf project.
---

# Co-authoring a Local Overleaf Paper

Treat this project as a **shared live workspace**: the user is actively reading the PDF, editing `.tex` files themselves, and prompting you to collaborate. Optimize for smooth back-and-forth without stepping on each other's edits.

`<SKILL_DIR>` below means the absolute directory containing this `SKILL.md` file (always quote it in shell commands).

## 0. First-time setup, CLI upgrade & environment check

Include `~/.local/bin` and `/Library/TeX/texbin` on `PATH` when checking tools so non-login shells don't miss an existing install:

```bash
export PATH="$HOME/.local/bin:/Library/TeX/texbin:$PATH"
for t in underleaf latexmk pdflatex pdftotext; do
  command -v "$t" >/dev/null 2>&1 && echo "[OK] $t" || echo "[MISSING] $t"
done
underleaf --version 2>/dev/null || echo "[UPGRADE NEEDED]"
```

(Once `underleaf` is up to date, `underleaf doctor` runs the full environment check in one command.)

- **If `underleaf` CLI is missing, fails `--version`, or is older than `bash "<SKILL_DIR>/scripts/build.sh" --version`**: install/upgrade the bundled script into `~/.local/bin/underleaf` (no `sudo` required):
  ```bash
  bash "<SKILL_DIR>/scripts/install.sh" --cli-only
  ```
  (You can also invoke `bash "<SKILL_DIR>/scripts/build.sh"` directly if `~/.local/bin` is not yet on `PATH`.)
- **If `latexmk`, `pdflatex`, or `pdftotext` is missing**:
  - **Ubuntu / Debian / WSL** (keep WSL paper folders on the Linux filesystem, not `/mnt/c`): explain what `"<SKILL_DIR>/scripts/install.sh"` installs (lightweight TeX Live + `biber` + `latexmk` + `poppler-utils`), ask whether the user needs `--cjk` or `--full`, and run after confirmation:
    ```bash
    bash "<SKILL_DIR>/scripts/install.sh"
    ```
  - **macOS**: uses Homebrew (`mactex-no-gui` + `poppler`, automatically skipping MacTeX if TeX already works unless `--full` is passed).
  - **Other Linux distros**: install TeX Live, `latexmk`, `biber`, and `poppler-utils` with the distro's package manager, then run `install.sh --cli-only`.
  - If the terminal is non-interactive and `sudo` prompts for a password, print that exact command for the user to run in their shell.

## 1. Sync with the project and user before editing

1. **Detect the real main file and engine**: don't assume `main.tex` + `pdflatex`. Check for `\documentclass` and `% !TEX program = ...` (or `.latexmkrc`), and pass `-f <file>` / `-e <engine>` to `underleaf` when needed.
2. **Check incoming Overleaf changes**: if the repo uses Overleaf GitHub Sync, check `git status -s` (and `git fetch` if appropriate) before editing so you don't conflict with remote Overleaf edits.
3. **Always re-read a file from disk right before editing it**: the user may have just modified and saved it. If an edit patch fails to match, re-read the file instead of forcing an overwrite.
4. **Take a quick baseline**: run `underleaf check` (read-only) before making edits so you know the starting page count and any pre-existing warnings — do not silently fix unrelated pre-existing warnings unless asked.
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

- **If `Watch status: running` on the current main file**:
  - Do **NOT** run `latexmk`, `pdflatex`, `underleaf build --force`, or `underleaf clean` in the same directory — concurrent builds or cleaning `.aux` files will interrupt the user's live preview.
  - Edit the `.tex` / `.bib` files directly, then run `underleaf check --wait` so `underleaf` waits until the MD5-verified rebuild finishes.
- **If `Watch status: running on <other>.tex`**: do not assume the current file was rebuilt; tell the user or confirm before building.
- **If `.underleaf.watch.pid` exists in a strict sandbox** and live status is uncertain (e.g. separate PID namespace), ask the user before running `underleaf build`.
- **If `Watch status: not running`**:
  - Run `underleaf build` (passing `-f` / `-e` if non-default) after editing so `<main>.pdf` is up to date.
  - If a paper fails because it uses `minted` or `svg`, ask the user for confirmation before retrying with `underleaf build --shell-escape` (it allows LaTeX to run shell commands).
- **Never hand back a broken build**: `underleaf check` reports LaTeX errors (`!` and `-file-line-error`), BibTeX/Biber `.blg` errors, stale sources (`.tex`, `.bib`, figures), and undefined refs/citations. Fix any error you introduced before replying.

## 3. Verify the rendered PDF before reporting done

1. **Errors, citations, references, and page count**:
   ```bash
   underleaf check --wait
   ```
   Confirm `Build freshness: up to date`, `LaTeX errors: 0`, `BibTeX/Biber errors: 0`, and no new undefined refs/citations compared to your baseline. If the user gave a page limit (e.g., an 8-page main body), confirm it still fits; otherwise note any page-count shift from your baseline.
2. **Exact page number & widow lines** (search for a short 3–5 word phrase to avoid line-break/hyphenation misses):
   ```bash
   pdftotext -layout <main>.pdf - | awk -v RS='\f' '/<short unique phrase>/ {print "Page " NR}'
   pdftotext -f <page> -l <page> -layout <main>.pdf -
   ```
3. **Visual layout check** (when changing figures, tables, or dense formatting):
   ```bash
   pdftoppm -png -r 150 -f <page> -l <page> <main>.pdf /tmp/underleaf_preview
   ```
   Inspect the rendered PNG(s) and keep temporary preview images outside the Overleaf folder (e.g., `/tmp`).

## 4. Report changes & sync back to Overleaf

- State **which file(s) and section** you edited, and the **verified PDF page number** to look at.
- Summarize what changed and flag any side effects (page-count shift, figure pushed to next page, or `% TODO` items needing user verification).
- If the user accidentally saved an unsaved editor buffer over your edit, re-read the file from disk and merge your changes back in without discarding theirs.
- **Syncing back to Overleaf**:
  - **Overleaf GitHub Sync**: summarize the changes and propose a commit message (wait for approval before committing/pushing).
  - **Free Overleaf (`underleaf pack`)**:
    - For uncommitted edits, run `underleaf pack`.
    - If edits are committed locally, tag the baseline right after the initial Overleaf import (`git tag -f overleaf-sync`), export with `underleaf pack --since overleaf-sync`, and move the tag (`git tag -f overleaf-sync`) **only after** the user confirms uploading to Overleaf.
    - For a clean full-project ZIP (*New Project → Upload Project*), run `underleaf pack --full`.
    - Flag any deleted files or `Skipped (gitignored)` files printed by `pack`.
