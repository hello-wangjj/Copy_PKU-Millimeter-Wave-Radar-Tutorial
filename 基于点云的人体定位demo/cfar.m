%% 请了解：什么是CFAR，以及什么是2D-CFAR
% 两步分离式 CFAR：先沿多普勒维、再沿距离维各做一次 1D CA/SO/GO-CFAR
% 输入：accumulateRD —— 非相干积累后的距离-多普勒图，单位 dB
% 输出：pointList 检测点 [rangeIdx; dopplerIdx]；cfarRD 检测点处的幅值(dB)
%
% 关键：门限因子 alpha = N*(Pfa^(-1/N)-1) 是在**线性功率域**、指数分布噪声下推导的，
% 所以噪声估计与门限比较必须先把 dB 转成功率。在 dB 上求均值再加减固定 dB 是错的
% —— 指数噪声下 dB 均值比功率均值系统性低 2.5 dB。

function [pointList,cfarRD] = cfar(parameter,accumulateRD)

    P = 10.^(accumulateRD/10);      % dB -> 线性功率，CFAR 全程在功率域计算

    [rangeLen,dopplerLen] = size(accumulateRD);
    %% doppler维度搜索
    dopplerMethod = parameter.dopplerMethod;
    dopplerSNR = parameter.dopplerSNR;
    dopplerPfa = parameter.dopplerPfa;
    dopplerWinGuardLen = parameter.dopplerWinGuardLen;
    dopplerWinTrainLen = parameter.dopplerWinTrainLen;

    nDop = 2*dopplerWinTrainLen;                    % 左右两侧训练单元总数
    alphaDop = nDop*(dopplerPfa^(-1/nDop) - 1);     % 门限因子 T = alpha*Pn

    dopplerLeft = P(:,dopplerLen - dopplerWinGuardLen - dopplerWinTrainLen + 1:dopplerLen);
    dopplerRight = P(:,1:dopplerWinGuardLen+dopplerWinTrainLen);
    dopplercfar = [dopplerLeft P dopplerRight];
    dopplerCfarList = [];
    for rangeIdx = 1:rangeLen
        for dopplerIdx = 1:dopplerLen
            dopplerCfarIdx = dopplerIdx + dopplerWinGuardLen + dopplerWinTrainLen;
            leftCell = dopplercfar(rangeIdx,dopplerIdx:dopplerIdx+dopplerWinTrainLen-1);
            rightCell = dopplercfar(rangeIdx,dopplerCfarIdx+dopplerWinGuardLen:dopplerCfarIdx+dopplerWinGuardLen+dopplerWinTrainLen-1);
            leftNoise = mean(leftCell);
            rightNoise = mean(rightCell);
            switch dopplerMethod
                case 2      % SO-CFAR：取较小一侧
                    noise = min(leftNoise, rightNoise);
                case 3      % GO-CFAR：取较大一侧
                    noise = max(leftNoise, rightNoise);
                otherwise   % CA-CFAR：两侧平均
                    noise = (leftNoise + rightNoise) / 2;
            end
            targetP = dopplercfar(rangeIdx,dopplerCfarIdx);
            targetSnr = 10*log10(targetP/(alphaDop*noise));   % 超出 CFAR 门限的余量(dB)
            if  targetSnr > dopplerSNR
                dopplerCfarList = [dopplerCfarList dopplerIdx];
            end
        end
    end
    dopplerCfarList = unique(dopplerCfarList);

    %% range维度搜索
    rangeMethod = parameter.rangeMethod;
    rangeSNR = parameter.rangeSNR;
    rangePfa = parameter.rangePfa;
    rangeWinGuardLen = parameter.rangeWinGuardLen;
    rangeWinTrainLen = parameter.rangeWinTrainLen;

    nRng = 2*rangeWinTrainLen;
    alphaRng = nRng*(rangePfa^(-1/nRng) - 1);

    rangeUp = P(rangeLen - rangeWinGuardLen - rangeWinTrainLen + 1:rangeLen,:);
    rangeDown = P(1:rangeWinGuardLen+rangeWinTrainLen,:);
    rangecfar = [rangeUp;P;rangeDown];
    rangeCfarList = [];
    cfarRD = zeros(rangeLen,dopplerLen);
    for dopplerIdx = dopplerCfarList
        for rangeIdx = 1:rangeLen
            rangeCfarIdx = rangeIdx + rangeWinGuardLen + rangeWinTrainLen;
            upCell = rangecfar(rangeIdx:rangeIdx+rangeWinTrainLen-1,dopplerIdx);
            downCell = rangecfar(rangeCfarIdx+rangeWinGuardLen:rangeCfarIdx+rangeWinGuardLen+rangeWinTrainLen-1,dopplerIdx);
            upNoise = mean(upCell);
            downNoise = mean(downCell);
            switch rangeMethod
                case 2      % SO-CFAR：取较小一侧
                    noise = min(upNoise, downNoise);
                case 3      % GO-CFAR：取较大一侧
                    noise = max(upNoise, downNoise);
                otherwise   % CA-CFAR：上下平均
                    noise = (upNoise + downNoise) / 2;
            end
            targetDb = 10*log10(rangecfar(rangeCfarIdx,dopplerIdx));
            targetSnr = targetDb - 10*log10(alphaRng*noise);
            if  targetSnr > rangeSNR
                rangeCfarList = [rangeCfarList [rangeIdx;dopplerIdx]];
                cfarRD(rangeIdx,dopplerIdx) = targetDb;
            end
        end
    end
    pointList = rangeCfarList;
end
