# ColoRadar 数据说明（12_21_2020_ec_hallways_run0）

这份数据是 CU Boulder ARPG 组的 **ColoRadar** 数据集中“室内走廊有人走动”的一条序列，用来给
`../Basic Mmwave Signal Processing/demo.m` 提供**真实回波**（不用自己拿板子采）。

- 来源：https://arpg.colorado.edu/coloradar/ （下载页是 SharePoint，需浏览器手动下载）
- 许可：**Apache-2.0**
- 采集平台：AWR1843BOOST + DCA1000EVM（单芯片雷达，原始 ADC）、MMWCAS-RF-EVM（级联雷达）、
  Ouster OS1 激光雷达、Lord Microstrain 3DM-GX5-25 IMU
- 场景：104 s 室内走廊（约 12 m），受试者来回走动

## 1. 当前目录状态

```
color-radar/
├── 12_21_2020_ec_hallways_run0.zip      3.73 GB  原始下载包（已完整解压，zip 可留存或删除）
├── ColoRadar_tools-master/              官方 development tools（MATLAB + Python 读取脚本）
├── azinke-coloradar/                    第三方 Python 工具（MIT，读取 + DSP 算法，见第 6.1 节）
├── ColoRadar_arXiv_2103.04510.pdf       29.7 MB  论文本体（arXiv v1，8 页）
├── calib/                               202 KB   参数与定标表
│   ├── single_chip/waveform_cfg.txt     ← 单芯片雷达波形参数（转换脚本要读这个）
│   ├── single_chip/heatmap_cfg.txt      ← 热力图 bin 的角度/距离标尺
│   ├── single_chip/antenna_cfg.txt      ← 12 个虚拟阵元的几何布局
│   └── cascade/  transforms/            ← 级联雷达定标、各传感器外参
└── 12_21_2020_ec_hallways_run0/         5.82 GB  已完整解压（5187 个文件）
    ├── single_chip/adc_samples/        785 MB  1047 帧原始 ADC  ← 本教程用这个
    ├── single_chip/heatmaps/           521 MB  1042 帧热力图
    ├── single_chip/pointclouds/        3 MB    1047 帧点云
    ├── cascade/                        3.6 GB  级联雷达 ADC 523 帧 + 热力图 520 帧
    ├── lidar/pointclouds/              998 MB  998 帧激光点云
    ├── imu/                            1.1 MB  IMU 数据 + 时间戳
    └── groundtruth/                    0.1 MB  位姿真值 + 时间戳
```

## 2. 完整解压后有什么

zip 里 5187 个非空文件，解压后 **5.82 GB**（约 5960 MB）：

| 路径（相对 `12_21_2020_ec_hallways_run0/`） | 帧数 | 单文件 | 内容与解析 |
|---|---|---|---|
| `single_chip/adc_samples/data/frame_N.bin` | 1047（编号 0–1046 连续） | 786,432 B | **本教程要用的原始 ADC**。int16，布局 `[tx=3, rx=4, chirp=128, sample=128, I/Q]`，I/Q 在最内层 |
| `single_chip/heatmaps/data/heatmap_N.bin` | 1042 | 524,288 B | float32，**每个 bin 两个数：(强度, 径向速度 m/s)**，range 变化最快，依次 range=64 → azimuth=64 → elevation=16。实测：强度最大 22567、速度绝对值中位数 0.41 m/s，静止 bin 的速度恰为 0。角度刻度见 `calib/single_chip/heatmap_cfg.txt`（弧度），距离 bin 宽 0.1249 m |
| `single_chip/pointclouds/data/radar_pointcloud_N.bin` | 1047 | 760–900 B 变长 | float32 五列 `x, y, z, 强度, 径向速度`，点数 = 字节数/4/5。实测 frame_0 共 45 点，x ∈ [0.05, 11.02] m（走廊长度约 12 m，吻合） |
| `cascade/adc_samples/data/frame_N.bin` | 523（0–522） | 3,145,728 B | 级联雷达原始 ADC。int16，`[tx=12, rx=16, chirp=16, sample=256, I/Q]` |
| `cascade/heatmaps/data/heatmap_N.bin` | 520（0–519 连续） | 4,194,304 B | float32，`[el=32, az=128, range=128, 2]`。距离 bin 宽 **0.0593 m**（`calib/cascade/heatmap_cfg.txt` 的 `range_bin_width`）→ 量程 7.59 m，**注意论文 Table 1 的 0.117 m / 15 m 是它的 2 倍，见第 7 节坑 4** |
| `lidar/pointclouds/lidar_pointcloud_N.bin` | 998 | 1,048,576 B 定长 | float32，`65536 × [x, y, z, 强度]`；实测每帧约 65,038 个有效点，其余补零 |
| `imu/imu_data.txt` | — | 964 KB | 10,468 行 × 6 列：加速度 `ax ay az`、角速度 `gx gy gz` |
| `groundtruth/groundtruth_poses.txt` | — | 106 KB | 985 行 × 7 列：位置 `x y z` + 四元数 `qx qy qz qw` |
| 各传感器 `timestamps.txt` | — | — | 每行一个 Unix 秒时间戳；单芯片 ADC 1047 行、热力图 1042 行、激光 998 行、IMU 10,468 行 |

注意：这条序列里 `cascade/pointclouds` 是空的，级联雷达只有原始 ADC 和热力图。另外三路帧数不一致
（ADC 1047 / 热力图 1042 / 点云 1047），要时间对齐得靠各自 `timestamps.txt` 插值。
所有 `*_N.bin` 的编号都是 `0, 1, 2, …` **不补零**，按文件名字符串排序会乱序，要用数值排序。

## 3. 单芯片雷达参数（`calib/single_chip/waveform_cfg.txt` 实测值）

```
num_tx 3            num_rx 4            每通道 128 chirp × 128 采样
start_frequency    77 GHz
frequency_slope    1e14 Hz/s（100 MHz/µs）
adc_sample_frequency 10.666 MHz
idle_time          110 µs             ramp_end_time 20 µs  → 单 chirp 时隙 130 µs
```

因为 3 个发射通道是 TDM 交织的，**同一发射通道相邻两 chirp 间隔 = 3 × 130 µs = 390 µs**，按这个算出来：

| 指标 | 数值 | ColoRadar 论文表 |
|---|---|---|
| 距离分辨率 / 最大距离 | 0.125 m / 16 m | 0.125 m / 12 m |
| 速度分辨率 / 最大速度 | 0.039 m/s / ±2.48 m/s | 0.04 m/s / ±2.56 m/s |

阵元布局（`antenna_cfg.txt`，单位是 76.8 GHz 下的半波长）：RX 在方位 0/1/2/3；三个 TX 分别在
(0,0)、(2,1)、(4,0)，所以 12 个虚拟阵元方位位置是 0–3、2–5、4–7（有重叠），其中第 2 个 TX 抬高
1 个半波长，用来做俯仰。这也是为什么方位谱不是简单均匀阵。

## 4. 解压方式与空间占用（已完整解压）

- **空间**：解压后 5.82 GB；再留着原 zip 3.73 GB，共约 9.6 GB。
- **时间**：几分钟（4 GB 级 zip，瓶颈在磁盘）。
- 完整解压用的命令（PowerShell）：
```powershell
cd D:\UGit\MOT\sub\PKU-Millimeter-Wave-Radar-Tutorial\color-radar
Expand-Archive .\12_21_2020_ec_hallways_run0.zip -DestinationPath .
```

- 如果只跑本教程（2D FFT + 距离方位热力图），其实**只需要 `single_chip/adc_samples`（785 MB）**，
  没必要把 1 GB 激光和 3.6 GB 级联雷达一起解开。只想补抽某个子目录时可以用：
```powershell
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [IO.Compression.ZipFile]::OpenRead('.\12_21_2020_ec_hallways_run0.zip')
$zip.Entries | Where-Object { $_.FullName -match 'single_chip/adc_samples/' } | ForEach-Object {
    $out = Join-Path '.\12_21_2020_ec_hallways_run0' ($_.FullName -replace '.*adc_samples/','')
    if ($_.Name) { New-Item -ItemType Directory -Force (Split-Path $out) | Out-Null
                   [IO.Compression.ZipFileExtensions]::ExtractToFile($_, $out, $true) }
}
$zip.Dispose()
```

- ⚠️ **别把 zip 提交进 git**：这个仓库没有针对它的 `.gitignore`，`git add -A` 会把 3.73 GB 塞进版本库。
  建议在仓库根 `.gitignore` 里加一行 `color-radar/*.zip`（以及 `color-radar/*/*/adc_samples/`）。

## 5. 和教程衔接

```matlab
% 当前目录切到 ../Basic Mmwave Signal Processing
convertColoradarADC('D:\UGit\MOT\sub\PKU-Millimeter-Wave-Radar-Tutorial\color-radar\12_21_2020_ec_hallways_run0', ...
                    'D:\UGit\MOT\sub\PKU-Millimeter-Wave-Radar-Tutorial\color-radar\calib', 'frame_500.bin')
```

转换脚本会读 `calib/single_chip/waveform_cfg.txt` 推参数、把该帧重排成 demo 的通道布局，输出
`adc_data_real.bin` + `coloradar_params.mat`；然后把 `demo.m` 顶部 `profile` 改成 `'coloradar'` 再跑。

挑帧建议：**`frame_500.bin`** 行人在 9.75 m、径向 +1.24 m/s，是全场最强峰；`frame_0` 是纯静止场景
（能量 72% 在零多普勒），适合看走廊墙面/远端墙的静止杂波（4.25 m、10.75 m、11.37 m）。
中间帧（200/400/600/800/1000）也都有行人，距离从 2 m 到 10 m 不等。

## 6. 格式说明去哪里看（参考实现）

解压出来的序列目录里没有文档，但 **`ColoRadar_tools-master/`（官方 development tools）** 已经把格式写死了：

| 位置 | 有什么 |
|---|---|
| `ColoRadar_tools-master/matlab/main_read_single_chip_radar_sensor_dataset.m` | **最权威**。第 98–104 行给出 ADC 的反序列化公式 `i = 2(s + Ns(c + Nc(r + t·Nr)))`（tx 最外层、rx、chirp、采样、I/Q 最内层）；第 163–168 行给出 heatmap 公式 `i = 2(r + Nr(a + Na·e))`（range 最快，每 bin 两个数）；第 214–222 行说明点云每点 5 个 float |
| 同目录 `main_read_cascade_radar_sensor_dataset.m` / `main_read_imu_dataset.m` / `main_read_lidar_point_cloud_dataset.m` | 级联雷达、IMU、激光雷达的对应读取脚本 |
| `ColoRadar_tools-master/python/dataset_loaders.py` | 同格式的 Python 版（`get_adc_frame` / `get_heatmap` / `get_pointcloud`），注释与 README 都写清了返回维度和列含义 |
| `arpg/coloradar-library` https://github.com/arpg/coloradar-library | CU Boulder 官方 C++ 库（带 Python bindings）。`src/configs/radar_configs.cpp` 定义 `waveform_cfg.txt` 每个字段的单位；`src/run/coloradar_run.cpp` 是目录约定 |
| `arpg/dca1000_device_msgs` https://github.com/arpg/dca1000_device_msgs | 官方 ROS 消息定义（`RadarCubeMsg` 等），采集端字段顺序看这里 |
| `azinke/coloradar` https://github.com/azinke/coloradar | 第三方 Python 读取器（本仓库转换脚本最早照它写），`core/radardsp.py` 有 FFT / OS-CFAR / Capon 实现可参考 |
| 论文 | 本地副本 `ColoRadar_arXiv_2103.04510.pdf`（8 页，7 图）；在线 https://arxiv.org/abs/2103.04510 。第 3 节讲 MIMO 虚拟阵元与距离多普勒流程，Fig.2 是单通道 RD 图示例，Table 1 是本文档「雷达参数」那节的来源 |

转换脚本已按官方公式逐采样核对过：`frame_500.bin` 用官方索引 `i = 2(s + Ns(c + Nc(r + t·Nr)))` 取出的复数序列，与
`convertColoradarADC` 输出的对应通道**逐点完全相同（最大差 0）**。

### 6.1 azinke-coloradar（第三方，MIT）

目录 `azinke-coloradar/`，140 KB，纯 Python（numpy / matplotlib / opencv），同时支持单芯片和级联雷达，
比官方 MATLAB 脚本多做了一步——**把雷达 DSP 也实现了**。`core/utils/radardsp.py` 里的现成算法：

| 函数 | 用途 | 对应 `STUDY_PLAN.md` 的实验 |
|---|---|---|
| `virtual_array` / `velocity_compensation` | TDM 虚拟阵元拼装、速度补偿 | 阶段 1「TDM-MIMO 虚拟阵列」 |
| `get_range_resolution` / `get_velocity_resolution` / `get_max_range` / `get_max_velocity` / `get_range_bins` / `get_velocity_bins` | 各项指标与坐标轴 bin 换算 | 阶段 1「三个分辨率公式」 |
| `os_cfar` / `nq_cfar_2d` | 1D OS-CFAR、2D 窗口 CFAR | 阶段 3「CFAR 两种实现对比」 |
| `steering_matrix` / `music` / `esprit` | 导向矢量、MUSIC、ESPRIT 测角 | 阶段 3「三种测角对比（DBF/FFT/Capon）」+ 子空间法 |
| `fft_size` | 2 的幂次 FFT 长度选择 | — |

`core/config.py` 里另有全局开关：`DOA_METHOD`（fft / esprit）、`RDSP_METHOD`（normal / fesprit / tdp）、
`RD_OS_CFAR_*`（2D CFAR 窗长、保护单元、分位数、Tos 因子）。

**怎么指到我们的数据**：它默认从 `dataset/`（`core/config.py` 的 `ROOTDIR`）读 `dataset.json` + `calib/` + 各序列目录。
最省事的做法是不复制那 6 GB，直接建目录联接（已建好，见下）：

```powershell
cd D:\UGit\MOT\sub\PKU-Millimeter-Wave-Radar-Tutorial\color-radar\azinke-coloradar
New-Item -ItemType Junction -Path dataset\calib -Target ..\..\calib
New-Item -ItemType Junction -Path dataset\12_21_2020_ec_hallways_run0 -Target ..\..\12_21_2020_ec_hallways_run0
uv venv .venv; uv pip install -r requirements.txt
```

已验证可用的两条命令（都实跑过）：

```powershell
# 1) 列出子数据集代号（注意 --codename 必须配合 -o 才生效）
uv run --no-project --with numpy --with matplotlib --with opencv-python python coloradar.py -o --codename

# 2) 用它的 API 直接读一帧（hallway0 = 12_21_2020_ec_hallways_run0）
uv run --no-project --with numpy --with matplotlib --with opencv-python python -c "from core.dataset import Coloradar; c=Coloradar(); r=c.getRecord('hallway0',500); r.load('scradar'); print(r.scradar.raw.shape, r.scradar.cld.shape, r.scradar.heatmap.shape)"
# -> (3, 4, 128, 128)  (160, 5)  (16, 64, 64, 2)
```

想渲染图就直接用它的 CLI 渲染开关：`-d hallway0 -i 500 --scradar --raw`（或 `--heatmap` / `-pcl` / `--lidar` / `--bird-eye-view`），
会弹 matplotlib 窗口；批处理可以用 `-s bin --save-to <目录>` 导出后处理结果。

注意三点：
1. `dataset.json` 里把这条序列叫 **`hallway0`**（对应目录 `12_21_2020_ec_hallways_run0`），`-d` 要用代号。
2. 上游代码有一处 numpy 2.x 不兼容：`core/utils/quaternion.py` 用了 `np.row_stack`（2.0 已移除）。
   **本地已改成 `np.vstack`**（语义等价），这是本目录与上游唯一差异。
3. heatmap 的**数组轴序**两种实现写法不同（这里返回 `(el, az, range, 2)`，官方 MATLAB 用 `[range, az, el]`），
   但字节顺序一致：range 变化最快，每个 bin 两个 float = (强度, 径向速度)。不要因为轴序不同就以为文件格式不一样。

## 7. 已知坑

1. 帧编号不补零（`frame_0.bin` … `frame_1046.bin`），按字符串排序必错。
2. `heatmap_cfg.txt` 里的角度是**弧度**、且是按 asin 均匀采样的，不是等间隔角度。
3. demo.m 自身有两个偏差（与数据无关）：多普勒循环只填了前 `rxNum`=4 个通道，方位 FFT 取的 1:8 里
   后 4 个恒为零；`Azimuth_Index` 是 FFT bin 线性轴（真实角度要 `asin(k/90)` 标定）。所以热力图方位
   会被展宽、刻度也偏。
4. **级联雷达距离轴以 `calib/cascade/heatmap_cfg.txt` 的 `range_bin_width = 0.0593 m` 为准，不要照论文 Table 1。**
   - `cascade/waveform_cfg.txt` 给出 `num_adc_samples_per_chirp=256`、`adc_sample_frequency=8 MHz`，
     算出 ΔR = c/(2·S·N_s/f_s) = **0.0593 m**，与 `range_bin_width` 的 0.0592943951488 **逐位相同**；
     128 个距离 bin × 0.0593 = **7.59 m** 量程。→ **交付的级联数据是自洽的。**
   - 论文 Table 1 级联行写 0.117 m / 15 m，**恰好都是交付值的 2 倍**（0.117/0.0593 = 1.97，15/7.59 = 1.98），
     说明表 1 描述的是另一套 profile（很可能 `f_s = 16 MHz`）。照表 1 建距离轴会整体偏 2 倍。
   - 另注：`cascade/waveform_cfg.txt` 里 `ramp_end_time = 4e-11 s`、`adc_start_time = 6.0` 是异常字段值，
     **别用它们推时间轴**；但用「采样点数 ÷ 采样率」推距离 bin 宽是对的（已被 `range_bin_width` 反证）。
5. **论文 Table 1 单芯片「最大距离 12 m」在本仓数据上无解**：IF 奈奎斯特 7.994 m（= 64 bin × 0.1249 m）、
   采样点数上限 15.988 m（= 128 × 0.1249 m），都不是 12。**实用值就是热力图的 7.99 m。**
   论文 Fig.5 的极坐标图径向上限接近 16 m，与交付的 64 个距离 bin 不一致——那张图产自另一套处理链，
   别拿它当量程依据。

## 8. 许可与引用

数据遵循 Apache-2.0（随数据集发布）。引用：

> A. Kramer, K. Harlow, C. Williams, C. Heckman, "ColoRadar: The direct 3D millimeter wave radar dataset,"
> The International Journal of Robotics Research, 41(4):351–360, 2022.
