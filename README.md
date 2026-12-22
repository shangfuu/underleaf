<div align="center">
  <h1>underleaf</h1>
  <p><strong>Write your Overleaf paper locally, with your AI agent in the same files.</strong></p>
  <p>
    <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue.svg?style=flat-square" alt="MIT License" /></a>
    <img src="https://img.shields.io/badge/platform-Ubuntu%20%7C%20Debian%20%7C%20macOS-slate?style=flat-square" alt="Platforms" />
  </p>
  <p><strong>English</strong> · <a href="README.zh-TW.md">繁體中文</a></p>
</div>

https://github.com/user-attachments/assets/43f6d6b4-ecb9-427b-85d1-ad682474b664

You edit in VS Code. **Claude Code**, **Codex**, or **Antigravity** edits right beside you in the same local `.tex`, `.bib`, and `figures/` files. The PDF refreshes on every save, and your changes go back to co-authors through **GitHub** or a clean **`underleaf pack`** export for Overleaf.

```bash
underleaf watch        # rebuild main.pdf automatically on every save
claude                 # or codex / agy: "Tighten the intro and fix the Fig. 2 ref"
underleaf check --wait # wait for rebuild; check LaTeX errors, refs/cites & page count
underleaf pack         # list & zip changed source files for Overleaf
```

| When you want to | `underleaf` gives you |
|---|---|
| Edit alongside an AI agent | One shared local folder, live PDF reload, and a `SKILL.md` that tells the agent to re-read your latest edits and keep diffs surgical |
| Keep the live preview stable | `build` and `clean` automatically stand down while `watch` is running, preventing colliding builds and wiped `.aux` files |
| Trust "done" | Read-only `underleaf check` catches LaTeX errors, stale builds, undefined refs/citations, duplicate labels, and page count — plus `poppler-utils` for visual layout checks |
| Collaborate with co-authors | GitHub branches/PRs (or Overleaf GitHub Sync), plus `underleaf pack` for teammates and advisors who stay on Overleaf web |

## Installation

`underleaf` ships as a self-contained Agent Skill (`SKILL.md` + `build.sh` + `install.sh`) and native plugin for **Claude Code**, **Codex**, and **Antigravity**.

### 1. Ask your agent to install

Paste into **Claude Code**, **Codex**, **Antigravity**, or **Cursor**:

```text
Install the underleaf skill from https://github.com/shangfuu/underleaf and set up my local underleaf environment.
```

In **Codex**, you can also use `$skill-installer`:

```text
Use $skill-installer to install skills/underleaf from https://github.com/shangfuu/underleaf
```

### 2. Install via `npx skills` (works across all agents)

```bash
npx skills add https://github.com/shangfuu/underleaf --skill underleaf -g
```

### 3. Native plugin install (Claude Code / Codex / Antigravity)

```bash
# Claude Code
/plugin marketplace add shangfuu/underleaf
/plugin install underleaf@underleaf

# Codex
codex plugin marketplace add shangfuu/underleaf
codex plugin add underleaf@underleaf

# Antigravity
agy plugin install https://github.com/shangfuu/underleaf
```

After installing via method 2 or 3, ask your agent to *"set up underleaf"* — it installs `~/.local/bin/underleaf` (no `sudo`) and checks TeX Live / `poppler-utils` with `underleaf doctor`.

<details>
<summary>Manual <code>git clone</code> install & installer details (Ubuntu / macOS)</summary>

```bash
git clone https://github.com/shangfuu/underleaf.git
cd underleaf
chmod +x install.sh build.sh

./install.sh          # Install LaTeX environment + global `underleaf` CLI
./install.sh --skill  # Also link the Agent Skill for Claude Code / Codex / Antigravity
```

- **Ubuntu / Debian**: installs lightweight TeX Live (`texlive-latex-extra`, `texlive-fonts-recommended`, `texlive-science`, `texlive-bibtex-extra`), `biber`, `latexmk`, and `poppler-utils`.
- **macOS** ([Homebrew](https://brew.sh/)): installs `mactex-no-gui` (skipped automatically if `latexmk` + `pdflatex` already work unless `--full` is passed) and `poppler`. Add `export PATH="/Library/TeX/texbin:$PATH"` to `~/.zshrc` if needed.
- Copies `build.sh` to `~/.local/share/underleaf/build.sh` and symlinks `~/.local/bin/underleaf` (add `export PATH="$HOME/.local/bin:$PATH"` if not on `PATH`).

```bash
./install.sh --skill       # Also link Agent Skill to ~/.agents/skills (plus ~/.claude & ~/.codex if present)
./install.sh --skill-only  # Skip system LaTeX packages; only install CLI and Agent Skill
./install.sh --cli-only    # Skip system LaTeX packages and skill links; only install ~/.local/bin/underleaf
./install.sh --cjk         # (Ubuntu) Add XeLaTeX & CJK fonts (texlive-xetex, texlive-lang-chinese, fonts-noto-cjk)
./install.sh --full        # Full distribution (Ubuntu: texlive-full; macOS: mactex with GUI)
./install.sh --dry-run     # Print commands without executing them
```

</details>

## Write with your agent

1. **Pull your Overleaf project locally**:
   - **Paid / University Overleaf**: connect **Menu → GitHub** and `git clone` locally.
   - **Free Overleaf**: click **Menu → Download → Source**, unzip, and initialize Git so `underleaf pack` can track changed files:
     ```bash
     unzip My_Paper.zip -d my_paper && cd my_paper
     git init && git add -A && git commit -m "Initial import from Overleaf"
     git tag overleaf-sync   # mark your baseline for `underleaf pack --since overleaf-sync`
     ```
2. **Start `underleaf watch` beside your PDF viewer**: open `main.pdf` in VS Code ([LaTeX Workshop](https://marketplace.visualstudio.com/items?itemName=James-Yu.latex-workshop) or [vscode-pdf](https://marketplace.visualstudio.com/items?itemName=tomoki1207.pdf)), Skim, Evince, or Okular — it auto-reloads on every save.
3. **Co-edit and verify**: edit `.tex` yourself or prompt your agent in a second terminal, then run `underleaf check --wait` to confirm 0 LaTeX errors, 0 undefined refs/citations, and the exact page count.

<details>
<summary>Tips to avoid unsaved editor overwrites while co-editing</summary>

- Enable `Files: Auto Save` (`afterDelay` or `onFocusChange`) in VS Code so your edits flush to disk before you switch to the agent terminal.
- If VS Code warns that disk contents are newer, click **Compare** instead of Overwrite. If you accidentally overwrite an agent edit, ask the agent in the same session to re-read the file and merge its changes back in (or use VS Code **Timeline / Local History**).

</details>

## Work with co-authors

| Your team | Recommended workflow |
|---|---|
| Has Overleaf GitHub Sync *(paid / university)* | Local authors collaborate via GitHub branches/PRs with `underleaf` + AI; web-only co-authors and advisors stay in Overleaf and click **Push / Pull** |
| Free Overleaf, multiple authors | Use a GitHub repo as the source of truth (no collaborator caps or compile timeouts); run `underleaf pack --full` whenever someone needs an Overleaf copy |
| Free Overleaf, solo | Run `underleaf pack` (or `underleaf pack --since <ref>`) to list & zip changed source files, then upload the listed files to Overleaf |

> [!NOTE]
> Overleaf does **not** auto-extract a `.zip` dragged into an existing project — upload the changed files printed by `underleaf pack` into their matching folders (and remove any deleted files it lists). For a full `.zip`, use **New Project → Upload Project** with `underleaf pack --full`.
> `underleaf pack` excludes `.git/`, `.env*`, gitignored files, `build.sh`, `.underleaf.watch.pid`, the compiled root PDF (`main.pdf`), and build temp files while preserving all figure PDFs (including standalone TikZ figures).

## Commands

```bash
underleaf                     # Compile main.tex once -> main.pdf
underleaf watch               # Auto-recompile on every save (Ctrl+C to stop)
underleaf check --wait        # Wait for watch, check errors / refs / cites / page count
underleaf pack                # List & zip changed source files (Git repos)
underleaf pack --since HEAD~2 # Zip source files changed since a Git ref or tag
underleaf pack --full         # Zip clean full project for Overleaf Upload Project
underleaf doctor              # Check local LaTeX, poppler, and CLI environment
underleaf clean               # Remove temp files, keep main.pdf (preserves hand-supplied .bbl)
underleaf init ./my_paper     # Copy standalone build.sh into a project folder
```

Run `underleaf --help` for all options (`-f/--file`, `-e/--engine xelatex|lualatex`, `--shell-escape`, `--view`, `--force`, `-o/--output`, `cleanall`, `-V/--version`).

## Troubleshooting

- **Missing `.sty` on Ubuntu / Debian**: install `apt-file` and run `apt-file search xxx.sty`, or install full TeX Live with `./install.sh --full`.
- **Inspect PDF layout directly (also used by agents)**:
  ```bash
  pdfinfo main.pdf
  pdftotext -f 1 -l 1 -layout main.pdf - | head -n 40
  pdftoppm -png -r 150 -f 1 -l 1 main.pdf /tmp/page_preview
  ```

## License

Copyright © 2026 [shangfuu](https://github.com/shangfuu). `underleaf` is available under the [MIT License](LICENSE).

The MIT License covers the code, scripts, and documentation in this repository. Third-party media in the demo video retains its own licenses.

## Demo credits

- **Music.** *Happy Beats / Business Moves Vol. 12* by [Sascha Ende](https://ende.app) ([CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)). We trimmed the track, added fades, and mixed in interface and keyboard sounds.
- **Sound effects.** [Interface Sounds](https://kenney.nl/assets/interface-sounds) and [Impact Sounds](https://kenney.nl/assets/impact-sounds) by Kenney ([CC0](https://creativecommons.org/publicdomain/zero/1.0/)), and Keyboard Soundpack #1 by unicae_games ([CC0](https://creativecommons.org/publicdomain/zero/1.0/)).
- **Demo paper.** A fictional LaTeX sample created specifically for the demo and compiled locally with `underleaf`.
