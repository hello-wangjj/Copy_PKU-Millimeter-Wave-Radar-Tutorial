%% 仿真生成 DCA1000 原始 ADC 数据 adc_data.bin
% 无需 IWR1843 + DCA1000 实测，即可直接跑 demo.m。
% 打包格式严格对齐 DCA1000_Read_Data.m 的解析方式：
%   每组 4 个 int16 -> 2 个复数采样 [re(z1) re(z2) im(z1) im(z2)]
%   复数序列顺序：chirp(慢时间) -> 虚拟通道(TX1RX1..TX3RX4) -> 采样点(快时间)
%
% 模型要点：
%   - 虚拟阵按 TX 慢变、RX 快变排列，位置 = (txIdx*numRx + r)*dx，构成连续 12 元 λ/2 ULA
%   - 慢时间只走同一 TX 的 chirp 间隔 Tc = numTx*时隙；TX 之间的时隙错位额外贡献
%     exp(j2π·fd·txIdx·TcSlot) 的常量相位（TDM-MIMO 的固有角度偏差）
%
% 场景：每行 = [距离(m) 径向速度(m/s) 方位角(deg) 幅度(int16 计数)]
function generateRawADC()

    global parameter;
    parameter = generateParameter();

    targets = [ 3.0,  0.8, -25, 6000;    % 行人 1
                4.5, -0.5,  30, 4200;    % 行人 2
                1.5,  0.1,   0, 8000 ];  % 近处静止强反射体
    noiseSigma = 30;                     % 复高斯噪声标准差（int16 计数）
    outFile = fullfile(fileparts(mfilename('fullpath')), 'adc_data.bin');

    c = parameter.c;
    f0 = parameter.stratFreq;
    lambda = parameter.lambda;
    K = parameter.Slope;
    N = parameter.Samples;
    M = parameter.Chirps;
    Tc = parameter.Tc;                   % 同一 TX 的相邻 chirp 间隔（TDM 下 = txNum*时隙）
    TcSlot = parameter.TcSlot;           % 单个 chirp 时隙
    numRx = parameter.rxNum;
    numCh = parameter.txNum * numRx;
    d = parameter.dx;

    tFast = (0:N-1) / parameter.Fs;      % 快时间
    mSlow = (0:M-1) * Tc;                % 慢时间：同一 TX 的采样时刻
    chIdx = 0:numCh-1;                   % 虚拟阵元序号（TX 慢变、RX 快变）
    txIdx = floor(chIdx / numRx);        % 每个虚拟通道由哪个 TX 发射（0-based）

    raw = zeros(N, M, numCh);
    for k = 1:size(targets,1)
        R = targets(k,1); v = targets(k,2); theta = targets(k,3); A = targets(k,4);
        fb = 2 * K * R / c;                                  % 差频（测距）
        fd = 2 * v / lambda;                                 % 多普勒频率（测速）
        phRange = exp(1i * 2 * pi * (fb * tFast + 2 * R * f0 / c));
        % TDM 慢时间：第 txIdx 个 TX 的 chirp 落在本帧第 txIdx 个时隙，
        % 故每个虚拟通道除了「按 chirp 序号累加的相位」外，还多一个只随 TX 变化的常量相位
        % exp(j2π·fd·txIdx·TcSlot)。它在阵列上表现为虚假的线性相位梯度 -> 角度偏移，
        % 速度越大偏移越大，这就是车载 TDM-MIMO 的经典问题。
        phDoppler = exp(1i * 2 * pi * fd * ...
                        (reshape(mSlow,1,M,1) + reshape(txIdx*TcSlot,1,1,numCh)));
        phAngle = exp(1i * 2 * pi * d * sind(theta) / lambda * chIdx);
        raw = raw + A * reshape(phRange, N, 1, 1) ...
                          .* phDoppler ...
                          .* reshape(phAngle, 1, 1, numCh);
    end

    raw = raw + noiseSigma * (randn(size(raw)) + 1i * randn(size(raw))) / sqrt(2);
    peakAmp = max(abs(raw(:)));
    if peakAmp > 32767
        error('信号峰值 %g 超出 int16 范围，请调小目标幅度', peakAmp);
    end

    %% 按 DCA1000 解析顺序重排并打包
    z = reshape(permute(raw, [1 3 2]), [], 1);   % 采样 -> 通道 -> chirp
    zp = reshape(z, 2, []);                      % 每列一对复数
    q = [real(zp(1,:)); real(zp(2,:)); imag(zp(1,:)); imag(zp(2,:))];
    q = int16(round(q(:)));

    fid = fopen(outFile, 'wb');
    if fid < 0
        error('无法写入 %s', outFile);
    end
    fwrite(fid, q, 'int16');
    fclose(fid);

    fprintf('已生成 %s\n', outFile);
    fprintf('  int16 个数 %d，文件 %.2f MB，峰值幅度 %d\n', ...
            numel(q), dir(outFile).bytes/1024/1024, max(abs(int32(q))));
end
