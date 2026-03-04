function compare_motion_groups_first30min(controlDir, experDir, outDir, varargin)
% compare_motion_groups_first30min - Group comparison for configurable time window
%
% PURPOSE:
%   Compares residual motion metrics between Control and Experimental groups
%   using a specified time window (default: first 30 minutes of each recording).
%   Designed for widefield GFP movement data (~1 Hz frame rate).
%
% CORE REPORTED METRICS (3):
%   1. Mean Speed (um/s)      - overall activity level
%   2. Median Step (um)       - typical per-frame displacement, robust to outliers
%   3. Jitter Ratio           - movement pattern quality (1=straight, high=wandering)
%
%   All 6 original metrics still computed internally for derived calculations
%   (distance, net displacement, drift rate, drift angle used in scatter/polar plots).
%
% Usage:
%   compare_motion_groups_first30min()                           % Use defaults (30 min)
%   compare_motion_groups_first30min(ctrlDir, expDir, outDir)    % Specify folders
%   compare_motion_groups_first30min(..., 'Name', Value)         % With options
%
% Name-Value Parameters:
%   'controlLabel'    - Display name for control (default: 'Hydrogel')
%   'experLabel'      - Display name for experimental (default: 'Diethyl Ether + Hydrogel')
%   'analysisMinutes' - Minutes to analyze (default: 30)
%   'pixelSize_um'    - Pixel size in microns (default: 266/1024)
%   'exportDPI'       - PNG resolution (default: 300)
%   'exportVector'    - Also export PDF (default: true)
%   'robustYLim'      - Cap y-axis at Q3+1.5*IQR (default: true)
%   'minSampleSize'   - Minimum n per group before warning (default: 5)

%% ==================== PARSE INPUTS ====================
p = inputParser;
p.addParameter('controlLabel', 'Hydrogel', @(x) ischar(x) || isstring(x));
p.addParameter('experLabel', 'Diethyl Ether + Hydrogel', @(x) ischar(x) || isstring(x));
p.addParameter('analysisMinutes', 30, @(x) isnumeric(x) && isscalar(x) && x > 0);
p.addParameter('pixelSize_um', 266/1024, @(x) isnumeric(x) && isscalar(x) && x > 0);
p.addParameter('exportDPI', 300, @(x) isnumeric(x) && isscalar(x) && x > 0);
p.addParameter('exportVector', true, @islogical);
p.addParameter('robustYLim', true, @islogical);
p.addParameter('minSampleSize', 5, @(x) isnumeric(x) && isscalar(x) && x >= 1);
p.parse(varargin{:});

controlLabel = char(p.Results.controlLabel);
experLabel   = char(p.Results.experLabel);
analysisMinutes = p.Results.analysisMinutes;
pixelSize_um = p.Results.pixelSize_um;
exportDPI    = p.Results.exportDPI;
exportVector = p.Results.exportVector;
robustYLim   = p.Results.robustYLim;
minSampleSize = p.Results.minSampleSize;

% Reproducibility
rngSeed = 42;
rng(rngSeed, 'twister');

% Greek symbols
mu = char(181);  % mu symbol
pm = char(177);  % plus-minus symbol

%% ==================== DEFAULT PATHS ====================
if nargin < 1 || isempty(controlDir)
    controlDir = '\\DATABASE\Database_0\Drosophila Wide Field Videos\Immobilization Data\Movement Data\Control (Hydrogel)\Same Videos Just AVI';
end
if nargin < 2 || isempty(experDir)
    experDir = '\\DATABASE\Database_0\Drosophila Wide Field Videos\Immobilization Data\Movement Data\Diethly Ether + Hydrogel\Same just AVI';
end
if nargin < 3 || isempty(outDir)
    outDir = '\\DATABASE\Database_0\Drosophila Wide Field Videos\Immobilization Data\Movement Data\Group Comparison Analysis first 30 min';
end
if ~isfolder(outDir), mkdir(outDir); end

%% ==================== HEADER ====================
fprintf('\n');
fprintf('========================================================================\n');
fprintf('  GFP Movement Group Comparison - First %d Minutes\n', analysisMinutes);
fprintf('  Core Metrics: Mean Speed, Median Step, Jitter Ratio\n');
fprintf('========================================================================\n\n');
fprintf('%s dir: %s\n', controlLabel, controlDir);
fprintf('%s dir: %s\n', experLabel, experDir);
fprintf('Output dir: %s\n\n', outDir);

%% ==================== LOAD AND COMPUTE METRICS FROM RAW SHIFTS ====================
fprintf('Loading per-frame shift data and computing %d-minute metrics...\n', analysisMinutes);

% Load QC tables to know which files passed
C_qc = load_qc_table(controlDir);
E_qc = load_qc_table(experDir);

% Filter to QC_PASS only
C_qc = filter_pass(C_qc);
E_qc = filter_pass(E_qc);

fprintf('QC PASS files: %s = %d, %s = %d\n', controlLabel, height(C_qc), experLabel, height(E_qc));

% Compute metrics from raw shifts for first N minutes
MC = compute_metrics_from_shifts(controlDir, C_qc, controlLabel, analysisMinutes, pixelSize_um);
ME = compute_metrics_from_shifts(experDir, E_qc, experLabel, analysisMinutes, pixelSize_um);

nC = height(MC);
nE = height(ME);
fprintf('Files with sufficient data: %s = %d, %s = %d\n\n', controlLabel, nC, experLabel, nE);

if nC == 0 || nE == 0
    error('Insufficient data in one or both groups. Check that shifts CSVs exist and have enough frames.');
end

%% ==================== SAMPLE SIZE WARNINGS ====================
if nC < 3 || nE < 3
    warning('CRITICAL: n < 3 in one group (%s=%d, %s=%d). Results unreliable.', ...
        controlLabel, nC, experLabel, nE);
elseif nC < minSampleSize || nE < minSampleSize
    warning('CAUTION: n < %d in one group (%s=%d, %s=%d). Limited statistical power.', ...
        minSampleSize, controlLabel, nC, experLabel, nE);
end
if max(nC, nE) / max(min(nC, nE), 1) > 3
    warning('Sample size imbalance > 3:1 (%s=%d, %s=%d). Consider balanced designs.', ...
        controlLabel, nC, experLabel, nE);
end

% Duration consistency check
allMin = [MC.Minutes_analyzed; ME.Minutes_analyzed];
if std(allMin) / mean(allMin) > 0.20
    warning('Duration CV > 20%% (%.1f%%). Some recordings may be shorter than %d min.', ...
        100 * std(allMin) / mean(allMin), analysisMinutes);
end

% Save included file lists
ctrlSafe = sanitize_filename(controlLabel);
expSafe  = sanitize_filename(experLabel);
writetable(MC(:,{'File'}), fullfile(outDir, sprintf('included_files_%s.csv', ctrlSafe)));
writetable(ME(:,{'File'}), fullfile(outDir, sprintf('included_files_%s.csv', expSafe)));

%% ==================== STATISTICS ====================
S = make_summary_stats(MC, ME, controlLabel, experLabel);

% Add analysis metadata for traceability
S.AnalysisDate = repmat(string(datestr(now, 'yyyy-mm-dd HH:MM:SS')), height(S), 1);
S.RNGSeed = repmat(rngSeed, height(S), 1);
S.BootstrapIterations = repmat(10000, height(S), 1);
S.AnalysisWindow_minutes = repmat(analysisMinutes, height(S), 1);

writetable(S, fullfile(outDir, 'group_compare_summary.csv'));
fprintf('Wrote: group_compare_summary.csv\n\n');

% Also save the per-file metrics for transparency (all 6 internal metrics)
allMetrics = [MC; ME];
writetable(allMetrics, fullfile(outDir, 'per_file_metrics_first30min.csv'));
fprintf('Wrote: per_file_metrics_first30min.csv\n\n');

%% ==================== COLORS ====================
c1 = [0.12 0.47 0.71];  % Blue (control)
c2 = [1.00 0.50 0.05];  % Orange (experimental)

% Filename suffix
fnSuffix = sprintf('_%s_vs_%s_first%dmin', expSafe, ctrlSafe, analysisMinutes);

%% ==================== GENERATE FIGURES ====================
fprintf('Generating figures...\n');

% === 3 CORE BOX + SWARM PLOTS ===
plot_box_swarm(MC, ME, S, 'Mean_speed_um_per_s', ...
    ['Mean speed (' mu 'm/s)'], ...
    fullfile(outDir, ['mean_speed_um_per_s' fnSuffix]), ...
    c1, c2, controlLabel, experLabel, exportDPI, exportVector, 'linear', robustYLim, analysisMinutes);

plot_box_swarm(MC, ME, S, 'Median_step_um', ...
    ['Median step (' mu 'm)'], ...
    fullfile(outDir, ['median_step_um' fnSuffix]), ...
    c1, c2, controlLabel, experLabel, exportDPI, exportVector, 'linear', robustYLim, analysisMinutes);

plot_box_swarm(MC, ME, S, 'Jitter_ratio', ...
    'Jitter ratio', ...
    fullfile(outDir, ['jitter_ratio' fnSuffix]), ...
    c1, c2, controlLabel, experLabel, exportDPI, exportVector, 'log', false, analysisMinutes);

% === FOREST PLOT (Hedges' g, standardized) ===
plot_forest(S, fullfile(outDir, ['effects_forest' fnSuffix]), ...
    controlLabel, experLabel, exportDPI, exportVector, analysisMinutes);

% === TIMECOURSE OVERLAY ===
plot_timecourse(controlDir, experDir, fullfile(outDir, ['timecourse_overlay' fnSuffix]), ...
    c1, c2, controlLabel, experLabel, nC, nE, exportDPI, exportVector, analysisMinutes);

% === STATS TABLE (3 core metrics) ===
plot_stats_table(MC, ME, S, fullfile(outDir, ['stats_table' fnSuffix]), ...
    controlLabel, experLabel, exportDPI, exportVector, analysisMinutes);

% === CONCLUSIONS PANEL ===
plot_conclusions(S, fullfile(outDir, ['conclusions_panel' fnSuffix]), ...
    controlLabel, experLabel, exportDPI, exportVector, analysisMinutes);

% === POLAR DRIFT ANGLE ===
plot_polar_drift(MC, ME, fullfile(outDir, ['drift_angle_polar' fnSuffix]), ...
    c1, c2, controlLabel, experLabel, exportDPI, exportVector, analysisMinutes);

% === DRIFT VS SPEED SCATTER ===
plot_rate_comparison(MC, ME, fullfile(outDir, ['drift_vs_speed' fnSuffix]), ...
    c1, c2, controlLabel, experLabel, exportDPI, exportVector, analysisMinutes);

% === 3 CORE RANKED SAMPLE PLOTS ===
fprintf('Generating ranked sample plots...\n');
plot_ranked_samples(MC, ME, 'Mean_speed_um_per_s', ['Mean speed (' mu 'm/s)'], ...
    fullfile(outDir, ['ranked_mean_speed' fnSuffix]), ...
    c1, c2, controlLabel, experLabel, exportDPI, exportVector, analysisMinutes);

plot_ranked_samples(MC, ME, 'Median_step_um', ['Median step (' mu 'm)'], ...
    fullfile(outDir, ['ranked_median_step' fnSuffix]), ...
    c1, c2, controlLabel, experLabel, exportDPI, exportVector, analysisMinutes);

plot_ranked_samples(MC, ME, 'Jitter_ratio', 'Jitter ratio', ...
    fullfile(outDir, ['ranked_jitter_ratio' fnSuffix]), ...
    c1, c2, controlLabel, experLabel, exportDPI, exportVector, analysisMinutes);

% Create combined rankings CSV (3 core metrics)
create_ranked_csv(MC, ME, fullfile(outDir, ['sample_rankings' fnSuffix '.csv']), ...
    controlLabel, experLabel);

%% ==================== DONE ====================
fprintf('\nDone! Figures at %d DPI', exportDPI);
if exportVector, fprintf(' + PDF vectors'); end
fprintf('.\n');
fprintf('Analysis window: first %d minutes\n', analysisMinutes);
fprintf('Core metrics: Mean Speed, Median Step, Jitter Ratio\n\n');

% Open output folder
open_folder(outDir);
end

%% ========================================================================
%% ====================== DATA LOADING & METRICS ==========================
%% ========================================================================

function T = load_qc_table(folder)
T = table();
qcPath = fullfile(folder, 'motion_qc.csv');
if exist(qcPath, 'file')
    T = readtable(qcPath, 'VariableNamingRule', 'preserve');
    if ~ismember('File', T.Properties.VariableNames)
        vars = T.Properties.VariableNames;
        hit = find(strcmpi(vars, 'file') | contains(lower(vars), 'file'), 1);
        if ~isempty(hit), T.File = T.(vars{hit}); end
    end
    if ismember('File', T.Properties.VariableNames)
        T.File = string(T.File);
    end
end
end

function T = filter_pass(T)
if isempty(T), return; end
if ismember('QC_PASS', T.Properties.VariableNames)
    passIdx = T.QC_PASS == true | T.QC_PASS == 1;
    T = T(passIdx, :);
end
end

function M = compute_metrics_from_shifts(folder, qcTable, groupName, analysisMinutes, defaultPixelSize)
% Computes all 6 internal metrics from raw shift CSVs for the specified time window.
% All 6 are needed for derived plots (drift vs speed, polar drift).
M = table();
if isempty(qcTable), return; end

shiftsFiles = dir(fullfile(folder, 'S*_shifts.csv'));
if isempty(shiftsFiles)
    warning('No S*_shifts.csv files found in %s', folder);
    return;
end

passedFiles = qcTable.File;
passedStems = regexprep(passedFiles, '\.avi$', '', 'ignorecase');

files = {}; groups = {};
distance_traveled = []; net_displacement = []; drift_rate = [];
mean_speed = []; median_step = []; drift_angle = []; jitter_ratio = [];
frames_used = []; actual_minutes = [];

for i = 1:numel(shiftsFiles)
    csvPath = fullfile(shiftsFiles(i).folder, shiftsFiles(i).name);
    [~, stem] = fileparts(csvPath);
    stem = regexprep(stem, '_shifts$', '');
    
    if ~any(strcmpi(passedStems, stem)), continue; end
    
    try
        T = readtable(csvPath, 'VariableNamingRule', 'preserve');
    catch
        continue;
    end
    
    fps = 1;
    if ismember('fps_used', T.Properties.VariableNames), fps = T.fps_used(1); end
    
    px_um = defaultPixelSize;
    if ismember('px_um', T.Properties.VariableNames), px_um = T.px_um(1); end
    
    framesNeeded = round(analysisMinutes * 60 * fps);
    nFrames = height(T);
    
    if nFrames < framesNeeded * 0.5, continue; end
    
    framesToUse = min(nFrames, framesNeeded);
    T = T(1:framesToUse, :);
    actualMin = framesToUse / (60 * fps);
    
    if all(ismember({'dx_um', 'dy_um'}, T.Properties.VariableNames))
        dx_um = T.dx_um; dy_um = T.dy_um;
    elseif all(ismember({'dx_px', 'dy_px'}, T.Properties.VariableNames))
        dx_um = T.dx_px * px_um; dy_um = T.dy_px * px_um;
    else
        continue;
    end
    
    steps_um = hypot([0; diff(dx_um)], [0; diff(dy_um)]);
    dist = sum(steps_um, 'omitnan');
    
    win = max(3, 2*floor((60*fps)/2)+1);
    try
        dx_s = medfilt1(dx_um, win, 'omitnan', 'truncate');
        dy_s = medfilt1(dy_um, win, 'omitnan', 'truncate');
    catch
        dx_s = movmedian(dx_um, win, 'omitnan');
        dy_s = movmedian(dy_um, win, 'omitnan');
    end
    netDisp = hypot(dx_s(end)-dx_s(1), dy_s(end)-dy_s(1));
    
    duration_s = (framesToUse - 1) / max(1, fps);
    driftRate = netDisp / max(1e-9, duration_s);
    meanSpeed = dist / max(1e-9, duration_s);
    medStep = median(steps_um, 'omitnan');
    driftAngle = atan2d(dy_s(end)-dy_s(1), dx_s(end)-dx_s(1));
    jitRatio = dist / max(netDisp, 1e-12);
    
    files{end+1} = [stem '.avi'];
    groups{end+1} = groupName;
    distance_traveled(end+1) = dist;
    net_displacement(end+1) = netDisp;
    drift_rate(end+1) = driftRate;
    mean_speed(end+1) = meanSpeed;
    median_step(end+1) = medStep;
    drift_angle(end+1) = driftAngle;
    jitter_ratio(end+1) = jitRatio;
    frames_used(end+1) = framesToUse;
    actual_minutes(end+1) = actualMin;
end

if ~isempty(files)
    M = table(files(:), groups(:), distance_traveled(:), net_displacement(:), ...
        drift_rate(:), mean_speed(:), median_step(:), drift_angle(:), jitter_ratio(:), ...
        frames_used(:), actual_minutes(:), ...
        'VariableNames', {'File', 'Group', 'Distance_traveled_um', 'Net_displacement_um', ...
        'Drift_rate_um_per_s', 'Mean_speed_um_per_s', 'Median_step_um', 'Drift_angle_deg', 'Jitter_ratio', ...
        'Frames_analyzed', 'Minutes_analyzed'});
    M.File = string(M.File);
    M.Group = string(M.Group);
end
end

%% ========================================================================
%% ============================ STATISTICS ================================
%% ========================================================================

function S = make_summary_stats(MC, ME, ctrlLabel, expLabel)
% Computes statistics for all 6 internal metrics.
% The 3 core reported metrics are: Mean_speed, Median_step, Jitter_ratio.
% All 6 are kept in the table for CSV export and derived plots.
metrics = {'Distance_traveled_um', 'Net_displacement_um', 'Drift_rate_um_per_s', ...
           'Mean_speed_um_per_s', 'Median_step_um', 'Jitter_ratio'};
pretty  = {'Distance traveled', 'Net displacement', 'Drift rate', ...
           'Mean speed', 'Median step', 'Jitter ratio'};

nB = 10000; nM = numel(metrics);

MetricVar = metrics(:); Metric = pretty(:);
N_Control = nan(nM, 1); Mean_Control = nan(nM, 1); Median_Control = nan(nM, 1);
SD_Control = nan(nM, 1); SEM_Control = nan(nM, 1);
N_Experimental = nan(nM, 1); Mean_Experimental = nan(nM, 1); Median_Experimental = nan(nM, 1);
SD_Experimental = nan(nM, 1); SEM_Experimental = nan(nM, 1);
MeanDiff_ExpMinusCtrl = nan(nM, 1); PctChange = nan(nM, 1);
BootCI_lo = nan(nM, 1); BootCI_hi = nan(nM, 1);
P_Welch = nan(nM, 1); P_MannWhitney = nan(nM, 1); P_Permutation = nan(nM, 1);
Hedges_g = nan(nM, 1);
BootCI_g_lo = nan(nM, 1);
BootCI_g_hi = nan(nM, 1);

for i = 1:nM
    xc = MC.(metrics{i}); xc = xc(isfinite(xc));
    xe = ME.(metrics{i}); xe = xe(isfinite(xe));
    nc = numel(xc); ne = numel(xe);
    N_Control(i) = nc; N_Experimental(i) = ne;
    
    if nc > 0
        Mean_Control(i) = mean(xc); Median_Control(i) = median(xc);
        SD_Control(i) = std(xc); SEM_Control(i) = std(xc) / sqrt(nc);
    end
    if ne > 0
        Mean_Experimental(i) = mean(xe); Median_Experimental(i) = median(xe);
        SD_Experimental(i) = std(xe); SEM_Experimental(i) = std(xe) / sqrt(ne);
    end
    
    if nc < 2 || ne < 2, continue; end
    
    MeanDiff_ExpMinusCtrl(i) = mean(xe) - mean(xc);
    
    % Percent change
    if abs(Mean_Control(i)) > 1e-12
        PctChange(i) = ((mean(xe) - mean(xc)) / abs(Mean_Control(i))) * 100;
    end
    
    P_Welch(i) = welch_ttest(xc, xe);
    
    try
        P_MannWhitney(i) = ranksum(xc, xe);
    catch
        P_MannWhitney(i) = NaN;
    end
    
    % Bootstrap CI for mean difference
    diffs = nan(nB, 1);
    for b = 1:nB
        diffs(b) = mean(xe(randi(ne, ne, 1))) - mean(xc(randi(nc, nc, 1)));
    end
    BootCI_lo(i) = quantile(diffs, 0.025);
    BootCI_hi(i) = quantile(diffs, 0.975);
    
    % Permutation test
    pool = [xc; xe];
    diff_obs = abs(mean(xe) - mean(xc));
    count = 0;
    for b = 1:nB
        idx = randperm(numel(pool));
        if abs(mean(pool(idx(1:ne))) - mean(pool(idx(ne+1:end)))) >= diff_obs
            count = count + 1;
        end
    end
    P_Permutation(i) = (count + 1) / (nB + 1);
    
    % Hedges' g (bias-corrected Cohen's d)
    sp = sqrt(((nc-1)*var(xc) + (ne-1)*var(xe)) / (nc + ne - 2));
    if sp > 0
        d = (mean(xe) - mean(xc)) / sp;
        J = 1 - 3 / (4*(nc + ne) - 9);
        Hedges_g(i) = J * d;
    end
    
    % Bootstrap CI for Hedges' g (for forest plot)
    gBoot = nan(nB, 1);
    for b = 1:nB
        xc_b = xc(randi(nc, nc, 1));
        xe_b = xe(randi(ne, ne, 1));
        sp_b = sqrt(((nc-1)*var(xc_b) + (ne-1)*var(xe_b)) / (nc + ne - 2));
        if sp_b > 0
            gBoot(b) = J * (mean(xe_b) - mean(xc_b)) / sp_b;
        end
    end
    gBoot = gBoot(isfinite(gBoot));
    if ~isempty(gBoot)
        BootCI_g_lo(i) = quantile(gBoot, 0.025);
        BootCI_g_hi(i) = quantile(gBoot, 0.975);
    end
end

P_FDR = fdr_bh(P_Permutation);

S = table(MetricVar, Metric, ...
          N_Control, Mean_Control, Median_Control, SD_Control, SEM_Control, ...
          N_Experimental, Mean_Experimental, Median_Experimental, SD_Experimental, SEM_Experimental, ...
          MeanDiff_ExpMinusCtrl, PctChange, BootCI_lo, BootCI_hi, ...
          P_Welch, P_MannWhitney, P_Permutation, P_FDR, Hedges_g, BootCI_g_lo, BootCI_g_hi);
S.ControlLabel = repmat(string(ctrlLabel), nM, 1);
S.ExperLabel = repmat(string(expLabel), nM, 1);
end

function p = welch_ttest(x, y)
mx = mean(x); my = mean(y);
vx = var(x); vy = var(y);
nx = numel(x); ny = numel(y);
se2 = vx/nx + vy/ny;
if se2 <= 0, p = 1; return; end
t = (my - mx) / sqrt(se2);
df = (se2^2) / ((vx^2)/((nx^2)*(nx-1) + eps) + (vy^2)/((ny^2)*(ny-1) + eps) + eps);
p = 2 * tcdf(-abs(t), max(df, 1));
end

function q = fdr_bh(p)
p = p(:); m = numel(p);
nanMask = isnan(p); p(nanMask) = 1;
[ps, idx] = sort(p);
q = nan(m, 1);
for k = m:-1:1
    if k == m
        q(idx(k)) = ps(k);
    else
        q(idx(k)) = min(q(idx(k+1)), ps(k) * m / k);
    end
end
q = min(q, 1);
q(nanMask) = NaN;
end

%% ========================================================================
%% ============================== PLOTTING ================================
%% ========================================================================

function plot_box_swarm(MC, ME, S, field, ylab, pathBase, c1, c2, ctrlLabel, expLabel, dpi, vec, scaleMode, robustY, analysisMin)
if ~ismember(field, MC.Properties.VariableNames) || ~ismember(field, ME.Properties.VariableNames)
    fprintf('  Skipped: %s (not found)\n', field);
    return;
end

xc = MC.(field); xc = xc(isfinite(xc));
xe = ME.(field); xe = xe(isfinite(xe));
nc = numel(xc); ne = numel(xe);
if nc == 0 || ne == 0
    fprintf('  Skipped: %s (empty group)\n', field);
    return;
end

useLog = strcmpi(scaleMode, 'log');
if useLog
    allData = [xc; xe];
    minPos = min(allData(allData > 0));
    if isempty(minPos), minPos = 1e-6; end
    epsVal = minPos * 0.1;
    nZerosFixed = sum(xc <= 0) + sum(xe <= 0);
    xc(xc <= 0) = epsVal;
    xe(xe <= 0) = epsVal;
else
    nZerosFixed = 0;
end

fig = figure('Color', 'w', 'Position', [100 100 700 420], 'Visible', 'off');
allData = [xc(:); xe(:)];
grp = [ones(nc, 1); 2*ones(ne, 1)];

boxplot(allData, grp, 'Labels', {ctrlLabel, expLabel}, 'Symbol', '', 'Widths', 0.5);
hold on;

h = findobj(gca, 'Tag', 'Box');
for j = 1:length(h)
    patch(get(h(j), 'XData'), get(h(j), 'YData'), [0.85 0.85 0.85], ...
        'FaceAlpha', 0.5, 'EdgeColor', [0.3 0.3 0.3], 'LineWidth', 1.2);
end

jw = 0.15;
scatter(1 + jw*(rand(nc,1)-0.5), xc, 55, c1, 'filled', 'MarkerEdgeColor', [0.15 0.15 0.15], 'LineWidth', 0.6);
scatter(2 + jw*(rand(ne,1)-0.5), xe, 55, c2, 'filled', 'MarkerEdgeColor', [0.15 0.15 0.15], 'LineWidth', 0.6);

if useLog
    set(gca, 'YScale', 'log');
    yl = ylim;
    ylim([yl(1)*0.8, yl(2)*1.4]);
end

outlierNote = '';
if robustY && ~useLog && ~isempty(allData)
    q1 = prctile(allData, 25);
    q3 = prctile(allData, 75);
    iqr_val = q3 - q1;
    upperFence = q3 + 1.5 * iqr_val;
    nOut = sum(allData > upperFence);
    if nOut > 0
        ylim([0, upperFence * 1.25]);
        outlierNote = sprintf('%d outlier%s clipped', nOut, ternary(nOut > 1, 's', ''));
    end
end

sigStar = '';
pValNote = '';
metricIdx = find(strcmp(S.MetricVar, field), 1);
if ~isempty(metricIdx)
    pPerm = S.P_Permutation(metricIdx);
    pFDR = S.P_FDR(metricIdx);
    if isfinite(pFDR)
        if pFDR < 0.001,     sigStar = '***';
        elseif pFDR < 0.01,  sigStar = '**';
        elseif pFDR < 0.05,  sigStar = '*';
        end
        pValNote = sprintf('p = %s, q_{FDR} = %s', p_fmt(pPerm), p_fmt(pFDR));
    end
end

if ~isempty(sigStar)
    yl = ylim;
    if useLog
        starY = 10^(log10(yl(2)) * 0.90);
        bracketY = 10^(log10(yl(2)) * 0.85);
    else
        starY = yl(2) * 0.94;
        bracketY = yl(2) * 0.88;
    end
    line([1 2], [bracketY bracketY], 'Color', 'k', 'LineWidth', 1.5);
    line([1 1], [bracketY bracketY*0.97], 'Color', 'k', 'LineWidth', 1.5);
    line([2 2], [bracketY bracketY*0.97], 'Color', 'k', 'LineWidth', 1.5);
    text(1.5, starY, sigStar, 'FontSize', 18, 'FontWeight', 'bold', 'HorizontalAlignment', 'center');
end

ylabel(ylab, 'FontSize', 12, 'FontWeight', 'bold');
title(sprintf('%s (first %d min)', ylab, analysisMin), 'FontSize', 13, 'FontWeight', 'bold');
set(gca, 'FontSize', 11, 'FontName', 'Arial', 'Box', 'off', 'LineWidth', 1.2, ...
    'TickDir', 'out', 'TickLength', [0.02 0.02], 'XTickLabelRotation', 0);

h1 = plot(nan, nan, 'o', 'MarkerFaceColor', c1, 'MarkerEdgeColor', [0.15 0.15 0.15], 'MarkerSize', 8);
h2 = plot(nan, nan, 'o', 'MarkerFaceColor', c2, 'MarkerEdgeColor', [0.15 0.15 0.15], 'MarkerSize', 8);
leg = legend([h1 h2], {sprintf('%s (n=%d)', ctrlLabel, nc), sprintf('%s (n=%d)', expLabel, ne)}, ...
    'Location', 'northeastoutside', 'FontSize', 9);
set(leg, 'Box', 'off');
legPos = get(leg, 'Position');
set(leg, 'Position', [legPos(1)-0.03, legPos(2), legPos(3), legPos(4)]);

noteY = 0.02;
if useLog && nZerosFixed > 0
    text(0.02, noteY, sprintf('Log scale; %d zeros adjusted', nZerosFixed), ...
        'Units', 'normalized', 'FontSize', 8, 'Color', [0.5 0.5 0.5]);
    noteY = noteY + 0.04;
end
if ~isempty(outlierNote)
    text(0.02, noteY, outlierNote, 'Units', 'normalized', 'FontSize', 8, 'Color', [0.5 0.3 0.3]);
    noteY = noteY + 0.04;
end
if ~isempty(pValNote)
    text(0.02, noteY, pValNote, 'Units', 'normalized', 'FontSize', 9, 'Color', [0.2 0.2 0.5], 'FontWeight', 'bold');
end

hold off;
save_figure(fig, [pathBase '.png'], dpi, vec, pathBase);
end

function plot_polar_drift(MC, ME, pathBase, c1, c2, ctrlLabel, expLabel, dpi, vec, analysisMin)
thC = MC.Drift_angle_deg; thC = thC(isfinite(thC));
thE = ME.Drift_angle_deg; thE = thE(isfinite(thE));
nc = numel(thC); ne = numel(thE);

if nc == 0 && ne == 0
    fprintf('  Skipped: drift_angle_polar (no valid angles)\n');
    return;
end

fig = figure('Color', 'w', 'Position', [100 100 650 480], 'Visible', 'off');
ax = polaraxes;
hold(ax, 'on');

toRad = @(d) d * pi / 180;

if nc > 0
    polarhistogram(ax, toRad(thC), 12, 'Normalization', 'probability', ...
        'FaceColor', c1, 'FaceAlpha', 0.6, 'EdgeColor', c1*0.6, 'LineWidth', 1.2, ...
        'DisplayName', sprintf('%s (n=%d)', ctrlLabel, nc));
end
if ne > 0
    polarhistogram(ax, toRad(thE), 12, 'Normalization', 'probability', ...
        'FaceColor', c2, 'FaceAlpha', 0.6, 'EdgeColor', c2*0.6, 'LineWidth', 1.2, ...
        'DisplayName', sprintf('%s (n=%d)', expLabel, ne));
end

leg = legend(ax, 'Location', 'northeastoutside', 'FontSize', 10);
set(leg, 'Box', 'off');
title(ax, sprintf('Net drift direction (first %d min)', analysisMin), 'FontSize', 13, 'FontWeight', 'bold');
ax.FontSize = 10;
ax.FontName = 'Arial';

save_figure(fig, [pathBase '.png'], dpi, vec, pathBase);
end

function plot_timecourse(ctrlDir, expDir, pathBase, c1, c2, ctrlLabel, expLabel, nC, nE, dpi, vec, analysisMin)
tcC = load_timecourse(ctrlDir);
tcE = load_timecourse(expDir);

if isempty(tcC) && isempty(tcE)
    fprintf('  Skipped: timecourse (no group_timecourse.csv found)\n');
    return;
end

mu = char(181);
pm = char(177);

fig = figure('Color', 'w', 'Position', [100 100 680 420], 'Visible', 'off');
hold on;

maxN_C = nC; maxN_E = nE;

if ~isempty(tcC)
    x = tcC.minute;
    validIdx = x <= analysisMin;
    x = x(validIdx);
    y = tcC.mean_perMinuteMedian_um(validIdx);
    e = tcC.sem_perMinuteMedian_um(validIdx);
    fill([x; flipud(x)], [y-e; flipud(y+e)], c1, 'FaceAlpha', 0.25, 'EdgeColor', 'none', 'HandleVisibility', 'off');
    if ismember('n_files_active', tcC.Properties.VariableNames)
        maxN_C = max(tcC.n_files_active(validIdx));
    end
    plot(x, y, '-', 'Color', c1, 'LineWidth', 2.5, 'DisplayName', sprintf('%s (n=%d)', ctrlLabel, maxN_C));
end

if ~isempty(tcE)
    x = tcE.minute;
    validIdx = x <= analysisMin;
    x = x(validIdx);
    y = tcE.mean_perMinuteMedian_um(validIdx);
    e = tcE.sem_perMinuteMedian_um(validIdx);
    fill([x; flipud(x)], [y-e; flipud(y+e)], c2, 'FaceAlpha', 0.25, 'EdgeColor', 'none', 'HandleVisibility', 'off');
    if ismember('n_files_active', tcE.Properties.VariableNames)
        maxN_E = max(tcE.n_files_active(validIdx));
    end
    plot(x, y, '-', 'Color', c2, 'LineWidth', 2.5, 'DisplayName', sprintf('%s (n=%d)', expLabel, maxN_E));
end

xlabel('Time (min)', 'FontSize', 12, 'FontWeight', 'bold');
ylabel(['Per-minute median step (' mu 'm)'], 'FontSize', 12, 'FontWeight', 'bold');
title(['Motion over time (mean ' pm ' SEM)'], 'FontSize', 13, 'FontWeight', 'bold');
leg = legend('Location', 'northeast', 'FontSize', 10);
set(leg, 'Box', 'off');
set(gca, 'FontSize', 11, 'FontName', 'Arial', 'Box', 'off', 'LineWidth', 1.2, 'TickDir', 'out');
xlim([0 analysisMin]);
hold off;

save_figure(fig, [pathBase '.png'], dpi, vec, pathBase);
end

function tc = load_timecourse(folder)
tc = [];
tcPath = fullfile(folder, 'group_timecourse.csv');
if ~exist(tcPath, 'file'), return; end

T = readtable(tcPath, 'VariableNamingRule', 'preserve');
req = {'minute', 'mean_perMinuteMedian_um', 'sem_perMinuteMedian_um'};
if all(ismember(req, T.Properties.VariableNames))
    tc = T;
end
end

function plot_forest(S, pathBase, ctrlLabel, expLabel, dpi, vec, analysisMin)
% Forest plot using STANDARDIZED Hedges' g (not raw mean differences)
% so all metrics are on the same scale regardless of units.
% Only plots the 3 core reported metrics.
coreIdx = find(ismember(S.MetricVar, {'Mean_speed_um_per_s', 'Median_step_um', 'Jitter_ratio'}));
S = S(coreIdx, :);
k = height(S);
if k == 0, return; end

% Sort by absolute effect size
[~, ord] = sort(abs(S.Hedges_g), 'descend');
S = S(ord, :);

x  = S.Hedges_g;
lo = S.BootCI_g_lo;
hi = S.BootCI_g_hi;
pFDR = S.P_FDR;
y  = (1:k)';

fig = figure('Color', 'w', 'Position', [100 100 820 300], 'Visible', 'off');
hold on;

% Negligible effect zone (|g| < 0.2)
fill([-0.2 0.2 0.2 -0.2], [0 0 k+1 k+1], [0.93 0.93 0.93], ...
    'EdgeColor', 'none', 'FaceAlpha', 0.5, 'HandleVisibility', 'off');

for i = 1:k
    if isfinite(lo(i)) && isfinite(hi(i))
        lineCol = [0.4 0.4 0.4];
        if pFDR(i) < 0.05, lineCol = [0.1 0.6 0.2]; end
        line([lo(i) hi(i)], [y(i) y(i)], 'Color', lineCol, 'LineWidth', 2.5);
        % CI caps
        line([lo(i) lo(i)], [y(i)-0.15 y(i)+0.15], 'Color', lineCol, 'LineWidth', 1.5);
        line([hi(i) hi(i)], [y(i)-0.15 y(i)+0.15], 'Color', lineCol, 'LineWidth', 1.5);
    end
end

for i = 1:k
    if pFDR(i) < 0.05
        scatter(x(i), y(i), 110, [0.1 0.6 0.2], 'filled', 'MarkerEdgeColor', 'w', 'LineWidth', 1.5);
    else
        scatter(x(i), y(i), 100, [0.35 0.35 0.35], 'filled', 'MarkerEdgeColor', 'w', 'LineWidth', 1.5);
    end
end

xline(0, 'k--', 'LineWidth', 1.5);

% Auto x-limits with padding
allX = [x; lo; hi];
allX = allX(isfinite(allX));
if isempty(allX), allX = [-1 1]; end
xr = max(allX) - min(allX);
if xr == 0, xr = 1; end
xlims = [min(allX) - 0.15*xr, max(allX) + 0.40*xr];
xlim(xlims);

set(gca, 'YTick', y, 'YTickLabel', cellstr(S.Metric), 'FontSize', 10, 'FontName', 'Arial');
ylim([0.3, k + 0.7]);

% Annotations: g value and CI on right side
for i = 1:k
    if isfinite(x(i)) && isfinite(lo(i)) && isfinite(hi(i))
        labelTxt = sprintf('g=%.2f [%.2f, %.2f]', x(i), lo(i), hi(i));
        if pFDR(i) < 0.05
            labelTxt = [labelTxt '  *'];
            txtCol = [0.1 0.6 0.2];
        else
            txtCol = [0.4 0.4 0.4];
        end
        text(xlims(2) - 0.02*xr, y(i), labelTxt, 'FontSize', 9, 'Color', txtCol, 'HorizontalAlignment', 'right');
    end
end

xlabel('Hedges'' g (standardized effect size)', 'FontSize', 12, 'FontWeight', 'bold');
title(sprintf('Effect sizes with 95%% Bootstrap CI (first %d min)', analysisMin), 'FontSize', 13, 'FontWeight', 'bold');
set(gca, 'Box', 'off', 'LineWidth', 1.2, 'TickDir', 'out');

% Direction labels
text(0.02, 0.97, sprintf('%s lower', expLabel), 'Units', 'normalized', 'FontSize', 8, 'Color', [0.4 0.4 0.4]);
text(0.55, 0.97, sprintf('%s higher', expLabel), 'Units', 'normalized', 'FontSize', 8, 'Color', [0.4 0.4 0.4]);
text(0.02, 0.02, 'Green = q_{FDR} < 0.05 | Gray zone = negligible (|g|<0.2)', ...
    'Units', 'normalized', 'FontSize', 8, 'Color', [0.4 0.4 0.4]);

hold off;
save_figure(fig, [pathBase '.png'], dpi, vec, pathBase);
end

function plot_rate_comparison(MC, ME, pathBase, c1, c2, ctrlLabel, expLabel, dpi, vec, analysisMin)
mu = char(181);

if ~ismember('Drift_rate_um_per_s', MC.Properties.VariableNames)
    fprintf('  Skipped: rate comparison (missing data)\n');
    return;
end

drC = MC.Drift_rate_um_per_s;
drE = ME.Drift_rate_um_per_s;

durC = MC.Minutes_analyzed * 60;
durE = ME.Minutes_analyzed * 60;
msC = MC.Distance_traveled_um ./ durC;
msE = ME.Distance_traveled_um ./ durE;

validC = isfinite(drC) & isfinite(msC);
validE = isfinite(drE) & isfinite(msE);

drC = drC(validC); msC = msC(validC);
drE = drE(validE); msE = msE(validE);

nC = numel(drC);
nE = numel(drE);

if nC == 0 && nE == 0
    fprintf('  Skipped: rate comparison (no valid data)\n');
    return;
end

fig = figure('Color', 'w', 'Position', [100 100 720 500], 'Visible', 'off');
hold on;

if nC > 0
    scatter(msC, drC, 80, c1, 'filled', 'MarkerEdgeColor', 'w', 'LineWidth', 0.8, ...
        'MarkerFaceAlpha', 0.8);
end
if nE > 0
    scatter(msE, drE, 80, c2, 'filled', 'MarkerEdgeColor', 'w', 'LineWidth', 0.8, ...
        'MarkerFaceAlpha', 0.8);
end

allMS = [msC; msE];
allDR = [drC; drE];
maxMS = max(allMS); if isempty(maxMS) || maxMS == 0, maxMS = 1; end
maxDR = max(allDR); if isempty(maxDR) || maxDR == 0, maxDR = 1; end

xMax = maxMS * 1.15;
yMax = maxDR * 1.15;
lineMax = min(xMax, yMax);
plot([0 lineMax], [0 lineMax], 'k--', 'LineWidth', 1.5);

xlim([0 xMax]);
ylim([0 yMax]);

xlabel(['Mean Speed (' mu 'm/s)'], 'FontSize', 12, 'FontWeight', 'bold');
ylabel(['Drift Rate (' mu 'm/s)'], 'FontSize', 12, 'FontWeight', 'bold');
title(sprintf('Movement Pattern (first %d min)', analysisMin), 'FontSize', 14, 'FontWeight', 'bold');

h1 = scatter(nan, nan, 80, c1, 'filled', 'MarkerEdgeColor', 'w');
h2 = scatter(nan, nan, 80, c2, 'filled', 'MarkerEdgeColor', 'w');
h3 = plot(nan, nan, 'k--', 'LineWidth', 1.5);
leg = legend([h1 h2 h3], {sprintf('%s (n=%d)', ctrlLabel, nC), sprintf('%s (n=%d)', expLabel, nE), 'Identity'}, ...
    'Location', 'northeastoutside', 'FontSize', 10);
set(leg, 'Box', 'off');

annotation('textbox', [0.55 0.15 0.35 0.12], ...
    'String', {'Below line: jittering/wandering', 'On line: straight drift'}, ...
    'FontSize', 9, 'FontName', 'Arial', 'EdgeColor', [0.7 0.7 0.7], ...
    'BackgroundColor', [1 1 1 0.9], 'FitBoxToText', 'on');

set(gca, 'FontSize', 11, 'FontName', 'Arial', 'Box', 'off', 'LineWidth', 1.2, 'TickDir', 'out');

hold off;
save_figure(fig, [pathBase '.png'], dpi, vec, pathBase);
end

function plot_stats_table(MC, ME, S, pathBase, ctrlLabel, expLabel, dpi, vec, analysisMin)
mu = char(181);
% Only 3 core metrics
metrics = {'Mean_speed_um_per_s', 'Median_step_um', 'Jitter_ratio'};
pretty  = {'Mean speed', 'Median step', 'Jitter ratio'};
units   = {[mu '/s'], mu, '-'};

fig = figure('Color', 'w', 'Position', [100 100 1050 300], 'Visible', 'off');
ax = axes('Position', [0.02 0.02 0.96 0.96]);
set(ax, 'XLim', [0 1], 'YLim', [0 1], 'Visible', 'off');
hold on;

text(0.5, 0.95, sprintf('Descriptive Statistics (first %d min): %s vs %s', analysisMin, expLabel, ctrlLabel), ...
    'FontSize', 14, 'FontWeight', 'bold', 'HorizontalAlignment', 'center');

cols = [0.01, 0.16, 0.30, 0.52, 0.64, 0.86];
fs = 10;
y = 0.78;

text(cols(1), y, 'Metric', 'FontWeight', 'bold', 'FontSize', fs);
text(cols(2), y, sprintf('%s (n)', ctrlLabel), 'FontWeight', 'bold', 'FontSize', fs);
text(cols(3), y, 'Mean / Median / SD', 'FontWeight', 'bold', 'FontSize', fs);
text(cols(4), y, sprintf('%s (n)', expLabel), 'FontWeight', 'bold', 'FontSize', fs);
text(cols(5), y, 'Mean / Median / SD', 'FontWeight', 'bold', 'FontSize', fs);
text(cols(6), y, 'p (q_{FDR})', 'FontWeight', 'bold', 'FontSize', fs);

line([0.01 0.99], [y-0.04 y-0.04], 'Color', [0.6 0.6 0.6], 'LineWidth', 1);

yy = y - 0.16;
rowStep = 0.16;
for i = 1:numel(metrics)
    if ~ismember(metrics{i}, MC.Properties.VariableNames), continue; end
    
    xc = MC.(metrics{i}); xc = xc(isfinite(xc));
    xe = ME.(metrics{i}); xe = xe(isfinite(xe));
    
    if isempty(xc) && isempty(xe), continue; end
    
    muC = mean(xc); mdC = median(xc); sdC = std(xc);
    muE = mean(xe); mdE = median(xe); sdE = std(xe);
    
    metricIdx = find(strcmp(S.MetricVar, metrics{i}), 1);
    if ~isempty(metricIdx) && isfinite(S.P_Permutation(metricIdx))
        pPerm = S.P_Permutation(metricIdx);
        pFDR = S.P_FDR(metricIdx);
        pStr = sprintf('%s (%s)', p_fmt(pPerm), p_fmt(pFDR));
        if pFDR < 0.05
            pCol = [0.1 0.6 0.2];
            pStr = [pStr ' *'];
        else
            pCol = [0.3 0.3 0.3];
        end
    else
        pStr = 'N/A';
        pCol = [0.5 0.5 0.5];
    end
    
    metricStr = sprintf('%s (%sm)', pretty{i}, units{i});
    text(cols(1), yy, metricStr, 'FontSize', fs-1);
    text(cols(2), yy, sprintf('%d', numel(xc)), 'FontSize', fs-1);
    text(cols(3), yy, sprintf('%s / %s / %s', smart_fmt(muC), smart_fmt(mdC), smart_fmt(sdC)), 'FontSize', fs-1);
    text(cols(4), yy, sprintf('%d', numel(xe)), 'FontSize', fs-1);
    text(cols(5), yy, sprintf('%s / %s / %s', smart_fmt(muE), smart_fmt(mdE), smart_fmt(sdE)), 'FontSize', fs-1);
    text(cols(6), yy, pStr, 'FontSize', fs-1, 'Color', pCol, 'FontWeight', 'bold');
    
    yy = yy - rowStep;
end

text(0.01, 0.10, 'p = permutation test (B=10,000); q_{FDR} = Benjamini-Hochberg corrected; * = q < 0.05', ...
    'FontSize', 8, 'Color', [0.4 0.4 0.4]);

save_figure(fig, [pathBase '.png'], dpi, vec, pathBase);
end

%% ========================================================================
%% ================ CONCLUSIONS (CLEAN LAYOUT - FIXED) ====================
%% ========================================================================

function plot_conclusions(S, pathBase, ctrlLabel, expLabel, dpi, vec, analysisMin)
% Only show 3 core reported metrics in conclusions
coreIdx = find(ismember(S.MetricVar, {'Mean_speed_um_per_s', 'Median_step_um', 'Jitter_ratio'}));
S = S(coreIdx, :);
nM = height(S);
if nM == 0, return; end

figH = max(550, 120 + nM * 150);
fig = figure('Color', 'w', 'Position', [100 100 1100 figH], 'Visible', 'off');
ax = axes('Position', [0.03 0.03 0.94 0.94]);
set(ax, 'XLim', [0 1], 'YLim', [0 1], 'Visible', 'off');
hold on;

% Title
text(0.5, 0.97, sprintf('Statistical Conclusions: %s vs %s', expLabel, ctrlLabel), ...
    'FontSize', 15, 'FontWeight', 'bold', 'HorizontalAlignment', 'center');
text(0.5, 0.93, sprintf('Analysis window: first %d minutes | 3 Core Metrics', analysisMin), ...
    'FontSize', 11, 'Color', [0.3 0.3 0.5], 'HorizontalAlignment', 'center');

% Layout: divide vertical space between title area, metrics, summary, footer
usableTop = 0.88;
usableBot = 0.12;
summaryH = 0.10;
metricH = (usableTop - usableBot - summaryH) / nM;
lineH = metricH / 8;

leftM = 0.02;
yy = usableTop;

isLowerBetter = @(name) contains(lower(name), ["distance", "step", "jitter", "drift", "displacement", "speed", "variance"]);

for i = 1:nM
    metric = S.Metric{i};
    d = S.MeanDiff_ExpMinusCtrl(i);
    pPerm = S.P_Permutation(i);
    pFDR = S.P_FDR(i);
    hg = S.Hedges_g(i);
    ci_lo = S.BootCI_lo(i);
    ci_hi = S.BootCI_hi(i);
    pMW = S.P_MannWhitney(i);
    pctChg = S.PctChange(i);
    
    % Metric name with significance indicator
    if isfinite(pFDR) && pFDR < 0.05
        metricDisplay = [metric '  *'];
        metricCol = [0.1 0.55 0.2];
    else
        metricDisplay = metric;
        metricCol = [0.1 0.1 0.1];
    end
    text(leftM, yy, metricDisplay, 'FontSize', 12, 'FontWeight', 'bold', 'Color', metricCol);
    
    if isfinite(d) && isfinite(ci_lo) && isfinite(ci_hi) && isfinite(hg)
        % LINE 1: Mean diff + CI
        effTxt = sprintf('Mean difference = %s, 95%% CI [%s, %s]', ...
            smart_fmt(d), smart_fmt(ci_lo), smart_fmt(ci_hi));
        text(leftM + 0.02, yy - lineH, effTxt, 'FontSize', 9, 'Color', [0.2 0.2 0.2]);
        
        % LINE 2: Hedges' g + % change
        esLabel = effect_size_label(hg);
        if isfinite(pctChg)
            esTxt = sprintf('Hedges'' g = %.2f (%s effect), %.1f%% change', hg, esLabel, pctChg);
        else
            esTxt = sprintf('Hedges'' g = %.2f (%s effect)', hg, esLabel);
        end
        if abs(hg) >= 0.8
            esCol = [0.1 0.5 0.1];
        elseif abs(hg) >= 0.5
            esCol = [0.6 0.4 0];
        else
            esCol = [0.4 0.4 0.4];
        end
        text(leftM + 0.02, yy - 2*lineH, esTxt, 'FontSize', 9, 'Color', esCol, 'FontWeight', 'bold');
        
        % LINE 3: CI interpretation
        ciExcludesZero = (ci_lo > 0) || (ci_hi < 0);
        if ciExcludesZero
            ciInterpret = '95% CI excludes zero: statistically significant';
            ciCol = [0.1 0.55 0.2];
        else
            ciInterpret = '95% CI includes zero: not statistically significant';
            ciCol = [0.5 0.5 0.5];
        end
        text(leftM + 0.02, yy - 3*lineH, ciInterpret, 'FontSize', 9, 'Color', ciCol);
        
        % LINE 4: Direction + practical meaning
        if d < 0
            dirTxt = sprintf('Lower in %s', expLabel);
            if isLowerBetter(metric)
                pracTxt = [dirTxt ' (favorable - reduced motion artifact potential)'];
                pracCol = [0.1 0.55 0.2];
            else
                pracTxt = dirTxt;
                pracCol = [0.4 0.4 0.4];
            end
        else
            dirTxt = sprintf('Higher in %s', expLabel);
            if isLowerBetter(metric)
                pracTxt = [dirTxt ' (unfavorable - increased motion artifact potential)'];
                pracCol = [0.7 0.2 0.2];
            else
                pracTxt = dirTxt;
                pracCol = [0.4 0.4 0.4];
            end
        end
        text(leftM + 0.02, yy - 4*lineH, pracTxt, 'FontSize', 9, 'Color', pracCol);
        
        % LINE 5: Precision assessment
        ciWidth = ci_hi - ci_lo;
        if abs(d) > 0
            ciRatio = ciWidth / abs(d);
            if ciRatio < 1
                precTxt = 'Precision: HIGH (CI width < effect size)';
                precCol = [0.1 0.55 0.2];
            elseif ciRatio < 2
                precTxt = 'Precision: MODERATE';
                precCol = [0.6 0.4 0];
            else
                precTxt = 'Precision: LOW (wide CI relative to effect)';
                precCol = [0.7 0.2 0.2];
            end
        else
            precTxt = 'Precision: N/A (zero effect)';
            precCol = [0.5 0.5 0.5];
        end
        text(leftM + 0.02, yy - 5*lineH, precTxt, 'FontSize', 8, 'Color', precCol);
        
        % LINE 6: P-values
        pLine = sprintf('p_{MW} = %s, p_{perm} = %s, q_{FDR} = %s', p_fmt(pMW), p_fmt(pPerm), p_fmt(pFDR));
        text(leftM + 0.02, yy - 6*lineH, pLine, 'FontSize', 8, 'Color', [0.4 0.4 0.4]);
        
    else
        text(leftM + 0.02, yy - 2*lineH, 'Insufficient data', 'FontSize', 9, 'Color', [0.5 0.5 0.5]);
    end
    
    yy = yy - metricH;
end

% ---- Overall summary ----
yy = yy - 0.01;
line([0.02 0.98], [yy+0.005 yy+0.005], 'Color', [0.6 0.6 0.6], 'LineWidth', 1);
text(leftM, yy, 'OVERALL SUMMARY', 'FontSize', 11, 'FontWeight', 'bold', 'Color', [0.2 0.2 0.2]);
yy = yy - 0.035;

nSig = sum(S.P_FDR < 0.05, 'omitnan');
nLarge = sum(abs(S.Hedges_g) >= 0.8, 'omitnan');
nMedium = sum(abs(S.Hedges_g) >= 0.5 & abs(S.Hedges_g) < 0.8, 'omitnan');
nSmall = sum(abs(S.Hedges_g) >= 0.2 & abs(S.Hedges_g) < 0.5, 'omitnan');

text(leftM + 0.02, yy, sprintf('%d / %d metrics show significant effects (q_{FDR} < 0.05)', nSig, nM), ...
    'FontSize', 9, 'Color', [0.2 0.2 0.2]);
yy = yy - 0.03;
text(leftM + 0.02, yy, sprintf('Effect sizes: %d large, %d medium, %d small', nLarge, nMedium, nSmall), ...
    'FontSize', 9, 'Color', [0.2 0.2 0.2]);
yy = yy - 0.03;

pctVals = S.PctChange(isfinite(S.PctChange));
if ~isempty(pctVals)
    avgPct = mean(pctVals);
    if avgPct < 0
        text(leftM + 0.02, yy, sprintf('Average %.1f%% reduction in %s group', abs(avgPct), expLabel), ...
            'FontSize', 9, 'Color', [0.1 0.55 0.2], 'FontWeight', 'bold');
    else
        text(leftM + 0.02, yy, sprintf('Average %.1f%% increase in %s group', avgPct, expLabel), ...
            'FontSize', 9, 'Color', [0.7 0.2 0.2], 'FontWeight', 'bold');
    end
end

% Footer
text(leftM, 0.02, 'Effect sizes: |g| < 0.2 negligible, 0.2-0.5 small, 0.5-0.8 medium, >= 0.8 large (Cohen 1988)', ...
    'FontSize', 7, 'Color', [0.4 0.4 0.4]);
text(leftM + 0.55, 0.02, 'Lower motion = reduced artifact potential for imaging', ...
    'FontSize', 7, 'Color', [0.3 0.3 0.5]);

save_figure(fig, [pathBase '.png'], dpi, vec, pathBase);
end

%% ========================================================================
%% ====================== RANKED SAMPLE PLOTS =============================
%% ========================================================================

function plot_ranked_samples(MC, ME, field, metricLabel, pathBase, c1, c2, ctrlLabel, expLabel, dpi, vec, analysisMin)
if ~ismember(field, MC.Properties.VariableNames) || ~ismember(field, ME.Properties.VariableNames)
    fprintf('  Skipped ranked_%s (field not found)\n', field);
    return;
end

allFiles = [MC.File; ME.File];
allGroups = [MC.Group; ME.Group];
allValues = [MC.(field); ME.(field)];

validIdx = isfinite(allValues);
allFiles = allFiles(validIdx);
allGroups = allGroups(validIdx);
allValues = allValues(validIdx);

nSamples = numel(allValues);
if nSamples == 0
    fprintf('  Skipped ranked_%s (no valid data)\n', field);
    return;
end

[sortedVals, sortIdx] = sort(allValues, 'ascend');
sortedFiles = allFiles(sortIdx);
sortedGroups = allGroups(sortIdx);

isControl = strcmp(sortedGroups, ctrlLabel);

figHeight = min(800, max(350, 60 + nSamples * 22));
fig = figure('Color', 'w', 'Position', [100 100 820 figHeight], 'Visible', 'off');

ax = axes('Position', [0.30 0.12 0.55 0.78]);
hold(ax, 'on');

barWidth = 0.7;
for i = 1:nSamples
    if isControl(i)
        barColor = c1;
    else
        barColor = c2;
    end
    rectangle('Position', [0, i - barWidth/2, sortedVals(i), barWidth], ...
              'FaceColor', barColor, 'EdgeColor', 'none');
end

yLabels = cell(nSamples, 1);
for i = 1:nSamples
    fname = char(sortedFiles(i));
    fname = regexprep(fname, '\.avi$', '', 'ignorecase');
    if length(fname) > 20
        fname = [fname(1:17) '...'];
    end
    yLabels{i} = fname;
end
set(ax, 'YTick', 1:nSamples, 'YTickLabel', yLabels, 'FontSize', 7);

xlim([0, max(sortedVals) * 1.12]);
ylim([0.3, nSamples + 0.7]);
set(ax, 'YDir', 'reverse');

ctrlVals = allValues(strcmp(allGroups, ctrlLabel));
expVals = allValues(strcmp(allGroups, expLabel));
if ~isempty(ctrlVals)
    xline(ax, median(ctrlVals), '--', 'Color', c1*0.7, 'LineWidth', 2);
end
if ~isempty(expVals)
    xline(ax, median(expVals), '--', 'Color', c2*0.7, 'LineWidth', 2);
end

nCtrl = sum(isControl);
nExp = sum(~isControl);
h1 = patch(nan, nan, c1, 'EdgeColor', 'none');
h2 = patch(nan, nan, c2, 'EdgeColor', 'none');
leg = legend([h1 h2], {sprintf('%s (n=%d)', ctrlLabel, nCtrl), sprintf('%s (n=%d)', expLabel, nExp)}, ...
    'Location', 'northeastoutside', 'FontSize', 9);
set(leg, 'Box', 'off');

xlabel(ax, metricLabel, 'FontSize', 11, 'FontWeight', 'bold');
title(ax, sprintf('Samples Ranked (first %d min)', analysisMin), 'FontSize', 12, 'FontWeight', 'bold');

topHalf = floor(nSamples / 2);
if topHalf > 0
    expInTopHalf = sum(~isControl(1:topHalf));
    ctrlInTopHalf = sum(isControl(1:topHalf));
    subtitle(ax, sprintf('Lower = Better | Top half: %d %s, %d %s', ...
        ctrlInTopHalf, ctrlLabel, expInTopHalf, expLabel), 'FontSize', 9, 'Color', [0.4 0.4 0.4]);
end

set(ax, 'FontName', 'Arial', 'Box', 'off', 'LineWidth', 1, 'TickDir', 'out');

hold(ax, 'off');
save_figure(fig, [pathBase '.png'], dpi, vec, pathBase);
end

function create_ranked_csv(MC, ME, csvPath, ctrlLabel, expLabel)
% Rankings based on 3 core metrics only
metrics = {'Mean_speed_um_per_s', 'Median_step_um', 'Jitter_ratio'};
metricNames = {'MeanSpeed', 'MedianStep', 'JitterRatio'};

allFiles = [MC.File; ME.File];
allGroups = [MC.Group; ME.Group];
nSamples = numel(allFiles);
if nSamples == 0, return; end

T = table();
T.File = allFiles;
T.Group = allGroups;
allRanks = zeros(nSamples, numel(metrics));

for m = 1:numel(metrics)
    vals = [MC.(metrics{m}); ME.(metrics{m})];
    T.(metricNames{m}) = vals;
    [~, sortIdx] = sort(vals, 'ascend');
    ranks = zeros(nSamples, 1);
    ranks(sortIdx) = 1:nSamples;
    ranks(~isfinite(vals)) = NaN;
    T.([metricNames{m} '_Rank']) = ranks;
    allRanks(:, m) = ranks;
end

T.AvgRank = mean(allRanks, 2, 'omitnan');
[~, sortIdx] = sort(T.AvgRank, 'ascend');
overallRank = zeros(nSamples, 1);
overallRank(sortIdx) = 1:nSamples;
T.OverallRank = overallRank;
T = sortrows(T, 'OverallRank');

writetable(T, csvPath);
fprintf('  Saved: %s\n', csvPath);
end

%% ========================================================================
%% ============================== UTILITIES ===============================
%% ========================================================================

function save_figure(fig, pngPath, dpi, exportVec, pathBase)
drawnow;

fig.Units = 'inches';
figPos = fig.Position;
fig.PaperUnits = 'inches';
fig.PaperSize = [figPos(3) figPos(4)];
fig.PaperPosition = [0 0 figPos(3) figPos(4)];

saved = false;
try
    exportgraphics(fig, pngPath, 'Resolution', dpi, 'BackgroundColor', 'white');
    saved = true;
catch
    try
        print(fig, pngPath, '-dpng', sprintf('-r%d', dpi));
        saved = true;
    catch
    end
end

if saved
    [~, fn, ext] = fileparts(pngPath);
    fprintf('  Saved: %s%s\n', fn, ext);
else
    fprintf('  FAILED: %s\n', pngPath);
end

if exportVec && saved
    pdfPath = [pathBase '.pdf'];
    try
        exportgraphics(fig, pdfPath, 'ContentType', 'vector', 'BackgroundColor', 'white');
    catch
        try
            print(fig, pdfPath, '-dpdf', '-fillpage');
        catch
        end
    end
end

close(fig);
end

function s = sanitize_filename(str)
s = lower(char(string(str)));
s = strrep(s, ' ', '_');
s = strrep(s, '+', 'plus');
s = regexprep(s, '[\\/:*?"<>|]', '-');
end

function s = smart_fmt(val)
if ~isfinite(val)
    s = 'N/A';
elseif abs(val) >= 100
    s = sprintf('%.1f', val);
elseif abs(val) >= 1
    s = sprintf('%.2f', val);
elseif abs(val) >= 0.01
    s = sprintf('%.3f', val);
elseif abs(val) >= 0.001
    s = sprintf('%.4f', val);
else
    s = sprintf('%.2g', val);
end
end

function s = p_fmt(p)
if ~isfinite(p)
    s = 'N/A';
elseif p < 0.001
    s = '<.001';
elseif p < 0.01
    s = sprintf('%.3f', p);
else
    s = sprintf('%.2f', p);
end
end

function s = effect_size_label(g)
g = abs(g);
if g < 0.2
    s = 'negligible';
elseif g < 0.5
    s = 'small';
elseif g < 0.8
    s = 'medium';
else
    s = 'large';
end
end

function out = ternary(cond, a, b)
if cond, out = a; else, out = b; end
end

function open_folder(folder)
try
    if ispc
        winopen(folder);
    elseif ismac
        system(['open "' folder '"']);
    else
        system(['xdg-open "' folder '" &']);
    end
catch
end
end