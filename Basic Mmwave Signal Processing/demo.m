clear;close all;clc;

%% 雷达参数（使用mmWave Studio默认参数）
% 档案切换：'sim1843' = 仿真/1843 默认配置；'coloradar' = ColoRadar 真实数据集
profile = 'sim1843';
global parameter;
parameter = generateParameter(profile);
Range_Res=parameter.c/(2*parameter.BandwidthValid);  %距离分辨率（用有效带宽，不是扫频带宽）
Range_Index=Range_Res*(0:parameter.rangeBin-1);      %距离轴：第1个bin是0Hz(DC)，故从0开始
Speed_Res=parameter.lambda/(2*parameter.dopplerBin*parameter.Tc);
Speed_Index=(-parameter.dopplerBin/2:1:parameter.dopplerBin/2-1)*Speed_Res;
% 角度轴：fftshift 后的 bin 号不是角度，λ/2 间距下 sinθ = 2k/N，需反解
Azimuth_Index=asind(2*(-parameter.angleBin/2:1:parameter.angleBin/2-1)/parameter.angleBin);
global frame;
frame = 1;  %第frame帧

%% 读取原始ADC数据
% 实测数据路径：C:\ti\mmwave_studio_02_01_01_00\mmWaveStudio\PostProc\adc_data.bin
% sim1843   -> generateRawADC.m 仿真生成的数据
% coloradar -> convertColoradarADC.m 从 ColoRadar 真实数据集转换出的数据
switch profile
    case 'coloradar'
        fname = fullfile(fileparts(mfilename('fullpath')),'adc_data_real.bin');
    otherwise
        fname = fullfile(fileparts(mfilename('fullpath')),'adc_data.bin');
end
data_radar=DCA1000_Read_Data(fname);

%% 距离FFT
range_win = hamming(parameter.Samples);   %加海明窗
doppler_win = hamming(parameter.Chirps);
range_profile = zeros(parameter.Samples,parameter.Chirps,parameter.txNum*parameter.rxNum);
for k=1:parameter.txNum*parameter.rxNum
   for m=1:parameter.Chirps
      temp=data_radar(:,m,k).*range_win;    %加窗函数
      temp_fft=fft(temp,parameter.rangeBin);    %对每个chirp做N点FFT
      range_profile(:,m,k)=temp_fft;
   end
end

%% 多普勒FFT
speed_profile = zeros(parameter.Samples,parameter.Chirps,parameter.txNum*parameter.rxNum);
for k=1:parameter.txNum*parameter.rxNum
    for n=1:parameter.rangeBin
      temp=range_profile(n,:,k).*(doppler_win)';    
      temp_fft=fftshift(fft(temp,parameter.dopplerBin));    %对rangeFFT结果进行M点FFT
      speed_profile(n,:,k)=temp_fft;  
    end
end

%% 方位角FFT
angle_profile = zeros(parameter.rangeBin,parameter.dopplerBin,parameter.angleBin);
for n=1:parameter.rangeBin   %range
    for m=1:parameter.dopplerBin   %chirp
      temp=squeeze(speed_profile(n,m,:));   %取全部 12 个虚拟通道，不再截断
      temp_fft=fftshift(fft(temp,parameter.angleBin));    %对2D FFT结果进行Q点FFT
      angle_profile(n,m,:)=temp_fft;  
    end
end

%% 绘制2D FFT的三维视图
figure(1);
speed_profile_temp = squeeze(sum(abs(speed_profile),3));   %全通道非相干积累，不再只看通道1
[X,Y]=meshgrid(Range_Index,Speed_Index);
mesh(X,Y,abs(speed_profile_temp'));
xlabel('距离(m)');ylabel('速度(m/s)');zlabel('信号幅值');
title('2D FFT处理三维视图');
xlim([Range_Index(1) Range_Index(end)]); ylim([Speed_Index(1) Speed_Index(end)]);

%% 得到Range-Azimuth热力图
angle_profile_display=abs(angle_profile);
angle_profile_display=squeeze(sum(angle_profile_display,2));
figure(2);
imagesc(Azimuth_Index,Range_Index,angle_profile_display);
set(gca,'YDir','normal');
title('Range-Azimuth Heatmap', 'FontWeight', 'bold');
xlabel('Azimuth(°)');
ylabel('Range(m)');
