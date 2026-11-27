# ColoRadar：直接的 3D 毫米波雷达数据集

**作者：** Andrew Kramer¹、Kyle Harlow¹、Christopher Williams²、Christoffer Heckman¹

¹ 科罗拉多大学博尔德分校计算机科学系，1111 Engineering Dr, Boulder Colorado USA
² 科罗拉多大学博尔德分校航空航天工程系，3775 Discovery Dr, Boulder Colorado USA

**通讯作者：** Andrew Kramer，University of Colorado Boulder, 1111 Engineering Dr, Boulder Colorado USA。邮箱：andrew.kramer@colorado.edu

**出处：** *The International Journal of Robotics Research* XX(X):1–8，© The Author(s) 2021。排版模板 `sagej.cls`。arXiv:2103.04510v1 [cs.RO]，2021 年 3 月 8 日。

---

> **本译文说明。** 本文与同目录英文底稿 `ColoRadar_arXiv_2103.04510.md` 逐节一一对应，公式编号、图表编号与原文一致（原文编号公式 (1)–(6)）。译文遵循以下口径：
>
> 1. 数据集名、传感器型号（AWR1843BOOST-EVM、MMWCAS-RF-EVM、DCA1000-EVM、Ouster OS1、3DM-GX5-25）、文件名（`frame_<number>.bin` 等）与指标单位保持原文，不译。
> 2. 专业术语首次出现时给中文并在括号内保留英文原词，此后一律用中文（如「视觉退化环境（visually degraded environments, VDEs）」）。
> 3. 原文作者的笔误按原样保留并在脚注中标出，例如 "range-Doppler velocity processing processing"（重复词）、「单芯片与级联雷达」句中重复的 "and and"，以及 Figure 6 中未加括号的子图标记 "f"。
> 4. 原文未说明、含义不明确之处不做补全，在译文中标注「原文未明确说明」。

---

## 摘要

毫米波雷达作为机器人建图与状态估计的传感模态正变得越来越流行。然而，公开可用且包含稠密、高分辨率毫米波雷达扫描的数据集非常少，而专注于 3D 里程计与建图的则一个都没有。本文给出这一问题的解决方案。ColoRadar 数据集包含来自 2 个 FMCW 雷达传感器的 3 种形式的稠密、高分辨率雷达数据，同时提供 3D 激光雷达、IMU，以及传感器支架位姿的高精度真值，覆盖约 2 小时的数据采集，场景在 3D 意义上高度多样。

## 关键词

数据集（dataset）、雷达（radar）、野外机器人（field robotics）、SLAM、里程计（odometry）、建图（mapping）

## 1. 引言

### 1.1 动机与贡献

机器人正被部署到越来越具有挑战性的角色中。在许多环境中 GPS 不可用，因此自主机器人必须仅依靠自身搭载的传感器完成定位与建图。这些任务通常由视觉、激光雷达与惯性传感器的某种组合来完成 Hess et al. (2016); Leutenegger et al. (2013, 2015)。然而，视觉与激光雷达方法给出的估计质量，在所谓「视觉退化环境（visually degraded environments, VDEs）」中会被严重削弱。这类环境包括黑暗、雾、烟以及类似情形——它们会损害可见光或近可见光谱的感知。此类条件在机器人研究高度关注的多种场景中都很常见，包括灾难响应与地下勘探。

用于高级驾驶辅助系统（ADAS）的那一类毫米波雷达，是 VDE 下感知的一个有吸引力的选择。这类传感器工作不依赖环境光，也不受烟、雾等悬浮颗粒影响。此外，车规级片上系统（SoC）雷达重量轻、功耗低，这使它们对载荷与功率受限的平台很有吸引力，例如微型飞行器（MAVs）。正因这些特性，过去几年里使用车规毫米波雷达传感器的机器人感知论文数量急剧增长 Schuster et al. (2016b,a); Rapp et al. (2017); Kramer et al. (2020); Lu et al. (2020); Xiaoxuan Lu et al. (2020)。

然而，有几个因素使新的雷达方法开发变得极其困难。第一，适合机器人研究的雷达传感器非常少：大型 2D 扫描式传感器 Cen and Newman (2018, 2019); Lakshay et al. (2020); Stefan Saftescu et al. (2020) 与小体积 3D 车规传感器占据了市场 Schuster et al. (2016b,a); Rapp et al. (2017); Kramer et al. (2020); Lu et al. (2020); Xiaoxuan Lu et al. (2020)。第二，几乎所有可得的雷达传感器都在板载实现了自己的信号处理与目标检测系统 Iovescu and Rao (2020)。这些系统对 ADAS 高度适配，但对机器人感知任务很不合适 Lu et al. (2020)。理想情况下研究者应能实现自己的目标检测和/或信号处理算法，但多数传感器不允许用户访问完整数据流，而那些允许的又不是为实时流式输出设计的。要改造这些传感器以实时流出数据，既需要领域专门知识，也需要大量时间投入，对多数研究者而言难以承受。对大多数刚起步的雷达机器人项目而言，最后一击是：没有任何公开的机器人数据集包含这些数据。

为移除这些障碍，我们提出**首个**面向 6DoF 雷达状态估计与建图设计的多传感器数据集。该数据集包含来自毫米波雷达传感器的稠密 4D 数据、3D 激光雷达点云、IMU 测量与真值位姿信息。数据集可在 arpg.colorado.edu/coloradar 下载。我们以 3 种不同形式提供雷达数据，为用户提供难度与复杂度各异的入口：第一，提供每次雷达测量的未处理 ADC 采样；第二，提供由原始 ADC 采样经信号处理生成的稠密 3D 热力图；第三，提供来自传感器板载信号处理与目标检测过程的点目标。尽管如前所述这些点目标对机器人状态估计与感知并不理想，我们仍提供它们，因为近期若干方法使用了这类数据 Kramer et al. (2020); Lu et al. (2020); Xiaoxuan Lu et al. (2020)，因此点目标为许多研究者提供了熟悉的入口。

## 2. 相关工作

虽然至少有 3 个公开的、包含雷达数据的机器人数据集 Barnes et al. (2020); Caesar et al. (2020); Leung et al. (2017)，但每一个都在某方面受限。Oxford Radar RobotCar 数据集 Barnes et al. (2020) 与 NuScenes 数据集 Caesar et al. (2020) 都面向道路自动驾驶车辆，传感器运动基本被限制在 2D 水平面内。相较之下，Radar RobotCar 数据集使用的是一类不同的雷达传感器 NavTech CTS350-X，它只提供水平面内的稠密 2D 扫描。NavTech 的 2D 输出使 Radar RobotCar 数据集不适合开发面向 3D 环境的方法。此外，NavTech 传感器重 6 kg、功耗 24 W，对 MAV 这类小型、灵活自主平台并不实用。智利地下矿井数据集提供了不同的环境，但它同样使用 2D 扫描雷达，且运动基本局限在 2D Leung et al. (2017)。最后，这些数据集共有的一个主要局限是：都不包含雷达传感器的原始 ADC 采样数据。这意味着这些数据集的使用者只能满足于传感器板载实现的信号处理与目标检测算法——如前所述，这些算法对机器人任务往往非常不合适。

Euroc MAV 数据集 Burri et al. (2016) 与 UZH FPV 数据集 Delmerico et al. (2019) 是可用于开发「在 3D 环境中运行的小型灵活机器人」算法的数据集示例。然而，它们是视觉-惯性数据集，不含雷达。目前没有类似的、以任何形式包含雷达数据的数据集。

与 Euroc MAV 和 UZH FPV 数据集 Burri et al. (2016); Delmerico et al. (2019) 一样，我们的数据集同时包含缓慢与快速的 6DoF 运动，因此可用于开发在多样 3D 环境中运行的小型灵活机器人的状态估计与建图方法。此外，我们的数据集同时包含原始 ADC 数据与来自多类 4D 雷达传感器的稠密图像（译注：原文用 "dense images" 指热力图这类稠密二维/三维成像结果），这允许用户开发专门为机器人任务设计的信号处理与目标检测新方法。最后，我们包含在高度多样的室内、室外与地下环境中采集的数据，使用户能针对大量环境与场景开发方法。这些是相对现有雷达数据集的明确优势。

## 3. 传感器平台

我们的传感器平台如图 1 所示，包含：

- **级联成像雷达传感器：** Texas Instruments MMWCAS-RF-EVM（细节见表 1）
- **单芯片雷达传感器：** Texas Instruments AWR1843BOOST-EVM，配 DCA1000-EVM 用于原始数据采集（细节见表 1）
- **激光雷达：** Ouster OS1；10 Hz；64 线；0.01° 角度精度；角分辨率水平 0.35°、垂直 0.7°；测距精度 3 cm；视场水平 360°、垂直 45°；最大测距 120 m；每帧 65,536 点
- **IMU：** Lord Microstrain 3DM-GX5-25；300 Hz

![图 1](assets/figure1.png)

*图 1. 用于采集本数据集的传感器支架。每个传感器都有标注，并标出其局部坐标系。*

注意我们的传感器支架包含两个德州仪器雷达传感器。单芯片传感器基于 AWR1843 片上雷达；级联传感器使用 4 片 AWR2243 雷达芯片，它们协同工作等效于一个雷达。级联传感器以更低帧率、更高数据率与更高功耗为代价，换取了远好的角分辨率。但由于两个传感器都使用调频连续波（FMCW）波形，同一套信号处理与目标检测算法对两者都适用。两个传感器的关键参数列于表 1。注意对雷达传感器而言「分辨率」指「在传感器输出中能区分两个目标所需的最小间距」，这与相机分辨率不同——后者只是相机输出的尺寸。传感器控制与数据记录由一台 Intel NUC 计算机承担，配置 i7 处理器、16 GB 内存与 500 GB 存储，运行 Ubuntu 18.04，并使用 ROS Melodic Stanford Artificial Intelligence Laboratory et al. (2018) 控制传感器并记录其数据流。

**表 1. 雷达传感器参数**

| 参数 | 单芯片雷达 | 级联雷达 |
|---|---|---|
| 帧率（Framerate） | 10 Hz | 5 Hz |
| 频率（Frequency） | 77 GHz | 77 GHz |
| 波形（Waveform） | FMCW | FMCW |
| 发射天线数（TX） | 3 | 12 |
| 接收天线数（RX） | 4 | 16 |
| 距离分辨率 | 0.125 m | 0.117 m |
| 最大距离 | 12 m | 15 m |
| 多普勒速度分辨率 | 0.04 m/s | 0.254 m/s |
| 最大多普勒速度 | 2.56 m/s | 2.02 m/s |
| 方位分辨率 | 11.3° | 1.05° |
| 俯仰分辨率 | 45° | 22.5° |
| 功耗 | 2 W | 9.5 W |
| 数据率 | 63 Mbps | 126 Mbps |

## 4. 数据集

### 4.1 雷达信号处理

要理解本数据集提供的不同雷达数据形式，有必要简述多输入多输出（MIMO）调频连续波（FMCW）雷达传感器的典型信号处理流水线。

**距离-多普勒速度处理。** 为简便，先考虑只有单个接收（RX）与单个发射（TX）天线的雷达的数据格式。每次雷达测量由同一单元的重复构成，该单元称为一个「chirp（扫频）」。每个 chirp 中，TX 天线发出一个频率线性上升的射频脉冲；该脉冲被环境中的物体反射，反射被 RX 天线检测。RX 检测到的信号与原始发射信号混频下变频，这一中频（IF）信号随后被模数转换器（ADC）采样，形成一个含 $N_S$ 个复采样的数组。单个 chirp 内的采样称为「快时间（fast-time）」。chirp 重复 $N_D$ 次，各 chirp 的接收信号堆叠成一个二维数组，称为一个「帧（frame）」，如图 4 所示。帧的高度维称为「慢时间（slow time）」。

![图 2](assets/figure2.png)

*图 2. 对单天线一帧数据做 2D FFT 的示例结果。注意多普勒速度 bin 0 处的水平回波带代表静止物体。距离 11、距离变化率 −0.8 处的强度峰表示一个位于 11 m、距离以 0.8 m/s 减小的物体。*

随后在数组的快时间与慢时间维上做复数快速傅里叶变换（FFT），得到接收功率在快、慢时间上的分布。幸运的是，快时间与距离之间、慢时间与距离变化率之间都存在线性关系，因此 FFT 输出可以很容易地转换为「接收功率关于距离与距离变化率」的图。图 2 给出了对一帧示例做距离-多普勒速度处理的结果（原文此处 "processing processing" 为重复笔误）。

**MIMO 天线阵列。** 本数据集使用的 MIMO 传感器具有 $N_T$ 个 TX 与 $N_R$ 个 RX 天线。各 TX 天线发射的信号在时域复用，这使我们能把 RX 天线检测到的信号拆分为由各发射信号引起的分量。这意味着每一帧雷达数据我们都有 $N_T N_R$ 个独立的接收信号。

每个 RX-TX 天线对可视为一个「虚拟」天线单元，其位置是该 RX 与 TX 物理天线的相位中心（质心）。图 3 演示了 MIMO 阵列中天线的空间布局如何转换为虚拟天线图样。由于这些虚拟天线在空间上分布，各天线收到信号的相对相位将取决于该信号的到达角——这正是让我们能做到达角处理步骤的原因。

![图 3](assets/figure3.png)

*图 3. 层 (a) 展示了由 TI AWR1843 贴片天线阵列 (c) 的逻辑天线布局 (b) 合成的虚拟天线阵列示例。*

**到达角处理。** 对 MIMO 天线阵列，先对每个虚拟天线单元的采样做距离-多普勒速度处理。各虚拟单元的处理输出随后堆叠成如图 4 所示的复数数据立方体；再沿虚拟天线维做第三次 FFT，得到传感器接收信号功率在「距离、多普勒速度、方位角」三维上的热力图。示例热力图见图 5。

若使用虚拟单元在两个维度上分布的天线阵列（而非图 3 所示的单一维度），这一过程还可再推进一步：沿天线阵列的两个维度分别做 FFT，即得到「距离、多普勒速度、方位、俯仰」四维热力图。

![图 4](assets/figure4.png)

*图 4. 一帧完整雷达数据在多个虚拟天线下的数据立方体格式。每个格子代表一个复 ADC 采样，每个二维矩阵代表单个虚拟天线一整帧数据的采样。*

在许多现成车规雷达传感器中还会额外做一步目标检测：使用恒虚警率（CFAR）目标检测器 Scharf and Demeure (1991)，在「距离-多普勒速度-角度」热力图中检测那些显著高出周边背景的峰；这些峰的位置与强度随后以点目标集合的形式返回给用户。这大幅压缩了每次测量的数据量，但同时也丢弃了大量潜在有价值的信息。

![图 5](assets/figure5.png)

*图 5. 到达角 FFT 的示例结果。注意 8 m 距离、+25° 方位处清晰可见的强度峰。为简洁起见未展示多普勒速度维。*

目标检测过程还会引入噪声，因为被检测到的目标中有一部分是虚警。

### 4.2 数据说明

数据在若干独特环境中采集，目标是提供多样化的传感器数据。Intelligent Robotics Laboratory（IRL）与工程中心（EC）走廊序列采于室内人造环境，EC 庭院序列采集室外人造环境数据。在 Boulder Creek Path 序列中，传感器支架快速穿过一个含行人、骑行者与道路车辆等动态障碍物的室外环境。Edgar 实验矿井（科罗拉多矿业学院管理的一座旧银金矿）有两组序列：Edgar Army 序列采于矿井内开阔的大空间，Edgar Classroom 序列采于矿井内更狭窄、约束更强的通道。ASPEN Lab 序列采于一个布满各种障碍物的动捕空间。

各环境的示例图像见图 6。每个位置采集的数据量及其对应的位置文件名见表 2。

![图 6](assets/figure6.png)

*图 6. 本数据集覆盖的多种环境示例，包括 (a) Intelligent Robotics Lab、(b) 工程中心走廊、(c) 采集 longboard 数据的 Boulder Creek Path、(d) Edgar 矿井、(e) Autonomous Systems Programming Evaluating and Networking Lab 动捕空间、(f) 采集室外数据的工程中心庭院。*

**表 2. 各位置采集的数据时长**

| 位置 | 文件根名（File Root） | 时长（mm:ss） |
|---|---|---|
| IRL | arpg_lab | 10:24 |
| EC Hallways | ec_hallways | 15:07 |
| Boulder Creek Path | longboard | 31:53 |
| Edgar Army | edgar_army | 25:20 |
| Edgar Classroom | edgar_classroom | 19:20 |
| ASPEN Lab | aspen | 21:14 |
| EC Courtyard | outdoors | 19:32 |

给定序列的所有传感器读数被打包成一个压缩文件，命名为 `<date>_<location>_<sequence>.zip`，其中 `<date>`、`<location>`、`<sequence>` 分别是采集日期、位置与序列号的占位符。目录结构见图 7。

每个传感器读数的时戳存于该传感器自己的 `timestamps.txt`；文件每一行给出一次传感器测量的时间（秒）。

如前所述，我们为雷达数据提供三级处理结果：未处理 ADC 采样、3D 距离-方位-俯仰-强度-多普勒速度热力图，以及来自单芯片雷达传感器的目标检测。级联传感器不做任何板载信号处理或目标检测，因此不为级联传感器提供点目标。提供这些不同数据类型，将使用户能开发面向具体应用的信号处理、目标检测、扫描对齐等方法。

**二进制文件格式。** 雷达与激光雷达的测量数据量极大。以人类可读格式存储这些测量既不现实（体积太大），也会让访问耗时过长。因此对这些传感器我们使用一种简单的二进制编码，任何语言都能在无外部依赖的情况下读取。每个二进制文件以小端序存储一个数值数组。要取得该数组，只需把文件内容读入字节数组，再用 `memcpy` 或类似手段转换为相应类型。数值在结果数组中的排布方式因测量类型而异，下面逐一详述。我们还提供 Python 与 MATLAB 脚本，演示对每类传感器二进制文件的正确解析。

**原始雷达数据。** 每帧原始雷达数据存于二进制文件 `frame_<number>.bin`。每个文件存储一个 16 位有符号整型数组。构成采样索引 $s$、chirp 索引 $c$、接收索引 $r$、发射索引 $t$ 对应 ADC 采样的数值，其索引为

$$i = 2\left(s + N_s\left(c + N_c\left(r + t N_r\right)\right)\right) \qquad (1)$$

索引 $i$ 处的值是实部（I）分量，索引 $i+1$ 处的值是虚部（Q）分量（原文 "the value at index $i$ make is" 为笔误）。我们提供 Python 与 MATLAB 示例，演示对这些二进制文件的正确解析。

**雷达热力图。** 每张雷达热力图存于二进制文件 `heatmap_<number>.bin`。每个文件存储一个 32 位浮点数组。热力图维度为 $N_e \times N_a \times N_r \times 2$，其中 $N_e$ 是俯仰 bin 数、$N_a$ 是方位 bin 数、$N_r$ 是距离 bin 数。热力图中的多普勒速度维已被折叠：每个「距离-方位-俯仰」bin 的返回由 2 个 32 位浮点值表示——该位置多普勒速度谱中峰的强度，以及该峰的距离变化率（米/秒）。负的距离变化率表示朝向传感器运动，正的距离变化率表示远离传感器运动。构成距离索引 $r$、方位索引 $a$、俯仰索引 $e$ 对应强度与距离变化率的数值，其索引为

$$i = 2\left(r + N_r\left(a + e N_a\right)\right) \qquad (2)$$

索引 $i$ 处的值是强度，索引 $i+1$ 处的值是距离变化率。与原始雷达数据一样，我们提供 Python 与 MATLAB 示例演示正确解析。

**雷达点云。** 每帧雷达点云存于二进制文件 `radar_pointcloud_<number>.bin`。每个文件存储一个 32 位浮点数组。每个雷达点由 5 个连续数值构成：其在传感器局部坐标系下的 $(x, y, z)$ 位置（米）、强度值，以及距离变化率（米/秒）。与其他数据类型一样，我们提供 Python 与 MATLAB 示例演示正确解析。每帧点数不固定，取决于该帧检测到的目标数，但一般少于 300 点。

**激光雷达点云。** 每帧激光点云存于二进制文件 `lidar_pointcloud_<number>.bin`。与雷达点云文件一样，每个文件存储一个 32 位浮点数组。每个激光点由 4 个连续数值构成：其在传感器局部坐标系下的 $(x, y, z)$ 位置（米）与其强度。每帧激光扫描有 65,536 点。我们提供 Python 与 MATLAB 示例演示正确解析。

![图 7](assets/figure7.png)

*图 7. 数据集中各序列 zip 文件的结构。*

**IMU。** 所有 IMU 测量存于单个文本文件 `imu_data.txt`，每行一次测量。每次测量由 6 个以空格分隔的浮点数构成：线加速度 $(a_x, a_y, a_z)$，随后是角速率 $(\alpha_x, \alpha_y, \alpha_z)$。我们提供 Python 与 MATLAB 示例演示正确解析。

**真值。** 传感器支架的真值位姿由一个全局优化的位姿图生成，约束为 IMU、激光雷达与回环，所用方法见 Hess et al. (2016)。一个序列的全部真值位姿存于单个文本文件 `groundtruth_poses.txt`，每行一个位姿。每个位姿由 7 个以空格分隔的浮点数构成：位置 $(x, y, z)$，随后是姿态四元数 $(x, y, z, w)$。真值位姿相对于该序列的起始位姿给出。我们提供 Python 与 MATLAB 示例演示正确解析。

**Vicon。** 一个序列的全部 Vicon 位姿存于单个文本文件 `vicon_poses.txt`，每行一个位姿。与基于激光雷达的真值文件一样，每个位姿由 7 个以空格分隔的浮点数构成：位置 $(x, y, z)$，随后是姿态四元数 $(x, y, z, w)$。Vicon 位姿相对于 Vicon 系统自身坐标系给出。Vicon 位姿仅对 ASPEN 实验室内的序列提供。我们提供 Python 与 MATLAB 示例演示正确解析。

### 4.3 开发工具

我们在 ColoRadar 网站上提供用于操作原始数据的开发工具，包括用于读取与绘制所提供数据文件的 Python 示例工具。这些工具在随附的 README.md 中有详细说明。这里简述工具及其功能：`dataset_loaders.py` 提供从数据集文件加载传感器测量与标定参数的函数，这些函数解析原始数据并组织成逻辑数据结构。例如，函数 `get_heatmap()` 读取雷达热力图文件的字节，将其转换为强度与距离变化率，并以维度为 $N_e \times N_a \times N_r \times 2$ 的 numpy 数组返回。函数 `get_cascade_params()` 读取级联雷达传感器的配置文件，返回一个字典，其中每个键值对都是该雷达传感器的一个参数。`plot_pointclouds.py` 演示如何用 `dataset_loaders.py` 中的函数，在传感器中心参考系下生成传感器读数与真值位姿的动画。我们也提供这些工具的 MATLAB 等价版本。

## 5. 传感器标定

### 5.1 雷达标定

我们为雷达传感器数据提供 4 类标定参数。第一类，是每块雷达板上 TX 与 RX 天线位置的映射，存于 `calib/cascade/antenna_cfg.txt` 与 `calib/single_chip/antenna_cfg.txt`。

第二类，是波形参数，包括起始频率、频率斜率、ADC 采样率以及其他信号处理必需参数，存于 `calib/cascade/waveform_cfg.txt` 与 `calib/single_chip/waveform_cfg.txt`。

第三类，是天线耦合标定。天线耦合发生在一个天线单元中的电流无意间在相邻单元上感应出电压时。天线耦合标定按下式补偿：

$$\mathbf{R}_{rca}^{\mathrm{calibrated}} = \mathbf{R}_{rca}^{\mathrm{raw}} - \mathbf{C}_{rca} \qquad (3)$$

其中 $\mathbf{R}_{rca}^{\mathrm{raw}}$ 是距离索引 $r$、chirp 索引 $c$、虚拟天线索引 $a$ 处的未标定距离 FFT 输出，$\mathbf{R}_{rca}^{\mathrm{calibrated}}$ 是对应的标定结果，$\mathbf{C}_{rca}$ 是标定值，即无目标存在时在 $r$、$c$、$a$ 处的距离 FFT 结果。

天线耦合标定文件存于 `calib/cascade/coupling_calib.txt` 与 `calib/single_chip/coupling_calib.txt`，并提供 Python 代码演示如何应用该标定。

第四类，是相位与频率标定。这些参数仅级联传感器需要，因为级联传感器用 4 片独立芯片控制天线阵列的不同部分，这 4 片芯片之间可能存在频率、相位与幅度的细微失配。相位与频率标定用于校正这一点。

在频率标定中，我们从一个维度为 $N_{rx} N_{tx}$ 的标定向量 $\mathbf{f}$ 出发，由此计算维度为 $N_{rx} N_{tx} \times N_{range}$ 的频率标定矩阵 $\mathbf{F}$：

$$\mathbf{F} = 2\pi \mathbf{f} \frac{f_s^{\mathrm{cal}} f_{\mathrm{slope}}}{f_s f_{\mathrm{slope}}^{\mathrm{cal}}} \times \mathbf{n} \qquad (4)$$

其中 $f_s$ 是 ADC 采样率，$f_s^{\mathrm{cal}}$ 是标定时使用的采样率，$f_{\mathrm{slope}}$ 是频率斜率，$f_{\mathrm{slope}}^{\mathrm{cal}}$ 是标定时使用的频率斜率，$\mathbf{n} = [0, N_{range})$。每个 chirp 的原始 ADC 采样 $\mathbf{A}_c$ 随后按下式标定：

$$\mathbf{A}_c^{\mathrm{fcal}} = \mathbf{A}_c \odot e^{-j\mathbf{F}} \qquad (5)$$

其中 $\odot$ 表示逐元素相乘。相位标定相对简单：我们从维度为 $N_{rx} \times N_{tx}$ 的矩阵 $\mathbf{P}$ 出发，把 $\mathbf{P}$ 作用于 $\mathbf{A}_{rc}^{\mathrm{fcal}}$，即距离索引 $r$、chirp 索引 $c$ 处每个天线对经频率标定后的 ADC 采样：

$$\mathbf{A}_{rc}^{\mathrm{pcal}} = \mathbf{A}_{rc}^{\mathrm{fcal}} \oslash \mathbf{P} \qquad (6)$$

其中 $\oslash$ 表示逐元素相除。

相位与频率标定向量可在 `calib/cascade/phase_frequency_calib.txt` 中找到，并提供 Python 代码演示如何应用该标定。

### 5.2 外参标定

传感器之间的外参变换相对于传感器支架的基坐标系给出。传感器支架的基坐标系在平移上与 IMU 重合，姿态对齐 ENU 坐标系（x 向右、y 向前、z 向上）。基坐标系与各传感器之间的变换存于 `calib/transforms/base_to_<sensor>.txt`。

这些文件各有两行：第一行给出平移 $(x, y, z)$，第二行给出以 $(x, y, z, w)$ 顺序表示的四元数旋转。所有传感器的外参变换均为手工测量。激光雷达与雷达传感器之间的变换按以下过程进一步细化：我们采集了一份传感器支架保持静止的数据集，其中两个障碍物在激光雷达点云以及单芯片与级联雷达的热力图中都清晰可见（原文此处 "and and" 为重复笔误）；然后手工调整激光雷达与单芯片传感器的外参变换，直到障碍物在激光雷达点云与单芯片热力图中的位置与它们在级联热力图中的位置重合。外参变换在各次运行之间变化不明显，因此我们只提供一组外参变换。

## 6. 总结与未来工作

本文提出了一个面向毫米波雷达机器人感知的数据集。我们提供覆盖室内、室外与地下环境等多样场景的数据，且包含 6DoF 运动。我们还以 3 种不同格式提供来自两个不同传感器的 4D 雷达测量。这些因素使该数据集在自主机器人任务（如里程计、建图与 SLAM，涵盖从灾难响应到地下勘探的多种角色）的研究中非常有用。目前研究界对基于雷达的 3D 里程计、建图与 SLAM 兴趣浓厚，但已发表的方法极少。一个面向这些任务的多样数据集将有助于推动该领域发展。若为激光点云添加语义标注，该数据集的用途还可扩展到目标分类与语义分割——这是另一个潜在的未来工作方向。

## 参考文献

（按本仓约定，参考文献条目保留原文不译，见英文底稿 `ColoRadar_arXiv_2103.04510.md` 同名章节。）

Barnes D, Gadd M, Murcutt P, Newman P and Posner I (2020) The oxford radar robotcar dataset: A radar extension to the oxford robotcar dataset. In: *Proceedings of the IEEE International Conference on Robotics and Automation (ICRA)*. Paris. URL https://arxiv.org/abs/1909.01300.

Burri M, Nikolic J, Gohl P, Schneider T, Rehder J, Omari S, Achtelik MW and Siegwart R (2016) The euroc micro aerial vehicle datasets. *The International Journal of Robotics Research* DOI:10.1177/0278364915620033. URL http://ijr.sagepub.com/content/early/2016/01/21/0278364915620033.abstract.

Caesar H, Bankiti V, Lang AH, Vora S, Liong VE, Xu Q, Krishnan A, Pan Y, Baldan G and Beijbom O (2020) nuscenes: A multimodal dataset for autonomous driving.

Cen SH and Newman P (2018) Precise Ego-Motion Estimation with Millimeter-Wave Radar Under Diverse and Challenging Conditions. In: *2018 IEEE International Conference on Robotics and Automation (ICRA)*. Brisbane, QLD: IEEE. ISBN 978-1-5386-3081-5.

Cen SH and Newman P (2019) Radar-only ego-motion estimation in difficult settings via graph matching. arXiv:1904.11476 [cs] URL http://arxiv.org/abs/1904.11476.

Delmerico J, Cieslewski T, Rebecq H, Faessler M and Scaramuzza D (2019) Are we ready for autonomous drone racing? the UZH-FPV drone racing dataset. In: *IEEE Int. Conf. Robot. Autom. (ICRA)*.

Hess W, Kohler D, Rapp H and Andor D (2016) Real-time loop closure in 2d lidar slam. In: *2016 IEEE International Conference on Robotics and Automation (ICRA)*. pp. 1271–1278.

Iovescu C and Rao S (2020) Fundamentals of millimeter wave sensors. Technical report, Texas Instruments, Dallas, Texas.

Kramer A, Stahoviak C, Santamaria-Navarro A, Aghamohammadi A and Heckman C (2020) Radar-inertial ego-velocity estimation for visually degraded environments. In: *2020 IEEE International Conference on Robotics and Automation (ICRA)*.

Lakshay N, Iannucci PA and Humphreys TE (2020) All-Weather sub-50-cm Radar-Inertial Positioning. Technical report.

Leung K, Lühr D, Houshiar H, Inostroza F, Borrmann D, Adams M, Nüchter A and del Solar JR (2017) Chilean underground mine dataset. *The International Journal of Robotics Research* 36(1): 16–23. DOI:10.1177/0278364916679497. URL https://doi.org/10.1177/0278364916679497.

Leutenegger S, Furgale P, Rabaud V, Chli M, Konolige K and Siegwart R (2013) Keyframe-based visual-inertial slam using nonlinear optimization.

Leutenegger S, Lynen S, Bosse M, Siegwart R and Furgale P (2015) Keyframe-based visual-inertial odometry using nonlinear optimization. *The International Journal of Robotics Research* 34(3): 314–334.

Lu CX, Rosa S, Zhao P, Wang B, Chen C, Stankovic JA, Trigoni N and Markham A (2020) See Through Smoke: Robust Indoor Mapping with Low-cost mmWave Radar : 14 DOI:10.1145/3386901.3388945. URL https://doi.org/10.1145/3386901.3388945.

Rapp M, Barjenbruch M, Hahn M, Dickmann J and Dietmayer K (2017) Probabilistic ego-motion estimation using multiple automotive radar sensors. *Robotics and Autonomous Systems* 89: 136–146. DOI:10.1016/j.robot.2016.11.009.

Scharf L and Demeure C (1991) *Statistical Signal Processing: Detection, Estimation, and Time Series Analysis*. Addison-Wesley series in electrical and computer engineering. Addison-Wesley Publishing Company. ISBN 9780201190380. URL https://books.google.com/books?id=y_dSAAAMAAJ.

Schuster F, Keller CG, Rapp M, Haueis M and Curio C (2016a) Landmark based radar SLAM using graph optimization. In: *2016 IEEE 19th International Conference on Intelligent Transportation Systems (ITSC)*. pp. 2559–2564.

Schuster F, Wörner M, Keller CG, Haueis M and Curio C (2016b) Robust localization based on radar signal clustering. pp. 839–844.

Stanford Artificial Intelligence Laboratory et al (2018) Robotic operating system. URL https://www.ros.org.

Stefan Saftescu S, Gadd M, de Martini D, Barnes D and Newman P (2020) Kidnapped radar: Topological radar localisation using rotationally-invariant metric learning. arXiv : 4358–4364.

Xiaoxuan Lu C, Risqi Saputra MU, Zhao P, Almalioglu Y, B de Gusmao PP, Chen C, Sun K, Trigoni N and Markham A (2020) milliEgo: Single-chip mmWave Radar Aided Egomotion Estimation via Deep Sensor Fusion mmWave radar IMU 6-DoF Pose Target Use Cases DOI:10.1145/3384419.3430776.
