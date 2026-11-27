"""ColoRadar 数据处理与自监督 BEV 学习 —— PaddlePaddle 实现。

环境：Python 3.12.10 / PaddlePaddle 3.4.0 / Windows 11

本文件做三件事，对应论文的两个接口契约与一条"使能"主张：
  A. 按论文式 (1) 解码 ADC 帧，按式 (2) 解码热力图（格式契约核验）；
  B. 用 Paddle 实现论文 4.1 节的三次 FFT 流水线，并复算已知距离-多普勒峰；
  C. 在热力图上训练一个轻量 3D CNN，用同一帧的激光点云做自监督 BEV 占用目标，
     演示"用户可以在原始数据上实现自己的信号处理/检测"这一主张的可操作性。

运行：
  D:/UGit/MOT/.venv/Scripts/python.exe paddle_colo_radar.py                # 默认 CPU
  D:/UGit/MOT/.venv/Scripts/python.exe paddle_colo_radar.py --device gpu    # GPU（自动规避退出崩溃）
"""

from __future__ import annotations

import argparse
import ctypes
import sys
from pathlib import Path
from typing import Dict, Tuple

import numpy as np


def preload_cufft_if_gpu() -> None:
    """`--device gpu` 时，在 `import paddle` 之前抢先映射 cuFFT。

    为什么必须抢在 import 之前：本机 paddle 用自家 C++ 路径加载 cufft64_11.dll 后，
    进程退出期（DLL_PROCESS_DETACH 静态析构）会在 ntdll.dll 堆路径上 0xC0000005。
    实测（2026-11-27，逐臂各 6 次独立进程）：正常加载 6/6 崩；同一份 DLL 改为提前
    映射则 0/6。与 cuFFT 版本无关（11.4.0.6 / 11.4.1.4 都能复现），与 Python finalize
    无关（os._exit(0) 也挡不住），也**不是**资源没释放——cudaDeviceReset() 与
    cuDevicePrimaryCtxReset() 都成功返回却仍然 6/6 崩。完整的归因表见
    分析报告 `ColoRadar_arXiv_2103.04510_分析_20261127.md` 第 6.3 节。
    """
    if "--device" not in sys.argv:
        return
    i = sys.argv.index("--device")
    if i + 1 >= len(sys.argv) or sys.argv[i + 1].lower() != "gpu":
        return

    for base in sys.path:
        cand = Path(base) / "nvidia" / "cufft" / "bin" / "cufft64_11.dll"
        if cand.exists():
            ctypes.CDLL(str(cand))          # 只要求"提前映射"，无需保留句柄
            print(f"[cuFFT] 已提前映射 {cand}")
            return
    print("[cuFFT] 未找到 nvidia/cufft/bin/cufft64_11.dll，跳过预加载（退出码可能为 -1073741819）")


preload_cufft_if_gpu()

import paddle  # noqa: E402  —— 必须在 preload_cufft_if_gpu() 之后
import paddle.nn as nn  # noqa: E402

# ── 数据集常量（全部来自 color-radar/calib/*.txt，勿在此硬编码新数值） ──
SEQ = Path(r"d:\UGit\MOT\sub\PKU-Millimeter-Wave-Radar-Tutorial\color-radar\12_21_2020_ec_hallways_run0")
C_LIGHT = 299_792_458.0
N_S, N_C, N_RX, N_TX = 128, 128, 4, 3        # 采样 / chirp / 接收 / 发射
N_E, N_A, N_R = 16, 64, 64                   # 俯仰 / 方位 / 距离 bin
FS, F0, SLOPE = 10.666e6, 77e9, 1e14
T_CHIRP = 110e-6 + 20e-6                     # idle + ramp_end
DR = 0.124905712903                          # range_bin_width
LAM = C_LIGHT / F0
DV = LAM / (2 * N_C * N_TX * T_CHIRP)        # 同一 TX 的慢时间间隔 = N_tx*T_chirp
AZ_BINS = np.linspace(-1.33186280727, 1.33186280727, N_A)      # 弧度，来自 heatmap_cfg.txt
EL_BINS = np.linspace(-1.18189096451, 1.18189096451, N_E)

LIDAR_POINTS = 65_536


# ══════════════════════════════════════════════════════════════
# A. 格式契约：式 (1) / 式 (2) 的解码
# ══════════════════════════════════════════════════════════════

def load_adc_frame(path: Path) -> paddle.Tensor:
    """读取一帧 ADC，返回复数张量，形状 (N_tx, N_rx, N_chirp, N_sample)。

    式 (1) 为 i = 2(s + N_s(c + N_c(r + t*N_r)))，即最内层是 I/Q，向外依次是
    采样 s、chirp c、接收 r、发射 t。因此把小端 int16 序列按
    (N_tx, N_rx, N_c, N_s, 2) 重排即逐元素等价于该式，无需显式循环。
    """
    raw = np.fromfile(path, dtype="<i2")
    expect = 2 * N_TX * N_RX * N_C * N_S
    if raw.size != expect:
        raise ValueError(f"{path.name}: {raw.size} int16 != {expect}（式 (1) 维度不匹配）")
    cube = paddle.to_tensor(raw.reshape(N_TX, N_RX, N_C, N_S, 2).astype("float32"))
    iq = cube[..., 0] + 1j * cube[..., 1]
    return iq.astype("complex64")


def load_heatmap(path: Path) -> Tuple[paddle.Tensor, paddle.Tensor]:
    """读取一张热力图，返回 (强度, 径向速度)，形状均为 (N_e, N_a, N_r)。

    式 (2) 为 i = 2(r + N_r(a + e*N_a))，即最内层是 (强度, 径向速度) 两个 float，
    向外依次是距离 r、方位 a、俯仰 e。按 (N_e, N_a, N_r, 2) 重排等价。
    """
    raw = np.fromfile(path, dtype="<f4")
    expect = N_E * N_A * N_R * 2
    if raw.size != expect:
        raise ValueError(f"{path.name}: {raw.size} float32 != {expect}（式 (2) 维度不匹配）")
    hm = paddle.to_tensor(raw.reshape(N_E, N_A, N_R, 2))
    return hm[..., 0], hm[..., 1]


# ══════════════════════════════════════════════════════════════
# B. 论文 4.1 节的三次 FFT（距离 → 多普勒 → 方位）
# ══════════════════════════════════════════════════════════════

class RangeDopplerAngleFFT(nn.Layer):
    """MIMO FMCW 三次 FFT 流水线，全部用 Paddle 算子实现。

    输入：adc (N_tx, N_rx, N_c, N_s) 复数张量
    输出：rd_power (N_c, N_s) 与 aoa_power (N_e, N_a, N_r)
    """

    def __init__(self, n_e: int = N_E, n_a: int = N_A, n_r: int = N_R) -> None:
        super().__init__()
        self.n_e, self.n_a, self.n_r = n_e, n_a, n_r
        self.register_buffer("win_r", paddle.to_tensor(np.hanning(N_S).astype("float32")))
        self.register_buffer("win_d", paddle.to_tensor(np.hanning(N_C).astype("float32")))

    def range_doppler(self, adc: paddle.Tensor) -> paddle.Tensor:
        """快时间 FFT 得距离、慢时间 FFT 得多普勒；返回 (N_tx*N_rx, N_c, N_s)。"""
        # adc: (t, r, c, s) -> (t*r, c, s)
        x = adc.reshape([N_TX * N_RX, N_C, N_S])
        rng = paddle.fft.fft(x * self.win_r, axis=-1)                 # 距离维
        rd = paddle.fft.fftshift(paddle.fft.fft(rng * self.win_d, axis=-2), axes=-2)
        return rd

    def forward(self, adc: paddle.Tensor) -> Dict[str, paddle.Tensor]:
        rd = self.range_doppler(adc)                                   # (V, c, s)
        rd_power = paddle.abs(rd).sum(axis=0)                          # 非相干累积虚拟通道

        # 方位/俯仰：在距离峰处取各虚拟通道的复值，补零到 (n_e, n_a) 后做 2D FFT
        peak_r = paddle.argmax(rd_power.sum(axis=0))                   # 全多普勒累积后的峰距离 bin
        snap = rd[:, :, peak_r]                                        # (V, c)
        snap = snap.sum(axis=1)                                        # (V,) 复数快拍
        virt = paddle.zeros([self.n_e * self.n_a], dtype=snap.dtype)
        n = min(N_TX * N_RX, self.n_e * self.n_a)
        virt[:n] = snap[:n]
        grid = virt.reshape([self.n_e, self.n_a])
        aoa = paddle.fft.fftshift(paddle.fft.fft2(grid))
        aoa_power = paddle.abs(aoa)
        return {"rd_power": rd_power, "aoa_power": aoa_power,
                "peak_range_bin": peak_r.astype("int64")}


# ══════════════════════════════════════════════════════════════
# C. 轻量 3D CNN：热力图 -> BEV 占用（激光点云自监督）
# ══════════════════════════════════════════════════════════════

class RadarBEVNet(nn.Layer):
    """把 (2, N_e, N_a, N_r) 的雷达强度/速度张量压缩成俯视占用栅格。

    结构：3D 卷积下采样 -> 沿俯仰维取 max -> BEV logits (H, W)
    """

    def __init__(self, bev_h: int = 64, bev_w: int = 64) -> None:
        super().__init__()
        self.bev_h, self.bev_w = bev_h, bev_w
        self.block = nn.Sequential(
            nn.Conv3D(2, 16, kernel_size=3, padding=1), nn.BatchNorm3D(16), nn.ReLU(),
            nn.Conv3D(16, 32, kernel_size=3, padding=1, stride=2), nn.BatchNorm3D(32), nn.ReLU(),
            nn.Conv3D(32, 32, kernel_size=3, padding=1), nn.BatchNorm3D(32), nn.ReLU(),
        )
        self.head = nn.Conv2D(32, 1, kernel_size=1)

    def forward(self, x: paddle.Tensor) -> paddle.Tensor:
        """x: (B, 2, N_e, N_a, N_r) -> logits (B, 1, bev_h, bev_w)"""
        f = self.block(x)
        f = f.max(axis=2)                       # 俯仰维折叠
        f = paddle.nn.functional.interpolate(
            f, size=[self.bev_h, self.bev_w], mode="bilinear", align_corners=False)
        return self.head(f)


def lidar_bev_target(path: Path, bev_h: int = 64, bev_w: int = 64,
                     r_max: float = 8.0) -> paddle.Tensor:
    """把一帧激光点云投影成 BEV 占用栅格（作为自监督目标）。

    激光点在传感器局部系下；只保留前方 x∈[0, r_max)、|y|<r_max 的点，
    按 x 分 bev_w 格、y 分 bev_h 格做占用计数并二值化。
    """
    pts = np.fromfile(path, dtype="<f4").reshape(-1, 4)
    x, y = pts[:, 0], pts[:, 1]
    keep = (x >= 0) & (x < r_max) & (np.abs(y) < r_max)
    x, y = x[keep], y[keep]
    xi = np.clip((x / r_max * bev_w).astype(int), 0, bev_w - 1)
    yi = np.clip(((y + r_max) / (2 * r_max) * bev_h).astype(int), 0, bev_h - 1)
    occ = np.zeros((bev_h, bev_w), dtype="float32")
    np.add.at(occ, (yi, xi), 1.0)
    return paddle.to_tensor((occ > 0).astype("float32")[None, None])


def heatmap_tensor(path: Path) -> paddle.Tensor:
    """热力图 -> (1, 2, N_e, N_a, N_r)，强度做 log 压缩，速度按 ±2 m/s 归一化。"""
    inten, rr = load_heatmap(path)
    inten = paddle.log1p(paddle.clip(inten, min=0.0))
    inten = inten / (paddle.max(inten) + 1e-6)
    rr = paddle.clip(rr / 2.0, min=-1.0, max=1.0)
    return paddle.stack([inten, rr]).unsqueeze(0)


# ══════════════════════════════════════════════════════════════
# 主程序：契约核验 + 少量步数自监督训练
# ══════════════════════════════════════════════════════════════

def verify_contract(frame: int = 500) -> None:
    """核验式 (1)(2) 的解码结果，并复算论文 4.1 节 FFT 峰。"""
    adc = load_adc_frame(SEQ / f"single_chip/adc_samples/data/frame_{frame}.bin")
    print(f"[契约] ADC 张量 shape = {tuple(adc.shape)}  dtype = {adc.dtype}")

    pipe = RangeDopplerAngleFFT()
    out = pipe(adc)
    rd = out["rd_power"].numpy()
    d_bin, r_bin = np.unravel_index(np.argmax(rd), rd.shape)
    rng = r_bin * DR
    dop = (d_bin - N_C // 2) * DV
    print(f"[FFT ] 最强峰: 距离 bin={r_bin} -> {rng:.2f} m, 多普勒 bin={d_bin} -> {dop:+.3f} m/s")
    print(f"[基线] 本仓 AGENTS.md 记录: 9.75 m / +1.24 m/s")

    inten, _ = load_heatmap(SEQ / f"single_chip/heatmaps/data/heatmap_{frame}.bin")
    print(f"[契约] 热力图 shape = {tuple(inten.shape)}（= N_e x N_a x N_r，与式 (2) 一致）")


def train_bev(steps: int = 30, frame0: int = 500) -> None:
    """在若干帧上用激光 BEV 目标训练 RadarBEVNet，观察 loss 是否下降。"""
    frames = [f for f in range(frame0, frame0 + steps)
              if (SEQ / f"single_chip/heatmaps/data/heatmap_{f}.bin").exists()
              and (SEQ / f"lidar/pointclouds/lidar_pointcloud_{f}.bin").exists()]
    print(f"\n[训练] 可用帧 {len(frames)} 帧，开始 {steps} 步自监督训练")

    net = RadarBEVNet()
    optim = paddle.optimizer.Adam(learning_rate=1e-3, parameters=net.parameters())
    bce = nn.BCEWithLogitsLoss()

    losses = []
    net.train()
    for i, f in enumerate(frames):
        x = heatmap_tensor(SEQ / f"single_chip/heatmaps/data/heatmap_{f}.bin")
        y = lidar_bev_target(SEQ / f"lidar/pointclouds/lidar_pointcloud_{f}.bin")
        logits = net(x)
        loss = bce(logits, y)
        loss.backward()
        optim.step()
        optim.clear_grad()
        losses.append(float(loss))
        if i % 5 == 0 or i == len(frames) - 1:
            print(f"  step {i:3d} frame {f:4d} loss = {float(loss):.4f} "
                  f"(正样本占比 {float(y.mean())*100:.2f}%)")

    print(f"[训练] 首步 loss={losses[0]:.4f}  末步 loss={losses[-1]:.4f}  "
          f"({'下降' if losses[-1] < losses[0] else '未下降'})")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--steps", type=int, default=30)
    ap.add_argument("--skip-train", action="store_true")
    ap.add_argument("--device", choices=["cpu", "gpu"], default="cpu",
                    help="gpu 时会先在 import 前预加载 cuFFT 规避退出崩溃（见 preload_cufft_if_gpu）")
    args = ap.parse_args()

    paddle.seed(0)
    paddle.set_device(args.device)
    print(f"[设备] {paddle.get_device()}")
    verify_contract()
    if not args.skip_train:
        train_bev(args.steps)


if __name__ == "__main__":
    main()
