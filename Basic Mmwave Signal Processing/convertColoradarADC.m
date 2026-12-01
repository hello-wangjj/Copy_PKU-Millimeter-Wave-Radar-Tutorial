%% 把 ColoRadar(AWR1843 单芯片 + DCA1000) 的原始 ADC 帧转成 demo.m 能直接读的 .bin
%
% 数据来源：https://arpg.colorado.edu/coloradar/ （Apache-2.0）
% 单芯片雷达：77 GHz，3 TX × 4 RX，每帧 128 采样 × 128 chirp/发射通道，
%             原始 ADC 存成 int16，布局为 [tx, rx, chirp, sample, I/Q]
%             （见 arpg/coloradar-library 与 azinke/coloradar 的读取代码）
%
% 用法：
%   convertColoradarADC(runDir, calibDir)                  % 取编号最小的那帧
%   convertColoradarADC(runDir, calibDir, frameIdx)        % 取排序后第 frameIdx 帧
%   convertColoradarADC(runDir, calibDir, 'frame_500.bin') % 直接指定文件名
%
%   runDir   : 解压后的某条序列目录，例如 ...\12_21_2020_ec_hallways_run0
%              其内应有 single_chip\adc_samples\data\frame_*.bin
%   calibDir : 数据集根目录下的 calib 目录，例如 ...\calib
%              其内应有 single_chip\waveform_cfg.txt
%
% 输出（都放在本文件所在目录）：
%   adc_data_real.bin     —— 按本教程 demo 的 12 通道布局重排后的原始数据
%   coloradar_params.mat  —— 由 calib 推导出的雷达参数，供 generateParameter('coloradar') 读取

function convertColoradarADC(runDir, calibDir, frameIdx)

    if nargin < 3 || isempty(frameIdx)
        frameIdx = 1;
    end
    here = fileparts(mfilename('fullpath'));

    %% 1. 解析 calib 里的波形配置
    cfgPath = fullfile(calibDir, 'single_chip', 'waveform_cfg.txt');
    if ~isfile(cfgPath)
        error('找不到 %s，请确认 calibDir 指向数据集根目录下的 calib 文件夹', cfgPath);
    end
    cfg = readCfg(cfgPath);

    numTx = getCfg(cfg, {'num_tx'}, 3);
    numRx = getCfg(cfg, {'num_rx'}, 4);
    nSample = getCfg(cfg, {'num_adc_samples_per_chirp'}, []);
    fs = getCfg(cfg, {'adc_sample_frequency'}, []);
    slope = getCfg(cfg, {'frequency_slope'}, []);
    f0 = getCfg(cfg, {'start_frequency'}, []);
    nChirpCfg = getCfg(cfg, {'num_chirps_per_frame'}, []);

    if isempty(nSample) || isempty(fs) || isempty(slope) || isempty(f0) || isempty(nChirpCfg)
        error(['waveform_cfg.txt 缺少必要字段（num_adc_samples_per_chirp / adc_sample_frequency / ' ...
               'frequency_slope / start_frequency / num_chirps_per_frame）。实际解析到的字段：%s'], ...
               strjoin(fieldnames(cfg).', ', '));
    end

    %% 2. 定位并读取一帧原始 ADC
    dataDir = fullfile(runDir, 'single_chip', 'adc_samples', 'data');
    files = dir(fullfile(dataDir, 'frame_*.bin'));
    if isempty(files)
        error('找不到 %s\\frame_*.bin', dataDir);
    end
    % 文件名形如 frame_0.bin ... frame_1046.bin（不补零），必须按编号排序
    nums = cellfun(@(s) str2double(regexp(s, '\d+', 'match', 'once')), {files.name});
    [~, order] = sort(nums);
    files = files(order);
    nums = nums(order);
    if ischar(frameIdx) || isstring(frameIdx)
        k = find(strcmp({files.name}, char(frameIdx)), 1);
        if isempty(k)
            error('目录里没有 %s', char(frameIdx));
        end
    else
        if frameIdx > numel(files)
            error('目录里只有 %d 帧（编号 %d..%d），frameIdx=%d 越界', ...
                  numel(files), nums(1), nums(end), frameIdx);
        end
        k = frameIdx;
    end
    fpath = fullfile(dataDir, files(k).name);

    fid = fopen(fpath, 'rb');
    raw = fread(fid, inf, 'int16=>double');
    fclose(fid);

    %% 3. 校验尺寸：int16 总数 = tx * rx * chirp * sample * 2(IQ)
    perChirpFrame = numTx * numRx * nSample * 2;
    if mod(numel(raw), perChirpFrame) ~= 0
        error('文件大小 %d 个 int16 与配置不符（每 chirp 帧应 %d 的整数倍）', ...
              numel(raw), perChirpFrame);
    end
    nChirp = numel(raw) / perChirpFrame;
    if nChirp ~= nChirpCfg
        fprintf('提示：文件推断 chirp 数 %d，cfg 写的是 %d，按文件推断值继续\n', nChirp, nChirpCfg);
    end

    %% 4. 拆成复数立方体 [tx, rx, chirp, sample]
    q = reshape(raw, 2, []);                       % 每列一对 I/Q
    z = complex(q(1,:), q(2,:));
    z = reshape(z, nSample, nChirp, numRx, numTx); % 文件里 I/Q 交错在最内层
    z = permute(z, [4 3 2 1]);                     % -> [tx, rx, chirp, sample]

    %% 5. 重排成 demo 期望的布局：chirp -> 虚拟通道(tx 慢变、rx 快变) -> 采样
    z = permute(z, [4 2 1 3]);                     % -> [sample, rx, tx, chirp]
    z = z(:);
    zp = reshape(z, 2, []);
    out = [real(zp(1,:)); real(zp(2,:)); imag(zp(1,:)); imag(zp(2,:))];
    out = int16(round(out(:)));

    binPath = fullfile(here, 'adc_data_real.bin');
    fid = fopen(binPath, 'wb');
    fwrite(fid, out, 'int16');
    fclose(fid);

    %% 6. 推导参数并存盘
    Tc = chirpTime(cfg, numTx);
    rampEnd = getCfg(cfg, {'ramp_end_time', 'ramp_end'}, []);
    parameter = buildParameter(numTx, numRx, nSample, nChirp, fs, slope, f0, Tc, rampEnd);
    save(fullfile(here, 'coloradar_params.mat'), 'parameter');

    expected = parameter.Samples * parameter.Chirps * parameter.virtualAntenna * 2;
    if numel(out) ~= expected
        error('打包后 int16 数 %d 与 demo 期望 %d 不一致', numel(out), expected);
    end

    c = parameter.c;
    fprintf('已转换 %s（目录内第 %d/%d 帧）\n', files(k).name, k, numel(files));
    fprintf('  输出 %s，%.2f MB\n', binPath, numel(out)*2/1024/1024);
    fprintf('  参数：%dTX%dRX  %d 采样  %d chirp  Fs=%.3g Hz  斜率=%.3g Hz/s  Tc=%.3g s\n', ...
            numTx, numRx, nSample, nChirp, fs, slope, Tc);
    fprintf('  距离分辨率 %.3f m，最大距离 %.2f m，速度分辨率 %.3f m/s，最大速度 %.2f m/s\n', ...
            c*fs/(2*slope*nSample), c*fs/(2*slope), ...
            parameter.lambda/(2*nChirp*Tc), parameter.lambda/(4*Tc));
    fprintf('跑 demo：把 demo.m 顶部的 profile 改成 ''coloradar''\n');
end

%% 读 "键 值" 形式的 txt（也兼容 "键,值" / "键=值"）
function cfg = readCfg(path)
    cfg = struct();
    txt = fileread(path);
    lines = regexp(txt, '\r?\n', 'split');
    for i = 1:numel(lines)
        tok = regexp(strtrim(lines{i}), '^([A-Za-z_][A-Za-z0-9_]*)\s*[,=:\s]\s*([-+0-9.eE]+)', 'tokens', 'once');
        if isempty(tok)
            continue;
        end
        cfg.(lower(tok{1})) = str2double(tok{2});
    end
end

function v = getCfg(cfg, names, default)
    v = default;
    for i = 1:numel(names)
        if isfield(cfg, names{i})
            v = cfg.(names{i});
            return;
        end
    end
end

%% chirp 间隔：3 个发射通道 TDM 交织，同一发射通道相邻两 chirp 隔 numTx 个时隙
% 优先用 idle + ramp 结束时间推时隙，缺失时按 10 Hz 帧率反推
function Tc = chirpTime(cfg, numTx)
    idle = getCfg(cfg, {'idle_time'}, []);
    rampEnd = getCfg(cfg, {'ramp_end_time', 'ramp_end'}, []);
    nChirp = getCfg(cfg, {'num_chirps_per_frame'}, 128);
    if ~isempty(idle) && ~isempty(rampEnd)
        Tc = numTx * (idle + rampEnd);
    else
        Tc = 0.1 / nChirp;
        fprintf('警告：waveform_cfg 缺 idle_time 或 ramp_end_time，Tc 回退为 10Hz 帧率反推值 %.3g s，速度刻度可能整体错误\n', Tc);
    end
end

function p = buildParameter(numTx, numRx, nSample, nChirp, fs, slope, f0, Tc, rampEnd)
    p = struct();
    p.c = 3e8;
    p.stratFreq = f0;
    p.Tr = nSample / fs;                       % ADC 有效采样时长
    p.Idle_time = max(Tc - p.Tr, 0);
    p.Tc = Tc;
    p.Samples = nSample;
    p.Fs = fs;
    p.Tframe_set = 0;
    p.rangeBin = nSample;
    p.Chirps = nChirp;
    p.dopplerBin = nChirp;
    p.Slope = slope;
    p.BandwidthValid = p.Tr * slope;           % 有效带宽：ADC 采样窗内扫过的带宽
    if isempty(rampEnd)
        p.Bandwidth = p.BandwidthValid;        % ramp 时长缺失，只能用有效带宽顶替（仅影响 centerFreq）
        fprintf('警告：waveform_cfg 缺 ramp_end_time，Bandwidth 退化为有效带宽\n');
    else
        p.Bandwidth = slope * rampEnd;         % 扫频带宽：整个 ramp 的带宽
    end
    p.centerFreq = f0 + p.Bandwidth / 2;
    p.lambda = p.c / p.centerFreq;
    p.txAntenna = ones(1, numTx);
    p.rxAntenna = ones(1, numRx);
    p.txNum = numTx;
    p.rxNum = numRx;
    p.virtualAntenna = numTx * numRx;
    p.angleBin = 180;
    p.dz = p.lambda / 2;
    p.dx = p.lambda / 2;
    p.numCPI = 1;
end
