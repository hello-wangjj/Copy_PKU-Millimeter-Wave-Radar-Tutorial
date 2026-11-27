"""对照论文正文与交付数据做数值审计。

审计项：
  A1  热力图字节数是否等于 N_e*N_a*N_r*2 个 float32（验证论文式 (2) 的维度）
  A2  热力图 64 个距离 bin 的强度剖面，判断是否存在截断/墙反射
  A3  点云点数与 (x,y,z,intensity,range_rate) 的取值范围（验证论文"每帧 <300 点"）
  A4  ADC 帧字节数是否等于 2*N_tx*N_rx*N_c*N_s（验证论文式 (1) 的维度）
  A5  用 numpy 复算 frame_500 的距离-多普勒峰，核对已知基线 9.75 m / +1.24 m/s
输出：控制台打印，全部数字可用于报告与底稿复核
"""

from pathlib import Path

import numpy as np

SEQ = Path(r"d:\UGit\MOT\sub\PKU-Millimeter-Wave-Radar-Tutorial\color-radar\12_21_2020_ec_hallways_run0")
CAL = Path(r"d:\UGit\MOT\sub\PKU-Millimeter-Wave-Radar-Tutorial\color-radar\calib")

C_LIGHT = 299_792_458.0
N_S, N_C, N_RX, N_TX = 128, 128, 4, 3
FS, F0, SLOPE = 10.666e6, 77e9, 1e14
T_CHIRP = 110e-6 + 20e-6
T_SLOW = N_TX * T_CHIRP

NE, NA, NR = 16, 64, 64
DR = 0.124905712903
LAM = C_LIGHT / F0
DV = LAM / (2 * N_C * T_SLOW)


def audit_heatmap() -> None:
    p = SEQ / "single_chip/heatmaps/data/heatmap_500.bin"
    raw = np.fromfile(p, dtype="<f4")
    print(f"\n[A1] heatmap_500.bin: {p.stat().st_size:,} bytes -> {raw.size:,} float32")
    print(f"     N_e*N_a*N_r*2 = {NE*NA*NR*2:,}  ->  {'一致' if raw.size == NE*NA*NR*2 else '不一致'}")

    # 论文式 (2): i = 2(r + N_r(a + e*N_a))，r 变化最快
    hm = raw.reshape(NE, NA, NR, 2)          # [e, a, r, (intensity, range_rate)]
    inten, rr = hm[..., 0], hm[..., 1]
    print(f"     intensity: min={inten.min():.3f} max={inten.max():.3f} mean={inten.mean():.3f}")
    print(f"     range_rate: min={rr.min():.3f} max={rr.max():.3f} m/s")

    print("\n[A2] 每个距离 bin 的最大强度（64 bin，bin 宽 %.4f m）:" % DR)
    prof = inten.max(axis=(0, 1))
    for start in range(0, NR, 8):
        seg = " ".join(f"{v:7.2f}" for v in prof[start:start + 8])
        print(f"     r={start:02d}-{start+7:02d} ({start*DR:5.2f}-{(start+7)*DR:5.2f} m): {seg}")
    print(f"     最大强度出现在 r={int(prof.argmax())} ({prof.argmax()*DR:.2f} m)")

    i = np.unravel_index(np.argmax(inten), inten.shape)
    az = -1.33186280727 + i[1] * (2 * 1.33186280727 / 63)
    print(f"     全局最强 bin: e={i[0]} a={i[1]} r={i[2]} -> "
          f"距离 {i[2]*DR:.2f} m, 方位索引 {i[1]}(≈{np.degrees(az):.1f}°), 强度 {inten[i]:.2f}, "
          f"径向速度 {rr[i]:+.3f} m/s")


def audit_pointcloud() -> None:
    p = SEQ / "single_chip/pointclouds/data/radar_pointcloud_500.bin"
    raw = np.fromfile(p, dtype="<f4")
    n = raw.size // 5
    pts = raw.reshape(n, 5)
    print(f"\n[A3] radar_pointcloud_500.bin: {p.stat().st_size:,} bytes -> {n} 点")
    print(f"     x range [{pts[:,0].min():.2f}, {pts[:,0].max():.2f}] m")
    print(f"     y range [{pts[:,1].min():.2f}, {pts[:,1].max():.2f}] m")
    print(f"     z range [{pts[:,2].min():.2f}, {pts[:,2].max():.2f}] m")
    print(f"     intensity [{pts[:,3].min():.1f}, {pts[:,3].max():.1f}]")
    print(f"     range_rate [{pts[:,4].min():+.2f}, {pts[:,4].max():+.2f}] m/s")
    far = pts[np.argsort(-np.linalg.norm(pts[:, :3], axis=1))[:3]]
    print("     最远 3 点 (x,y,z,inten,rr):")
    for row in far:
        print(f"       {row[0]:+7.2f} {row[1]:+7.2f} {row[2]:+7.2f}  {row[3]:7.1f}  {row[4]:+.3f}")


def audit_adc_peak(sensor: str = "single_chip") -> None:
    p = SEQ / f"{sensor}/adc_samples/data/frame_500.bin"
    raw = np.fromfile(p, dtype="<i2")
    expect = 2 * N_TX * N_RX * N_C * N_S if sensor == "single_chip" else None
    print(f"\n[A4] {sensor}/frame_500.bin: {p.stat().st_size:,} bytes -> {raw.size:,} int16")
    if expect:
        print(f"     2*N_tx*N_rx*N_c*N_s = {expect:,}  ->  {'一致' if raw.size == expect else '不一致'}")
    if sensor != "single_chip":
        return

    # 论文式 (1): i = 2(s + N_s(c + N_c(r + t*N_r)))
    cube = raw.reshape(N_TX, N_RX, N_C, N_S, 2)      # [t, r, c, s, (I,Q)]
    sig = cube[..., 0].astype(np.float64) + 1j * cube[..., 1].astype(np.float64)
    print(f"     数据立方体 shape (t, r, c, s) = {sig.shape}")

    # 距离 FFT（快时间）+ 多普勒 FFT（慢时间），并对 12 个虚拟通道非相干累积
    win_r = np.hanning(N_S)
    win_d = np.hanning(N_C)
    rd = np.fft.fftshift(np.fft.fft(np.fft.fft(sig * win_r, axis=-1) * win_d, axis=-2), axes=-2)
    power = np.abs(rd).sum(axis=(0, 1))              # 累加 TX/RX -> [c(doppler), s(range)]
    idx = np.unravel_index(np.argmax(power), power.shape)
    d_bin, r_bin = idx
    rng = r_bin * DR
    dop = (d_bin - N_C // 2) * DV
    print(f"\n[A5] frame_500 最强峰: 距离 bin={r_bin} -> {rng:.2f} m, "
          f"多普勒 bin={d_bin} -> {dop:+.3f} m/s")
    print(f"     已知基线（本仓 AGENTS.md）: 9.75 m / +1.24 m/s")


if __name__ == "__main__":
    audit_heatmap()
    audit_pointcloud()
    audit_adc_peak("single_chip")
