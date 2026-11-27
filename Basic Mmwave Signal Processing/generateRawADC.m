%% 仿真生成 DCA1000 原始 ADC 数据 adc_data.bin
% 无需 IWR1843 + DCA1000 实测，即可直接跑 demo.m。
% 打包格式严格对齐 DCA1000_Read_Data.m 的解析方式：
%   每组 4 个 int16 -> 2 个复数采样 [re(z1) re(z2) im(z1) im(z2)]
%   复数序列顺序：chirp(慢时间) -> 虚拟通道(TX1RX1..TX3RX4) -> 采样点(快时间)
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
    Tc = parameter.Tc;
    numCh = parameter.txNum * parameter.rxNum;
    d = parameter.dx;

    tFast = (0:N-1) / parameter.Fs;      % 快时间
    mSlow = (0:M-1) * Tc;                % 慢时间
    chIdx = 0:numCh-1;                   % 虚拟阵元序号

    raw = zeros(N, M, numCh);
    for k = 1:size(targets,1)
        R = targets(k,1); v = targets(k,2); theta = targets(k,3); A = targets(k,4);
        fb = 2 * K * R / c;                                  % 差频（测距）
        fd = 2 * v / lambda;                                 % 多普勒频率（测速）
        phRange = exp(1i * 2 * pi * (fb * tFast + 2 * R * f0 / c));
        phDoppler = exp(1i * 2 * pi * fd * mSlow);
        phAngle = exp(1i * 2 * pi * d * sind(theta) / lambda * chIdx);
        raw = raw + A * reshape(phRange, N, 1, 1) ...
                          .* reshape(phDoppler, 1, M, 1) ...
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
