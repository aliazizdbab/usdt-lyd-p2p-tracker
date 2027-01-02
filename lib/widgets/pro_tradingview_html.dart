/// Self-contained offline TradingView Studio Replica engine built on
/// Lightweight Charts v4.2.3:
/// - True TradingView dark palette (#131722 / #1E222D / #2A2E39 / #089981 / #F23645 / #2962FF)
/// - Dynamic country/device timezone offset (`cfg.tzOffsetSec`) + live ticking clock bar
/// - Silky kinetic scrolling, axis drag scaling, double-click axis reset, TrackingMode OnNextTap
/// - Inline-safe `vertTouchDrag: Boolean(cfg.isFullscreen)` so dashboard scroll never locks
/// - Zero-flicker incremental live updates preserving user's pan/zoom range
/// - Full OHLC ticker HUD + Binance-style floating Y-axis badge (`price` + `% vs live`)
/// - Bottom control bar: clickable timezone clock + `%` / `Log` / `Auto` scale modes
/// - Floating `>>` jump-to-latest pill when scrolled into history
/// - Magnet snap (`setProMagnet`) + tap-to-select/recolor/delete drawings bar
/// - 5 Technical Indicators: EMA 9/21 & SMA 50, Bollinger Bands, Auto S/R, RSI 14, MACD
/// - 8 SVG Drawing Tools: H-Line, Trendline, Ruler, Fib Ret, Fib Ext, Channel, Zone Box, Note
String buildProTradingViewHtml(String libJs) {
  return r'''<!DOCTYPE html>
<html lang="ar">
<head>
<meta charset="UTF-8" />
<meta name="viewport" content="width=device-width,initial-scale=1.0,maximum-scale=1.0,user-scalable=no" />
<style>
  * { box-sizing: border-box; margin: 0; padding: 0; -webkit-tap-highlight-color: transparent; }
  html, body {
    width: 100%; height: 100%;
    overflow: hidden;
    background: #131722;
    color: #D1D4DC;
    font-family: system-ui, -apple-system, "Segoe UI", Roboto, sans-serif;
    user-select: none;
    touch-action: none;
  }
  #root { display: flex; flex-direction: column; width: 100%; height: 100%; }
  #legend-bar {
    flex: 0 0 auto;
    background: #1E222D;
    border-bottom: 1px solid #2A2E39;
    padding: 4px 8px;
    font-size: 10.5px;
    line-height: 1.32;
    min-height: 36px;
  }
  .leg-top { display: flex; justify-content: space-between; align-items: center; gap: 6px; margin-bottom: 1px; }
  .leg-pair { font-weight: 800; color: #F0B90B; font-size: 10.5px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
  .leg-time { color: #787B86; font-size: 9.5px; font-variant-numeric: tabular-nums; white-space: nowrap; }
  .leg-vals { display: flex; flex-wrap: wrap; align-items: center; gap: 6px; font-variant-numeric: tabular-nums; }
  .lv { font-weight: 700; white-space: nowrap; }
  .ohlc-k { color: #787B86; font-weight: 600; margin-inline-end: 1px; }
  .lv-delta { font-size: 9.5px; font-weight: 800; padding: 0 4px; border-radius: 4px; background: rgba(255,255,255,0.06); }
  .pos { color: #089981; }
  .neg { color: #F23645; }
  .gold { color: #F0B90B; }
  #panes { flex: 1 1 auto; display: flex; flex-direction: column; min-height: 0; position: relative; }
  #main-wrap { flex: 1 1 auto; position: relative; min-height: 120px; width: 100%; }
  #main-canvas { position: absolute; inset: 0; }
  #draw-svg {
    position: absolute; inset: 0;
    width: 100%; height: 100%;
    pointer-events: none;
    z-index: 10;
  }
  #draw-overlay {
    position: absolute; inset: 0;
    z-index: 11;
    display: none;
    touch-action: none;
    cursor: crosshair;
  }
  #draw-banner {
    position: absolute; top: 6px; left: 50%; transform: translateX(-50%);
    z-index: 15;
    display: none;
    background: rgba(41, 98, 255, 0.94);
    color: #FFFFFF;
    padding: 3px 10px;
    border-radius: 999px;
    font-size: 10px;
    font-weight: 800;
    white-space: nowrap;
    box-shadow: 0 2px 8px rgba(0,0,0,0.45);
  }
  #draw-edit-bar {
    position: absolute; top: 6px; left: 50%; transform: translateX(-50%);
    z-index: 18;
    display: none;
    align-items: center;
    gap: 6px;
    background: rgba(30, 34, 45, 0.96);
    border: 1px solid #2A2E39;
    padding: 4px 8px;
    border-radius: 999px;
    box-shadow: 0 4px 14px rgba(0,0,0,0.55);
  }
  .swatch {
    width: 16px; height: 16px;
    border-radius: 50%;
    border: 1.5px solid rgba(255,255,255,0.45);
    cursor: pointer;
  }
  .edit-btn {
    border: none;
    background: rgba(242,54,69,0.18);
    color: #F23645;
    font-size: 11px;
    font-weight: 800;
    padding: 2px 7px;
    border-radius: 999px;
    cursor: pointer;
  }
  .nudge-btn {
    border: none;
    background: rgba(41,98,255,0.2);
    color: #60A5FA;
    font-size: 9.5px;
    font-weight: 800;
    padding: 2px 5px;
    border-radius: 6px;
    cursor: pointer;
    font-variant-numeric: tabular-nums;
  }
  .nudge-btn:active { background: rgba(41,98,255,0.45); }
  .edit-close {
    border: none;
    background: transparent;
    color: #9598A1;
    font-size: 12px;
    font-weight: 800;
    padding: 0 4px;
    cursor: pointer;
  }
  #y-crosshair-tag {
    position: absolute;
    right: 0;
    top: 0;
    z-index: 16;
    display: none;
    flex-direction: column;
    align-items: center;
    justify-content: center;
    min-width: 62px;
    padding: 3px 6px;
    background: #F1F5F9;
    color: #0B0E14;
    border-radius: 6px 0 0 6px;
    border-left: 2px solid #2962FF;
    box-shadow: -2px 2px 8px rgba(0,0,0,0.45);
    pointer-events: none;
    font-variant-numeric: tabular-nums;
    line-height: 1.18;
  }
  #y-crosshair-tag .yct-price { font-size: 10.5px; font-weight: 900; color: #0B0E14; }
  #y-crosshair-tag .yct-pct { font-size: 9px; font-weight: 800; color: #334155; }
  #y-crosshair-tag .yct-pct.up { color: #089981; }
  #y-crosshair-tag .yct-pct.dn { color: #F23645; }
  #btn-latest {
    position: absolute;
    right: 68px;
    bottom: 28px;
    z-index: 14;
    display: none;
    align-items: center;
    justify-content: center;
    width: 28px; height: 28px;
    border-radius: 50%;
    background: rgba(30, 34, 45, 0.92);
    border: 1px solid #434651;
    color: #D1D4DC;
    font-size: 12px;
    font-weight: 900;
    box-shadow: 0 2px 8px rgba(0,0,0,0.45);
    cursor: pointer;
  }
  .sub-pane {
    flex: 0 0 84px;
    position: relative;
    border-top: 1px solid #2A2E39;
    display: none;
    width: 100%;
  }
  .sub-label {
    position: absolute; top: 2px; left: 6px;
    z-index: 5;
    font-size: 9px; font-weight: 800;
    color: #787B86;
    pointer-events: none;
  }
  #tv-bottom-bar {
    flex: 0 0 26px;
    height: 26px;
    display: flex;
    align-items: center;
    justify-content: space-between;
    background: #1E222D;
    border-top: 1px solid #2A2E39;
    padding: 0 6px;
    font-size: 10px;
    font-variant-numeric: tabular-nums;
  }
  #tz-clock-btn {
    border: none;
    background: transparent;
    color: #B2B5BE;
    font-size: 10px;
    font-weight: 700;
    padding: 2px 6px;
    border-radius: 4px;
    cursor: pointer;
    white-space: nowrap;
  }
  #tz-clock-btn:active { background: rgba(255,255,255,0.08); }
  .scale-group { display: flex; align-items: center; gap: 2px; }
  .scale-btn {
    border: none;
    background: transparent;
    color: #9598A1;
    font-size: 10px;
    font-weight: 800;
    padding: 2px 7px;
    border-radius: 4px;
    cursor: pointer;
  }
  .scale-btn.active {
    background: rgba(41, 98, 255, 0.22);
    color: #2962FF;
  }
</style>
<script>''' + libJs + r'''</script>
</head>
<body>
<div id="root">
  <div id="legend-bar" dir="rtl">
    <div class="leg-top">
      <span class="leg-pair">--</span>
      <span class="leg-time">--</span>
    </div>
  </div>
  <div id="panes">
    <div id="main-wrap">
      <div id="main-canvas"></div>
      <svg id="draw-svg"></svg>
      <div id="draw-overlay"></div>
      <div id="draw-banner"></div>
      <div id="draw-edit-bar">
        <span class="swatch" data-col="#F0B90B" style="background:#F0B90B"></span>
        <span class="swatch" data-col="#2962FF" style="background:#2962FF"></span>
        <span class="swatch" data-col="#089981" style="background:#089981"></span>
        <span class="swatch" data-col="#F23645" style="background:#F23645"></span>
        <button class="nudge-btn" data-delta="-0.05">-0.05</button>
        <button class="nudge-btn" data-delta="-0.01">-0.01</button>
        <button class="nudge-btn" data-delta="0.01">+0.01</button>
        <button class="nudge-btn" data-delta="0.05">+0.05</button>
        <button class="edit-btn" id="draw-del-btn">🗑</button>
        <button class="edit-close" id="draw-close-btn">✓</button>
      </div>
      <div id="y-crosshair-tag"><span class="yct-price">--</span><span class="yct-pct">--</span></div>
      <button id="btn-latest" title="Latest">&raquo;</button>
    </div>
    <div id="rsi-pane" class="sub-pane">
      <div class="sub-label">RSI (14)</div>
      <div id="rsi-canvas" style="position:absolute;inset:0;"></div>
    </div>
    <div id="macd-pane" class="sub-pane">
      <div class="sub-label">MACD (12,26,9)</div>
      <div id="macd-canvas" style="position:absolute;inset:0;"></div>
    </div>
  </div>
  <div id="tv-bottom-bar">
    <button id="tz-clock-btn">--:--:-- (UTC+0)</button>
    <div class="scale-group">
      <button class="scale-btn" id="scale-pct">%</button>
      <button class="scale-btn" id="scale-log">Log</button>
      <button class="scale-btn active" id="scale-auto">Auto</button>
    </div>
  </div>
</div>

<script>
(function() {
  const legendBar = document.getElementById('legend-bar');
  const mainWrap = document.getElementById('main-wrap');
  const mainCanvas = document.getElementById('main-canvas');
  const drawSvg = document.getElementById('draw-svg');
  const drawOverlay = document.getElementById('draw-overlay');
  const drawBanner = document.getElementById('draw-banner');
  const drawEditBar = document.getElementById('draw-edit-bar');
  const drawDelBtn = document.getElementById('draw-del-btn');
  const drawCloseBtn = document.getElementById('draw-close-btn');
  const yTag = document.getElementById('y-crosshair-tag');
  const yTagPrice = yTag.querySelector('.yct-price');
  const yTagPct = yTag.querySelector('.yct-pct');
  const btnLatest = document.getElementById('btn-latest');
  const tzClockBtn = document.getElementById('tz-clock-btn');
  const scalePctBtn = document.getElementById('scale-pct');
  const scaleLogBtn = document.getElementById('scale-log');
  const scaleAutoBtn = document.getElementById('scale-auto');
  const rsiPane = document.getElementById('rsi-pane');
  const rsiCanvas = document.getElementById('rsi-canvas');
  const macdPane = document.getElementById('macd-pane');
  const macdCanvas = document.getElementById('macd-canvas');

  let cfg = {
    mode: 'p2p',
    isRtl: true,
    isFullscreen: false,
    title: '',
    unit: 'LYD',
    intervalLabel: '',
    tzOffsetSec: 7200,
    tzLabel: 'UTC+2',
    percentMode: false,
    labels: {},
    indicators: {},
  };

  let scaleMode = 'normal'; // 'normal' | 'log' | 'pct'
  let autoScaleOn = true;
  let magnetEnabled = false;
  let lastStructKey = '';
  let latestBars = []; // [{t, o, h, l, c}] for magnet snapping

  const getTzOffsetSec = () => Number.isFinite(cfg.tzOffsetSec) ? Number(cfg.tzOffsetSec) : 7200;

  const fmtTick = (sec, tickType) => {
    const d = new Date((Number(sec) + getTzOffsetSec()) * 1000);
    const pad = (n) => String(n).padStart(2, '0');
    const lbl = cfg.intervalLabel || '';
    if (lbl === '1Y' || tickType === 0) return `${d.getUTCFullYear()}`;
    if (lbl === '1M') return `${d.getUTCFullYear()}/${pad(d.getUTCMonth()+1)}`;
    if (lbl === '1W') return `${String(d.getUTCFullYear()).slice(2)}/${pad(d.getUTCMonth()+1)}/${pad(d.getUTCDate())}`;
    if (tickType <= 2) return `${pad(d.getUTCMonth()+1)}/${pad(d.getUTCDate())}`;
    return `${pad(d.getUTCHours())}:${pad(d.getUTCMinutes())}`;
  };

  function fmtTime(sec) {
    if (!Number.isFinite(sec) || sec <= 0) return '--';
    const d = new Date((Number(sec) + getTzOffsetSec()) * 1000);
    const pad = (n) => String(n).padStart(2, '0');
    const lbl = cfg.intervalLabel || '';
    if (lbl === '1Y') return `${d.getUTCFullYear()}`;
    if (lbl === '1M') return `${d.getUTCFullYear()}-${pad(d.getUTCMonth()+1)}`;
    if (lbl === '1W' || lbl === '1D') return `${d.getUTCFullYear()}-${pad(d.getUTCMonth()+1)}-${pad(d.getUTCDate())}`;
    return `${pad(d.getUTCMonth()+1)}/${pad(d.getUTCDate())} ${pad(d.getUTCHours())}:${pad(d.getUTCMinutes())}`;
  }

  function updateLiveClock() {
    const nowSec = Math.floor(Date.now() / 1000);
    const d = new Date((nowSec + getTzOffsetSec()) * 1000);
    const pad = (n) => String(n).padStart(2, '0');
    const lbl = cfg.tzLabel || '';
    tzClockBtn.textContent = `${pad(d.getUTCHours())}:${pad(d.getUTCMinutes())}:${pad(d.getUTCSeconds())} ${lbl ? '(' + lbl + ')' : ''}`;
  }
  setInterval(updateLiveClock, 1000);

  const chartOpts = (showTimeAxis) => ({
    layout: {
      background: { color: '#131722' },
      textColor: '#9598A1',
      fontSize: 10,
    },
    localization: {
      timeFormatter: (t) => fmtTime(Number(t)),
    },
    grid: {
      vertLines: { color: 'rgba(42,46,57,0.45)' },
      horzLines: { color: 'rgba(42,46,57,0.55)' },
    },
    rightPriceScale: {
      borderColor: '#2A2E39',
      scaleMargins: { top: 0.08, bottom: 0.10 },
      autoScale: true,
    },
    timeScale: {
      borderColor: '#2A2E39',
      timeVisible: true,
      secondsVisible: false,
      rightOffset: 6,
      barSpacing: 8,
      minBarSpacing: 0.5,
      shiftVisibleRangeOnNewBar: true,
      visible: showTimeAxis,
      tickMarkFormatter: (t, tickType) => fmtTick(t, tickType),
    },
    crosshair: {
      mode: LightweightCharts.CrosshairMode.Normal,
      vertLine: { color: 'rgba(149,152,161,0.55)', labelBackgroundColor: '#2A2E39' },
      horzLine: { color: 'rgba(149,152,161,0.55)', labelVisible: false, labelBackgroundColor: '#2962FF' },
    },
    kineticScroll: { touch: true, mouse: true },
    trackingMode: { exitMode: LightweightCharts.TrackingModeExitMode.OnNextTap },
    handleScroll: { mouseWheel: true, pressedMouseMove: true, horzTouchDrag: true, vertTouchDrag: !!cfg.isFullscreen },
    handleScale: {
      axisPressedMouseMove: { time: true, price: true },
      axisDoubleClickReset: { time: true, price: true },
      mouseWheel: true,
      pinch: true,
    },
  });

  const chart = LightweightCharts.createChart(mainCanvas, chartOpts(true));
  let rsiChart = null;
  let macdChart = null;
  let syncingRange = false;

  let mainSeriesList = []; // [{key, label, color, series, live, isPrimary, isCandle}]
  let auxSeriesList = [];
  let spreadSeries = null;
  let priceLines = [];
  let primarySeries = null;
  let primaryLive = NaN;
  let defaultLegendHtml = '';

  let drawings = [];
  let activeTool = 'none';
  let pendingPoints = [];
  let previewCursor = null;
  let selectedDrawingId = null;

  const TOOL_PTS = { none: 0, hline: 1, note: 1, trendline: 2, ruler: 2, fibRet: 2, box: 2, fibExt: 3, channel: 3 };
  const TOOL_COLOR = { hline: '#F0B90B', trendline: '#2962FF', ruler: '#94A3B8', fibRet: '#F59E0B', fibExt: '#A855F7', channel: '#14B8A6', box: '#3B82F6', note: '#F0B90B' };

  function postFlutter(obj) {
    try {
      if (window.ChartBridge && window.ChartBridge.postMessage) {
        window.ChartBridge.postMessage(JSON.stringify(obj));
      }
    } catch (_) {}
  }

  function applyScaleButtons() {
    scalePctBtn.classList.toggle('active', scaleMode === 'pct');
    scaleLogBtn.classList.toggle('active', scaleMode === 'log');
    scaleAutoBtn.classList.toggle('active', autoScaleOn);

    let modeEnum = LightweightCharts.PriceScaleMode.Normal;
    if (scaleMode === 'pct') modeEnum = LightweightCharts.PriceScaleMode.Percentage;
    else if (scaleMode === 'log') modeEnum = LightweightCharts.PriceScaleMode.Logarithmic;

    chart.priceScale('right').applyOptions({
      mode: modeEnum,
      autoScale: autoScaleOn,
    });
  }

  tzClockBtn.addEventListener('click', () => postFlutter({ type: 'openTimezonePicker' }));
  scalePctBtn.addEventListener('click', () => {
    scaleMode = scaleMode === 'pct' ? 'normal' : 'pct';
    applyScaleButtons();
  });
  scaleLogBtn.addEventListener('click', () => {
    scaleMode = scaleMode === 'log' ? 'normal' : 'log';
    applyScaleButtons();
  });
  scaleAutoBtn.addEventListener('click', () => {
    autoScaleOn = true;
    applyScaleButtons();
    chart.timeScale().fitContent();
    renderDrawings();
  });
  btnLatest.addEventListener('click', () => {
    chart.timeScale().scrollToRealTime();
    btnLatest.style.display = 'none';
  });

  drawDelBtn.addEventListener('click', () => {
    if (selectedDrawingId === null) return;
    const id = selectedDrawingId;
    selectedDrawingId = null;
    drawEditBar.style.display = 'none';
    syncEditOverlayState();
    postFlutter({ type: 'drawingDeleted', id: id });
  });
  drawCloseBtn.addEventListener('click', () => {
    selectedDrawingId = null;
    drawEditBar.style.display = 'none';
    syncEditOverlayState();
    renderDrawings();
  });
  drawEditBar.querySelectorAll('.swatch').forEach((sw) => {
    sw.addEventListener('click', () => {
      if (selectedDrawingId === null) return;
      const col = sw.getAttribute('data-col');
      const id = selectedDrawingId;
      for (const d of drawings) { if (d.id === id) d.colorHex = col; }
      renderDrawings();
      postFlutter({ type: 'drawingUpdated', id: id, colorHex: col });
    });
  });
  drawEditBar.querySelectorAll('.nudge-btn').forEach((nb) => {
    nb.addEventListener('click', () => {
      if (selectedDrawingId === null) return;
      const delta = parseFloat(nb.getAttribute('data-delta') || '0');
      if (!Number.isFinite(delta) || delta === 0) return;
      const d = drawings.find((x) => x.id === selectedDrawingId);
      if (!d || !Array.isArray(d.points)) return;
      d.points = d.points.map((pt) => ({ t: pt.t, p: Number((pt.p + delta).toFixed(4)) }));
      renderDrawings();
      postFlutter({ type: 'drawingUpdated', id: d.id, points: d.points });
    });
  });

  function applyChartTheme(th) {
    if (!th) return;
    const bg = th.bg || '#131722';
    const surf = th.surface || '#1E222D';
    const grid = th.grid || 'rgba(42,46,57,0.45)';
    const border = th.border || '#2A2E39';
    const text = th.text || '#9598A1';
    document.documentElement.style.background = bg;
    document.body.style.background = bg;
    document.body.style.color = th.isLight ? '#0F172A' : '#D1D4DC';
    legendBar.style.background = surf;
    legendBar.style.borderBottomColor = border;
    const bot = document.getElementById('tv-bottom-bar');
    if (bot) { bot.style.background = surf; bot.style.borderTopColor = border; }
    tzClockBtn.style.color = text;
    const lo = {
      layout: { background: { type: 'solid', color: bg }, textColor: text },
      grid: { vertLines: { color: grid }, horzLines: { color: grid } },
      rightPriceScale: { borderColor: border },
      timeScale: { borderColor: border },
    };
    try { chart.applyOptions(lo); } catch (_) {}
    if (rsiChart) { try { rsiChart.applyOptions(lo); } catch (_) {} }
    if (macdChart) { try { macdChart.applyOptions(lo); } catch (_) {} }
  }

  function updateLatestButton() {
    try {
      const pos = chart.timeScale().scrollPosition();
      btnLatest.style.display = (Number.isFinite(pos) && pos < -2.5) ? 'flex' : 'none';
    } catch (_) {}
  }

  function fmtDur(s1, s2) {
    const mins = Math.max(0, Math.round(Math.abs(s2 - s1) / 60));
    if (mins < 60) return `${mins}m`;
    const h = Math.floor(mins / 60);
    const m = mins % 60;
    if (h < 24) return m > 0 ? `${h}h ${m}m` : `${h}h`;
    const d = Math.floor(h / 24);
    const rh = h % 24;
    return rh > 0 ? `${d}d ${rh}h` : `${d}d`;
  }

  function fmtVal(v) {
    if (!Number.isFinite(v)) return '--';
    if (cfg.percentMode) return `${v >= 0 ? '+' : ''}${v.toFixed(2)}%`;
    return Math.abs(v) >= 100 ? v.toFixed(1) : v.toFixed(2);
  }

  function deltaBadge(cur, live) {
    if (!Number.isFinite(cur) || !Number.isFinite(live) || live <= 0) return '';
    const d = cur - live;
    const pct = (d / live) * 100;
    const cls = d >= 0 ? 'pos' : 'neg';
    const s = d >= 0 ? '+' : '';
    const lbl = (cfg.labels && cfg.labels.vsLive) || (cfg.isRtl ? 'عن الحالي' : 'vs Live');
    const unit = cfg.percentMode ? '%' : '';
    return `<span class="lv-delta ${cls}">${lbl}: ${s}${d.toFixed(2)}${unit} (${s}${pct.toFixed(2)}%)</span>`;
  }

  function clearChartSeries() {
    for (const m of mainSeriesList) { try { chart.removeSeries(m.series); } catch (_) {} }
    for (const a of auxSeriesList) { try { chart.removeSeries(a); } catch (_) {} }
    if (spreadSeries) { try { chart.removeSeries(spreadSeries); } catch (_) {} spreadSeries = null; }
    if (primarySeries) {
      for (const pl of priceLines) { try { primarySeries.removePriceLine(pl); } catch (_) {} }
    }
    mainSeriesList = [];
    auxSeriesList = [];
    priceLines = [];
    primarySeries = null;
    primaryLive = NaN;
  }

  function calcEMA(pts, period) {
    if (pts.length < period) return [];
    const k = 2 / (period + 1);
    let ema = 0;
    const out = [];
    for (let i = 0; i < pts.length; i++) {
      if (i < period - 1) { ema += pts[i].value; continue; }
      if (i === period - 1) { ema = (ema + pts[i].value) / period; }
      else { ema = pts[i].value * k + ema * (1 - k); }
      out.push({ time: pts[i].time, value: ema });
    }
    return out;
  }

  function calcSMA(pts, period) {
    const out = [];
    let sum = 0;
    for (let i = 0; i < pts.length; i++) {
      sum += pts[i].value;
      if (i >= period) sum -= pts[i - period].value;
      if (i >= period - 1) out.push({ time: pts[i].time, value: sum / period });
    }
    return out;
  }

  function calcBB(pts, period, mult) {
    const u = [], m = [], l = [];
    for (let i = period - 1; i < pts.length; i++) {
      let sum = 0;
      for (let j = i - period + 1; j <= i; j++) sum += pts[j].value;
      const mean = sum / period;
      let vSum = 0;
      for (let j = i - period + 1; j <= i; j++) vSum += Math.pow(pts[j].value - mean, 2);
      const sd = Math.sqrt(vSum / period);
      const t = pts[i].time;
      m.push({ time: t, value: mean });
      u.push({ time: t, value: mean + mult * sd });
      l.push({ time: t, value: mean - mult * sd });
    }
    return { u, m, l };
  }

  function calcRSI(pts, period) {
    if (pts.length <= period) return [];
    let gain = 0, loss = 0;
    for (let i = 1; i <= period; i++) {
      const d = pts[i].value - pts[i - 1].value;
      if (d >= 0) gain += d; else loss -= d;
    }
    let avgG = gain / period, avgL = loss / period;
    const out = [{ time: pts[period].time, value: avgL === 0 ? 100 : 100 - 100 / (1 + avgG / avgL) }];
    for (let i = period + 1; i < pts.length; i++) {
      const d = pts[i].value - pts[i - 1].value;
      avgG = (avgG * (period - 1) + (d > 0 ? d : 0)) / period;
      avgL = (avgL * (period - 1) + (d < 0 ? -d : 0)) / period;
      out.push({ time: pts[i].time, value: avgL === 0 ? 100 : 100 - 100 / (1 + avgG / avgL) });
    }
    return out;
  }

  function calcMACD(pts) {
    const e12 = calcEMA(pts, 12);
    const e26 = calcEMA(pts, 26);
    if (!e12.length || !e26.length) return { macd: [], signal: [], hist: [] };
    const map12 = new Map(e12.map((x) => [x.time, x.value]));
    const macd = [];
    for (const p of e26) {
      if (map12.has(p.time)) macd.push({ time: p.time, value: map12.get(p.time) - p.value });
    }
    const sig = calcEMA(macd, 9);
    const mapSig = new Map(sig.map((x) => [x.time, x.value]));
    const hist = [];
    for (const p of macd) {
      if (mapSig.has(p.time)) {
        const hv = p.value - mapSig.get(p.time);
        hist.push({ time: p.time, value: hv, color: hv >= 0 ? 'rgba(8,153,129,0.7)' : 'rgba(242,54,69,0.7)' });
      }
    }
    return { macd, signal: sig, hist };
  }

  function syncRangeFrom(sourceChart, targets) {
    sourceChart.timeScale().subscribeVisibleLogicalRangeChange((range) => {
      if (syncingRange || !range) return;
      syncingRange = true;
      for (const tc of targets) {
        if (tc) { try { tc.timeScale().setVisibleLogicalRange(range); } catch (_) {} }
      }
      syncingRange = false;
      renderDrawings();
      updateLatestButton();
    });
  }

  function ensureSubPanes(ind, baseLinePts) {
    const showRsi = !!(ind && ind.rsi);
    const showMacd = !!(ind && ind.macd);

    rsiPane.style.display = showRsi ? 'block' : 'none';
    macdPane.style.display = showMacd ? 'block' : 'none';

    if (showRsi && !rsiChart) {
      rsiChart = LightweightCharts.createChart(rsiCanvas, chartOpts(true));
      syncRangeFrom(rsiChart, [chart, macdChart]);
      syncRangeFrom(chart, [rsiChart, macdChart]);
    }
    if (showMacd && !macdChart) {
      macdChart = LightweightCharts.createChart(macdCanvas, chartOpts(true));
      syncRangeFrom(macdChart, [chart, rsiChart]);
      syncRangeFrom(chart, [rsiChart, macdChart]);
    }

    if (showRsi && rsiChart) {
      rsiChart.applyOptions({ timeScale: { visible: !showMacd, tickMarkFormatter: (t, tt) => fmtTick(t, tt) } });
      if (window._rsiS) { try { rsiChart.removeSeries(window._rsiS); } catch (_) {} }
      const rsiData = calcRSI(baseLinePts, 14);
      window._rsiS = rsiChart.addLineSeries({ color: '#A855F7', lineWidth: 1.8, priceFormat: { type: 'price', precision: 1, minMove: 0.1 } });
      window._rsiS.setData(rsiData);
      window._rsiS.createPriceLine({ price: 70, color: 'rgba(242,54,69,0.5)', lineWidth: 1, lineStyle: 2, axisLabelVisible: true, title: '70' });
      window._rsiS.createPriceLine({ price: 30, color: 'rgba(8,153,129,0.5)', lineWidth: 1, lineStyle: 2, axisLabelVisible: true, title: '30' });
    }

    if (showMacd && macdChart) {
      macdChart.applyOptions({ timeScale: { visible: true, tickMarkFormatter: (t, tt) => fmtTick(t, tt) } });
      if (window._macdS) { try { macdChart.removeSeries(window._macdS); } catch (_) {} }
      if (window._macdSig) { try { macdChart.removeSeries(window._macdSig); } catch (_) {} }
      if (window._macdHist) { try { macdChart.removeSeries(window._macdHist); } catch (_) {} }
      const m = calcMACD(baseLinePts);
      window._macdHist = macdChart.addHistogramSeries({ priceFormat: { type: 'price', precision: 3, minMove: 0.001 } });
      window._macdHist.setData(m.hist);
      window._macdS = macdChart.addLineSeries({ color: '#2962FF', lineWidth: 1.5 });
      window._macdS.setData(m.macd);
      window._macdSig = macdChart.addLineSeries({ color: '#F59E0B', lineWidth: 1.5 });
      window._macdSig.setData(m.signal);
    }

    chart.applyOptions({
      timeScale: {
        visible: !showRsi && !showMacd,
        tickMarkFormatter: (t, tt) => fmtTick(t, tt),
      },
    });
    resizeAll();
  }

  function resizeAll() {
    const mw = mainWrap.clientWidth || 300;
    const mh = mainWrap.clientHeight || 200;
    chart.resize(mw, mh);
    drawSvg.setAttribute('viewBox', `0 0 ${mw} ${mh}`);
    if (rsiChart && rsiPane.style.display === 'block') {
      rsiChart.resize(rsiPane.clientWidth || mw, rsiPane.clientHeight || 84);
    }
    if (macdChart && macdPane.style.display === 'block') {
      macdChart.resize(macdPane.clientWidth || mw, macdPane.clientHeight || 84);
    }
    renderDrawings();
  }

  function buildOhlcHtml(timeSec, title, ohlc, live) {
    const dir = cfg.isRtl ? 'rtl' : 'ltr';
    legendBar.setAttribute('dir', dir);
    const diff = ohlc.close - ohlc.open;
    const pct = ohlc.open > 0 ? (diff / ohlc.open) * 100 : 0;
    const cls = diff >= 0 ? 'pos' : 'neg';
    const sign = diff >= 0 ? '+' : '';
    const intTag = cfg.intervalLabel ? ` • ${cfg.intervalLabel}` : '';
    let html = `<div class="leg-top"><span class="leg-pair">${title}${intTag}</span><span class="leg-time">${fmtTime(timeSec)}</span></div>`;
    html += `<div class="leg-vals">`;
    html += `<span class="lv ${cls}"><span class="ohlc-k">O</span>${fmtVal(ohlc.open)}</span>`;
    html += `<span class="lv ${cls}"><span class="ohlc-k">H</span>${fmtVal(ohlc.high)}</span>`;
    html += `<span class="lv ${cls}"><span class="ohlc-k">L</span>${fmtVal(ohlc.low)}</span>`;
    html += `<span class="lv ${cls}"><span class="ohlc-k">C</span>${fmtVal(ohlc.close)} (${sign}${pct.toFixed(2)}%)</span>`;
    if (Number.isFinite(live) && live > 0 && Math.abs(ohlc.close - live) > 0.001) {
      html += deltaBadge(ohlc.close, live);
    }
    html += `</div>`;
    return html;
  }

  function buildLegendHtml(timeSec, items) {
    const dir = cfg.isRtl ? 'rtl' : 'ltr';
    legendBar.setAttribute('dir', dir);
    const intTag = cfg.intervalLabel ? ` • ${cfg.intervalLabel}` : '';
    let html = `<div class="leg-top"><span class="leg-pair">${cfg.title || ''}${intTag}</span><span class="leg-time">${fmtTime(timeSec)}</span></div>`;
    html += `<div class="leg-vals">`;
    for (const it of items) {
      if (!Number.isFinite(it.val)) continue;
      html += `<span class="lv" style="color:${it.color}">${it.label}: ${fmtVal(it.val)} ${cfg.percentMode ? '' : (cfg.unit || '')}</span>`;
    }
    if (items.length >= 1 && Number.isFinite(items[0].val) && Number.isFinite(items[0].live) && items[0].live > 0 && !cfg.percentMode) {
      html += deltaBadge(items[0].val, items[0].live);
    }
    if (cfg.mode === 'compare' && items.length >= 2 && Number.isFinite(items[0].val) && Number.isFinite(items[1].val)) {
      const gap = items[0].val - items[1].val;
      const gSign = gap >= 0 ? '+' : '';
      const gLbl = (cfg.labels && cfg.labels.gap) || (cfg.isRtl ? 'الفرق' : 'Gap');
      html += `<span class="lv gold">${gLbl}: ${gSign}${gap.toFixed(2)}${cfg.percentMode ? '%' : ''}</span>`;
    }
    html += `</div>`;
    return html;
  }

  function renderDefaultLegend(lastTs) {
    if (mainSeriesList.length === 1 && mainSeriesList[0].isCandle && latestBars.length > 0) {
      const last = latestBars[latestBars.length - 1];
      defaultLegendHtml = buildOhlcHtml(lastTs, cfg.title || '', { open: last.o, high: last.h, low: last.l, close: last.c }, last.c);
    } else {
      const items = mainSeriesList.map((m) => ({ label: m.label, color: m.color, val: m.live, live: m.live }));
      defaultLegendHtml = buildLegendHtml(lastTs, items);
    }
    legendBar.innerHTML = defaultLegendHtml;
  }

  chart.subscribeCrosshairMove((param) => {
    if (!param || !param.point || !Number.isFinite(param.point.y) || !primarySeries) {
      yTag.style.display = 'none';
      if (defaultLegendHtml) legendBar.innerHTML = defaultLegendHtml;
      return;
    }

    const mh = mainWrap.clientHeight || 200;
    const yPrice = primarySeries.coordinateToPrice(param.point.y);
    if (Number.isFinite(yPrice)) {
      yTagPrice.textContent = fmtVal(yPrice);
      yTagPct.className = 'yct-pct';
      if (cfg.percentMode) {
        const baseLive = Number.isFinite(primaryLive) ? primaryLive : 0;
        const diffPct = yPrice - baseLive;
        const sign = diffPct >= 0 ? '+' : '';
        yTagPct.textContent = `${sign}${diffPct.toFixed(2)}%`;
        yTagPct.classList.add(diffPct >= 0 ? 'up' : 'dn');
      } else if (Number.isFinite(primaryLive) && primaryLive > 0) {
        const pct = ((yPrice - primaryLive) / primaryLive) * 100;
        const sign = pct >= 0 ? '+' : '';
        yTagPct.textContent = `${sign}${pct.toFixed(2)}%`;
        yTagPct.classList.add(pct >= 0 ? 'up' : 'dn');
      } else {
        yTagPct.textContent = '--';
      }
      yTag.style.display = 'flex';
      const th = yTag.offsetHeight || 30;
      const clampedTop = Math.max(2, Math.min(mh - th - 2, param.point.y - th / 2));
      yTag.style.top = `${clampedTop}px`;
    } else {
      yTag.style.display = 'none';
    }

    if (!param.time || !param.seriesData || param.seriesData.size === 0) {
      if (Number.isFinite(yPrice) && Number.isFinite(primaryLive) && primaryLive > 0 && !cfg.percentMode) {
        const tsLabel = param.time ? fmtTime(Number(param.time)) : (cfg.isRtl ? 'المؤشر' : 'Cursor');
        legendBar.innerHTML = `<div class="leg-top"><span class="leg-pair">${cfg.title || ''}</span><span class="leg-time">${tsLabel}</span></div><div class="leg-vals"><span class="lv gold">${fmtVal(yPrice)} ${cfg.unit || ''}</span>${deltaBadge(yPrice, primaryLive)}</div>`;
      } else if (defaultLegendHtml) {
        legendBar.innerHTML = defaultLegendHtml;
      }
      return;
    }

    if (mainSeriesList.length === 1 && mainSeriesList[0].isCandle) {
      const d = param.seriesData.get(mainSeriesList[0].series);
      if (d && Number.isFinite(d.open) && Number.isFinite(d.close)) {
        legendBar.innerHTML = buildOhlcHtml(Number(param.time), cfg.title || '', d, primaryLive);
        return;
      }
    }

    const items = [];
    for (const m of mainSeriesList) {
      const d = param.seriesData.get(m.series);
      if (!d) continue;
      const v = (d.value !== undefined) ? d.value : (d.close !== undefined ? d.close : NaN);
      if (Number.isFinite(v)) items.push({ label: m.label, color: m.color, val: v, live: m.live });
    }
    if (items.length > 0) {
      legendBar.innerHTML = buildLegendHtml(Number(param.time), items);
    }
  });

  // Coordinate helpers for SVG drawings
  function tToX(sec) {
    const c = chart.timeScale().timeToCoordinate(sec);
    return c === null || !Number.isFinite(c) ? null : c;
  }
  function pToY(price) {
    if (!primarySeries) return null;
    const c = primarySeries.priceToCoordinate(price);
    return c === null || !Number.isFinite(c) ? null : c;
  }
  function svgEl(tag, attrs, text) {
    const el = document.createElementNS('http://www.w3.org/2000/svg', tag);
    for (const k in attrs) el.setAttribute(k, String(attrs[k]));
    if (text !== undefined) el.textContent = text;
    return el;
  }

  function renderSingleDrawing(d, isPreview) {
    const pts = d.points || [];
    if (!pts.length) return;
    const isSel = d.id !== undefined && d.id === selectedDrawingId;
    const col = d.colorHex || TOOL_COLOR[d.tool] || '#F0B90B';
    const w = mainWrap.clientWidth || 300;
    const dash = isPreview ? '4,3' : '';
    const extraW = isSel ? 1.0 : 0.0;

    if (d.tool === 'hline') {
      const y = pToY(pts[0].p);
      if (y === null) return;
      drawSvg.appendChild(svgEl('line', { x1: 0, y1: y, x2: w, y2: y, stroke: col, 'stroke-width': 1.6 + extraW, 'stroke-dasharray': dash || '5,3' }));
      drawSvg.appendChild(svgEl('rect', { x: 4, y: y - 14, width: 58, height: 13, rx: 3, fill: col }));
      drawSvg.appendChild(svgEl('text', { x: 33, y: y - 4, fill: '#0B0E14', 'font-size': 9, 'font-weight': 800, 'text-anchor': 'middle' }, pts[0].p.toFixed(2)));
    } else if (d.tool === 'note') {
      const x = tToX(pts[0].t), y = pToY(pts[0].p);
      if (x === null || y === null) return;
      const txt = d.text || 'Note';
      const tw = Math.max(40, txt.length * 6.5 + 14);
      drawSvg.appendChild(svgEl('circle', { cx: x, cy: y, r: isSel ? 5.5 : 4, fill: col }));
      drawSvg.appendChild(svgEl('line', { x1: x, y1: y, x2: x, y2: y - 16, stroke: col, 'stroke-width': 1.2 + extraW }));
      drawSvg.appendChild(svgEl('rect', { x: x - tw / 2, y: y - 34, width: tw, height: 18, rx: 5, fill: '#1E222D', stroke: col, 'stroke-width': isSel ? 2 : 1 }));
      drawSvg.appendChild(svgEl('text', { x: x, y: y - 22, fill: '#D1D4DC', 'font-size': 9.5, 'font-weight': 700, 'text-anchor': 'middle' }, txt));
    } else if (d.tool === 'trendline' && pts.length >= 2) {
      const x1 = tToX(pts[0].t), y1 = pToY(pts[0].p);
      const x2 = tToX(pts[1].t), y2 = pToY(pts[1].p);
      if (x1 === null || y1 === null || x2 === null || y2 === null) return;
      drawSvg.appendChild(svgEl('line', { x1, y1, x2, y2, stroke: col, 'stroke-width': 2 + extraW, 'stroke-dasharray': dash }));
      drawSvg.appendChild(svgEl('circle', { cx: x1, cy: y1, r: isSel ? 5 : 3.5, fill: col }));
      drawSvg.appendChild(svgEl('circle', { cx: x2, cy: y2, r: isSel ? 5 : 3.5, fill: col }));
    } else if (d.tool === 'box' && pts.length >= 2) {
      const x1 = tToX(pts[0].t), y1 = pToY(pts[0].p);
      const x2 = tToX(pts[1].t), y2 = pToY(pts[1].p);
      if (x1 === null || y1 === null || x2 === null || y2 === null) return;
      const rx = Math.min(x1, x2), ry = Math.min(y1, y2), rw = Math.max(2, Math.abs(x2 - x1)), rh = Math.max(2, Math.abs(y2 - y1));
      drawSvg.appendChild(svgEl('rect', { x: rx, y: ry, width: rw, height: rh, fill: col, 'fill-opacity': isSel ? 0.22 : 0.14, stroke: col, 'stroke-width': 1.4 + extraW, 'stroke-dasharray': dash }));
      drawSvg.appendChild(svgEl('text', { x: rx + 4, y: ry + 11, fill: col, 'font-size': 8.5, 'font-weight': 800 }, Math.max(pts[0].p, pts[1].p).toFixed(2)));
      drawSvg.appendChild(svgEl('text', { x: rx + 4, y: ry + rh - 3, fill: col, 'font-size': 8.5, 'font-weight': 800 }, Math.min(pts[0].p, pts[1].p).toFixed(2)));
    } else if (d.tool === 'ruler' && pts.length >= 2) {
      const x1 = tToX(pts[0].t), y1 = pToY(pts[0].p);
      const x2 = tToX(pts[1].t), y2 = pToY(pts[1].p);
      if (x1 === null || y1 === null || x2 === null || y2 === null) return;
      const diff = pts[1].p - pts[0].p;
      const pct = pts[0].p > 0 ? (diff / pts[0].p) * 100 : 0;
      const rCol = diff >= 0 ? '#089981' : '#F23645';
      const rx = Math.min(x1, x2), ry = Math.min(y1, y2), rw = Math.max(2, Math.abs(x2 - x1)), rh = Math.max(2, Math.abs(y2 - y1));
      drawSvg.appendChild(svgEl('rect', { x: rx, y: ry, width: rw, height: rh, fill: rCol, 'fill-opacity': 0.12, stroke: rCol, 'stroke-width': 1.2 + extraW, 'stroke-dasharray': '3,2' }));
      const label = `${diff >= 0 ? '+' : ''}${diff.toFixed(2)} (${pct >= 0 ? '+' : ''}${pct.toFixed(2)}%) • ${fmtDur(pts[0].t, pts[1].t)}`;
      const lw = Math.max(96, label.length * 5.8);
      const cx = rx + rw / 2, cy = ry + rh / 2;
      drawSvg.appendChild(svgEl('rect', { x: cx - lw / 2, y: cy - 10, width: lw, height: 19, rx: 5, fill: '#131722', stroke: rCol, 'stroke-width': 1 }));
      drawSvg.appendChild(svgEl('text', { x: cx, y: cy + 3, fill: rCol, 'font-size': 9, 'font-weight': 800, 'text-anchor': 'middle' }, label));
    } else if (d.tool === 'fibRet' && pts.length >= 2) {
      const x1 = tToX(pts[0].t), x2 = tToX(pts[1].t);
      if (x1 === null || x2 === null) return;
      const lx = Math.min(x1, x2), rx = Math.max(x1, x2, lx + 80);
      const hi = pts[0].p, lo = pts[1].p;
      const levels = [0, 0.236, 0.382, 0.5, 0.618, 0.786, 1.0];
      const colors = ['#94A3B8', '#F23645', '#F59E0B', '#089981', '#14B8A6', '#2962FF', '#94A3B8'];
      for (let i = 0; i < levels.length; i++) {
        const lv = levels[i];
        const price = hi - (hi - lo) * lv;
        const y = pToY(price);
        if (y === null) continue;
        drawSvg.appendChild(svgEl('line', { x1: lx, y1: y, x2: Math.min(w, rx), y2: y, stroke: colors[i], 'stroke-width': (lv === 0.5 || lv === 0.618 ? 1.5 : 1) + extraW * 0.5, 'stroke-opacity': 0.85 }));
        drawSvg.appendChild(svgEl('text', { x: lx + 3, y: y - 2, fill: colors[i], 'font-size': 8.5, 'font-weight': 700 }, `${(lv * 100).toFixed(1)}% (${price.toFixed(2)})`));
      }
    } else if (d.tool === 'fibExt' && pts.length >= 3) {
      const xA = tToX(pts[0].t), yA = pToY(pts[0].p);
      const xB = tToX(pts[1].t), yB = pToY(pts[1].p);
      const xC = tToX(pts[2].t), yC = pToY(pts[2].p);
      if (xA !== null && yA !== null && xB !== null && yB !== null && xC !== null && yC !== null) {
        drawSvg.appendChild(svgEl('polyline', { points: `${xA},${yA} ${xB},${yB} ${xC},${yC}`, fill: 'none', stroke: '#A855F7', 'stroke-width': 1.2 + extraW, 'stroke-dasharray': '4,3' }));
      }
      const impulse = pts[1].p - pts[0].p;
      const levels = [0, 0.618, 1.0, 1.272, 1.618, 2.0, 2.618];
      const lx = xC !== null ? xC : 20;
      for (const lv of levels) {
        const price = pts[2].p + impulse * lv;
        const y = pToY(price);
        if (y === null) continue;
        drawSvg.appendChild(svgEl('line', { x1: lx, y1: y, x2: w, y2: y, stroke: '#A855F7', 'stroke-width': lv === 1.618 || lv === 1.0 ? 1.5 : 1, 'stroke-opacity': 0.8 }));
        drawSvg.appendChild(svgEl('text', { x: lx + 3, y: y - 2, fill: '#D8B4FE', 'font-size': 8.5, 'font-weight': 700 }, `Ext ${(lv * 100).toFixed(1)}% (${price.toFixed(2)})`));
      }
    } else if (d.tool === 'channel' && pts.length >= 3) {
      const t1 = pts[0].t, p1 = pts[0].p, t2 = pts[1].t, p2 = pts[1].p, t3 = pts[2].t, p3 = pts[2].p;
      const dt = t2 - t1;
      const interp = Math.abs(dt) < 1 ? p1 : p1 + ((p2 - p1) * (t3 - t1)) / dt;
      const offset = p3 - interp;
      const x1 = tToX(t1), y1 = pToY(p1), x2 = tToX(t2), y2 = pToY(p2);
      const y1b = pToY(p1 + offset), y2b = pToY(p2 + offset);
      const y1m = pToY(p1 + offset / 2), y2m = pToY(p2 + offset / 2);
      if (x1 === null || y1 === null || x2 === null || y2 === null || y1b === null || y2b === null) return;
      drawSvg.appendChild(svgEl('polygon', { points: `${x1},${y1} ${x2},${y2} ${x2},${y2b} ${x1},${y1b}`, fill: col, 'fill-opacity': isSel ? 0.2 : 0.12 }));
      drawSvg.appendChild(svgEl('line', { x1, y1, x2, y2, stroke: col, 'stroke-width': 1.8 + extraW }));
      drawSvg.appendChild(svgEl('line', { x1, y1: y1b, x2, y2: y2b, stroke: col, 'stroke-width': 1.8 + extraW }));
      if (y1m !== null && y2m !== null) {
        drawSvg.appendChild(svgEl('line', { x1, y1: y1m, x2, y2: y2m, stroke: col, 'stroke-width': 1, 'stroke-dasharray': '4,3', 'stroke-opacity': 0.8 }));
      }
    }

    // Draw interactive white-ringed drag handles when selected
    if (isSel && !isPreview) {
      if (d.tool === 'hline') {
        const y = pToY(pts[0].p);
        if (y !== null) {
          drawSvg.appendChild(svgEl('circle', { cx: w * 0.5, cy: y, r: 7, fill: col, stroke: '#FFFFFF', 'stroke-width': 2 }));
        }
      } else {
        for (const pt of pts) {
          const hx = tToX(pt.t), hy = pToY(pt.p);
          if (hx !== null && hy !== null) {
            drawSvg.appendChild(svgEl('circle', { cx: hx, cy: hy, r: 6.5, fill: col, stroke: '#FFFFFF', 'stroke-width': 2 }));
          }
        }
      }
    }
  }

  function renderDrawings() {
    while (drawSvg.firstChild) drawSvg.removeChild(drawSvg.firstChild);
    for (const d of drawings) renderSingleDrawing(d, false);
    if (activeTool !== 'none' && pendingPoints.length > 0) {
      const previewPts = previewCursor ? pendingPoints.concat([previewCursor]) : pendingPoints;
      if (previewPts.length >= 2) {
        renderSingleDrawing({ tool: activeTool, points: previewPts, colorHex: TOOL_COLOR[activeTool] }, true);
      }
      for (const pp of pendingPoints) {
        const px = tToX(pp.t), py = pToY(pp.p);
        if (px !== null && py !== null) {
          drawSvg.appendChild(svgEl('circle', { cx: px, cy: py, r: 4.5, fill: '#2962FF', stroke: '#131722', 'stroke-width': 1.5 }));
        }
      }
    }
  }

  function distToSegment(px, py, x1, y1, x2, y2) {
    const dx = x2 - x1, dy = y2 - y1;
    const lenSq = dx * dx + dy * dy;
    if (lenSq < 1e-6) return Math.hypot(px - x1, py - y1);
    let t = ((px - x1) * dx + (py - y1) * dy) / lenSq;
    t = Math.max(0, Math.min(1, t));
    return Math.hypot(px - (x1 + t * dx), py - (y1 + t * dy));
  }

  function hitTestDrawing(px, py) {
    for (let i = drawings.length - 1; i >= 0; i--) {
      const d = drawings[i];
      const pts = d.points || [];
      if (!pts.length) continue;
      if (d.tool === 'hline') {
        const y = pToY(pts[0].p);
        if (y !== null && Math.abs(py - y) <= 14) return d.id;
      } else if (d.tool === 'note') {
        const x = tToX(pts[0].t), y = pToY(pts[0].p);
        if (x !== null && y !== null && Math.hypot(px - x, py - (y - 12)) <= 22) return d.id;
      } else if ((d.tool === 'trendline' || d.tool === 'ruler' || d.tool === 'box') && pts.length >= 2) {
        const x1 = tToX(pts[0].t), y1 = pToY(pts[0].p);
        const x2 = tToX(pts[1].t), y2 = pToY(pts[1].p);
        if (x1 === null || y1 === null || x2 === null || y2 === null) continue;
        if (d.tool === 'trendline' && distToSegment(px, py, x1, y1, x2, y2) <= 14) return d.id;
        if (d.tool !== 'trendline') {
          const rx = Math.min(x1, x2), ry = Math.min(y1, y2), rw = Math.abs(x2 - x1), rh = Math.abs(y2 - y1);
          if (px >= rx - 8 && px <= rx + rw + 8 && py >= ry - 8 && py <= ry + rh + 8) return d.id;
        }
      } else {
        for (const pt of pts) {
          const x = tToX(pt.t), y = pToY(pt.p);
          if (x !== null && y !== null && Math.hypot(px - x, py - y) <= 18) return d.id;
        }
      }
    }
    return null;
  }

  let dragState = null; // { id, mode: 'point'|'move', pointIdx, startX, startY, startPts, startPtTime, startPtPrice, moved }
  let erasedDuringDrag = new Set();

  function hitTestSelectedHandle(px, py) {
    if (selectedDrawingId === null) return null;
    const d = drawings.find((x) => x.id === selectedDrawingId);
    if (!d || !Array.isArray(d.points)) return null;
    const w = mainWrap.clientWidth || 300;
    if (d.tool === 'hline') {
      const y = pToY(d.points[0].p);
      if (y !== null && Math.abs(py - y) <= 20) return { id: d.id, mode: 'point', pointIdx: 0 };
      return null;
    }
    for (let idx = 0; idx < d.points.length; idx++) {
      const hx = tToX(d.points[idx].t), hy = pToY(d.points[idx].p);
      if (hx !== null && hy !== null && Math.hypot(px - hx, py - hy) <= 20) {
        return { id: d.id, mode: 'point', pointIdx: idx };
      }
    }
    if (hitTestDrawing(px, py) === d.id) {
      return { id: d.id, mode: 'move', pointIdx: -1 };
    }
    return null;
  }

  function syncEditOverlayState() {
    const needOverlay = activeTool !== 'none' || selectedDrawingId !== null;
    drawOverlay.style.display = needOverlay ? 'block' : 'none';
    drawOverlay.style.cursor = activeTool === 'eraser' ? 'not-allowed' : (selectedDrawingId !== null ? 'move' : 'crosshair');
    const lockScroll = activeTool !== 'none' || selectedDrawingId !== null;
    chart.applyOptions({
      handleScroll: lockScroll ? false : { mouseWheel: true, pressedMouseMove: true, horzTouchDrag: true, vertTouchDrag: !!cfg.isFullscreen },
      handleScale: lockScroll ? false : { axisPressedMouseMove: { time: true, price: true }, axisDoubleClickReset: { time: true, price: true }, mouseWheel: true, pinch: true },
    });
    updateBanner();
  }

  chart.subscribeClick((param) => {
    if (activeTool !== 'none' || !param || !param.point) return;
    const hitId = hitTestDrawing(param.point.x, param.point.y);
    if (hitId !== null && hitId !== undefined) {
      selectedDrawingId = hitId;
      drawEditBar.style.display = 'flex';
      syncEditOverlayState();
      renderDrawings();
    } else if (selectedDrawingId !== null) {
      selectedDrawingId = null;
      drawEditBar.style.display = 'none';
      syncEditOverlayState();
      renderDrawings();
    }
  });

  chart.timeScale().subscribeVisibleLogicalRangeChange(() => {
    renderDrawings();
    updateLatestButton();
  });
  chart.timeScale().subscribeVisibleTimeRangeChange(() => {
    renderDrawings();
    updateLatestButton();
  });

  function updateBanner() {
    if (activeTool === 'eraser') {
      drawBanner.style.display = 'block';
      drawBanner.style.background = 'rgba(242, 54, 69, 0.94)';
      drawBanner.textContent = cfg.isRtl
        ? 'وضع الممحاة • اضغط أو اسحب فوق أي رسمة لحذفها'
        : 'Eraser Mode • Tap or drag over any drawing to delete';
      return;
    }
    drawBanner.style.background = 'rgba(41, 98, 255, 0.94)';
    if (activeTool === 'none' && selectedDrawingId !== null) {
      drawBanner.style.display = 'block';
      drawBanner.textContent = cfg.isRtl
        ? 'اسحب الرسمة أو نقاطها للتحريك • أو اضغط بالخارج للعودة'
        : 'Drag drawing or handles to move • Tap outside to finish';
      return;
    }
    const need = TOOL_PTS[activeTool] || 0;
    if (need === 0) {
      drawBanner.style.display = 'none';
      return;
    }
    const step = pendingPoints.length + 1;
    drawBanner.style.display = 'block';
    const mag = magnetEnabled ? ' 🧲' : '';
    drawBanner.textContent = cfg.isRtl
      ? `وضع الرسم${mag} • ضع النقطة ${step} من ${need}`
      : `Draw Mode${mag} • Tap point ${step} of ${need}`;
  }

  function snapToNearestOhlc(t, p, screenY) {
    if (!magnetEnabled || !latestBars.length || !primarySeries) return p;
    let best = latestBars[0];
    let bestDt = Math.abs(best.t - t);
    for (let i = 1; i < latestBars.length; i++) {
      const dt = Math.abs(latestBars[i].t - t);
      if (dt < bestDt) { bestDt = dt; best = latestBars[i]; }
    }
    const candidates = [best.o, best.h, best.l, best.c].filter(Number.isFinite);
    let snapped = p;
    let minPx = 22;
    for (const c of candidates) {
      const cy = primarySeries.priceToCoordinate(c);
      if (cy !== null && Math.abs(cy - screenY) < minPx) {
        minPx = Math.abs(cy - screenY);
        snapped = c;
      }
    }
    return snapped;
  }

  function coordFromEvent(ev) {
    const rect = mainWrap.getBoundingClientRect();
    const touch = ev.touches && ev.touches[0] ? ev.touches[0] : (ev.changedTouches && ev.changedTouches[0] ? ev.changedTouches[0] : ev);
    const x = touch.clientX - rect.left;
    const y = touch.clientY - rect.top;
    if (!primarySeries) return null;
    const t = chart.timeScale().coordinateToTime(x);
    let p = primarySeries.coordinateToPrice(y);
    if (t === null || p === null || !Number.isFinite(p)) return null;
    p = snapToNearestOhlc(Number(t), Number(p), y);
    return { t: Number(t), p: Number(p) };
  }

  function rawPixelFromEvent(ev) {
    const rect = mainWrap.getBoundingClientRect();
    const touch = ev.touches && ev.touches[0] ? ev.touches[0] : (ev.changedTouches && ev.changedTouches[0] ? ev.changedTouches[0] : ev);
    return { x: touch.clientX - rect.left, y: touch.clientY - rect.top };
  }

  function eraseAtPixel(px, py) {
    const hitId = hitTestDrawing(px, py);
    if (hitId !== null && hitId !== undefined && !erasedDuringDrag.has(hitId)) {
      erasedDuringDrag.add(hitId);
      drawings = drawings.filter((d) => d.id !== hitId);
      renderDrawings();
      postFlutter({ type: 'drawingDeleted', id: hitId });
    }
  }

  drawOverlay.addEventListener('pointerdown', (ev) => {
    const px = rawPixelFromEvent(ev);
    ev.preventDefault();
    ev.stopPropagation();

    // 1. Eraser tool: tap or drag to erase specific drawings
    if (activeTool === 'eraser') {
      erasedDuringDrag = new Set();
      dragState = { mode: 'erase' };
      eraseAtPixel(px.x, px.y);
      return;
    }

    // 2. Edit / Move selected drawing in Pan mode
    if (activeTool === 'none' && selectedDrawingId !== null) {
      const handle = hitTestSelectedHandle(px.x, px.y);
      if (handle) {
        const d = drawings.find((x) => x.id === handle.id);
        const cur = coordFromEvent(ev);
        if (d && cur) {
          dragState = {
            id: d.id,
            mode: handle.mode,
            pointIdx: handle.pointIdx,
            startT: cur.t,
            startP: cur.p,
            startPts: d.points.map((pt) => ({ t: pt.t, p: pt.p })),
            moved: false,
          };
        }
        return;
      }
      // Tapped another drawing -> select it; tapped empty space -> deselect
      const otherId = hitTestDrawing(px.x, px.y);
      if (otherId !== null && otherId !== undefined) {
        selectedDrawingId = otherId;
        drawEditBar.style.display = 'flex';
        syncEditOverlayState();
        renderDrawings();
      } else {
        selectedDrawingId = null;
        drawEditBar.style.display = 'none';
        syncEditOverlayState();
        renderDrawings();
      }
      return;
    }

    // 3. Creating a new drawing
    if (activeTool === 'none') return;
    const pt = coordFromEvent(ev);
    if (!pt) return;
    if (activeTool === 'note') {
      postFlutter({ type: 'requestNoteText', timeSec: pt.t, price: pt.p });
      return;
    }
    pendingPoints.push(pt);
    const need = TOOL_PTS[activeTool] || 1;
    if (pendingPoints.length >= need) {
      const done = {
        type: 'drawingCreated',
        tool: activeTool,
        points: pendingPoints.slice(),
        colorHex: TOOL_COLOR[activeTool] || '#F0B90B',
        text: '',
      };
      pendingPoints = [];
      previewCursor = null;
      postFlutter(done);
    }
    updateBanner();
    renderDrawings();
  });

  drawOverlay.addEventListener('pointermove', (ev) => {
    if (dragState && dragState.mode === 'erase') {
      const px = rawPixelFromEvent(ev);
      eraseAtPixel(px.x, px.y);
      return;
    }
    if (dragState && (dragState.mode === 'point' || dragState.mode === 'move')) {
      const cur = coordFromEvent(ev);
      if (!cur) return;
      const d = drawings.find((x) => x.id === dragState.id);
      if (!d) return;
      dragState.moved = true;
      if (dragState.mode === 'point') {
        const nextPts = dragState.startPts.map((pt) => ({ t: pt.t, p: pt.p }));
        nextPts[dragState.pointIdx] = { t: cur.t, p: Number(cur.p.toFixed(4)) };
        d.points = nextPts;
      } else {
        const dt = cur.t - dragState.startT;
        const dp = cur.p - dragState.startP;
        d.points = dragState.startPts.map((pt) => ({
          t: Math.round(pt.t + dt),
          p: Number((pt.p + dp).toFixed(4)),
        }));
      }
      renderDrawings();
      return;
    }
    if (activeTool === 'none' || pendingPoints.length === 0) return;
    const pt = coordFromEvent(ev);
    if (pt) {
      previewCursor = pt;
      renderDrawings();
    }
  });

  function finishDrag() {
    if (!dragState) return;
    const st = dragState;
    dragState = null;
    if (st.moved && (st.mode === 'point' || st.mode === 'move')) {
      const d = drawings.find((x) => x.id === st.id);
      if (d) {
        postFlutter({ type: 'drawingUpdated', id: d.id, points: d.points });
      }
    }
  }
  drawOverlay.addEventListener('pointerup', finishDrag);
  drawOverlay.addEventListener('pointercancel', finishDrag);

  function updateIndicators(ind, baseLinePts) {
    // Aux indicator series are only built on full rebuild; skip on incremental tick if unchanged.
    if (baseLinePts.length >= 2 && primarySeries) {
      if (ind.emaSma) {
        const e9 = chart.addLineSeries({ color: '#38BDF8', lineWidth: 1.3, priceLineVisible: false, lastValueVisible: false });
        e9.setData(calcEMA(baseLinePts, 9)); auxSeriesList.push(e9);
        const e21 = chart.addLineSeries({ color: '#F59E0B', lineWidth: 1.3, priceLineVisible: false, lastValueVisible: false });
        e21.setData(calcEMA(baseLinePts, 21)); auxSeriesList.push(e21);
        const s50 = chart.addLineSeries({ color: '#A855F7', lineWidth: 1.3, priceLineVisible: false, lastValueVisible: false });
        s50.setData(calcSMA(baseLinePts, 50)); auxSeriesList.push(s50);
      }
      if (ind.boll && baseLinePts.length >= 20) {
        const bb = calcBB(baseLinePts, 20, 2);
        const uS = chart.addLineSeries({ color: 'rgba(56,189,248,0.65)', lineWidth: 1.1, lineStyle: 2, priceLineVisible: false, lastValueVisible: false });
        const lS = chart.addLineSeries({ color: 'rgba(56,189,248,0.65)', lineWidth: 1.1, lineStyle: 2, priceLineVisible: false, lastValueVisible: false });
        uS.setData(bb.u); lS.setData(bb.l);
        auxSeriesList.push(uS, lS);
      }
      if (ind.autoSr) {
        let hi = -Infinity, lo = Infinity;
        for (const p of baseLinePts) {
          if (p.value > hi) hi = p.value;
          if (p.value < lo) lo = p.value;
        }
        if (Number.isFinite(hi) && Number.isFinite(lo) && hi > lo) {
          const mid = (hi + lo) / 2;
          priceLines.push(primarySeries.createPriceLine({ price: hi, color: 'rgba(242,54,69,0.7)', lineWidth: 1, lineStyle: 2, axisLabelVisible: true, title: 'R' }));
          priceLines.push(primarySeries.createPriceLine({ price: mid, color: 'rgba(240,185,11,0.55)', lineWidth: 1, lineStyle: 3, axisLabelVisible: true, title: 'Pivot' }));
          priceLines.push(primarySeries.createPriceLine({ price: lo, color: 'rgba(8,153,129,0.7)', lineWidth: 1, lineStyle: 2, axisLabelVisible: true, title: 'S' }));
        }
      }
      ensureSubPanes(ind, baseLinePts);
    } else {
      ensureSubPanes({}, []);
    }
  }

  // Public API called from Flutter
  window.setProChartData = function(nextCfg) {
    cfg = Object.assign({}, cfg, nextCfg || {});
    if (cfg.theme) applyChartTheme(cfg.theme);
    updateLiveClock();

    chart.applyOptions({
      handleScroll: {
        mouseWheel: true,
        pressedMouseMove: activeTool === 'none',
        horzTouchDrag: activeTool === 'none',
        vertTouchDrag: activeTool === 'none' && !!cfg.isFullscreen,
      },
      timeScale: {
        tickMarkFormatter: (t, tt) => fmtTick(t, tt),
      },
    });

    const ind = cfg.indicators || {};
    const structKey = JSON.stringify([
      cfg.mode,
      cfg.side,
      cfg.style,
      !!cfg.showSpread,
      !!cfg.percentMode,
      ind,
      cfg.walletAvgBuy || null,
      (cfg.series || []).map((s) => s.key),
      getTzOffsetSec(),
      cfg.intervalLabel || '',
      !!cfg.isFullscreen,
    ]);

    // Zero-flicker incremental update when only price bars changed
    if (structKey === lastStructKey && !cfg.autoFit && primarySeries && mainSeriesList.length > 0) {
      const prevRange = chart.timeScale().getVisibleLogicalRange();
      const scrollPos = chart.timeScale().scrollPosition();
      const nearRight = Number.isFinite(scrollPos) ? scrollPos >= -1.5 : true;

      if (cfg.mode === 'p2p') {
        const pts = Array.isArray(cfg.points) ? cfg.points : [];
        if (pts.length > 0) {
          const last = pts[pts.length - 1];
          latestBars = pts.map((p) => ({
            t: p.t,
            o: cfg.side === 'sell' ? p.so : p.bo,
            h: cfg.side === 'sell' ? p.sh : p.bh,
            l: cfg.side === 'sell' ? p.sl : p.bl,
            c: cfg.side === 'sell' ? p.sc : p.bc,
          }));
          for (const m of mainSeriesList) {
            if (m.isCandle) {
              const cData = pts.map((p) => m.key === 'buy'
                ? { time: p.t, open: p.bo, high: p.bh, low: p.bl, close: p.bc }
                : { time: p.t, open: p.so, high: p.sh, low: p.sl, close: p.sc });
              m.series.setData(cData);
              m.live = m.key === 'buy' ? last.bc : last.sc;
            } else {
              const lData = pts.map((p) => ({ time: p.t, value: m.key === 'buy' ? p.bc : p.sc }));
              m.series.setData(lData);
              m.live = m.key === 'buy' ? last.bc : last.sc;
            }
            if (m.isPrimary) primaryLive = m.live;
          }
          if (spreadSeries) {
            spreadSeries.setData(pts.map((p) => ({ time: p.t, value: Math.max(0, p.bc - p.sc), color: 'rgba(240,185,11,0.4)' })));
          }
          renderDefaultLegend(last.t);
        }
      } else if (cfg.mode === 'compare') {
        const seriesArr = Array.isArray(cfg.series) ? cfg.series : [];
        let lastTs = 0;
        for (let i = 0; i < seriesArr.length; i++) {
          const s = seriesArr[i];
          const match = mainSeriesList.find((m) => m.key === s.key);
          const solidPts = s.solid || [];
          if (match && solidPts.length > 0) {
            match.series.setData(solidPts);
            match.live = solidPts[solidPts.length - 1].value;
            if (match.isPrimary) primaryLive = match.live;
            const lt = solidPts[solidPts.length - 1].time;
            if (lt > lastTs) lastTs = lt;
          }
        }
        renderDefaultLegend(lastTs);
      }

      if (!nearRight && prevRange) {
        try { chart.timeScale().setVisibleLogicalRange(prevRange); } catch (_) {}
      }
      renderDrawings();
      updateLatestButton();
      return;
    }

    lastStructKey = structKey;
    clearChartSeries();
    latestBars = [];

    let baseLinePts = [];

    const walletAvgAutoscale = (original) => {
      const res = original();
      if (!res || !res.priceRange) return res;
      const wb = cfg.walletAvgBuy;
      if (wb && Number.isFinite(wb.price) && wb.price > 0 && !cfg.percentMode) {
        const lo = res.priceRange.minValue;
        const hi = res.priceRange.maxValue;
        if (hi > 0 && wb.price >= lo * 0.5 && wb.price <= hi * 2.0) {
          return {
            priceRange: {
              minValue: Math.min(lo, wb.price),
              maxValue: Math.max(hi, wb.price),
            },
            margins: res.margins,
          };
        }
      }
      return res;
    };

    if (cfg.mode === 'p2p') {
      const pts = Array.isArray(cfg.points) ? cfg.points : [];
      if (pts.length > 0) {
        latestBars = pts.map((p) => ({
          t: p.t,
          o: cfg.side === 'sell' ? p.so : p.bo,
          h: cfg.side === 'sell' ? p.sh : p.bh,
          l: cfg.side === 'sell' ? p.sl : p.bl,
          c: cfg.side === 'sell' ? p.sc : p.bc,
        }));
        const last = pts[pts.length - 1];
        if (cfg.style === 'candles') {
          const isSellPrimary = cfg.side === 'sell';
          const cs = chart.addCandlestickSeries({
            upColor: '#089981', downColor: '#F23645',
            borderUpColor: '#089981', borderDownColor: '#F23645',
            wickUpColor: '#089981', wickDownColor: '#F23645',
            autoscaleInfoProvider: walletAvgAutoscale,
          });
          const cData = pts.map((p) => isSellPrimary
            ? { time: p.t, open: p.so, high: p.sh, low: p.sl, close: p.sc }
            : { time: p.t, open: p.bo, high: p.bh, low: p.bl, close: p.bc });
          cs.setData(cData);
          const lv = isSellPrimary ? last.sc : last.bc;
          const pKey = isSellPrimary ? 'sell' : 'buy';
          mainSeriesList.push({
            key: pKey,
            label: isSellPrimary ? (cfg.labels.sell || 'Sell') : (cfg.labels.buy || 'Buy'),
            color: isSellPrimary ? '#F23645' : '#089981',
            series: cs,
            live: lv,
            isPrimary: true,
            isCandle: true,
          });
          primarySeries = cs;
          primaryLive = lv;
          baseLinePts = cData.map((x) => ({ time: x.time, value: x.close }));

          // When viewing Both + Candles, overlay Sell as a crisp line alongside Buy candles
          if (cfg.side === 'both') {
            const ss = chart.addLineSeries({ color: '#F23645', lineWidth: 1.8 });
            const sData = pts.map((p) => ({ time: p.t, value: p.sc }));
            ss.setData(sData);
            mainSeriesList.push({
              key: 'sell',
              label: cfg.labels.sell || 'Sell',
              color: '#F23645',
              series: ss,
              live: last.sc,
              isPrimary: false,
              isCandle: false,
            });
          }
        } else {
          if (cfg.side !== 'sell') {
            const bs = chart.addAreaSeries({ lineColor: '#089981', topColor: 'rgba(8,153,129,0.22)', bottomColor: 'rgba(8,153,129,0.01)', lineWidth: 2.2, autoscaleInfoProvider: walletAvgAutoscale });
            const bData = pts.map((p) => ({ time: p.t, value: p.bc }));
            bs.setData(bData);
            mainSeriesList.push({ key: 'buy', label: cfg.labels.buy || 'Buy', color: '#089981', series: bs, live: last.bc, isPrimary: true, isCandle: false });
            primarySeries = bs; primaryLive = last.bc;
            baseLinePts = bData;
          }
          if (cfg.side !== 'buy') {
            const ss = chart.addLineSeries({ color: '#F23645', lineWidth: 2.1, autoscaleInfoProvider: !primarySeries ? walletAvgAutoscale : undefined });
            const sData = pts.map((p) => ({ time: p.t, value: p.sc }));
            ss.setData(sData);
            mainSeriesList.push({ key: 'sell', label: cfg.labels.sell || 'Sell', color: '#F23645', series: ss, live: last.sc, isPrimary: !primarySeries, isCandle: false });
            if (!primarySeries) { primarySeries = ss; primaryLive = last.sc; baseLinePts = sData; }
          }
        }
        if (cfg.showSpread) {
          spreadSeries = chart.addHistogramSeries({ priceScaleId: 'spread', priceFormat: { type: 'price', precision: 2, minMove: 0.01 } });
          spreadSeries.priceScale().applyOptions({ scaleMargins: { top: 0.80, bottom: 0 } });
          spreadSeries.setData(pts.map((p) => ({ time: p.t, value: Math.max(0, p.bc - p.sc), color: 'rgba(240,185,11,0.4)' })));
        }
        renderDefaultLegend(last.t);
      }
    } else if (cfg.mode === 'compare') {
      const seriesArr = Array.isArray(cfg.series) ? cfg.series : [];
      let lastTs = 0;
      for (let i = 0; i < seriesArr.length; i++) {
        const s = seriesArr[i];
        const solidPts = s.solid || [];
        const dashedSegs = s.dashed || [];
        if (solidPts.length > 0) {
          const ls = chart.addLineSeries({
            color: s.color,
            lineWidth: 2.2,
            priceFormat: { type: 'price', precision: 2, minMove: 0.01 },
            autoscaleInfoProvider: !primarySeries ? walletAvgAutoscale : undefined,
          });
          ls.setData(solidPts);
          const lv = solidPts[solidPts.length - 1].value;
          const lt = solidPts[solidPts.length - 1].time;
          if (lt > lastTs) lastTs = lt;
          mainSeriesList.push({ key: s.key, label: s.label, color: s.color, series: ls, live: lv, isPrimary: !primarySeries, isCandle: false });
          if (!primarySeries) {
            primarySeries = ls;
            primaryLive = lv;
            baseLinePts = solidPts;
            latestBars = solidPts.map((p) => ({ t: p.time, o: p.value, h: p.value, l: p.value, c: p.value }));
          }
        }
        for (const seg of dashedSegs) {
          if (seg.length < 2) continue;
          const ds = chart.addLineSeries({
            color: s.color,
            lineWidth: 1.5,
            lineStyle: LightweightCharts.LineStyle.Dashed,
            lastValueVisible: false,
            priceLineVisible: false,
            crosshairMarkerVisible: false,
          });
          ds.setData(seg);
          auxSeriesList.push(ds);
          if (seg[seg.length - 1].time > lastTs) lastTs = seg[seg.length - 1].time;
        }
      }
      renderDefaultLegend(lastTs);
    }

    updateIndicators(ind, baseLinePts);

    // Wallet average buy price reference line (when toggled on)
    if (cfg.walletAvgBuy && Number.isFinite(cfg.walletAvgBuy.price) && cfg.walletAvgBuy.price > 0 && !cfg.percentMode && primarySeries) {
      const wb = cfg.walletAvgBuy;
      const title = wb.label || (cfg.isRtl ? 'متوسط الشراء' : 'Avg Buy');
      priceLines.push(primarySeries.createPriceLine({
        price: wb.price,
        color: '#089981',
        lineWidth: 2,
        lineStyle: LightweightCharts.LineStyle.Dashed,
        axisLabelVisible: true,
        title: title,
      }));
    }

    applyScaleButtons();
    if (cfg.autoFit !== false) {
      const visBars = Number(cfg.defaultVisibleBars);
      const totalBars = latestBars.length;
      if (Number.isFinite(visBars) && visBars > 0 && totalBars > visBars) {
        try {
          chart.timeScale().setVisibleLogicalRange({
            from: Math.max(0, totalBars - visBars),
            to: totalBars + 3,
          });
        } catch (_) {
          chart.timeScale().fitContent();
        }
      } else {
        chart.timeScale().fitContent();
      }
    }
    renderDrawings();
    updateLatestButton();
  };

  window.setProDrawings = function(list) {
    drawings = Array.isArray(list) ? list : [];
    renderDrawings();
  };

  window.setProTool = function(tool) {
    activeTool = tool || 'none';
    pendingPoints = [];
    previewCursor = null;
    dragState = null;
    if (activeTool !== 'none') {
      selectedDrawingId = null;
      drawEditBar.style.display = 'none';
    }
    syncEditOverlayState();
    renderDrawings();
  };

  window.setProMagnet = function(enabled) {
    magnetEnabled = !!enabled;
    updateBanner();
  };

  window.fitProChart = function() {
    autoScaleOn = true;
    applyScaleButtons();
    chart.timeScale().fitContent();
    renderDrawings();
    updateLatestButton();
  };

  window.addEventListener('resize', resizeAll);
  updateLiveClock();
  resizeAll();
})();
</script>
</body>
</html>''';
}
