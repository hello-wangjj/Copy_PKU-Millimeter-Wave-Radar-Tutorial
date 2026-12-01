%% 生成CFAR所需的参数
%
% 门限因子 alpha = N*(Pfa^(-1/N)-1)，N 为该维训练单元总数：
%   doppler 维 N = 2*dopplerWinTrainLen = 16 -> Pfa=4e-4 时 alpha 折算 10.04 dB
%   range   维 N = 2*rangeWinTrainLen   =  8 -> Pfa=4e-4 时 alpha 折算 11.23 dB
% *SNR 是在 alpha 门限之上再额外要求的余量(dB)，0 表示纯 CFAR（推荐）。

function parameter = generateCfarParameter()

    parameter.dopplerMethod = 1; %1：ca-cfar 2：so-cfar 3：go-cfar
    parameter.dopplerPfa = 4e-4; %期望虚警概率
    parameter.dopplerSNR = 0;    %在 alpha 门限之上的额外余量(dB)
    parameter.dopplerWinGuardLen = 2;
    parameter.dopplerWinTrainLen = 8;

    parameter.rangeMethod = 1; %1：ca-cfar 2：so-cfar 3：go-cfar
    parameter.rangePfa = 4e-4; %期望虚警概率
    parameter.rangeSNR = 0;    %在 alpha 门限之上的额外余量(dB)
    parameter.rangeWinGuardLen = 2;
    parameter.rangeWinTrainLen = 4;
end
