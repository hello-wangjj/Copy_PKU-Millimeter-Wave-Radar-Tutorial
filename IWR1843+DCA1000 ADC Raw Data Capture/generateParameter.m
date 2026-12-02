%% 雷达参数设置
% 【同源说明】本档案与 Basic Mmwave Signal Processing/generateParameter.m 的 'sim1843' 逐字段相同，
% 唯一实质差异是 Tc 的取法（有意保留，因为本目录读的是另一份 adc_data.bin）：
%   Tc = Tr + Idle_time = 160 µs   （Basic 为 txNum*TcSlot = 480 µs）
%   -> dV = 0.0940 m/s            （Basic 为 0.0313 m/s，差 3 倍）
%   哪个对取决于采集时是否开 3TX TDM；本仓没有该采集配置的记录，改动前必须先确认。
% 与 基于热力图的人体定位demo/generateParameter.m 完全一致；对照表见
% LessonLearn/2026-12-01_毫米波雷达教程仓踩坑_格式与算法陷阱汇编.md 的「十、参数档案对照」。
function parameter = generateParameter()
 
    parameter.c = 3e8;                                  %光速
    
    parameter.stratFreq = 77e9;                         %起始频率

    parameter.Tr = 60e-6;                               %扫频时间
    parameter.Idle_time = 100e-6;                       %空闲时间
    parameter.Tc = parameter.Tr+parameter.Idle_time;    %Chirp之间的间隔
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
    parameter.virtualAntenna = length(parameter.txAntenna) * length(parameter.rxAntenna);
    parameter.angleBin = 180;            %anglebin
    
    parameter.dz = parameter.lambda / 2; %接收天线俯仰间距
    parameter.dx = parameter.lambda / 2; %接收天线水平间距
    
    parameter.numCPI = 50; % 帧数
    
end
