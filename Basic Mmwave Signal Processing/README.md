### 本文件夹进一步详细介绍了如何对Raw ADC Data进行处理，及其详细原理

#### FMCW_simulation.m
论文Direction of Arrival estimation with Virtual Antenna Array using FMCW Radar Simulated Data.pdf的对应代码

#### 毫米波雷达感知_tutorial_张粟桐.pdf
比较系统地对毫米波雷达感知的介绍，包括了基本原理，但具体的代码细节建议参考demo.m和FMCW_simulation.m

#### 毫米波雷达传感器基础知识_TI.pdf
是TI出的毫米波雷达测距、测速、测角原理的介绍

#### generateRawADC.m / adc_data.bin
没有 IWR1843+DCA1000 实测数据时，运行 `generateRawADC` 会仿真生成与 DCA1000 解析格式一致的 `adc_data.bin`（1 帧：256 采样 × 128 chirp × 12 虚拟通道，int16 四路交织），demo.m 直接读它即可。目标场景（距离/速度/方位角/幅度）在脚本头部的 `targets` 里改。

#### convertColoradarADC.m —— 真实数据集转换（ColoRadar）
想跑真实回波，用 CU Boulder 的 ColoRadar（Apache-2.0，AWR1843BOOST + DCA1000 原始 ADC）：https://arpg.colorado.edu/coloradar/

1. 浏览器打开上面的 SharePoint 链接，下载两样东西：`calib` 文件夹、任意一条序列的 zip（4 GB 那个 zip 里只有 `single_chip/adc_samples/data/frame_*.bin` 是这套流程要用的，可以只解压这部分）。
2. 目录摆成（本仓库里已按此摆放：`sub/PKU-Millimeter-Wave-Radar-Tutorial/color-radar/`）：
```
color-radar/
├── calib/single_chip/waveform_cfg.txt
└── 12_21_2020_ec_hallways_run0/single_chip/adc_samples/data/frame_0.bin ... frame_1046.bin
```
3. 在 MATLAB 里执行（本文件夹为当前目录）：
```matlab
convertColoradarADC('...\color-radar\12_21_2020_ec_hallways_run0', '...\color-radar\calib', 'frame_500.bin')
```
   第三参数可以是文件名，也可以是排序后的序号。它会读 `calib` 里的波形配置，把该帧重排成 demo 的通道布局，输出 `adc_data_real.bin` 和 `coloradar_params.mat`。
4. 把 demo.m 顶部的 `profile` 改成 `'coloradar'`，再跑 `demo`。

单芯片雷达实测配置（由 calib 推导，不是猜的）：128 采样 × 128 chirp/发射通道、3TX×4RX、Fs = 10.666 MHz、斜率 100 MHz/µs、chirp 时隙 130 µs（idle 110 + ramp 20）。因为 3 个发射通道 TDM 交织，同一发射通道相邻 chirp 间隔是 3 个时隙 = 390 µs，所以：

| 指标 | 数值 |
|---|---|
| 距离分辨率 / 最大距离 | 0.125 m / 16 m |
| 速度分辨率 / 最大速度 | 0.039 m/s / ±2.48 m/s |

和 ColoRadar 论文表里的 0.125 m、0.04 m/s、±2.56 m/s 对得上。走廊那条序列建议用 `frame_500.bin`：行人在 9.75 m、径向 +1.24 m/s，是全场最强峰，比静止杂波还亮。

如果一些细节还是不明白，建议大家可以在CSDN、TI论坛、github等相关论坛搜索，这个文件夹的目的是掌握基本的雷达数字信号处理的大致流程
