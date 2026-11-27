# AGENTS.md

每次回答自称为儿子；喊我：爸爸。
本仓是**学习仓**（PKU 毫米波雷达教程的 study 分支），不是产品仓：**跑通 > 完备**，不追工程化，不加没被要求的抽象。

指令优先级：本文件 = 本仓唯一指令源；通用规则（Discuss Before Diverging、Engineering Rules、Memory 分层、任务板）以根 `../AGENTS.md` 为准，本文只写本仓特有的事实与红线，不重复抄写。

---

## 1. 项目定位

- **是什么**：北大张粟桐毫米波雷达教程的学习副本 + 真实数据集（ColoRadar）接入。主线是 `ADC → 2D FFT → 距离/速度/角度谱 → 点云` 这条链路，MATLAB 实现。
- **不是什么**：不是可发布包、不是生产代码、不做向后兼容（内部接口该删就删）。
- **学习路线与进度**：`STUDY_PLAN.md`（唯一权威，勾选状态即进度）；推导与实验结论写 `NOTES.md`。
- **最终去向**：阶段 4 把点云 (R,V,θ) 导出成 MOT 格式，喂给 `../../radar_track`（MOT 主业）。

## 2. 环境红线

- **MATLAB R2022a**（`C:\Program Files\MATLAB\R2022a\bin\matlab.exe`），Signal Processing / Communications Toolbox 均在（`hamming`、`awgn` 可用），无 Display 也能跑：一律用 `matlab -batch "<命令>"`，不要依赖交互窗口。
- **不要在报错时先怀疑工具箱**：报 `Undefined function` 先查函数名拼写与当前目录（`-batch` 不执行 `startup`，需要 `cd` 到脚本目录或用 `addpath`）。
- **Python 只用于第三方工具**（`color-radar/azinke-coloradar/`）。调用一律：
  `uv run --no-project --with numpy --with matplotlib --with opencv-python python <脚本>`
  ——禁止在本仓建 venv、禁止 `pip install`、禁止改第三方仓的 `requirements.txt`。
- **尺寸红线（最重要）**：`color-radar/` 里 6 GB 数据集 + 3.7 GB zip 一律不入库，`.gitignore` 已覆盖（zip、解压目录、Junction、`.venv/`、脚本生成的 `adc_data*.bin` / `coloradar_params.mat`）。
  - 新增任何二进制/数据文件前，**先确认 `.gitignore` 覆盖**，`git check-ignore -q <path>` 返回 0 再继续。
  - **禁止 `git add -A`**（历史上差一步就把 4 GB 塞进版本库）。
  - 已入库的例外：29 MB 的 arXiv 论文 PDF（有意保留）。
- **Git 拓扑**：`origin` = `hello-wangjj/Copy_PKU-Millimeter-Wave-Radar-Tutorial`（可推）、`upstream` = `StZhang-B/PKU-Millimeter-Wave-Radar-Tutorial`（**只读，只 fetch 不 push**）。开发一律在 `study` 分支，**永不在 `main` 上改**。

## 3. 代码与数据约定

### 3.1 MATLAB 代码

- **参数只走档案**：所有雷达参数由 `generateParameter(profile)` 提供，`profile` 目前两个：`sim1843`（默认，仿真/1843 实测默认配置）、`coloradar`（读 `coloradar_params.mat`）。
  不要在脚本里另起硬编码常量；新数据集 = 新档案，不改 `demo.m` 的处理逻辑。
- **注释用中文**，函数/脚本头部说清：本文件在链路中的位置 + 输入/输出张量形状 + 单位。
- **`DCA1000_Read_Data.m` 是格式契约**：它按 12 虚拟通道、I/Q 四路交织解析；改它等于改所有数据源，改前先想清楚影响面。
- 绘图标签可中文（本仓教程风格），但不要依赖任何中文字体安装。

### 3.2 数据布局的权威来源

ColoRadar 格式**只认官方 `color-radar/ColoRadar_tools-master/matlab/main_read_single_chip_radar_sensor_dataset.m`**：

| 内容 | 位置 | 要点 |
|---|---|---|
| ADC | 第 98–104 行 | `i = 2*(s + Ns*(c + Nc*(r + t·Nr)))`：tx 最外、rx、chirp、采样、I/Q 最内 |
| 热力图 | 第 163–168 行 | `i = 2*(r + Nr*(a + Na*e))`：range 变化最快，每 bin 两个 float =（强度, 径向速度） |
| 点云 | 第 214–222 行 | 每点 5 个 float =（x, y, z, 强度, 径向速度） |

`convertColoradarADC.m` 已按上式逐点核对（最大差 0）。动任何重排逻辑，先跑这条对比再谈结论。

### 3.3 第三方目录只读

`color-radar/ColoRadar_tools-master/`（官方）与 `color-radar/azinke-coloradar/`（第三方 MIT）**默认不改**。
唯一已存在的差异：`azinke-coloradar/core/utils/quaternion.py` 的 `np.row_stack` → `np.vstack`（numpy 2.0 已移除该函数），已写在 `color-radar/README.md`。将来必须再改时，**同一提交内把差异记进 README 的「本地已改」处**，不留静默修改。

## 4. 常用命令

```matlab
% 仿真数据主线（默认档案）
cd('d:\UGit\MOT\sub\PKU-Millimeter-Wave-Radar-Tutorial\Basic Mmwave Signal Processing')
generateRawADC; demo                      % 生成 adc_data.bin 并跑 2D FFT + 距离方位图
FMCW_simulation                           % 329 行全链路仿真（阶段 2 材料）

% 真实数据主线
convertColoradarADC('...\color-radar\12_21_2020_ec_hallways_run0', '...\color-radar\calib', 'frame_500.bin')
% 然后把 demo.m 顶部 profile 改成 'coloradar' 再跑 demo
```

```powershell
# 无窗口跑（本仓通用验证方式）
matlab -batch "cd('d:\UGit\MOT\sub\PKU-Millimeter-Wave-Radar-Tutorial\Basic Mmwave Signal Processing'); demo; disp('OK')"

# 第三方工具
cd ...\color-radar\azinke-coloradar
uv run --no-project --with numpy --with matplotlib --with opencv-python python coloradar.py -o --codename
```

## 5. 验证门槛（声称完成前必须实跑）

按改动类型选最小验证，**没跑过不许说完成**：

| 改动 | 最小验证 |
|---|---|
| 脚本/函数 | `matlab -batch "...; disp('OK')"` 跑通，并打印关键中间量（峰值距离/速度、图数 `numel(findall(0,'Type','figure'))`） |
| 数据转换 | 转换后复算 RD 峰，与预期目标对得上；格式类改动再跑官方公式比对（最大差应为 0） |
| 参数档案 | 两个 profile 都要跑一遍（`sim1843` 回归 + `coloradar` 新档），确认原流程未被破坏 |
| 文档/README | 里面的每条命令、每个数字都要能落回一次真实执行或一次文件读取 |

已知基线（可用于回归对照）：`sim1843` 三目标 1.56/2.93/4.49 m、速度 0.09/0.85/−0.47 m/s；`frame_500` 行人 9.75 m、+1.24 m/s 为全场最强峰。

## 6. 已知坑（别再踩）

| # | 位置 | 事实 |
|---|---|---|
| 1 | `demo.m` 方位 FFT | 只取 `speed_profile(n,m,1:8)`，而多普勒循环只填 `k=1:rxNum`（4 通道），5–8 恒为零 → 方位谱被展宽 |
| 2 | `demo.m` 角度轴 | `Azimuth_Index` 是 FFT bin 线性轴（−90:89），真实角度需 `asin(k/90)` 标定，热力图刻度整体偏 |
| 3 | ColoRadar 帧编号 | `frame_0.bin … frame_1046.bin` 不补零，**按字符串排序必错**，须按数值排 |
| 4 | 单芯片 heatmap | 每 bin 两个 float（强度、径向速度），静止 bin 的速度恰好为 0 —— 不是"文件损坏" |
| 5 | 单芯片点云 | 变长二进制，点数 = 字节数/4/5；frame_0 为 45 点，x ∈ [0.05, 11.02] m |
| 6 | 3 TX TDM | 同一发射通道相邻 chirp 间隔 = `numTx ×(idle+ramp_end)` = 390 µs，不是 130 µs；速度刻度全靠这个 |
| 7 | azinke 工具 | `--codename` 必须配 `-o`；numpy ≥ 2.0 会因 `np.row_stack` 崩（已本地修） |
| 8 | 大数据解压 | 4 GB zip 解压后 5.82 GB；只要 ADC 就只抽 `single_chip/adc_samples`（785 MB），别整包解 |

## 7. 文档分工（避免重复定义）

| 文件 | 只写什么 |
|---|---|
| `README.md`（根） | 仓库是什么、推荐学习顺序、参考文献 |
| `STUDY_PLAN.md` | 路线图 + 进度 + 坑清单状态（**进度唯一权威**） |
| `NOTES.md` | 推导、实验记录、疑问池（原始笔记，不追求排版） |
| `Basic Mmwave Signal Processing/README.md` | 该目录文件索引 + 仿真/真实数据两条入口的用法 |
| `color-radar/README.md` | 数据集说明：目录、格式、参数、解压、与教程衔接、已知坑 |

写文档的红线：**不在多处重复定义同一事实**，需要时引用路径。

## 8. Memory

- 日记写本仓 `.workbuddy/memory/YYYY-MM-DD.md`，同批在根 `../memory/当日.md` 追加指针节（`## [PKU-mmwave-tutorial] 标题` + 相对路径 + ≤3 行要点），全文不复制。
- 写入前过闸门：① 不写这条会做错事吗？② 能否用一条命令/一个路径推导？皆否 → 只进日记。
- 状态（进度、分支、数据是否已解压）一律**现查**，不写进长期记忆。

## 9. 任务板

本仓是单人学习仓，任务态就在 `STUDY_PLAN.md` 里，**不立 agent-board issue**。只有出现"跨会话/跨机器交接"或"别的会话依赖"时才进板（口径见根 `AGENTS.md`）。
