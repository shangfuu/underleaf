<div align="center">
  <h1>underleaf</h1>
  <p><strong>在本機寫 Overleaf 論文，讓 AI Agent 跟你在同一份檔案裡並肩共編。</strong></p>
  <p>
    <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue.svg?style=flat-square" alt="MIT License" /></a>
    <img src="https://img.shields.io/badge/platform-Ubuntu%20%7C%20Debian%20%7C%20macOS-slate?style=flat-square" alt="Platforms" />
  </p>
  <p><a href="README.md">English</a> · <strong>繁體中文</strong></p>
</div>

https://github.com/user-attachments/assets/43f6d6b4-ecb9-427b-85d1-ad682474b664

你在 VS Code 編輯，**Claude Code**、**Codex** 或 **Antigravity** 就在同一份本機 `.tex`、`.bib`、`figures/` 裡跟你共編。每次存檔 PDF 自動刷新，改完後透過 **GitHub** 或 **`underleaf pack`** 乾淨同步回 Overleaf 與合作者。

```bash
underleaf watch        # 存檔自動重編 main.pdf
claude                 # 或 codex / agy：「幫我精簡 Intro 並修好 Fig. 2 的引用」
underleaf check --wait # 等重編完成；檢查 LaTeX 錯誤、未定義引用與總頁數
underleaf pack         # 列出並打包異動原始檔，方便傳回 Overleaf
```

| 當你想要 | `underleaf` 給你的解法 |
|---|---|
| 和 AI Agent 一起改同一篇論文 | 共享本機資料夾、存檔即更新 PDF，加上 `SKILL.md` 讓 Agent 改前先重讀檔案、只做精準小修改 |
| 讓即時預覽穩定不中斷 | `watch` 執行期間，`build` 與 `clean` 會自動避讓，不會撞檔或中途刪掉 `.aux` |
| 真正放心 Agent 說的「改好了」 | 唯讀 `underleaf check` 抓出 LaTeX 錯誤、過期建置、未定義引用、重複 label 與頁數，並可搭配 `poppler-utils` 檢查排版畫面 |
| 和同學、老師多人協作 | 用 GitHub branch / PR（或 Overleaf GitHub Sync）協作，或用 `underleaf pack` 給留在 Overleaf 網頁版的合作者 |

## 安裝方式

`underleaf` 已打包為自包含 Agent Skill（內含 `SKILL.md`、`build.sh`、`install.sh`）與 **Claude Code**、**Codex**、**Antigravity** 三平台原生 Plugin。

### 1. 請 Agent 從 Repo 直接安裝

直接貼這句話給 **Claude Code**、**Codex**、**Antigravity** 或 **Cursor**：

```text
請幫我從 https://github.com/shangfuu/underleaf 安裝 underleaf skill 並設定好本機環境。
```

在 **Codex** 中也可以直接用 `$skill-installer`：

```text
使用 $skill-installer 從 https://github.com/shangfuu/underleaf 安裝 skills/underleaf
```

### 2. 手動一行安裝（`npx skills`，跨所有 Agent 通用）

```bash
npx skills add https://github.com/shangfuu/underleaf --skill underleaf -g
```

### 3. 各平台原生 Plugin 安裝（Claude Code / Codex / Antigravity）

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

用方式 2 或 3 裝完後，只要跟 Agent 說「幫我設定 underleaf 環境」，它就會自動安裝 `~/.local/bin/underleaf`（免 `sudo`）並用 `underleaf doctor` 檢查 TeX Live 與 `poppler-utils`。

<details>
<summary>傳統手動 <code>git clone</code> 安裝與系統套件說明（Ubuntu / macOS）</summary>

```bash
git clone https://github.com/shangfuu/underleaf.git
cd underleaf
chmod +x install.sh build.sh

./install.sh          # 安裝 LaTeX 環境 + 全域指令 underleaf
./install.sh --skill  # 一併連結 Agent Skill（Claude Code / Codex / Antigravity）
```

- **Ubuntu / Debian**：安裝精簡版 TeX Live（`texlive-latex-extra`、`texlive-fonts-recommended`、`texlive-science`、`texlive-bibtex-extra`）、`biber`、`latexmk` 與 `poppler-utils`。
- **macOS**（需 [Homebrew](https://brew.sh/)）：安裝 `mactex-no-gui`（若本機已有可用 `latexmk` + `pdflatex` 會自動跳過 4 GB 下載，除非加 `--full`）與 `poppler`。必要時在 `~/.zshrc` 加上 `export PATH="/Library/TeX/texbin:$PATH"`。
- 會將 `build.sh` 複製到 `~/.local/share/underleaf/build.sh` 並連結到 `~/.local/bin/underleaf`（若不在 `PATH` 請補上 `export PATH="$HOME/.local/bin:$PATH"`）。

```bash
./install.sh --skill       # 一併連結 Agent Skill 到 ~/.agents/skills（及 ~/.claude、~/.codex）
./install.sh --skill-only  # 略過系統套件安裝，只裝 CLI 與 Agent Skill
./install.sh --cli-only    # 略過系統套件與 Skill，只裝 ~/.local/bin/underleaf
./install.sh --cjk         # （Ubuntu）額外安裝 XeLaTeX 與中文字型（texlive-xetex, texlive-lang-chinese, fonts-noto-cjk）
./install.sh --full        # 完整版（Ubuntu: texlive-full；macOS: 含 GUI 的 mactex）
./install.sh --dry-run     # 只印出將執行的指令，不實際安裝
```

</details>

## 與 Agent 共編流程

1. **把 Overleaf 專案拉到本機**：
   - **學校授權／付費版 Overleaf**：綁定 **Menu → GitHub** 後直接 `git clone`。
   - **免費版 Overleaf**：點 **Menu → Download → Source**，解壓後初始化 Git，讓 `underleaf pack` 能自動追蹤異動檔：
     ```bash
     unzip My_Paper.zip -d my_paper && cd my_paper
     git init && git add -A && git commit -m "Initial import from Overleaf"
     git tag overleaf-sync   # 標記同步基準點，日後可跑 `underleaf pack --since overleaf-sync`
     ```
2. **開著 `underleaf watch` 搭配 PDF 預覽**：在 VS Code（[LaTeX Workshop](https://marketplace.visualstudio.com/items?itemName=James-Yu.latex-workshop) 或 [vscode-pdf](https://marketplace.visualstudio.com/items?itemName=tomoki1207.pdf)）、Skim、Evince 或 Okular 開啟 `main.pdf`，每次存檔就會自動刷新。
3. **共編與驗證**：自己改稿或在另一個終端機請 Agent 修改，接著跑 `underleaf check --wait` 確認 `0` 個 LaTeX 錯誤、`0` 個未定義引用與正確頁數。

<details>
<summary>避免人機同時編輯時「未存檔覆蓋」的小習慣</summary>

- 在 VS Code 開啟 `Files: Auto Save`（`afterDelay` 或 `onFocusChange`），切去跟 Agent 對話前你的修改就已存到磁碟。
- 若 VS Code 提醒磁碟檔案較新，點 **Compare** 合併而非 Overwrite；若真的不小心蓋掉 Agent 的修改，在同一個對話請它重讀檔案並在不刪掉你修改的前提下補回即可（或用 VS Code **Timeline / Local History**）。

</details>

## 多人協作與同步回 Overleaf

| 你的團隊情境 | 推薦做法 |
|---|---|
| 有 Overleaf GitHub Sync*（學校授權／付費版）* | 本機用 `underleaf` + AI 走 GitHub branch / PR 協作；習慣網頁版的 co-author 與指導教授照常在 Overleaf 點 **Push / Pull** |
| 免費版 Overleaf、多人協作 | 以 GitHub repo 當主力（避開協作人數上限與編譯逾時）；需要給老師在 Overleaf 看時跑 `underleaf pack --full` 匯出乾淨 ZIP |
| 免費版 Overleaf、單人快速同步 | 跑 `underleaf pack`（或 `underleaf pack --since <ref>`）列出並打包異動檔，依清單上傳回 Overleaf |

> [!NOTE]
> 在**既有** Overleaf 專案內直接拖曳 `.zip` **不會自動解壓**——更新既有專案請把 `underleaf pack` 列出的異動檔上傳到對應資料夾（若有列出已刪除檔案也記得一併移除）；上傳完整 `.zip` 請用 **New Project → Upload Project** 搭配 `underleaf pack --full`。
> `underleaf pack` 會自動排除 `.git/`、`.env*`、`.gitignore` 忽略的檔案、`build.sh`、`.underleaf.watch.pid`、主編譯 PDF（`main.pdf`）與中間檔，並完整保留所有向量圖 PDF（包含同目錄有 `.tex` 的 TikZ 獨立圖檔）。

## 常用指令

```bash
underleaf                     # 編譯一次，產生 main.pdf
underleaf watch               # 存檔即自動重編（Ctrl+C 結束）
underleaf check --wait        # 等 watch 重編完後檢查錯誤、引用與頁數
underleaf pack                # 列出並打包異動原始檔（Git repo 預設）
underleaf pack --since HEAD~2 # 打包指定 Git ref 或 tag 以來的異動檔
underleaf pack --full         # 打包完整乾淨專案，可直接丟進 Overleaf Upload Project
underleaf doctor              # 檢查本機 LaTeX、poppler 與 CLI 環境
underleaf clean               # 清除中間檔，保留 main.pdf（無 .bib 時保留手寫 .bbl）
underleaf init ./my_paper     # 複製獨立的 build.sh 到專案資料夾
```

完整參數請見 `underleaf --help`（支援 `-f/--file`、`-e/--engine xelatex|lualatex`、`--shell-escape`、`--view`、`--force`、`-o/--output`、`cleanall`、`-V/--version`）。

## 疑難排解

- **Ubuntu / Debian 缺少 `.sty` 套件**：可安裝 `apt-file` 後執行 `apt-file search xxx.sty` 找對應套件，或改跑 `./install.sh --full` 安裝完整版 TeX Live。
- **快速檢查 PDF 內容（Agent 也會用這組指令驗證排版）**：
  ```bash
  pdfinfo main.pdf
  pdftotext -f 1 -l 1 -layout main.pdf - | head -n 40
  pdftoppm -png -r 150 -f 1 -l 1 main.pdf /tmp/page_preview
  ```

## 授權條款

Copyright © 2026 [shangfuu](https://github.com/shangfuu)。`underleaf` 依 [MIT 授權條款](LICENSE) 釋出。

MIT 授權條款涵蓋本專案的程式碼、腳本與文件；示範影片中所使用的第三方影音素材均保留其原有授權條款。

## 示範影片素材致謝

- **配樂**：*Happy Beats / Business Moves Vol. 12* by [Sascha Ende](https://ende.app)（[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)）。本片依長度剪輯、加上淡入淡出並混入介面與鍵盤音效。
- **音效**：Kenney 製作的 [Interface Sounds](https://kenney.nl/assets/interface-sounds) 與 [Impact Sounds](https://kenney.nl/assets/impact-sounds)（[CC0](https://creativecommons.org/publicdomain/zero/1.0/)），以及 unicae_games 製作的 Keyboard Soundpack #1（[CC0](https://creativecommons.org/publicdomain/zero/1.0/)）。
- **示範論文**：為示範影片特別製作的虛構 LaTeX 範例，並直接以本機 `underleaf` 編譯產生。
