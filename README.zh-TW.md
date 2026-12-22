# underleaf

[English](README.md) | **繁體中文**

> 人機協作的本機 Overleaf 論文工作流 —— 搭配 GitHub 與 `underleaf pack` 順暢多人協作。

https://github.com/user-attachments/assets/b0547470-7c79-497e-92c6-9fe117abebf4

**`underleaf`** 把 Overleaf 論文專案變成**人與 AI Agent 共編的本機工作區**（支援 Claude Code、Codex、Antigravity 等），結合即時 PDF 預覽與安全防護，並可透過 **GitHub** 或 **`underleaf pack`** 順暢同步回 Overleaf 與團隊協作。

```text
Overleaf（免費／付費版） ──▶  人機本機共編（Human + AI）        ──▶  團隊協作與回傳
                              • underleaf watch（存檔即更新）        • GitHub Sync / PR 協作
                              • SKILL.md + check（安全防撞檔）       • underleaf pack [--full]
```

## 為什麼選擇 underleaf？

### 🤝 專為「人機共編（Human + AI）」打造
不只是把 LaTeX 搬到本機編譯，而是專為「你和 AI Agent CLI 同時改同一篇論文」設計的協作體驗：

- **共享即時工作區（`underleaf watch`）**：你自己在編輯器改稿的同時，Claude Code、Codex 或 Antigravity 也能直接讀寫本機的 `.tex`、`.bib` 與 `figures/`；每次存檔立刻觸發本機重編並自動刷新 PDF 預覽——不用來回複製貼上，也不受 Overleaf 免費版編譯逾時限制。
- **內建跨 Agent 共編規範（`skills/underleaf/SKILL.md`）**：支援 **Claude Code、Codex 與 Antigravity**，教導 Agent 遵守人機共編禮儀——編輯前先重讀檔案避免蓋掉你的手改、只做精準小範圍修改、尊重常駐的 `watch`，改完後直接告訴你去 PDF 第幾頁確認。
- **安心常駐 `watch` 不撞檔（Watch PID 防護）**：`watch` 執行時會自動記錄 PID；即使 Agent 誤呼叫 `build` 或 `clean`，腳本也會自動保護進行中的即時編譯，避免撞檔或中途刪掉 `.aux`。
- **AI 自主驗證排版（`underleaf check` + `poppler-utils`）**：唯讀的 `underleaf check` 可在 `watch` 執行時隨時確認 undefined reference/citation 與頁數；搭配安裝好的 `pdfinfo`、`pdftotext`、`pdftoppm`，Agent 能自行檢查頁數上限、換頁斷行，甚至轉 PNG 檢查圖表版面。

### 🔄 透過 GitHub 與 `underleaf pack` 彈性協作
無論合作者習慣 GitHub 還是只用 Overleaf 網頁版、無論使用**付費或免費方案**都能順暢銜接*（詳見[多人協作與同步指南](#同步回-overleaf-與多人協作指南)）*：

- **GitHub 多人協作（GitHub Sync 或 GitHub 主力）**：
  - **學校授權／付費版 Overleaf**：綁定 Overleaf **GitHub Sync**，本機用 `underleaf` + AI Agent 走 `git pull/push` 與 PR 協作，習慣網頁的 co-author 或指導教授照常在 Overleaf 點 **Push / Pull** 同步。
  - **免費版 Overleaf**：直接以 **GitHub repo 當作團隊主力**（branch / PR review）搭配本機 `underleaf` 寫作，完美避開免費版協作人數上限與編譯逾時。
- **一鍵乾淨匯出 Overleaf（`underleaf pack`）**：
  - 不使用 GitHub Sync 或想給老師／投稿一份乾淨快照時，執行 `underleaf pack` 會自動列出並打包**異動的原始檔**（也支援 `--since <ref>` 指定 commit 區間）；加 `--full` 則產出完整乾淨專案 `.zip`，可直接丟進 Overleaf **New Project → Upload Project**。
  - 自動排除 `.git/`、`build.sh`、`.underleaf.watch.pid`、編譯產出的主 PDF（`main.pdf`）與所有中間檔（`.aux`、`.log`、`.bbl` 等），同時**完整保留**向量圖檔 PDF（如 `figures/*.pdf`）。

### ⚡ 輕量、跨平台、支援遠端開發
- 一鍵安裝於 **Ubuntu / Debian**（精簡版 TeX Live，免下載數 GB 完整包）與 **macOS**（`mactex-no-gui` + `poppler`），在本機與 **VS Code Remote-SSH** 環境下都能順暢使用。

## 專案內容

| 路徑 | 說明 |
|---|---|
| `install.sh` | 一鍵安裝本機 LaTeX 環境（TeX Live / MacTeX + `latexmk` + `poppler-utils`），建立全域指令 `underleaf`，並可選安裝 Agent Skill |
| `build.sh` | 編譯（`build`）、自動監看重編（`watch`）、清理中間檔（`clean`）、唯讀檢查（`check`）與 Overleaf 打包匯出（`pack`）腳本 |
| `skills/underleaf/SKILL.md` | 可選的輕量 Agent Skill，教 Claude Code / Codex / Antigravity 配合 `watch`、驗證排版並安全共編 |

---

## 1. 安裝環境（Ubuntu / macOS）

```bash
git clone https://github.com/shangfuu/underleaf.git
cd underleaf
chmod +x install.sh build.sh

# 安裝 LaTeX 環境 + 全域指令 underleaf
./install.sh

# 推薦：一併安裝 Agent Skill（支援 Claude Code / Codex / Antigravity）
./install.sh --skill
```

> - 想先預覽會執行哪些指令而不實際安裝，可先跑 `./install.sh --dry-run`。
> - 如果本機已經裝過 TeX Live / MacTeX，只想建立 `underleaf` 指令與安裝 Agent Skill，可執行 `./install.sh --skill-only`。

### 預設會安裝什麼？

- **Ubuntu / Debian**（透過 `apt` 安裝精簡版 TeX Live，足以編譯多數 CVPR / ICCV / NeurIPS / ICLR / IEEE 會議論文，不用下載數 GB 完整版）：
  - `texlive-latex-extra`、`texlive-fonts-recommended`、`texlive-science`、`texlive-bibtex-extra`
  - `latexmk`（自動處理多輪 `pdflatex` + `bibtex` 與存檔監看重編 `-pvc`）
  - `poppler-utils`（提供 `pdfinfo`、`pdftotext`、`pdftoppm` 供人與 Agent 檢查 PDF）
- **macOS**（需先安裝 [Homebrew](https://brew.sh/)）：
  - `mactex-no-gui`（約 4 GB，已內含完整 TeX Live、`latexmk`、XeLaTeX 與 CJK 支援，只是不含 TeXShop 等 GUI 軟體；加 `--full` 會改裝含 GUI 的 `mactex`）
  - `poppler`
  - 安裝完畢後請重新開啟終端機，或在 `~/.zshrc` 加上 `export PATH="/Library/TeX/texbin:$PATH"`。

同時會在 `~/.local/bin/underleaf` 建立符號連結，讓你在任何資料夾都能直接執行 `underleaf`。

> 如果提示 `~/.local/bin` 不在 `PATH` 中，請將以下指令加入 `~/.bashrc` 或 `~/.zshrc` 後重開終端機：
> ```bash
> export PATH="$HOME/.local/bin:$PATH"
> ```

### 安裝腳本選用參數

```bash
./install.sh --skill       # 一併安裝 Agent Skill 到 ~/.agents/skills（及偵測到的 ~/.claude/skills、~/.codex/skills）
./install.sh --skill-only  # 略過系統套件安裝，只連結 underleaf 與 Agent Skill
./install.sh --cjk         # （Ubuntu）額外安裝 XeLaTeX 與中文字型（texlive-xetex, texlive-lang-chinese, fonts-noto-cjk）
./install.sh --full        # 安裝完整版（Ubuntu: texlive-full；macOS: 含 GUI 的 mactex）
./install.sh --no-link     # 不建立 ~/.local/bin/underleaf 連結
./install.sh --dry-run     # 只印出將執行的指令，不實際安裝
```

---

## 2. 推薦的 Overleaf + Agent CLI 協作流程

### Step 1：把 Overleaf 專案拉到本機

- **免費版（下載 ZIP）**：在 Overleaf 左上角選單點 **Download → Source**，解壓到本機，建議順手建立一個本機 Git 倉庫（方便看 `git diff`、隨時回退，也能一眼看出哪些檔案有改過要傳回 Overleaf）：
  ```bash
  unzip My_Paper.zip -d my_paper
  cd my_paper
  git init && git add -A && git commit -m "Initial import from Overleaf"
  ```
- **付費版（Git Integration）**：直接 `git clone` Overleaf 專案，改完後 `git push` 即可同步回 Overleaf。

### Step 2：常駐開啟 `watch` 與 PDF 預覽

建議開 **兩個終端 + 一個 PDF 預覽視窗**（在 VS Code 本機或 Remote-SSH 中最順手）：

```text
┌─────────────────────────────┬─────────────────────────────┐
│  Terminal 1（常駐自動編譯）   │  PDF 預覽視窗                │
│  $ underleaf watch          │  開啟 main.pdf               │
│  （開著不用關，存檔自動重編） │  （每次重編自動刷新頁面）     │
├─────────────────────────────┴─────────────────────────────┤
│  Terminal 2（與 Agent CLI 協作）                           │
│  $ claude  /  codex  /  agy                               │
│  「幫我精簡 sec/1_intro.tex，修好 Fig. 2 的引用」           │
└───────────────────────────────────────────────────────────┘
```

- **支援自動重新載入的 PDF 檢視器**：
  - **VS Code（本機與 Remote-SSH 皆適用，推薦）**：安裝 [LaTeX Workshop](https://marketplace.visualstudio.com/items?itemName=James-Yu.latex-workshop) 或 [vscode-pdf](https://marketplace.visualstudio.com/items?itemName=tomoki1207.pdf)，在右側分割視窗打開 `main.pdf`。
  - **Linux 桌面**：Evince、Okular、Zathura。
  - **macOS**：Skim（Preferences → Sync 勾選 *Check for file changes*）或 Preview。

### Step 3：與 Agent 迭代修改並同步回 Overleaf

1. 你開著 `underleaf watch` 不必關；在另一個終端機請 Agent 改稿、調表格或修段落。
2. Agent 改檔會直接寫入磁碟（等於自動存檔），`watch` 幾秒內就會自動重新編譯並更新右側的 `main.pdf`。
3. 改到滿意後，跑 `underleaf check`（唯讀，開著 `watch` 也能隨時跑）確認沒有 undefined reference/citation 與目前頁數。
4. 依照你的團隊設定，透過 **GitHub Sync**（`git push`）或 **`underleaf pack`** 同步回 Overleaf（詳見下方協作指南）。

### 同步回 Overleaf 與多人協作指南

依團隊規模與 Overleaf 方案選擇最適合的方式：

| 情境 | 推薦方式 | 運作方式 |
|---|---|---|
| **多人協作 + 學校授權／付費版 Overleaf** *（最推薦）* | **Overleaf GitHub Sync** | 開一個 GitHub repo 並在 Overleaf 綁定（**Menu → GitHub**）。習慣本機 + Agent CLI 的人用 `underleaf` + `git pull/push` 或 PR 協作；習慣網頁的 co-author 或老師照常在 Overleaf 編輯，想同步時點一下 **Push / Pull** 即可。*（許多大學提供免費 Overleaf Professional 授權，記得先確認！）* |
| **多人協作 + 免費版 Overleaf** | **GitHub Repo 當主力** | 學生之間全部用 GitHub（branch / PR）+ 本機 `underleaf` 寫作，避開免費版協作人數上限與編譯逾時；需要給老師在 Overleaf 線上看或歸檔時，再跑 `underleaf pack --full` 匯出乾淨 ZIP 上傳。 |
| **單人／快速同步免費版 Overleaf** | **`underleaf pack`** | 下載 Source ZIP → `git init && git commit -m "base"` → 本地編修 → 執行 `underleaf pack` 自動列出並打包異動原始檔（或加 `--full` 打包整個乾淨專案）。 |

> **Overleaf 網頁版小提醒**：在**既有** Overleaf 專案內直接拖曳 `.zip` **不會自動解壓**，更新既有專案時請把 `underleaf pack` 列出的異動檔上傳覆蓋對應資料夾；若要上傳整個 `.zip`，請用 **New Project → Upload Project** 搭配 `underleaf pack --full`。
>
> `underleaf pack` 會自動排除 `.git/`、`build.sh`、`.underleaf.watch.pid`、編譯產出的主 PDF（例如與 `main.tex` 同名的 `main.pdf`）與所有中間檔（`.aux`、`.log`、`.bbl` 等），並**完整保留**向量圖檔 PDF（例如 `figures/arch.pdf`）。

### 人與 Agent 同時編輯的防呆建議（避免未存檔覆蓋）

如果你在編輯器裡自己改了某份 `.tex` 卻忘了存檔，這時 Agent 也改了同一份檔案，你事後再按存檔可能會把 Agent 的修改蓋掉。建議養成兩個零痛點的小習慣：

1. **開啟編輯器 Auto Save（最推薦）**：在 VS Code 開啟 `Files: Auto Save`（設為 `afterDelay` 或 `onFocusChange`），切去終端機跟 Agent 講話的瞬間你的修改就已經自動存到磁碟，幾乎不會產生未存檔衝突。
2. **善用本機 Git + 不慎覆蓋時的補救方式**：
   - 在 VS Code 裡若磁碟上的檔案較新，按存檔時 VS Code 會跳出警告提醒檔案已被外部修改，此時點 **Compare** 合併即可，不要直接點 Overwrite。
   - 就算真的不小心蓋掉了 Agent 的修改，也不用緊張：**在同一個對話裡直接跟 Agent 說「我剛不小心用舊版存檔蓋掉你的修改了，請重讀檔案並在不刪掉我剛改的內容的前提下把你的修改補回來」**，Agent 對話紀錄裡還留著剛剛的修改內容，可以幫你重新合併回去（VS Code 左側的 **Timeline / Local History** 也能找回先前的存檔版本）。

---

## 3. 常用指令與參數

### 方式一：全域指令 `underleaf`（推薦）

```bash
cd my_paper

underleaf             # 編譯一次，產生 main.pdf
underleaf watch       # 監看模式：任何檔案變更存檔就自動重編（Ctrl+C 結束）
underleaf check       # 唯讀檢查：watch 狀態、undefined ref/cite 與 PDF 頁數
underleaf pack        # 列出並打包異動原始檔（Git repo 預設）
underleaf pack --full # 打包完整乾淨專案，可直接丟進 Overleaf Upload Project
underleaf clean       # 清除中間檔，保留 main.pdf（需先停掉 watch）
underleaf cleanall    # 清除中間檔與 main.pdf（需先停掉 watch）
```

也可以直接從外部指定資料夾或 `.tex` 檔：

```bash
underleaf watch ./my_paper
underleaf build ./my_paper/paper.tex
```

### 方式二：複製獨立 `build.sh` 到論文資料夾

如果你想讓某個專案資料夾自帶腳本（不依賴全域指令）：

```bash
underleaf init ./my_paper
cd ./my_paper

./build.sh          # 編譯一次
./build.sh watch    # 存檔自動重編
./build.sh check    # 檢查狀態、log 與頁數
./build.sh clean    # 清中間檔，保留 main.pdf
```

### 完整指令與參數表

```text
underleaf [COMMAND] [TARGET] [OPTIONS]
```

| 指令 | 說明 |
|---|---|
| `build`（預設） | 單次編譯。若偵測到 `watch` 正在跑，會自動略過避免撞檔（可用 `--force` 強制執行）。 |
| `watch` | 持續監看所有相關 `.tex` / `.bib` / 圖片檔，存檔即自動重編。遇到錯誤不會退出，修好再存檔就會自動繼續。 |
| `clean` | 清除中間檔（`.aux`, `.log`, `.fdb_latexmk`, `.fls`, `.bbl`, `.brf`, `.synctex.gz` 等），保留 `.pdf`。 |
| `cleanall` | 清除所有中間檔與生成的 `.pdf`。 |
| `check` | 唯讀檢查 `watch` 是否執行中、`.log` 中的未定義 reference/citation、rerun 警告，以及 `pdfinfo` 總頁數。 |
| `pack` | 匯出乾淨原始檔成 `.zip`（Git repo 預設只收異動檔；加 `--full` 打包完整乾淨專案）。會自動排除中間檔與主 PDF，同時保留圖片 PDF。 |
| `init DIR` | 複製獨立的 `build.sh` 到目標專案資料夾 `DIR`。 |

| 參數 | 說明 |
|---|---|
| `-f, --file FILE` | 指定主 `.tex` 檔名（預設為 `main.tex`）。 |
| `-e, --engine ENGINE` | 指定編譯引擎：`pdflatex`（預設）、`xelatex`（中文推薦）或 `lualatex`。 |
| `--view` | 在 `watch` 模式自動開啟系統預設 PDF 檢視器（預設為 `-view=none`，避免 SSH / headless 環境報錯）。 |
| `--force` | 強制執行 `build`（略過 `watch` 偵測防護）。 |
| `--full` | *（pack）* 打包整個乾淨專案，而不只打包異動檔。 |
| `--since REF` | *（pack）* 打包自某個 Git `REF`（如 `HEAD~2`、`origin/main`）以來異動的原始檔。 |
| `-o, --output FILE` | *（pack）* 自訂輸出的 `.zip` 路徑。 |
| `-h, --help` | 顯示說明訊息。 |

### 進階範例

```bash
# 主檔名不是 main.tex 時
underleaf watch -f paper.tex

# 使用 XeLaTeX 編譯中文論文
underleaf watch -e xelatex -f thesis.tex

# 本機桌面環境希望 watch 自動開啟預設 PDF 檢視器
underleaf watch --view
```

---

## 4. 常見檢查指令與疑難排解

- **編譯時提示缺少 `.sty` 套件（例如 `File 'xxx.sty' not found`）**：
  - Ubuntu / Debian 可搜尋對應套件補裝，或直接改裝完整版：
    ```bash
    apt-cache search xxx.sty
    # 或安裝完整版 TeX Live：
    ./install.sh --full
    ```
- **搭配 `poppler-utils` 快速檢查 PDF 內容（也很適合讓 Agent 執行）**：
  ```bash
  # 查看總頁數與 PDF 資訊
  pdfinfo main.pdf

  # 擷取第 1 頁文字（確認頁界、行數或段落）
  pdftotext -f 1 -l 1 -layout main.pdf - | head -n 40

  # 將特定頁轉成 PNG 讓多模態 Agent 檢查排版或圖表
  pdftoppm -png -r 150 -f 1 -l 1 main.pdf /tmp/page_preview
  ```

---

## Credits

- Demo video music: Sascha Ende, [ende.app](https://ende.app/en) ([CC BY 4.0](https://ende.app/en/standard-license)).

## License

[MIT](LICENSE)
