---
name: underleaf
description: Co-author a local Overleaf LaTeX paper alongside the user with underleaf (watch/build/check). Keeps edits surgical, respects the user's own edits and live PDF preview, verifies compiled output (refs, pages, layout), and makes changes easy to review and sync back to Overleaf. Use when editing, reviewing, or checking a local LaTeX/Overleaf project.
---

# Co-authoring a Local Overleaf Paper

Treat this project as a **shared live workspace**: the user is actively reading the PDF, editing `.tex` files themselves, and prompting you to collaborate. Optimize for smooth back-and-forth without stepping on each other's edits.

## 1. Sync with the user's latest edits before changing anything

- **Always re-read a file from disk right before editing it** — the user may have just modified and saved it in their editor.
- If the directory is a Git repo, check `git status -s` / `git diff` when context feels stale so you stay aware of what the user recently changed.
- **Make surgical, scoped edits**: only change what the user asked for. Do not silently reformat untouched paragraphs, delete user comments/TODOs, or rewrite macros/styles the user chose.
- Respect existing project conventions (e.g., author highlight macros in `preamble.tex`, `\noindent\textbf{...}` vs `\paragraph`, citation style).
- **For major rewrites** (restructuring a section, cutting a whole paragraph/table, or changing claims/numbers), briefly align on the direction first unless the user explicitly asked you to go ahead directly.

## 2. Work smoothly with the user's live PDF preview (`watch`)

The user typically keeps `underleaf watch` (or `./build.sh watch`) running so their PDF viewer refreshes automatically on every save.

Check status first (read-only and always safe):

```bash
underleaf check
```

- **If `Watch status: running`**:
  - Do **NOT** run `latexmk`, `pdflatex`, `underleaf build --force`, or `underleaf clean` in the same directory — concurrent builds or cleaning `.aux` files will interrupt the user's live preview.
  - Edit the `.tex` / `.bib` files directly, wait ~2–3 seconds for `watch` to recompile, then run `underleaf check` to confirm the build succeeded.
- **If `Watch status: not running`**:
  - Run `underleaf build` (or `./build.sh`) after editing so `main.pdf` is up to date for the user to inspect.
- **Never hand back a broken build**: if an edit introduces a LaTeX error, check `main.log` and fix it before replying.

## 3. Verify the rendered PDF before reporting done

1. **Citations, references, and page count**:
   ```bash
   underleaf check
   ```
   Verify `Undefined references: 0` and `Undefined citations: 0`. If the user specified a page limit (e.g., an 8-page main body), verify the page count stays within that limit; otherwise simply report if the page count shifted noticeably.
2. **Page boundaries and widow lines** (when editing prose length or spacing):
   ```bash
   pdftotext -f <page> -l <page> -layout main.pdf -
   ```
3. **Visual layout check** (when changing figures, tables, or dense formatting):
   ```bash
   pdftoppm -png -r 150 -f <page> -l <page> main.pdf /tmp/underleaf_preview
   ```
   Inspect the rendered PNG(s) and keep temporary preview images outside the Overleaf folder (e.g., `/tmp`).

## 4. Report changes so the user can review immediately

Keep your reply easy to verify against the live PDF:
- State **which file(s) and section** you edited, and **which PDF page** to look at in the live preview.
- Summarize what changed and flag any side effects (e.g., page count shift, figure pushed to next page, or anything needing the user's decision).
- If the user says they accidentally saved an unsaved editor buffer over your edit, re-read the file from disk and merge your changes back in without discarding the user's edits.
- When wrapping up for Overleaf upload, run `underleaf pack` (for changed source files) or `underleaf pack --full` (for a clean full-project ZIP) so the user gets an exact file list and clean archive — never include `build.sh`, `.underleaf.watch.pid`, compiled root PDFs, or intermediate files (`.aux`, `.log`, `.fdb_latexmk`, `.fls`, `.bbl`, `.synctex.gz`). If the project uses Overleaf GitHub Sync, simply summarize changes for `git commit && git push`.
