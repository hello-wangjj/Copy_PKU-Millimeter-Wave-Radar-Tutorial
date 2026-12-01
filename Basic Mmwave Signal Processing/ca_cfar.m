function [RDM_mask, cfar_ranges, cfar_dopps, K] = ca_cfar(RDM_dB, numGuard, numTrain, P_fa, SNR_OFFSET)
% CA-CFAR（单元平均恒虚警）检测 + 检测点凝聚
% 输入：
%   RDM_dB     - 距离-多普勒图，dB，已归一化到全图峰值为 0 dB
%   numGuard   - 保护单元半宽
%   numTrain   - 训练单元半宽（不含保护单元）
%   P_fa       - 期望虚警概率
%   SNR_OFFSET - 绝对门限下限，dB（相对全图峰值）
% 输出：
%   RDM_mask    - 0/1 检测掩膜（距图边 winHalf 个单元内不检测）
%   cfar_ranges - 检测点行索引（距离 bin）
%   cfar_dopps  - 检测点列索引（多普勒 bin）
%   K           - 凝聚后的目标数

% 门限因子 α = N·(P_fa^(-1/N) - 1)，N 为训练单元数。
% 该式推导前提是线性功率域、指数分布噪声（Rayleigh 幅度），所以必须先由 dB 转回功率；
% 直接在 dB 上求均值再乘 α 没有物理意义（dB 域乘法 ≠ 功率域放大）。
P = 10.^(RDM_dB/10);

winHalf = numTrain + numGuard;                      % 窗口半宽
kernel  = ones(2*winHalf+1);
kernel(winHalf-numGuard+1:winHalf+numGuard+1, ...
       winHalf-numGuard+1:winHalf+numGuard+1) = 0;  % 挖掉中心保护窗
numTrain2D = nnz(kernel);                           % 真实训练单元数 = 大窗 - 保护窗
a = numTrain2D*(P_fa^(-1/numTrain2D) - 1);

Pn = conv2(P, kernel/numTrain2D, 'same');           % 局部噪声功率 = 训练单元均值
RDM_mask = (P > a*Pn) & (RDM_dB > SNR_OFFSET);

valid = false(size(RDM_mask));                      % 窗口必须完整落在图内
valid(winHalf+1:end-winHalf, winHalf+1:end-winHalf) = true;
RDM_mask = RDM_mask & valid;

%% 检测点凝聚：距离与多普勒同时相邻（≤5 bin）的视为同一目标
[cfar_ranges, cfar_dopps] = find(RDM_mask);
drop = false(size(cfar_ranges));
for i = 2:numel(cfar_ranges)
    if abs(cfar_ranges(i)-cfar_ranges(i-1)) <= 5 && abs(cfar_dopps(i)-cfar_dopps(i-1)) <= 5
        drop(i) = true;
    end
end
cfar_ranges(drop) = [];
cfar_dopps(drop)  = [];
K = numel(cfar_ranges);
end
