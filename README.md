# underleaf

**English** | [繁體中文](README.zh-TW.md)

> Local Overleaf workflow for human + AI co-authoring — sync and collaborate via GitHub or `underleaf pack`.

https://github.com/user-attachments/assets/b0547470-7c79-497e-92c6-9fe117abebf4

**`underleaf`** turns your Overleaf paper into a **shared local workspace for human + AI agent co-authoring** (Claude Code, Codex, Antigravity, etc.) — with live PDF preview, built-in safety guards, and effortless team collaboration through **GitHub** or **`underleaf pack`**.

```text
Overleaf (Free / Paid)  ──▶  Human + AI Local Co-Authoring  ──▶  Team Sync & Delivery
                             • underleaf watch (live PDF)         • GitHub Sync / PRs
                             • SKILL.md + check (safe edits)      • underleaf pack [--full]
```

## Why underleaf?

### 🤝 Built for Real Human + AI Co-Authoring
Not just copy-pasting from a web chat or running `latexmk` alone — `underleaf` is designed for you and your AI Agent CLI editing the **same paper side-by-side**:

- **Live shared workspace (`underleaf watch`)**: Edit `.tex` yourself while Claude Code, Codex, or Antigravity modifies `.tex`, `.bib`, and `figures/` directly on disk. Every save triggers instant local recompilation with live PDF reload — no copy-pasting and no Overleaf free-tier compile timeouts.
- **Co-authoring etiquette via Agent Skill (`skills/underleaf/SKILL.md`)**: Works across **Claude Code, Codex, and Antigravity**. Teaches agents to re-read files before editing so your own changes aren't clobbered, keep diffs surgical, respect your `watch` loop, and tell you which PDF page to review.
- **Zero build collisions (Watch PID guard)**: Keep `underleaf watch` running nonstop. If an agent invokes `build` or `clean` while `watch` is active, `underleaf` protects the live build from colliding or deleting `.aux` files mid-compile.
- **Autonomous verification (`underleaf check` + `poppler-utils`)**: Read-only `underleaf check` reports watch status, undefined references/citations, and page counts while `watch` is running; bundled `pdfinfo`, `pdftotext`, and `pdftoppm` let agents inspect page limits, line breaks, and rendered page images before replying.

### 🔄 Collaborate Seamlessly via GitHub & `underleaf pack`
Keep working smoothly with co-authors and advisors — whether they live in GitHub or stay on Overleaf web, on **Paid or Free plans** *(see [Collaboration Guide](#syncing-back-to-overleaf--multi-author-collaboration))*:

- **GitHub Collaboration (GitHub Sync or GitHub-first)**:
  - **Paid / University Overleaf**: Connect Overleaf's **GitHub Sync** so local AI-assisted authors use `underleaf` + `git pull/push` & PRs while web-only co-authors or advisors stay in Overleaf and click **Push / Pull**.
  - **Free Overleaf**: Use a **GitHub repo as the source of truth** (branches & PRs) with local `underleaf` — bypassing Overleaf's free-tier collaborator caps and compile timeouts.
- **Clean Overleaf ZIP Export (`underleaf pack`)**:
  - Run `underleaf pack` to list and zip **only changed source files** (or `--since <ref>` across commits), or `underleaf pack --full` for a clean full-project `.zip` ready for Overleaf **New Project → Upload Project**.
  - Automatically excludes `.git/`, `build.sh`, `.underleaf.watch.pid`, compiled root PDFs (`main.pdf`), and build artifacts (`.aux`, `.log`, `.bbl`, etc.) while **preserving** vector figure PDFs (`figures/*.pdf`).

### ⚡ Minimal & Cross-Platform
- One-command setup for **Ubuntu / Debian** (lightweight TeX Live — no multi-GB full download needed) and **macOS** (`mactex-no-gui` + `poppler`), built to work cleanly both locally and over **VS Code Remote-SSH**.

## Contents

| Path | Description |
|---|---|
| `install.sh` | Installs TeX Live / MacTeX + `latexmk` + `poppler-utils`, links `underleaf` into `~/.local/bin`, and optionally installs the Agent Skill |
| `build.sh` | Build (`build`), live auto-recompile (`watch`), clean (`clean` / `cleanall`), read-only check (`check`), Overleaf ZIP export (`pack`), and project `init` |
| `skills/underleaf/SKILL.md` | Optional Agent Skill for human + AI LaTeX co-authoring (Claude Code, Codex, Antigravity) |

---

## 1. Installation (Ubuntu / macOS)

```bash
git clone https://github.com/shangfuu/underleaf.git
cd underleaf
chmod +x install.sh build.sh

# Install LaTeX environment + global `underleaf` command
./install.sh

# Recommended: also install the Agent Skill (Claude Code / Codex / Antigravity)
./install.sh --skill
```

> - Preview commands without installing anything: `./install.sh --dry-run`
> - Already have TeX Live / MacTeX installed? Link only the CLI and Agent Skill: `./install.sh --skill-only`

### What gets installed?

- **Ubuntu / Debian** (lightweight TeX Live set via `apt`, sufficient for most CVPR / ICCV / NeurIPS / ICLR / IEEE papers without downloading multi-GB full TeX Live):
  - `texlive-latex-extra`, `texlive-fonts-recommended`, `texlive-science`, `texlive-bibtex-extra`
  - `latexmk` (handles multi-pass `pdflatex` + `bibtex` and continuous watch via `-pvc`)
  - `poppler-utils` (`pdfinfo`, `pdftotext`, `pdftoppm`)
- **macOS** (requires [Homebrew](https://brew.sh/)):
  - `mactex-no-gui` (~4 GB; full TeX Live with `latexmk`, XeLaTeX, and CJK support, without GUI apps; pass `--full` for `mactex` with GUI)
  - `poppler`
  - After installation, open a new terminal or add `export PATH="/Library/TeX/texbin:$PATH"` to `~/.zshrc`.

The installer also symlinks `build.sh` to `~/.local/bin/underleaf`. If `~/.local/bin` is not in your `PATH`, add this to `~/.bashrc` or `~/.zshrc`:

```bash
export PATH="$HOME/.local/bin:$PATH"
```

### Installer options

```bash
./install.sh --skill       # Also install Agent Skill to ~/.agents/skills (plus ~/.claude/skills & ~/.codex/skills if present)
./install.sh --skill-only  # Skip system LaTeX packages; only link CLI and Agent Skill
./install.sh --cjk         # (Ubuntu) Also install XeLaTeX & CJK fonts (texlive-xetex, texlive-lang-chinese, fonts-noto-cjk)
./install.sh --full        # Full distribution (Ubuntu: texlive-full; macOS: mactex with GUI)
./install.sh --no-link     # Skip creating ~/.local/bin/underleaf symlink
./install.sh --dry-run     # Print commands without executing them
```

---

## 2. Recommended Overleaf + Agent CLI Workflow

### Step 1: Pull your Overleaf project locally

- **Free tier (ZIP download)**: In Overleaf, click **Menu → Download → Source**, unzip locally, and initialize a local Git repo (great for `git diff`, easy rollback, and knowing exactly which files to upload back to Overleaf):
  ```bash
  unzip My_Paper.zip -d my_paper
  cd my_paper
  git init && git add -A && git commit -m "Initial import from Overleaf"
  ```
- **Paid tier (Git Integration)**: `git clone` your Overleaf project directly and `git push` when ready to sync back.

### Step 2: Keep `watch` and your PDF viewer open

A two-terminal + PDF split works best (especially in VS Code locally or over Remote-SSH):

```text
┌─────────────────────────────┬─────────────────────────────┐
│  Terminal 1 (persistent)    │  PDF Viewer                 │
│  $ underleaf watch          │  Open main.pdf              │
│  (recompiles on every save) │  (auto-reloads live)        │
├─────────────────────────────┴─────────────────────────────┤
│  Terminal 2 (Agent CLI)                                   │
│  $ claude  /  codex  /  agy                               │
│  "Tighten sec/1_intro.tex and fix the Fig. 2 reference"   │
└───────────────────────────────────────────────────────────┘
```

- **PDF viewers with auto-reload**:
  - **VS Code (local & Remote-SSH, recommended)**: Install [LaTeX Workshop](https://marketplace.visualstudio.com/items?itemName=James-Yu.latex-workshop) or [vscode-pdf](https://marketplace.visualstudio.com/items?itemName=tomoki1207.pdf) and open `main.pdf` in a split pane.
  - **Linux desktop**: Evince, Okular, or Zathura.
  - **macOS**: Skim (*Preferences → Sync → Check for file changes*) or Preview.

### Step 3: Iterate with your agent and sync back to Overleaf

1. Keep `underleaf watch` running in Terminal 1.
2. Prompt your agent (or edit `.tex` directly yourself). Agent edits write straight to disk, triggering `underleaf watch` to update `main.pdf` within seconds.
3. Run `underleaf check` (read-only and safe while `watch` is running) to verify 0 undefined references/citations and check page count.
4. Sync back to Overleaf using either **GitHub Sync** (`git push`) or **`underleaf pack`** (see the collaboration guide below).

### Syncing Back to Overleaf & Multi-Author Collaboration

Choose the sync setup that fits your team and Overleaf plan:

| Scenario | Recommended Workflow | How It Works |
|---|---|---|
| **Multi-author + University / Paid Overleaf** *(Best)* | **Overleaf GitHub Sync** | Link your Overleaf project to a GitHub repo (**Menu → GitHub**). Local users work with `underleaf` + Agent CLIs via `git pull/push` or PRs; web-only co-authors or advisors stay in Overleaf and click **Push / Pull**. *(Tip: many universities provide Overleaf Professional for free!)* |
| **Multi-author + Free Overleaf** | **GitHub Repo as Source of Truth** | Collaborate on GitHub (branches/PRs) with local `underleaf` — avoiding Overleaf free-tier collaborator limits and compile timeouts. Export a clean snapshot with `underleaf pack --full` whenever you want an Overleaf copy for advisor review or archival. |
| **Solo / Quick Free-Tier Round-Trip** | **`underleaf pack`** | Download Source ZIP → `git init && git commit -m "base"` → edit locally → run `underleaf pack` to list & zip only changed source files (or `--full` for a clean full-project archive). |

> **Important Overleaf UI note**: Dragging a `.zip` into an **existing** Overleaf project does **not** auto-extract it — upload the changed files printed by `underleaf pack` into their matching folders instead. To upload a complete `.zip`, use **New Project → Upload Project** with `underleaf pack --full`.
>
> `underleaf pack` automatically excludes `.git/`, `build.sh`, `.underleaf.watch.pid`, compiled root PDFs (`main.pdf` next to `main.tex`), and LaTeX intermediate files (`.aux`, `.log`, `.bbl`, etc.) — while **keeping** vector figure PDFs such as `figures/arch.pdf`.

### Tips for smooth human + agent co-editing

When both you and an agent edit the same `.tex` file, an unsaved editor buffer could accidentally overwrite an agent edit if saved later:

1. **Enable Auto Save (recommended)**: Turn on `Files: Auto Save` (`afterDelay` or `onFocusChange`) in VS Code so your edits are saved to disk before you switch to the agent terminal.
2. **Use local Git & recover easily if an overwrite happens**:
   - If disk contents are newer, VS Code warns before saving — click **Compare** instead of Overwrite.
   - If you do accidentally overwrite an agent's edit, simply tell the agent in the same session to re-read the file and re-apply its changes without losing yours (or restore from VS Code's **Timeline / Local History**).

---

## 3. Commands & Options

### Option A: Global `underleaf` CLI (recommended)

```bash
cd my_paper

underleaf             # Compile main.tex once -> main.pdf
underleaf watch       # Auto-recompile on every save (Ctrl+C to stop)
underleaf check       # Read-only check: watch status, undefined refs/cites, page count
underleaf pack        # List & zip changed source files for Overleaf (Git repos)
underleaf pack --full # Zip full clean project for Overleaf New Project -> Upload Project
underleaf clean       # Remove intermediate files, keep main.pdf (stop watch first)
underleaf cleanall    # Remove intermediate files and main.pdf (stop watch first)
```

Or target a folder / `.tex` file from anywhere:

```bash
underleaf watch ./my_paper
underleaf build ./my_paper/paper.tex
```

### Option B: Standalone `build.sh` inside a project folder

```bash
underleaf init ./my_paper
cd ./my_paper

./build.sh          # Compile once
./build.sh watch    # Auto-recompile on save
./build.sh check    # Check status, log, and page count
./build.sh clean    # Clean intermediate files, keep main.pdf
```

### Reference

```text
underleaf [COMMAND] [TARGET] [OPTIONS]
```

| Command | Description |
|---|---|
| `build` (default) | One-shot compile (`-halt-on-error`). Automatically skips if `watch` is running unless `--force` is passed. |
| `watch` | Continuous file watcher (`latexmk -pvc`). Stays alive across syntax errors and recompiles as soon as you fix and save. |
| `clean` | Remove intermediate files (`.aux`, `.log`, `.fdb_latexmk`, `.fls`, `.bbl`, `.brf`, `.synctex.gz`), keeping `.pdf`. |
| `cleanall` | Remove all build artifacts including `.pdf`. |
| `check` | Read-only check for active `watch` PID, undefined references/citations, rerun warnings, and PDF page count. |
| `pack` | Export clean source files to a `.zip` (changed files by default in Git repos; full clean project with `--full`). Automatically strips build artifacts & root compiled PDFs while preserving figure PDFs. |
| `init DIR` | Copy standalone `build.sh` into project directory `DIR`. |

| Option | Description |
|---|---|
| `-f, --file FILE` | Main `.tex` filename (default: `main.tex`). |
| `-e, --engine ENGINE` | Compiler engine: `pdflatex` (default), `xelatex` (recommended for CJK), or `lualatex`. |
| `--view` | Open default PDF viewer in `watch` mode (default: `-view=none` for SSH/VS Code friendliness). |
| `--force` | Force `build` even when `watch` is running. |
| `--full` | *(pack)* Export the entire clean project instead of only changed files. |
| `--since REF` | *(pack)* Export source files changed since Git `REF` (e.g., `HEAD~2`, `origin/main`). |
| `-o, --output FILE` | *(pack)* Custom output `.zip` path. |
| `-h, --help` | Show help message. |

### Examples

```bash
# Custom main file
underleaf watch -f paper.tex

# Compile with XeLaTeX (e.g. CJK / custom fonts)
underleaf watch -e xelatex -f thesis.tex

# Open system PDF viewer automatically on desktop
underleaf watch --view
```

---

## 4. Troubleshooting & Useful PDF Checks

- **Missing `.sty` file (`File 'xxx.sty' not found`)**:
  - On Ubuntu / Debian, find the package or install full TeX Live:
    ```bash
    apt-cache search xxx.sty
    # or install full TeX Live:
    ./install.sh --full
    ```
- **Quick PDF inspection via `poppler-utils` (also used by agents)**:
  ```bash
  # Check page count and metadata
  pdfinfo main.pdf

  # Inspect text & line breaks on page 1
  pdftotext -f 1 -l 1 -layout main.pdf - | head -n 40

  # Render page 1 to PNG for visual layout inspection
  pdftoppm -png -r 150 -f 1 -l 1 main.pdf /tmp/page_preview
  ```

---

## Credits

- Demo video music: Sascha Ende, [ende.app](https://ende.app/en) ([CC BY 4.0](https://ende.app/en/standard-license)).

## License

[MIT](LICENSE)
