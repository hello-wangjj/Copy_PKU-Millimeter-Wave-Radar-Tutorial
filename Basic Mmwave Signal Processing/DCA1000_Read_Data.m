function data_radar=DCA1000_Read_Data(fname)
% 读取 DCA1000 采集的原始 ADC 数据
% 输入：fname - .bin 文件路径
% 输出：data_radar - Samples × Chirps × (txNum*rxNum) 的复数回波立方体
%
% 文件格式（int16）：每组 4 个 = [re(z1) re(z2) im(z1) im(z2)]，
% 复数序列顺序 = chirp(慢时间) -> 虚拟通道(TX1RX1..TX3RX4) -> 采样点(快时间)
    global parameter;
    global frame;

    numCh    = parameter.txNum*parameter.rxNum;
    perFrame = parameter.Samples*parameter.Chirps*numCh*2;   % 每帧 int16 个数

    %% 读取回波数据
    fid = fopen(fname,'rb');
    if fid < 0
        error('无法打开 ADC 数据文件：%s', fname);
    end
    sdata = fread(fid, frame*perFrame, 'int16');
    fclose(fid);

    if numel(sdata) < frame*perFrame
        error('%s 只有 %d 个 int16，不足 %d 帧所需的 %d 个', ...
              fname, numel(sdata), frame, frame*perFrame);
    end
    sdata = sdata((frame-1)*perFrame+1 : frame*perFrame);

    %% 拆 I/Q：每 4 个 int16 复原一对交错复数
    q  = reshape(sdata, 4, []);
    z1 = complex(q(1,:), q(3,:));
    z2 = complex(q(2,:), q(4,:));
    lvds_data = reshape([z1; z2], 1, []);

    %% 重排成 采样 × chirp × 通道
    % 注意 reshape 的维度顺序：column-major 下第 1 维变化最快，
    % 而列内顺序是「采样最快、其次通道」，所以采样必须是 reshape 的第 2 维（紧跟 chirp 之后被切分）
    lvds_data = reshape(lvds_data, parameter.Samples*numCh, parameter.Chirps);
    T = reshape(lvds_data.', parameter.Chirps, parameter.Samples, numCh);  % chirp × 采样 × 通道
    data_radar = permute(T, [2 1 3]);                                      % 采样 × chirp × 通道
end
