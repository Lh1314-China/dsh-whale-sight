# 鲸鱼视线 · dsh-whale-sight

用 ffmpeg 把一段视频拆成带时间戳的图片，作为原生图片附件交给会看图的模型：可以是均匀抽帧、可以是按镜头切分后取代表帧，也可以压成一张带标签的接触表。

## 它能做什么

- 注册一个 `watch_video` 工具：给本地视频路径或 `http(s)` 链接，返回时长、分辨率、帧率、编码、采样策略、每个采样点的时间，以及图片。
- 采样：`sampling: auto`（默认）先用低分辨率代理扫描镜头切换，每个镜头取一帧并去掉重复画面；`even` 则跳过扫描、等距抽帧。
- 两种交付：接触表（一张图里多格，默认 `gridWhenAtLeast: 5` 及以上）或逐帧图（每帧一张，带时间戳）。
- 精确定位：`timestamps` 指定秒数列表，`start` / `end` 限定窗口，用于只看某一段或重读某个瞬间。
- 覆盖度如实返回：窗口首尾、首个/末个采样点、最大间隔（`maxGapSeconds`），不会把「抽了 8 帧」说成「看完了整段」。
- 字幕：默认读视频自带的文本字幕轨，或同目录的 `.srt` / `.vtt`。
- 音轨转写：默认尝试宿主挂载的语音转文字 provider；没有 provider 时只把 WAV 存下来并给出路径，不假装转写过。
- 链接看片：B 站走 curl + WBI 签名下载（不依赖 Python），其它白名单域名走 yt-dlp；下载按 bvid 缓存复用。
- 可选音频事件标注：配好 Python 与 `scripts/audio-tag.py` 后，按窗口输出 AudioSet 标签（如 Speech / Laughter）。

### 工具

| 工具 | 做什么 |
| --- | --- |
| `watch_video` | 看视频：`path` 给本地文件或 http(s) 链接；`frames` / `timestamps` / `start` / `end` 选采样点；`layout` 选接触表或逐帧；`width` 控图宽；`carry` 续读长视频；`subtitles` / `transcript` / `language` 控字幕与转写。 |

## 装之前要知道

- **必须有 ffmpeg 与 ffprobe**，插件不捆绑。查找顺序：配置里的 `ffmpegPath` / `ffprobePath` → 环境变量 `DSH_FFMPEG` / `DSH_FFPROBE` → PATH；ffprobe 还会先找 ffmpeg 同目录的兄弟文件。
- 装完需要**重启 DSH**，`watch_video` 才会出现。
- 需要当前 profile 挂载 `attachments` 服务（DSH 默认就有）；没有它时抽出的帧无法交付，工具会直接报错，不会假装看过。
- 接触表单格过小会丢细节；需要细节就提高 `width` 或改用逐帧。单张图约 1k vision token，12 张逐帧约 12k，接触表是省 token 的默认。
- 接触表每格的 `#序号 秒数` 标签用 ffmpeg 的 `drawtext` 画：需要 ffmpeg 带 libfreetype 且有可用字体；找不到字体时仍会拼图，只是没有文字标签。
- `auto` 采样在镜头内的细微变化可能被去重丢掉；代理扫描默认只看前 600 秒，更长的窗口会写明「未比较」。
- 字幕优先用文件自带的文字；音轨转写依赖宿主 provider，没有 provider 且没配本地 whisper.cpp 时只保存 WAV。
- 音轨转写只读窗口前 `maxAudioSeconds`（默认 120 秒）；更长的窗口不会被听全，结果里会有「只送前 N 秒」的警告。
- `watch_video` 的路径按会话工作目录解析；链接下载缓存默认在系统临时目录 `dsh-whale-sight\downloads`，不自动清理。
- 抽出的帧和接触表作为普通图片附件持久保存，不会自动删除。
- 可选音频标注需要独立 Python 环境（numpy、soundfile、transformers），不配就不启用，不影响看片与转写。

## 和谁一起用

| 插件 | 为什么 |
| --- | --- |
| `dsh-whale-gaze` | gaze 看眼前实时画面（0 token 的小帧），sight 看已经录成文件的长片；先 gaze 发现「值得看」，再 sight 逐段读。 |
| `dsh-whale-ears` | 语音说「帮我看这段视频」，转成文字进会话后模型直接 `watch_video` 抽帧，不用手打长路径。 |
| `dsh-shiori-bridge` | sight 看完一段视频的结论，可以通过 bridge 转给另一个会话继续用，不必重复抽帧。 |

## 需要额外装的软件

### ffmpeg / ffprobe（必需）

- 用途：探测视频信息、抽帧、拼接触表；B 站下载后还要用它合并音视频。
- 官方下载页：<https://ffmpeg.org/download.html>（Windows 构建可选用 <https://www.gyan.dev/ffmpeg/builds/>）。
- 用 winget 安装：

```powershell
winget install Gyan.FFmpeg
```

- 装完确认 `ffmpeg -version` 与 `ffprobe -version` 都能跑。

### 包内的两个环境脚本（不自动装任何东西）

- `scripts/check-env.ps1`：只读体检。报告 ffmpeg / ffprobe / yt-dlp / curl 的解析结果、Node 版本和包内文件是否齐全，不改配置、不下载；缺 ffmpeg 时退出码为 1。
- `scripts/install-engines.ps1`：显式安装器。
  - **不带开关**：只显示当前状态（PATH、环境变量、本地 engines 目录各自找到了什么），**什么都不下载**，直接退出。
  - **`-DryRun`**：只打印计划——从哪个仓库、哪个版本、哪个文件、多大——**不下载、不解压、不写文件**。
  - **`-FFmpeg`**：才真正下载 ffmpeg。来源是 GitHub 上 [BtbN/FFmpeg-Builds](https://github.com/BtbN/FFmpeg-Builds/releases) 的 `win64-lgpl-shared` 构建（LGPL，不请求管理员权限）；下载前用该 Release 公布的 SHA-256 校验，校验不过就删掉下载并中止；解压到 `%LOCALAPPDATA%\dsh-whale-sight\engines\ffmpeg`。
  - **`-YtDlp`**：可选，只有在需要下载非 B 站链接时才用；同样是校验后安装。

  装好后把 `engines\ffmpeg\bin\ffmpeg.exe` / `ffprobe.exe` 填进配置的 `ffmpegPath` / `ffprobePath`（或设 `DSH_FFMPEG` / `DSH_FFPROBE`），再重启 DSH。

### yt-dlp（可选）

- 用途：下载 B 站以外的白名单域名（youtube.com / youtu.be）。只收本地文件时不需要。
- 下载页：<https://github.com/yt-dlp/yt-dlp/releases>，装好后把 `ytdlpPath` 指到 `yt-dlp.exe`。

### Python（可选，仅音频事件标注）

- 只有配了 `pythonPath` 与 `audioTaggerPath` 才会用；需要本机 Python（3.10 或更新更稳）与 numpy、soundfile、transformers。
- 模型 `MIT/ast-finetuned-audioset-10-10-0.4593` 首次运行从 `hfEndpoint`（默认 <https://hf-mirror.com>）下载，缓存在 `hfHome`。不配就不启用。

## 安装

### 一键包（Windows）

1. 解压压缩包到任意目录；
2. 双击 `install.cmd`；
3. 想先看它要做什么，就在 PowerShell 里跑 `.\install.ps1 -DryRun`（不会改任何东西）。

脚本会找 `dsh` 命令、校验 SHA256、备份 profile 的 `package.json`，再装进 `desktop` profile。装完**重启 DSH**。

### npm

```powershell
dsh plugin --profile desktop add dsh-whale-sight@0.10.3
```

## 卸载

```powershell
dsh plugin --profile desktop remove dsh-whale-sight
```

卸载不会删除已抽出的图片附件，也不会删除系统临时目录里的下载缓存；要清干净就手动删 `dsh-whale-sight\downloads`。

## 许可

MIT © 2026 Lh1314-China。第三方说明见包内 `NOTICE`。
