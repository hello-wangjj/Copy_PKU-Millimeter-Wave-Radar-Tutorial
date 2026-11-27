"""用真实数据集反推雷达波形参数，交叉核对论文 Table 1 的数值。

输入：calib/*/waveform_cfg.txt、calib/*/antenna_cfg.txt、单个序列的 bin 文件尺寸
输出：控制台打印推导链（每步给公式与数值），便于事后复核
"""

from pathlib import Path

C_LIGHT = 299_792_458.0
ROOT = Path(r"d:\UGit\MOT\sub\PKU-Millimeter-Wave-Radar-Tutorial\color-radar")
CAL = ROOT / "calib"
SEQ = ROOT / "12_21_2020_ec_hallways_run0"


def read_cfg(path: Path) -> dict[str, float]:
    """读取 key value 形式的标定配置。"""
    out: dict[str, float] = {}
    for line in path.read_text(encoding="utf-8", errors="replace").splitlines():
        parts = line.split()
        if len(parts) == 2:
            try:
                out[parts[0]] = float(parts[1])
            except ValueError:
                pass
    return out


def report(tag: str, cfg: dict[str, float]) -> None:
    n_s = cfg["num_adc_samples_per_chirp"]
    n_c = cfg["num_chirps_per_frame"]
    n_rx, n_tx = cfg["num_rx"], cfg["num_tx"]
    fs = cfg["adc_sample_frequency"]
    f0 = cfg["start_frequency"]
    slope = cfg["frequency_slope"]
    t_idle, t_ramp = cfg["idle_time"], cfg["ramp_end_time"]
    lam = C_LIGHT / f0

    t_s = 1.0 / fs
    t_chirp = t_idle + t_ramp
    # TDM：同一 TX 的相邻 chirp 间隔 = n_tx * t_chirp
    t_slow = n_tx * t_chirp

    t_meas = n_s * t_s                 # 单个 chirp 有效采样时长
    bw = slope * t_meas
    dr = C_LIGHT / (2 * bw)
    r_max_nyquist = C_LIGHT * (fs / 2) / (2 * slope)   # 受 IF 采样率限制
    r_max_bins = n_s * dr                              # 受采样点数限制（复采样）

    dv = lam / (2 * n_c * t_slow)
    v_max = n_c / 2 * dv

    az_res = 2.0 / 8 * 57.2958 if n_tx * n_rx <= 16 else 2.0 / 32 * 57.2958
    el_res = 2.0 / 2 * 57.2958 if n_tx * n_rx <= 16 else 2.0 / 8 * 57.2958

    print(f"\n===== {tag} =====")
    print(f"  N_s={n_s:.0f}  N_c={n_c:.0f}  N_rx={n_rx:.0f}  N_tx={n_tx:.0f}  fs={fs/1e6:.3f} MHz")
    print(f"  f0={f0/1e9:.3f} GHz  lambda={lam*1e3:.4f} mm  slope={slope/1e12:.4f} MHz/us")
    print(f"  T_chirp = idle+ramp = {t_chirp*1e6:.1f} us")
    print(f"  T_slow(TDM) = N_tx*T_chirp = {t_slow*1e6:.1f} us")
    print(f"  T_meas = N_s/fs = {t_meas*1e6:.1f} us  ->  B = {bw/1e9:.4f} GHz")
    print(f"  dR = c/(2B) = {dr*1e3:.4f} mm        ({dr:.4f} m)")
    print(f"  R_max(IF Nyquist) = c*fs/(4S) = {r_max_nyquist:.3f} m")
    print(f"  R_max(N_s* dR)    = {r_max_bins:.3f} m")
    print(f"  dv = lambda/(2*N_c*T_slow) = {dv:.4f} m/s")
    print(f"  v_max = N_c/2*dv = {v_max:.4f} m/s")
    print(f"  (粗算) 方位/俯仰分辨率 {az_res:.2f} deg / {el_res:.2f} deg")


def main() -> None:
    sc = read_cfg(CAL / "single_chip" / "waveform_cfg.txt")
    ca = read_cfg(CAL / "cascade" / "waveform_cfg.txt")
    report("single chip (AWR1843)", sc)
    report("cascade (MMWCAS-RF-EVM)", ca)

    print("\n===== 文件尺寸反推 =====")
    for rel, formula in [
        ("single_chip/adc_samples/data/frame_500.bin", "int16 x2(IQ) x N_s x N_c x N_rx x N_tx"),
        ("single_chip/heatmaps/data/heatmap_500.bin", "float32 x N_el x N_az x N_r x2"),
        ("single_chip/pointclouds/data/radar_pointcloud_500.bin", "float32 x5 x n_points"),
        ("cascade/adc_samples/data/frame_500.bin", "int16 x2(IQ) x N_s x N_c x N_rx x N_tx"),
    ]:
        p = SEQ / rel
        if not p.exists():
            print(f"  {rel}: MISSING")
            continue
        size = p.stat().st_size
        print(f"  {rel}: {size:,} bytes  ({formula})")

    sc_sz = SEQ / "single_chip/adc_samples/data/frame_500.bin"
    if sc_sz.exists():
        n = sc_sz.stat().st_size / 2 / 2  # int16, IQ
        print(f"\n  single_chip 每帧复样本数 = {n:,.0f}")
        print(f"    若 N_s=128, N_rx=4, N_tx=3 -> N_c = {n / (128*4*3):.2f}")
        print(f"    若 N_s=128, N_rx=4, 12 虚拟通道 -> N_c = {n / (128*4*3):.2f}")

    hm = SEQ / "single_chip/heatmaps/data/heatmap_500.bin"
    if hm.exists():
        n = hm.stat().st_size / 4
        print(f"\n  heatmap float 数 = {n:,.0f}; /2 = {n/2:,.0f} 个 (r,a,e) bin")
        print(f"    16*64*64 = {16*64*64}")

    hcfg = read_cfg(CAL / "single_chip" / "heatmap_cfg.txt")
    if "range_bin_width" in hcfg:
        print(f"\n  heatmap range_bin_width = {hcfg['range_bin_width']:.6f} m")
        print(f"  heatmap 覆盖距离 = 64 * {hcfg['range_bin_width']:.6f} = {64*hcfg['range_bin_width']:.4f} m")

    print("\n===== 序列目录结构 =====")
    for sub in sorted(p for p in SEQ.rglob("*") if p.is_dir()):
        rel = sub.relative_to(SEQ)
        n = len(list(sub.glob("*")))
        print(f"  {rel}: {n} entries")


if __name__ == "__main__":
    main()
