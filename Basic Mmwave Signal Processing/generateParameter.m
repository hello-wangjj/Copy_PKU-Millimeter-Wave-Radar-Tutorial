%% 雷达参数设置
% profile：'sim1843'   = 仿真数据 / IWR1843+DCA1000 默认采集配置（默认）
%          'coloradar' = ColoRadar 真实数据集，参数由 convertColoradarADC 从
%                        calib/single_chip/waveform_cfg.txt 推导后存进 coloradar_params.mat
function parameter = generateParameter(profile)

    if nargin < 1
        profile = 'sim1843';
    end

    switch profile
        case 'sim1843'
            parameter = sim1843Params();
        case 'coloradar'
            parameter = coloradarParams();
        otherwise
            error('未知参数档案：%s', profile);
    end
end

function parameter = coloradarParams()
    matFile = fullfile(fileparts(mfilename('fullpath')), 'coloradar_params.mat');
    if ~isfile(matFile)
        error(['缺少 coloradar_params.mat。先用 convertColoradarADC 转换 ColoRadar 的一帧数据，' ...
               '它会按数据集自带的 calib 推导并写出该参数文件。']);
    end
    S = load(matFile);
    parameter = S.parameter;
end

function parameter = sim1843Params()
 
    parameter.c = 3e8;                                  %光速
    
    parameter.stratFreq = 77e9;                         %起始频率

    parameter.Tr = 60e-6;                               %扫频时间
    parameter.Idle_time = 100e-6;                       %空闲时间
    parameter.TcSlot = parameter.Tr+parameter.Idle_time; %单个 chirp 时隙（TDM 下每个 TX 占一个时隙）
    parameter.Samples = 256;                            %采样点
    parameter.Fs = 10e6;                                %采样率
    parameter.Tframe_set = 80e-3;                       % 帧周期

    parameter.rangeBin = parameter.Samples ;            %rangebin
    parameter.Chirps = 128;                             %chirp数
    parameter.dopplerBin = parameter.Chirps;            %dopplerbin

    parameter.Slope = 29.982e12;                            %chirp斜率
    parameter.Bandwidth = parameter.Slope * parameter.Tr ;  %扫频带宽（整个 ramp 扫过的带宽）
    parameter.BandwidthValid = parameter.Samples/parameter.Fs*parameter.Slope;  %有效带宽（ADC 采样窗内实际扫过的带宽）
    parameter.centerFreq = parameter.stratFreq + parameter.Bandwidth / 2;       %中心频率
    parameter.lambda = parameter.c / parameter.centerFreq;  %波长

    parameter.txAntenna = ones(1,3); %发射天线个数
    parameter.rxAntenna = ones(1,4); %接收天线个数
    parameter.txNum = length(parameter.txAntenna);
    parameter.rxNum = length(parameter.rxAntenna);
    parameter.Tc = parameter.txNum*parameter.TcSlot;    %同一 TX 的相邻 chirp 间隔（TDM 下 = txNum*时隙，速度刻度全靠这个）
    parameter.virtualAntenna = length(parameter.txAntenna) * length(parameter.rxAntenna);
    parameter.angleBin = 180;            %anglebin
    
    parameter.dz = parameter.lambda / 2; %接收天线俯仰间距
    parameter.dx = parameter.lambda / 2; %接收天线水平间距
    
    parameter.numCPI = 50; % 帧数
    
end
