<div align="center">

<img src="assets/logo.svg" width="120" height="100" alt="ClaudePet logo" />

# ClaudePet

**会看屏幕、能聊天、带语音与多 Agent 管家的 Claude Code 桌面宠物**

把 Claude Code 从终端里「请」出来，<br/>变成 Windows 桌面上一只会实时看屏、用漫画气泡说话、还能替你派单干活的小家伙。

<sub>A Windows desktop companion &amp; butler for Claude Code — live screen vision, comic bubbles, voice I/O and a multi-agent task runner.</sub>

[![Windows 10 | 11](https://img.shields.io/badge/Windows-10%20%7C%2011-D77757?style=flat-square&logo=windows11&logoColor=white)](#-安装)
[![PowerShell 5.1](https://img.shields.io/badge/PowerShell-5.1-5391FE?style=flat-square&logo=powershell&logoColor=white)](#-架构原理)
[![Claude Code Plugin](https://img.shields.io/badge/Claude%20Code-Plugin-7C5CFF?style=flat-square)](#-安装)
[![npm](https://img.shields.io/badge/npm-@belate%2Fclaudepet-CB3837?style=flat-square&logo=npm&logoColor=white)](#-安装)
[![PyPI](https://img.shields.io/badge/pip-claudepet-3775A9?style=flat-square&logo=pypi&logoColor=white)](#-安装)
[![Version](https://img.shields.io/badge/version-v0.23.2-D77757?style=flat-square)](#-开发与发布)
[![License: MIT](https://img.shields.io/badge/License-MIT-3DA639?style=flat-square)](LICENSE)

</div>

<p align="center">
  <img src="assets/hero.png" alt="ClaudePet preview" width="100%" />
</p>

<p align="center">
  <a href="#-界面预览">界面预览</a> ·
  <a href="#-功能特性">功能特性</a> ·
  <a href="#-安装">安装</a> ·
  <a href="#-使用指南">使用指南</a> ·
  <a href="#-架构原理">架构原理</a> ·
  <a href="#-配置与数据目录">配置</a> ·
  <a href="#-常见问题">常见问题</a>
</p>

---

> **ClaudePet** 是一个纯 PowerShell + WPF 实现的 Windows 桌面伙伴：它常驻托盘、蹲在桌面上，定期或在被召唤时看一眼你的屏幕，再以简洁自然的口气给出回应——不刷屏、不废话，画面没变时**零 Token 消耗**。它不是一个新的聊天窗口，而是 Claude Code 在桌面上的「身体」：同一个 `claude` 会话既能在桌宠气泡里聊，也能一键交回终端继续；复杂的编码或研究任务，还可以直接派给后台独立的 Agent 并行处理。

## ✨ 功能特性

- **👀 实时看屏** — 自动识别游戏 / 追剧 / 工作学习 / 会议场景并切换节奏；本地像素差分过滤，画面没变直接跳过；会议和 PPT 放映自动勿扰
- **💬 漫画气泡** — 无边框高光气泡 + 四向自适应尾巴 + iOS 级弹簧动效，支持「歌词」浮字样式；聊天抽屉内联展示思考与工具调用，不占桌面
- **🎙 语音交互** — Windows 原生 TTS 播报（瑶瑶 / 慧慧 / 康康）、按住热键离线中文语音输入、系统音频内录理解，播报时自动防回声
- **⚡ 多 Agent 管家** — 复杂任务自动派给后台独立的 Claude Agent，可并行 2–4 个；看板实时查看进度、转达修改，或一键跳进终端接管
- **🧠 上下文与额度遥测** — 实时显示上下文占比；Claude 官方会员显示 5 小时 / 周额度，第三方 API 显示真实余额，不支持的接口回落本次消耗
- **👔 桌宠养成** — 12 套多部位服装 + 12 种美食特效，在线陪伴 1 分钟 = 1 时光分；心情 / 饱食度会随互动变化，还会在深夜打盹
- **🧰 效率工具** — 翻译 / 总结 / 解释 / 润色 / 查错 / 提取、框选高清截图识屏（`Ctrl+Alt+S`）、`/remind` 提醒与 `/pomodoro` 番茄钟
- **🪟 原生桌面体验** — 系统托盘、隐身待机、开机自启、亚克力磨砂、跟随系统深浅色、GitHub Releases 更新检查；**无需任何自研 exe 与编译**

## 📸 界面预览

<p align="center">
  <img src="assets/screenshots/settings-companion.png" width="47%" alt="陪伴与对话设置" />
  &nbsp;&nbsp;
  <img src="assets/screenshots/settings-agents.png" width="47%" alt="多 Agent 管家设置" />
  <br/>
  <sub><b>陪伴与对话</b> · 四种观察模式、实时推理、遥测状态条、会议勿扰　　│　　<b>多 Agent 管家</b> · 自动派发后台独立 Claude Agent，主聊天不阻塞</sub>
</p>

<p align="center">
  <img src="assets/screenshots/wardrobe-neko.png" width="47%" alt="衣橱试穿" />
  &nbsp;&nbsp;
  <img src="assets/screenshots/wardrobe-mecha.png" width="47%" alt="传说高达试穿" />
  <br/>
  <sub><b>ClaudePet 衣橱</b> · 12 套服装实时试穿，在线时长兑换解锁　　│　　<b>传说高达</b> · 双光翼、光剑与喷焰核，时长不足如实提示</sub>
</p>

<p align="center">
  <img src="assets/screenshots/quick-tools.png" width="46%" alt="快捷工具面板" />
  &nbsp;&nbsp;&nbsp;
  <img src="assets/screenshots/context-menu.png" height="300" alt="右键菜单" />
  <br/>
  <sub><b>快捷工具</b> · 读取剪贴板或当前屏幕，一键翻译 / 总结 / 解释 / 润色 / 查错 / 提取　　│　　<b>右键菜单</b> · 状态与功能入口一屏可达</sub>
</p>

<p align="center">
  <img src="assets/screenshots/bubble.png" width="60%" alt="漫画气泡对话" />
  <br/>
  <sub><b>漫画气泡</b> · 默认带尾标的暖色对话框，支持悬停保持、一键复制与手动关闭</sub>
</p>

## 🚀 安装

**系统要求**

| 依赖 | 说明 |
| :--- | :--- |
| **Windows 10 / 11** | 自带 Windows PowerShell 5.1 与 .NET Framework 4.8；不支持 macOS / Linux |
| **[Claude Code CLI](https://docs.anthropic.com/en/docs/claude-code)** | `claude` 命令在 PATH 中（或常见 npm / 原生安装目录），建议 ≥ 2.1；已登录订阅或配置好 API |
| **[FFmpeg](https://ffmpeg.org/)** | 需在 PATH 中；推荐带 `ddagrab` 的官方全量版（≥ 6），失败时自动回落 `gdigrab`。可用 `winget install Gyan.FFmpeg` 安装 |
| 语音（可选） | TTS 使用系统人声；离线中文识别需要系统装有 zh-CN 语音识别（英文系统缺失也不影响其他功能） |

> 所有安装方式均**无需管理员权限、不创建桌面快捷方式**，最终都提供同一个 `claudepet` 命令。

### 方式一：Claude Code 插件（推荐）

在 Claude Code 中依次执行：

```text
/plugin marketplace add Belate-stay/ClaudePet
/plugin install claudepet@claudepet
```

装好即得斜杠命令：`/claudepet:start`、`/claudepet:stop`、`/claudepet:status`、`/claudepet:say <文本>`；插件自带完整运行时，**不要求再全局安装 `claudepet`**。

### 方式二：GitHub Release

```powershell
irm https://github.com/Belate-stay/ClaudePet/releases/latest/download/install.ps1 | iex
```

或下载 Release 中的 `ClaudePet.zip`，解压后运行安装器：

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1
# 也可以指定本地 zip 或版本
powershell -ExecutionPolicy Bypass -File .\install.ps1 -ZipPath .\ClaudePet.zip
powershell -ExecutionPolicy Bypass -File .\install.ps1 -Version 0.23.2
```

安装器会把运行时放到 `%LOCALAPPDATA%\ClaudePet`，并把 `%LOCALAPPDATA%\ClaudePet\bin` 加入**用户 PATH**。

### 方式三：npm

```powershell
npm install -g @belate/claudepet
```

> npm 上 `claudepet` 与已有包 `claude-pet` 名称过于相近被平台拒绝，因此改用 `@belate` 作用域发布；安装后的命令仍然是 `claudepet`。

### 方式四：pip

```powershell
pip install claudepet
```

### 安装后自检

```powershell
claudepet doctor
```

会逐项检查 Windows 版本、PowerShell、数据目录、Claude Code CLI 及必需参数、FFmpeg 滤镜、语音识别/合成组件，以及 GitHub Releases 更新检查是否可达。

## 💡 使用指南

### 命令行

```powershell
claudepet                  # 启动（等价于 claudepet start）
claudepet start --no-backend
claudepet status           # 查看进程、会话、上下文、余额与养成状态
claudepet say "你好呀"     # 让桌宠气泡显示一句话
claudepet stop             # 优雅退出：桌宠、后端、语音服务
claudepet doctor           # 环境自检
claudepet version
```

启动后桌宠与托盘图标出现，**不需要任何终端窗口**：后端默认由隐藏的 `conhost.exe` 托管；可在「设置 → 桌宠与系统 → Claude 后台方式」切到「保留窗口」观察会话。

### 快捷键

| 快捷键 | 动作 |
| :--- | :--- |
| <kbd>Ctrl</kbd> + <kbd>Alt</kbd> + <kbd>L</kbd> | 切换聊天抽屉 / 回到桌宠模式 |
| <kbd>Ctrl</kbd> + <kbd>Alt</kbd> + <kbd>S</kbd> | 框选屏幕高清区域发送识图 |
| <kbd>Ctrl</kbd> + <kbd>Alt</kbd> + <kbd>Q</kbd> | 退出 ClaudePet |
| 按住 <kbd>右 Ctrl</kbd> | 按住说话，松开自动识别发送（设置可换 <kbd>F4</kbd> / <kbd>Alt</kbd>+<kbd>V</kbd>） |
| 双击桌宠 / 单击气泡 | 打开或收起聊天抽屉 |
| 右键桌宠 / 中键桌宠 | 打开右键菜单 / 打开或关闭设置窗口 |

### 斜杠指令（聊天输入框）

| 指令 | 说明 |
| :--- | :--- |
| `/clear`、`/new` | 清空上下文，开启全新对话 |
| `/resume` | 打开历史会话列表，选择后恢复上下文 |
| `/model [名称]` | 查看或切换模型（`sonnet` / `opus` / `default` 等） |
| `/effort [low\|medium\|high\|max\|default]` | 调整推理强度 |
| `/status`、`/cost`、`/balance` | 查看会话/上下文/余额/额度 |
| `/agents`、`/agent stop #n`、`/agent clear` | 后台任务看板与任务管理 |
| `/remind 10m 喝水`、`/pomodoro [分钟]` | 本地提醒与专注番茄钟 |
| `/compact`、`/review`、`/plan` 等 | 自动透传给原生 Claude Code |

### 桌宠交互

- **左键单击**：随机卖萌（脸红、转圈、吹泡泡、拍球、追蝴蝶……）
- **左键拖拽**：真实物理感的提起、倾斜与掉落；拖到屏幕左右边缘会吸附，闲置时探头偷看
- **拖入文件**：把图片 / 文本 / 代码文件直接丢到桌宠身上即可提问
- **聊天顶栏 `>_`**：把当前会话交给真实终端继续（自动 `/handoff`），在终端里聊完再回桌宠会自动衔接上下文

<p align="center">
  <img src="assets/screenshots/pet-happy.png" height="150" alt="开心" />&nbsp;&nbsp;&nbsp;&nbsp;
  <img src="assets/screenshots/pet-sleep.png" height="150" alt="打盹" />&nbsp;&nbsp;&nbsp;&nbsp;
  <img src="assets/screenshots/pet-peek.png" height="150" alt="探头" />
  <br/>
  <sub>音乐律动 · 深夜打盹 · 边缘探头——30 fps 自绘动画引擎，全部动作均由代码实时绘制</sub>
</p>

## 🏗️ 架构原理

```mermaid
flowchart TB
    U["用户消息 / 指令 / 附件<br/>（聊天框输入或语音转写 → inbox.txt）"]
    T["场景节拍 · 屏幕变化 · 系统声音<br/>game 10–20s · media 2–3.5min · work 4–7min"]

    CAP["capture.ps1 · 本地看门（零 Token）<br/>场景识别 → ffmpeg 截帧并遮罩桌宠 → 像素差分<br/>画面没变就本地跳过"]
    CORE["run-backend.ps1 · 后端主控<br/>拼装上下文 + 截图"]
    WARM["常驻 warm worker<br/>claude -p --stream-json"]
    CLI["Claude Code CLI<br/>订阅或第三方 API"]
    TEL["遥测<br/>上下文 / 余额 / 额度"]
    AGENT["多 Agent 管家<br/>agent-worker.ps1 × N → 后台独立 Agent"]
    UI["bubble.ps1 · 桌宠 UI（WPF · 30 fps）<br/>漫画气泡 / 聊天抽屉 / 状态 / 任务看板"]
    VOICE["voice-service.ps1<br/>WinRT TTS 播报 · SAPI 离线中文识别"]

    U --> CORE
    T --> CAP
    CAP -->|"有变化 / 新消息 / Agent 事件"| CORE
    CORE --> WARM
    WARM -->|"stream-json + 截图"| CLI
    CLI -->|"流式回复"| WARM
    WARM --> TEL
    WARM -->|"派单 / 跟进 / 中止"| AGENT
    WARM -->|"bubble.txt / status.txt"| UI
    TEL -->|"telemetry.json"| UI
    AGENT -->|"完成 / 失败事件"| UI
    UI -->|"bubble.txt → TTS"| VOICE
    VOICE -->|"语音转写"| U
```

<p align="center"><sub>示意图：触发 → 本地看门 → 后端主控 → 输出／语音；所有跨进程通信均为 <code>%LOCALAPPDATA%\ClaudePet</code> 下的文本 / JSON 文件</sub></p>

**一句话数据流**：用户消息 / 定时节拍 / 画面变化任意一个触发 `capture.ps1` → 命中后在本地截一帧并拼上上下文 → `run-backend.ps1` 把图文发给常驻的 `claude -p` 流式 worker → 回复经 `bubble.txt` 回到桌宠 UI（和可选的 TTS 语音），思考与工具调用经 `status.txt` 实时内联显示。

### 核心设计

| 模块 | 做法 |
| :--- | :--- |
| **本地零成本看门** | `capture.ps1` 独立于模型：识别前台进程/标题/全屏 → 分类 `game / media / work` 并检测会议与 PPT 放映；按场景设定节拍（游戏 10–20 s、追剧 2–3.5 min、工作 4–7 min、定时 15–600 s），叠加冷却与「距上次说话」节流；到点后用 `ffmpeg ddagrab` 截帧并把桌宠/气泡/菜单/设置窗口矩形涂成遮罩，再做 32×18 亮度缩略图差分（阈值：工作 3.6 / 追剧 4.2 / 游戏 0.5 / 定时 2.8）。画面与窗口签名都没变就**本地直接跳过**，不调用模型。 |
| **常驻 warm worker** | 只启动一次 `claude -p --permission-mode auto --input-format stream-json --output-format stream-json --verbose --include-partial-messages --effort low --append-system-prompt …`，之后每轮通过 stdin/stdout 流式收发，省去反复冷启动；stdin 异步写 + stdout 并发读，规避 Windows 4 KB 管道死锁；45 s 无事件或 180 s 硬超时会自动重连。 |
| **文件 IPC** | 所有进程间通信走数据目录里的文本/JSON 文件（按 mtime ticks 变更触发），跨多个 PowerShell 进程零依赖：`inbox.txt`（用户→后端）、`bubble.txt`（后端→UI/语音）、`status.txt`（思考与工具状态）、`ui_cmd.txt`、`voice_cmd.txt` / `voice_state.txt`、`telemetry.json`、`agents.json`、`agent_events.txt`、`pet_state.json`、`config.json`。 |
| **多 Agent 管家** | 主 worker 在回复开头输出 `[AGENT_SPAWN\|name=…\|dir=…\|prompt=…]` 指令即可派单；`run-backend.ps1` 用 `Global\ClaudePetAgentsLock` 互斥锁维护 `agents.json`，`agent-worker.ps1` 以独立 `claude --session-id/--resume` 会话执行（15 分钟硬超时），再把 `[FOLLOWUP]` 或 `[STOP]` 转达/中止；子 Agent 完成或失败时写入事件，主循环立即唤醒并在气泡里汇报。同目录并发派单会被拒绝以避免文件冲突。 |
| **语音服务** | 自写 C# COM 互操作直调 WASAPI：麦克风 + 系统回环采集 → 重采样 16 kHz 单声道并自动增益 → Windows SAPI zh-CN 离线识别；系统音频经 RMS 门限 + 静音 0.65 s / 最长 6.5 s 分段送入，识别结果写入 `sys_audio.txt` 供模型理解剧情或语音；TTS 优先 WinRT OneCore 人声（瑶瑶 / 慧慧 / 康康），`speaking.ts` 预估播报时长期间自动清空系统音频缓冲防止自说自话。 |
| **遥测** | 上下文 = 最近一次请求的 `input_tokens + cache_creation_input_tokens + cache_read_input_tokens`，窗口优先取 `result.modelUsage.contextWindow`，否则按模型名推断（含 `[1m]` → 1M、deepseek → 128k、其余 200k）。额度：Claude 官方登录读取 `~/.claude/.credentials.json` 的 OAuth access token 查询 `api/oauth/usage`（5 小时 / 周 / Sonnet / Opus 已用百分比，剩余 = 100 − 已用）；第三方按 host 分流 DeepSeek（`/user/balance`）、Moonshot、SiliconFlow、OpenRouter 及通用计费接口；无法查询时回落显示本次会话消耗。 |
| **纯脚本 UI** | `bubble.ps1` 单文件混合 XAML 与逻辑：阴影与文字分离保证 DirectWrite ClearType；每块拟态卡片背后放置同步定位的 DWM Acrylic 窗口（`SetWindowCompositionAttribute`）实现真磨砂；带弹簧曲线的 `Start-EaseAnim` 驱动面板入场退出；设置页使用 Win11 风格 ToggleSwitch，深浅色与 Win10/11 均可用（Win11 专属属性在 Win10 上自动忽略）。 |

## ⚙️ 配置与数据目录

所有运行数据都在 `%LOCALAPPDATA%\ClaudePet`，可用环境变量 `CLAUDEPET_HOME` 改到别处（升级 npm / pip / Release 时只覆盖脚本与字体，不会碰下列用户数据）。

### `config.json`

| 字段 | 默认值 | 说明 |
| :--- | :--- | :--- |
| `workDir` | `""` | Claude 会话与子 Agent 的默认工作目录；留空则取系统桌面，再回落到用户主目录 |
| `watchMode` | `smart` | `smart` 智能陪伴 / `reactive` 响应回复 / `game` 游戏陪伴 / `interval` 定时观察 |
| `intervalSec` | `60` | 定时观察间隔（15–600 秒） |
| `holdSec` | `10` | 气泡自动淡出前的停留秒数（3–60，鼠标悬停不消失） |
| `model` / `effort` | `""` | 传给 `claude` 的模型与推理强度，空 = 默认 |
| `backendMode` | `tray` | `tray` 托盘隐藏 / `window` 保留终端窗口 |
| `multiAgent` / `maxAgents` | `false` / `3` | 多 Agent 自动调度开关与最大并行数（1–5） |
| `showReasoning` | `true` | 在气泡/聊天中内联展示思考与工具调用 |
| `showTelemetry` | `true` | 显示上下文与余额/额度状态条 |
| `showStats` | `true` | 启用心情 / 饱食度养成显示 |
| `meetingDnd` | `true` | 会议、全屏演示自动静默 |
| `ttsEnabled` / `ttsVoice` | `false` / `yaoyao` | 语音播报开关与音色（`yaoyao` / `huihui` / `kangkang`） |
| `micEnabled` / `micHotkey` | `true` / `rctrl` | 按住说话开关与热键（`rctrl` / `f4` / `altv`） |
| `sysAudioEnabled` | `false` | 系统声音内录识别 |
| `theme` / `acrylic` | `auto` / `false` | 主题（`auto` / `light` / `dark`）与亚克力磨砂 |
| `style` / `fontFamily` / `fontSize` | `bubble` / 霞鹜文楷 / `15` | 气泡样式（漫画气泡 / 歌词）、字体与字号 |
| `outfit` / `petScale` / `petActivity` | `classic` / `1` / `normal` | 服装、缩放（0.75–1.35）与自主动作频率（`quiet` / `normal` / `lively`） |

### 数据文件

| 文件 | 用途 |
| :--- | :--- |
| `config.json` | 应用设置 |
| `pet_state.json` | 心情、饱食度、累计陪伴时长、可用时光分、已解锁服装 |
| `agents.json` / `agent_events.txt` | 后台 Agent 任务列表与完成/失败事件 |
| `telemetry.json` | 上下文占用与余额/额度（只读展示） |
| `bubble.txt` / `inbox.txt` / `status.txt` | 气泡内容 / 用户消息 / 实时思考状态 |
| `frame.jpg` / `prev_frame.jpg` / `prev_win.txt` | 最近截帧与差分基准 |
| `*.log` | `bubble.log`、`backend.log`、`voice.log` 等排障日志 |

### 其他环境变量

| 变量 | 作用 |
| :--- | :--- |
| `CLAUDEPET_HOME` | 覆盖应用数据目录（默认 `%LOCALAPPDATA%\ClaudePet`） |
| `CLAUDEPET_RUNTIME_DIR` | 仅供开发：覆盖运行时脚本来源目录 |

## 📁 项目结构

```text
ClaudePet/
├─ .claude-plugin/          # Claude Code 插件与市场清单
│  ├─ plugin.json
│  └─ marketplace.json
├─ commands/                # 插件斜杠命令：start / stop / status / say
├─ skills/claudepet/        # 插件 Skill：教 Claude 如何驱动桌宠
├─ runtime/                 # 唯一一份运行代码（PowerShell + WPF）
│  ├─ bubble.ps1            # 桌宠 / 气泡 / 聊天抽屉 / 设置 / 衣橱 / 投喂 / 工具（约 7,400 行）
│  ├─ run-backend.ps1       # 后端主控：看屏循环、warm worker、多 Agent、遥测
│  ├─ capture.ps1           # 本地看门：场景识别、节拍、截帧、像素差分
│  ├─ voice-service.ps1     # WASAPI 采集、离线中文识别、TTS 播报
│  ├─ agent-worker.ps1      # 后台独立 Agent 执行器
│  ├─ start-bubble.ps1      # 启动编排：清理旧进程 → 启动三件套
│  ├─ launch-silent.vbs     # 无窗口自启入口
│  └─ fonts/                # 内置霞鹜文楷 Lite + SIL OFL 1.1 许可
├─ scripts/                 # 统一入口脚本（不放 bin/ 以满足 claude.ai 插件目录规范）
│  ├─ claudepet.ps1         # 统一 CLI：start / stop / status / say / doctor / version
│  ├─ claudepet.js          # npm 薄壳（转调 powershell.exe）
│  └─ claudepet.cmd         # Release 入口
├─ python/claudepet/        # pip 薄壳（console_scripts → claudepet）
├─ assets/                  # README 使用的 LOGO、宣传图与界面截图
├─ install.ps1              # Release zip 安装器（解压 + 解除 MOTW + 用户 PATH）
├─ .github/workflows/       # 打 tag 自动校验语法并发布 ClaudePet.zip
├─ package.json             # npm 清单
├─ pyproject.toml           # PyPI 清单（hatchling 打包时带入 runtime/）
├─ LICENSE                  # MIT
└─ README.md
```

## 🛠️ 开发与发布

- **从源码直接启动**（不经过安装，适合调试）：

  ```powershell
  powershell -NoProfile -ExecutionPolicy Bypass -STA -File .\runtime\start-bubble.ps1
  # 或使用统一 CLI / 指定数据目录
  $env:CLAUDEPET_HOME = "$env:TEMP\claudepet-dev"
  powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\claudepet.ps1 doctor
  ```

- **语法自检**（无需安装任何依赖，PowerShell 自带解析器）：

  ```powershell
  Get-ChildItem runtime, scripts -Filter *.ps1 | ForEach-Object {
    $t = $null; $e = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile($_.FullName, [ref]$t, [ref]$e)
    if ($e.Count) { Write-Host "FAIL $($_.Name): $($e[0].Message)" }
  }
  ```

- **本地打包**：

  ```powershell
  # npm（发布前可用 npm pack --dry-run 检查内容）
  npm pack
  # pip
  python -m pip install build
  python -m build            # 生成 dist/claudepet-0.23.2-py3-none-any.whl 与 sdist
  ```

- **发布 Release**：打 `v*` tag 并推送，GitHub Actions 会自动校验全部 PowerShell 语法、打包 `ClaudePet.zip`（含 `runtime/` 与 `bin/` 启动器）并创建 Release，同时附带 `install.ps1`。

  ```powershell
  git tag v0.23.2
  git push origin v0.23.2
  ```

- **版本号同步位置**：`runtime/bubble.ps1`（`$script:AppVersion` 及设置页文案）、`scripts/claudepet.ps1`（`$script:CliVersion`）、`package.json`、`pyproject.toml`、`.claude-plugin/plugin.json`、`.claude-plugin/marketplace.json`、`python/claudepet/__init__.py`。

- **编码约定**：`runtime/` 下含中文的 `.ps1` 必须保存为 **UTF-8 with BOM**，否则 Windows PowerShell 5.1 会解析乱码；其余 `.md` / `.json` / `.js` / `.py` 使用 UTF-8 无 BOM。

## ❓ 常见问题

<details>
<summary><b>启动后没看到桌宠 / 气泡？</b></summary>

先运行 `claudepet doctor` 看是否有关键项失败，再查 `%LOCALAPPDATA%\ClaudePet\` 下的 `bubble.log`、`backend.log` 与 `voice.log`。常见原因：`claude` 不在 PATH、未登录或额度不足（后端会在气泡里说明）、FFmpeg 缺失导致无法截屏（桌宠本身仍可见）；也可以运行 `claudepet status` 看进程是否都在。
</details>

<details>
<summary><b>支持 Windows 10 吗？亚克力会不会卡？</b></summary>

支持 Windows 10 / 11（脚本仅依赖系统自带的 PowerShell 5.1 + WPF + WinRT）。Win11 专属的圆角 DWM 属性在 Win10 上会被忽略；Win10 拖动亚克力窗口可能有轻微发滞，可在「设置 → 外观与样式」关闭「亚克力磨砂材质」，或改用无边框卡片材质。截屏在 `ddagrab` 不可用（旧版 FFmpeg 或混合显卡）时会自动回落 `gdigrab`。
</details>

<details>
<summary><b>会员额度 / 第三方余额 / 上下文是怎么算的？</b></summary>

- <b>Claude 官方登录（Pro / Max）</b>：读取 `~/.claude/.credentials.json` 的 OAuth token 请求 Anthropic usage 接口，显示 5 小时与周额度剩余百分比及重置时间；接口失败时保留上次缓存，从未成功过则显示本次会话估算消耗（`api/oauth/usage` 为内部接口，如变更可能影响显示）。
- <b>第三方 API</b>：按 Base URL 自动识别 DeepSeek、Moonshot、SiliconFlow、OpenRouter 及通用计费接口并显示真实余额；不支持余额查询的服务商（如 MiniMax、Anthropic 控制台纯 API Key）回落显示本次 `total_cost_usd`。
- <b>上下文占比</b>：最近一次请求的 `input + cache_creation + cache_read` 除以模型窗口（优先取 Claude Code 返回的 `modelUsage.contextWindow`），不含当前回复的 output tokens，下一轮会自动计入。
</details>

<details>
<summary><b>会不会偷偷上传我的屏幕或数据？</b></summary>

不会。截帧、像素差分、场景识别、冷却判断全部在本机完成且不消耗 Token；只有在被触发（定时到点且画面有变化 / 你发了消息 / 后台 Agent 有事件）时，当前这一帧或你的附件才会随提示词发送给<b>你自己配置的 Claude 模型服务</b>。项目没有任何遥测上报；余额查询只请求你所用服务商的官方 API。
</details>

<details>
<summary><b>如何更换工作目录 / 模型 / 换一个 API 服务商？</b></summary>

在 `%LOCALAPPDATA%\ClaudePet\config.json` 里修改 `workDir`（空则系统桌面 → 用户主目录）和 `model` / `effort`；后端会话目录 `~/.claude/projects/<编码后的工作目录>` 会自动跟随。API 服务商、Key 与模型别名沿用 Claude Code 自身配置（环境变量或 `~/.claude/settings.json`），ClaudePet 不自存密钥。
</details>

<details>
<summary><b>如何彻底卸载？</b></summary>

1. `claudepet stop`
2. 若开过开机自启：设置里关闭，或删除注册表 `HKCU:\Software\Microsoft\Windows\CurrentVersion\Run` 下的 `ClaudePet`
3. 按安装方式卸载：`npm uninstall -g @belate/claudepet` / `pip uninstall claudepet`；并把 `%LOCALAPPDATA%\ClaudePet\bin` 从用户 PATH 中移除
4. 删除数据目录 `%LOCALAPPDATA%\ClaudePet`（会一并清掉配置、养成进度与日志）
</details>

## 🤝 贡献与许可

欢迎提 Issue 与 PR！提交前请先跑一遍 `claudepet doctor` 与上面的语法自检；涉及 PowerShell 中文文件请保持 UTF-8 BOM，改动涉及多 Agent、UI 或语音链路时建议注明测试过的 Windows 版本（Win10 / Win11）。

- 代码以 [MIT License](LICENSE) 开源
- 内置字体 [霞鹜文楷 Lite](https://github.com/lxgw/LxgwWenKai) 遵循 SIL Open Font License 1.1，见 [runtime/fonts/OFL.txt](runtime/fonts/OFL.txt)
- ClaudePet 是独立的社区项目，与 Anthropic 无隶属或背书关系；Claude 与 Claude Code 为 Anthropic 的商标

<p align="center"><sub>如果 ClaudePet 让你的桌面多了一点温度，欢迎给个 ⭐ Star</sub></p>
