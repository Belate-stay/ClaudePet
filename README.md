# ClaudePet

**ClaudePet** 是一个面向 Windows 10/11 的 Claude Code 桌面宠物 + 管家：一个会蹲在桌面上的小人和漫画气泡，带实时看屏、语音输入/播报、番茄钟、换装养成，以及把复杂任务丢给后台独立 Claude Agent 并行处理的「多 Agent 管家」。

- 纯 PowerShell 5.1 + WPF 实现，**无需编译**、无自研 exe
- 既是独立应用（`claudepet` 命令），也是 **Claude Code 插件**（`/plugin` 安装）
- 仅支持 **Windows 10 / 11**；Linux / macOS 不支持

## 功能速览

| 模块 | 说明 |
|---|---|
| 看屏陪伴 | 智能 / 响应 / 游戏 / 定时 四种观察模式；本地像素差分过滤，画面没变不消耗 token；识别追剧/游戏/工作并自动调节节奏；会议与 PPT 放映自动勿扰 |
| 桌宠 | 12 套服装 + 12 种食物、心情/饱食度养成、在线时长兑换、边缘吸附、拖拽、30fps 自绘动画、气泡四向自适应 |
| 对话 | 漫画气泡 / 歌词样式、聊天抽屉、`/` 指令补全、一键复制、内联思考与工具状态、上下文占比与余额显示 |
| 语音 | Windows 系统 TTS 播报（瑶瑶/慧慧/康康）、按住说话（右 Ctrl / F4 / Alt+V）离线中文识别、系统声音内录辅助理解（播报时自动防回声） |
| 多 Agent 管家 | 复杂任务自动派发给后台独立 Claude Agent，任务看板可查看进度、转达修改或跳终端接管 |
| 工具 | 翻译 / 总结 / 解释 / 润色 / 查错 / 提取、框选高清截图（`Ctrl+Alt+S`）、文件拖入提问、`/remind`、`/pomodoro` |
| 系统 | 系统托盘、隐身模式、开机自启（注册表 Run 项）、亚克力磨砂、跟随系统深浅色、GitHub Releases 更新检查 |

## 环境要求

| 依赖 | 说明 |
|---|---|
| Windows 10 / 11 | 自带 Windows PowerShell 5.1 与 .NET Framework 4.8 |
| [Claude Code CLI](https://docs.anthropic.com/en/docs/claude-code) | `claude` 命令在 PATH 中（或常见 npm / 原生安装位置），建议 ≥ 2.1；已登录或配置好 API |
| [FFmpeg](https://ffmpeg.org/) | 需在 PATH 中，带 `ddagrab`（FFmpeg ≥ 6，推荐 gyan.dev 全量版）；没有 `ddagrab` 时自动回落 `gdigrab` |
| 语音（可选） | 系统 TTS 人声；离线中文语音识别需要系统装有 zh-CN 语音识别（英文系统没有也不影响其他功能） |

装好后运行一次自检：

```powershell
claudepet doctor
```

## 安装

四种方式任选其一，用的都是同一份 `runtime/` 与同一个 `claudepet` 命令。

### 1. Claude Code 插件（推荐 Claude Code 用户）

在 Claude Code 里：

```text
/plugin marketplace add Belate-stay/ClaudePet
/plugin install claudepet@claudepet
```

装完即带命令：`/claudepet:start`、`/claudepet:stop`、`/claudepet:status`、`/claudepet:say <文本>`，不要求全局安装 `claudepet`。

### 2. GitHub Release 安装包

```powershell
irm https://github.com/Belate-stay/ClaudePet/releases/latest/download/install.ps1 | iex
```

或下载 Release 里的 `ClaudePet.zip` 解压后运行 `install.ps1`：

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1
# 或指定本地 zip / 版本
powershell -ExecutionPolicy Bypass -File .\install.ps1 -ZipPath .\ClaudePet.zip
powershell -ExecutionPolicy Bypass -File .\install.ps1 -Version 0.23.2
```

安装器把文件放到 `%LOCALAPPDATA%\ClaudePet`，并把 `%LOCALAPPDATA%\ClaudePet\bin` 加入**用户 PATH**（无需管理员权限，不创建桌面快捷方式）。

### 3. npm

```powershell
npm install -g claudepet
```

### 4. pip

```powershell
pip install claudepet
```

## 使用

```powershell
claudepet                 # 启动（等价于 claudepet start）
claudepet start --no-backend
claudepet status          # 进程 / 会话 / 上下文 / 余额 / 养成状态
claudepet say "你好"      # 让桌宠气泡显示一句话
claudepet stop            # 优雅退出（桌宠、后端、语音服务）
claudepet doctor          # 环境自检
claudepet version
```

启动后桌宠出现在屏幕上（默认右下区域），托盘有图标，右键小人有菜单。**不再需要终端窗口**：后端默认由隐藏的 conhost 托管，设置里可切「保留窗口」查看。

### 快捷键

| 快捷键 | 作用 |
|---|---|
| `Ctrl+Alt+L` | 切换对话抽屉 / 桌宠模式 |
| `Ctrl+Alt+S` | 框选高清区域识图 |
| `Ctrl+Alt+Q` | 退出 |
| 右 `Ctrl`（长按） | 按住说话，松开识别发送（可在设置里换 F4 / Alt+V） |

### 常用斜杠指令（在聊天输入框里发）

`/clear` 新对话 · `/resume` 切换历史会话 · `/model` 切模型 · `/effort` 调推理强度 · `/cost` `/status` `/balance` · `/agents` 后台任务看板 · `/remind 10m 喝水` · `/pomodoro` 番茄钟 · `/compact` 等原生 Claude Code 指令会透传给 `claude`。

## 配置与数据目录

所有运行数据都在 `%LOCALAPPDATA%\ClaudePet`（可用环境变量 `CLAUDEPET_HOME` 改到别处）：

| 文件 | 说明 |
|---|---|
| `config.json` | 应用设置（`workDir`、`watchMode`、`intervalSec`、`model`、`effort`、`theme`、`outfit`、`showStats` 等） |
| `pet_state.json` | 心情 / 饱食度 / 在线时长 / 已解锁服装 |
| `agents.json` | 后台多 Agent 任务列表 |
| `telemetry.json` | 后端上下文占用与余额（只读展示） |
| `bubble.txt` / `inbox.txt` / `status.txt` | 桌宠气泡 / 用户消息 / 实时思考状态（文件 IPC） |

**工作目录**：`config.json` 里的 `workDir` 为空时默认取当前用户桌面（`桌面` → 用户主目录）。后端会话目录 `~/.claude/projects/<编码后的工作目录>` 按工作目录自动推导，不再写死任何机器路径。多 Agent 派发的任务也默认在这个目录里执行。

## 仓库结构

```text
.claude-plugin/        Claude Code 插件与市场清单（plugin.json / marketplace.json）
commands/              插件斜杠命令（start / stop / status / say）
skills/claudepet/      插件 Skill 说明
runtime/               唯一一份运行代码（PowerShell + WPF + 内置霞鹜文楷字体）
bin/                   统一 CLI：claudepet.ps1 + npm 壳 claudepet.js + Release 壳 claudepet.cmd
python/claudepet/      pip 壳（console_scripts → claudepet）
install.ps1            Release zip 安装器
.github/workflows/     打 tag 自动校验语法并发布 Release zip
```

- **npm / pip / Release / 插件** 都只是入口壳，启动时会把 `runtime/` 同步到 `%LOCALAPPDATA%\ClaudePet`（按 SHA-256 对比，只覆盖脚本与字体，**不碰** `config.json`、`pet_state.json`、日志和 IPC 文件），所以升级不会丢数据。
- 从源码直接运行也支持：`powershell -NoProfile -ExecutionPolicy Bypass -File .\bin\claudepet.ps1 start`。

## 发布（维护者）

```powershell
git tag v0.23.2
git push origin v0.23.2     # 触发 .github/workflows/release.yml，生成 Release 附件 ClaudePet.zip + install.ps1

npm publish                 # 需先确认 npm 上 claudepet 名称可用
python -m pip install build hatchling
python -m build             # 生成 sdist / wheel，再用 twine 上传 PyPI
```

版本号需同步于：`runtime/bubble.ps1`（`$script:AppVersion` 与设置页文案）、`bin/claudepet.ps1`、`package.json`、`pyproject.toml`、`.claude-plugin/plugin.json`、`.claude-plugin/marketplace.json`。

## 隐私

- 屏幕截图只在本机采集，仅在触发观察/提问时随消息发送给**你自己配置的 Claude 模型服务**；
- 像素差分、场景识别、冷却判断都在本机完成，不消耗 token，也不上传任何遥测；
- 设置里的「余额/额度」查询直接调用对应服务商 API（Claude 官方 / DeepSeek / Moonshot / SiliconFlow / OpenRouter 等），仅用于显示。

## 许可

- 代码：MIT（见 [LICENSE](LICENSE)）
- 内置字体：霞鹜文楷 Lite，SIL Open Font License 1.1（见 [runtime/fonts/OFL.txt](runtime/fonts/OFL.txt)）
