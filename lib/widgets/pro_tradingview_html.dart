/// Self-contained offline TradingView Lightweight Charts v4.2.3 HTML/JS engine
/// with:
/// - Non-overlapping top HUD showing cursor price + Δ & % vs current live price
/// - Multi-series compare mode with solid real lines + dashed gap-fill lines
/// - 5 Technical Indicators: EMA 9/21 & SMA 50, Bollinger Bands, Auto High/Low & S/R,
///   RSI 14 sub-pane, and MACD (12,26,9) sub-pane (synced time scales)
/// - 8 SVG Drawing Tools: H-Line, Trendline, Measure Ruler, Fib Retracement,
///   Fib Extension (3-pt), Parallel Channel (3-pt), Price Zone Box, and Note
/// - Clean `navigate` vs `draw` mode switching (`handleScroll` / `handleScale`)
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
    background: #0E131D;
    color: #ECEFF4;
    font-family: system-ui, -apple-system, "Segoe UI", Roboto, sans-serif;
    user-select: none;
    touch-action: none;
  }
  #root { display: flex; flex-direction: column; width: 100%; height: 100%; }
  #legend-bar {
    flex: 0 0 auto;
    background: #131926;
    border-bottom: 1px solid #222B3B;
    padding: 5px 8px;
    font-size: 10.5px;
    line-height: 1.35;
    min-height: 36px;
  }
  .leg-top { display: flex; justify-content: space-between; align-items: center; gap: 6px; margin-bottom: 2px; }
  .leg-pair { font-weight: 800; color: #F0B90B; font-size: 10.5px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
  .leg-time { color: #8E9AAF; font-size: 9.5px; font-variant-numeric: tabular-nums; white-space: nowrap; }
  .leg-vals { display: flex; flex-wrap: wrap; align-items: center; gap: 6px; font-variant-numeric: tabular-nums; }
  .lv { font-weight: 700; white-space: nowrap; }
  .lv-delta { font-size: 9.5px; font-weight: 800; padding: 0 4px; border-radius: 4px; background: rgba(255,255,255,0.06); }
  .pos { color: #0ECB81; }
  .neg { color: #F6465D; }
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
    background: rgba(240, 185, 11, 0.94);
    color: #0B0E14;
    padding: 3px 10px;
    border-radius: 999px;
    font-size: 10.5px;
    font-weight: 800;
    white-space: nowrap;
    box-shadow: 0 2px 8px rgba(0,0,0,0.4);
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
    border-left: 2px solid #F0B90B;
    box-shadow: -2px 2px 8px rgba(0,0,0,0.45);
    pointer-events: none;
    font-variant-numeric: tabular-nums;
    line-height: 1.18;
  }
  #y-crosshair-tag .yct-price {
    font-size: 10.5px;
    font-weight: 900;
    color: #0B0E14;
  }
  #y-crosshair-tag .yct-pct {
    font-size: 9px;
    font-weight: 800;
    color: #334155;
  }
  #y-crosshair-tag .yct-pct.up { color: #059669; }
  #y-crosshair-tag .yct-pct.dn { color: #DC2626; }
  .sub-pane {
    flex: 0 0 88px;
    position: relative;
    border-top: 1px solid #222B3B;
    display: none;
    width: 100%;
  }
  .sub-label {
    position: absolute; top: 2px; left: 6px;
    z-index: 5;
    font-size: 9px; font-weight: 800;
    color: #8E9AAF;
    pointer-events: none;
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
      <div id="y-crosshair-tag"><span class="yct-price">--</span><span class="yct-pct">--</span></div>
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
</div>

<script>
(function() {
  const legendBar = document.getElementById('legend-bar');
  const mainWrap = document.getElementById('main-wrap');
  const mainCanvas = document.getElementById('main-canvas');
  const drawSvg = document.getElementById('draw-svg');
  const drawOverlay = document.getElementById('draw-overlay');
  const drawBanner = document.getElementById('draw-banner');
  const yTag = document.getElementById('y-crosshair-tag');
  const yTagPrice = yTag.querySelector('.yct-price');
  const yTagPct = yTag.querySelector('.yct-pct');
  const rsiPane = document.getElementById('rsi-pane');
  const rsiCanvas = document.getElementById('rsi-canvas');
  const macdPane = document.getElementById('macd-pane');
  const macdCanvas = document.getElementById('macd-canvas');

  const fmtLibyaTick = (sec, tickType) => {
    const d = new Date((Number(sec) + 7200) * 1000);
    const pad = (n) => String(n).padStart(2, '0');
    if (tickType <= 2) return `${pad(d.getUTCMonth()+1)}/${pad(d.getUTCDate())}`;
    return `${pad(d.getUTCHours())}:${pad(d.getUTCMinutes())}`;
  };

  const chartOpts = (showTimeAxis) => ({
    layout: {
      background: { color: '#0E131D' },
      textColor: '#8E9AAF',
      fontSize: 10,
    },
    localization: {
      timeFormatter: (t) => fmtTime(Number(t)),
    },
    grid: {
      vertLines: { color: 'rgba(38,48,66,0.35)' },
      horzLines: { color: 'rgba(38,48,66,0.45)' },
    },
    rightPriceScale: {
      borderColor: '#263042',
      scaleMargins: { top: 0.08, bottom: 0.08 },
    },
    timeScale: {
      borderColor: '#263042',
      timeVisible: true,
      secondsVisible: false,
      visible: showTimeAxis,
      tickMarkFormatter: (t, tickType) => fmtLibyaTick(t, tickType),
    },
    crosshair: {
      mode: LightweightCharts.CrosshairMode.Normal,
      vertLine: { color: 'rgba(240,185,11,0.55)', labelBackgroundColor: '#263042' },
      horzLine: { color: 'rgba(240,185,11,0.65)', labelVisible: false, labelBackgroundColor: '#F0B90B' },
    },
    handleScroll: { mouseWheel: true, pressedMouseMove: true, horzTouchDrag: true, vertTouchDrag: true },
    handleScale: { axisPressedMouseMove: true, mouseWheel: true, pinch: true },
  });

  const chart = LightweightCharts.createChart(mainCanvas, chartOpts(true));
  let rsiChart = null;
  let macdChart = null;
  let syncingRange = false;

  let cfg = { mode: 'p2p', isRtl: true, title: '', unit: 'LYD', percentMode: false, labels: {}, indicators: {} };
  let mainSeriesList = []; // [{key, label, color, series, live, isPrimary}]
  let auxSeriesList = [];
  let priceLines = [];
  let primarySeries = null;
  let primaryLive = NaN;
  let defaultLegendHtml = '';

  let drawings = [];
  let activeTool = 'none';
  let pendingPoints = [];
  let previewCursor = null;

  const TOOL_PTS = { none: 0, hline: 1, note: 1, trendline: 2, ruler: 2, fibRet: 2, box: 2, fibExt: 3, channel: 3 };
  const TOOL_COLOR = { hline: '#F0B90B', trendline: '#38BDF8', ruler: '#94A3B8', fibRet: '#F59E0B', fibExt: '#A855F7', channel: '#14B8A6', box: '#3B82F6', note: '#F0B90B' };

  function postFlutter(obj) {
    try {
      if (window.ChartBridge && window.ChartBridge.postMessage) {
        window.ChartBridge.postMessage(JSON.stringify(obj));
      }
    } catch (_) {}
  }

  function fmtTime(sec) {
    if (!Number.isFinite(sec) || sec <= 0) return '--';
    const d = new Date((sec + 7200) * 1000); // Libya UTC+2
    const pad = (n) => String(n).padStart(2, '0');
    return `${pad(d.getUTCMonth()+1)}/${pad(d.getUTCDate())} ${pad(d.getUTCHours())}:${pad(d.getUTCMinutes())}`;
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
        hist.push({ time: p.time, value: hv, color: hv >= 0 ? 'rgba(14,203,129,0.7)' : 'rgba(246,70,93,0.7)' });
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
      rsiChart.applyOptions({ timeScale: { visible: !showMacd } });
      if (window._rsiS) { try { rsiChart.removeSeries(window._rsiS); } catch (_) {} }
      const rsiData = calcRSI(baseLinePts, 14);
      window._rsiS = rsiChart.addLineSeries({ color: '#A855F7', lineWidth: 1.8, priceFormat: { type: 'price', precision: 1, minMove: 0.1 } });
      window._rsiS.setData(rsiData);
      window._rsiS.createPriceLine({ price: 70, color: 'rgba(246,70,93,0.5)', lineWidth: 1, lineStyle: 2, axisLabelVisible: true, title: '70' });
      window._rsiS.createPriceLine({ price: 30, color: 'rgba(14,203,129,0.5)', lineWidth: 1, lineStyle: 2, axisLabelVisible: true, title: '30' });
    }

    if (showMacd && macdChart) {
      if (window._macdS) { try { macdChart.removeSeries(window._macdS); } catch (_) {} }
      if (window._macdSig) { try { macdChart.removeSeries(window._macdSig); } catch (_) {} }
      if (window._macdHist) { try { macdChart.removeSeries(window._macdHist); } catch (_) {} }
      const m = calcMACD(baseLinePts);
      window._macdHist = macdChart.addHistogramSeries({ priceFormat: { type: 'price', precision: 3, minMove: 0.001 } });
      window._macdHist.setData(m.hist);
      window._macdS = macdChart.addLineSeries({ color: '#38BDF8', lineWidth: 1.5 });
      window._macdS.setData(m.macd);
      window._macdSig = macdChart.addLineSeries({ color: '#F59E0B', lineWidth: 1.5 });
      window._macdSig.setData(m.signal);
    }

    chart.applyOptions({ timeScale: { visible: !showRsi && !showMacd } });
    resizeAll();
  }

  function resizeAll() {
    const mw = mainWrap.clientWidth || 300;
    const mh = mainWrap.clientHeight || 200;
    chart.resize(mw, mh);
    drawSvg.setAttribute('viewBox', `0 0 ${mw} ${mh}`);
    if (rsiChart && rsiPane.style.display === 'block') {
      rsiChart.resize(rsiPane.clientWidth || mw, rsiPane.clientHeight || 88);
    }
    if (macdChart && macdPane.style.display === 'block') {
      macdChart.resize(macdPane.clientWidth || mw, macdPane.clientHeight || 88);
    }
    renderDrawings();
  }

  function buildLegendHtml(timeSec, items) {
    const dir = cfg.isRtl ? 'rtl' : 'ltr';
    legendBar.setAttribute('dir', dir);
    let html = `<div class="leg-top"><span class="leg-pair">${cfg.title || ''}</span><span class="leg-time">${fmtTime(timeSec)}</span></div>`;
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
    const items = mainSeriesList.map((m) => ({ label: m.label, color: m.color, val: m.live, live: m.live }));
    defaultLegendHtml = buildLegendHtml(lastTs, items);
    legendBar.innerHTML = defaultLegendHtml;
  }

  chart.subscribeCrosshairMove((param) => {
    // Update Binance-style two-line floating Y-axis tag (price + % vs live)
    if (!param || !param.point || !Number.isFinite(param.point.y) || !primarySeries) {
      yTag.style.display = 'none';
      if (defaultLegendHtml) legendBar.innerHTML = defaultLegendHtml;
      return;
    }

    const mh = mainWrap.clientHeight || 200;
    const yPrice = primarySeries.coordinateToPrice(param.point.y);
    let yPctStr = '';
    if (Number.isFinite(yPrice)) {
      yTagPrice.textContent = fmtVal(yPrice);
      yTagPct.className = 'yct-pct';
      if (cfg.percentMode) {
        const baseLive = Number.isFinite(primaryLive) ? primaryLive : 0;
        const diffPct = yPrice - baseLive;
        const sign = diffPct >= 0 ? '+' : '';
        yPctStr = `${sign}${diffPct.toFixed(2)}%`;
        yTagPct.textContent = yPctStr;
        yTagPct.classList.add(diffPct >= 0 ? 'up' : 'dn');
      } else if (Number.isFinite(primaryLive) && primaryLive > 0) {
        const pct = ((yPrice - primaryLive) / primaryLive) * 100;
        const sign = pct >= 0 ? '+' : '';
        yPctStr = `${sign}${pct.toFixed(2)}%`;
        yTagPct.textContent = yPctStr;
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
    const col = d.colorHex || TOOL_COLOR[d.tool] || '#F0B90B';
    const w = mainWrap.clientWidth || 300;
    const h = mainWrap.clientHeight || 200;
    const dash = isPreview ? '4,3' : '';

    if (d.tool === 'hline') {
      const y = pToY(pts[0].p);
      if (y === null) return;
      drawSvg.appendChild(svgEl('line', { x1: 0, y1: y, x2: w, y2: y, stroke: col, 'stroke-width': 1.6, 'stroke-dasharray': dash || '5,3' }));
      drawSvg.appendChild(svgEl('rect', { x: 4, y: y - 14, width: 58, height: 13, rx: 3, fill: col }));
      drawSvg.appendChild(svgEl('text', { x: 33, y: y - 4, fill: '#0B0E14', 'font-size': 9, 'font-weight': 800, 'text-anchor': 'middle' }, pts[0].p.toFixed(2)));
    } else if (d.tool === 'note') {
      const x = tToX(pts[0].t), y = pToY(pts[0].p);
      if (x === null || y === null) return;
      const txt = d.text || 'Note';
      const tw = Math.max(40, txt.length * 6.5 + 14);
      drawSvg.appendChild(svgEl('circle', { cx: x, cy: y, r: 4, fill: col }));
      drawSvg.appendChild(svgEl('line', { x1: x, y1: y, x2: x, y2: y - 16, stroke: col, 'stroke-width': 1.2 }));
      drawSvg.appendChild(svgEl('rect', { x: x - tw / 2, y: y - 34, width: tw, height: 18, rx: 5, fill: '#1C2331', stroke: col, 'stroke-width': 1 }));
      drawSvg.appendChild(svgEl('text', { x: x, y: y - 22, fill: '#ECEFF4', 'font-size': 9.5, 'font-weight': 700, 'text-anchor': 'middle' }, txt));
    } else if (d.tool === 'trendline' && pts.length >= 2) {
      const x1 = tToX(pts[0].t), y1 = pToY(pts[0].p);
      const x2 = tToX(pts[1].t), y2 = pToY(pts[1].p);
      if (x1 === null || y1 === null || x2 === null || y2 === null) return;
      drawSvg.appendChild(svgEl('line', { x1, y1, x2, y2, stroke: col, 'stroke-width': 2, 'stroke-dasharray': dash }));
      drawSvg.appendChild(svgEl('circle', { cx: x1, cy: y1, r: 3.5, fill: col }));
      drawSvg.appendChild(svgEl('circle', { cx: x2, cy: y2, r: 3.5, fill: col }));
    } else if (d.tool === 'box' && pts.length >= 2) {
      const x1 = tToX(pts[0].t), y1 = pToY(pts[0].p);
      const x2 = tToX(pts[1].t), y2 = pToY(pts[1].p);
      if (x1 === null || y1 === null || x2 === null || y2 === null) return;
      const rx = Math.min(x1, x2), ry = Math.min(y1, y2), rw = Math.max(2, Math.abs(x2 - x1)), rh = Math.max(2, Math.abs(y2 - y1));
      drawSvg.appendChild(svgEl('rect', { x: rx, y: ry, width: rw, height: rh, fill: col, 'fill-opacity': 0.14, stroke: col, 'stroke-width': 1.4, 'stroke-dasharray': dash }));
      drawSvg.appendChild(svgEl('text', { x: rx + 4, y: ry + 11, fill: col, 'font-size': 8.5, 'font-weight': 800 }, Math.max(pts[0].p, pts[1].p).toFixed(2)));
      drawSvg.appendChild(svgEl('text', { x: rx + 4, y: ry + rh - 3, fill: col, 'font-size': 8.5, 'font-weight': 800 }, Math.min(pts[0].p, pts[1].p).toFixed(2)));
    } else if (d.tool === 'ruler' && pts.length >= 2) {
      const x1 = tToX(pts[0].t), y1 = pToY(pts[0].p);
      const x2 = tToX(pts[1].t), y2 = pToY(pts[1].p);
      if (x1 === null || y1 === null || x2 === null || y2 === null) return;
      const diff = pts[1].p - pts[0].p;
      const pct = pts[0].p > 0 ? (diff / pts[0].p) * 100 : 0;
      const rCol = diff >= 0 ? '#0ECB81' : '#F6465D';
      const rx = Math.min(x1, x2), ry = Math.min(y1, y2), rw = Math.max(2, Math.abs(x2 - x1)), rh = Math.max(2, Math.abs(y2 - y1));
      drawSvg.appendChild(svgEl('rect', { x: rx, y: ry, width: rw, height: rh, fill: rCol, 'fill-opacity': 0.12, stroke: rCol, 'stroke-width': 1.2, 'stroke-dasharray': '3,2' }));
      const label = `${diff >= 0 ? '+' : ''}${diff.toFixed(2)} (${pct >= 0 ? '+' : ''}${pct.toFixed(2)}%) • ${fmtDur(pts[0].t, pts[1].t)}`;
      const lw = Math.max(96, label.length * 5.8);
      const cx = rx + rw / 2, cy = ry + rh / 2;
      drawSvg.appendChild(svgEl('rect', { x: cx - lw / 2, y: cy - 10, width: lw, height: 19, rx: 5, fill: '#0E131D', stroke: rCol, 'stroke-width': 1 }));
      drawSvg.appendChild(svgEl('text', { x: cx, y: cy + 3, fill: rCol, 'font-size': 9, 'font-weight': 800, 'text-anchor': 'middle' }, label));
    } else if (d.tool === 'fibRet' && pts.length >= 2) {
      const x1 = tToX(pts[0].t), x2 = tToX(pts[1].t);
      if (x1 === null || x2 === null) return;
      const lx = Math.min(x1, x2), rx = Math.max(x1, x2, lx + 80);
      const hi = pts[0].p, lo = pts[1].p;
      const levels = [0, 0.236, 0.382, 0.5, 0.618, 0.786, 1.0];
      const colors = ['#94A3B8', '#F6465D', '#F59E0B', '#0ECB81', '#14B8A6', '#38BDF8', '#94A3B8'];
      for (let i = 0; i < levels.length; i++) {
        const lv = levels[i];
        const price = hi - (hi - lo) * lv;
        const y = pToY(price);
        if (y === null) continue;
        drawSvg.appendChild(svgEl('line', { x1: lx, y1: y, x2: Math.min(w, rx), y2: y, stroke: colors[i], 'stroke-width': lv === 0.5 || lv === 0.618 ? 1.5 : 1, 'stroke-opacity': 0.85 }));
        drawSvg.appendChild(svgEl('text', { x: lx + 3, y: y - 2, fill: colors[i], 'font-size': 8.5, 'font-weight': 700 }, `${(lv * 100).toFixed(1)}% (${price.toFixed(2)})`));
      }
    } else if (d.tool === 'fibExt' && pts.length >= 3) {
      const xA = tToX(pts[0].t), yA = pToY(pts[0].p);
      const xB = tToX(pts[1].t), yB = pToY(pts[1].p);
      const xC = tToX(pts[2].t), yC = pToY(pts[2].p);
      if (xA !== null && yA !== null && xB !== null && yB !== null && xC !== null && yC !== null) {
        drawSvg.appendChild(svgEl('polyline', { points: `${xA},${yA} ${xB},${yB} ${xC},${yC}`, fill: 'none', stroke: '#A855F7', 'stroke-width': 1.2, 'stroke-dasharray': '4,3' }));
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
      drawSvg.appendChild(svgEl('polygon', { points: `${x1},${y1} ${x2},${y2} ${x2},${y2b} ${x1},${y1b}`, fill: col, 'fill-opacity': 0.12 }));
      drawSvg.appendChild(svgEl('line', { x1, y1, x2, y2, stroke: col, 'stroke-width': 1.8 }));
      drawSvg.appendChild(svgEl('line', { x1, y1: y1b, x2, y2: y2b, stroke: col, 'stroke-width': 1.8 }));
      if (y1m !== null && y2m !== null) {
        drawSvg.appendChild(svgEl('line', { x1, y1: y1m, x2, y2: y2m, stroke: col, 'stroke-width': 1, 'stroke-dasharray': '4,3', 'stroke-opacity': 0.8 }));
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
          drawSvg.appendChild(svgEl('circle', { cx: px, cy: py, r: 4.5, fill: '#F0B90B', stroke: '#0B0E14', 'stroke-width': 1.5 }));
        }
      }
    }
  }

  chart.timeScale().subscribeVisibleLogicalRangeChange(renderDrawings);
  chart.timeScale().subscribeVisibleTimeRangeChange(renderDrawings);

  function updateBanner() {
    const need = TOOL_PTS[activeTool] || 0;
    if (need === 0) {
      drawBanner.style.display = 'none';
      return;
    }
    const step = pendingPoints.length + 1;
    drawBanner.style.display = 'block';
    drawBanner.textContent = cfg.isRtl
      ? `وضع الرسم • ضع النقطة ${step} من ${need}`
      : `Draw Mode • Tap point ${step} of ${need}`;
  }

  function coordFromEvent(ev) {
    const rect = mainWrap.getBoundingClientRect();
    const touch = ev.touches && ev.touches[0] ? ev.touches[0] : (ev.changedTouches && ev.changedTouches[0] ? ev.changedTouches[0] : ev);
    const x = touch.clientX - rect.left;
    const y = touch.clientY - rect.top;
    if (!primarySeries) return null;
    const t = chart.timeScale().coordinateToTime(x);
    const p = primarySeries.coordinateToPrice(y);
    if (t === null || p === null || !Number.isFinite(p)) return null;
    return { t: Number(t), p: Number(p) };
  }

  drawOverlay.addEventListener('pointerdown', (ev) => {
    if (activeTool === 'none') return;
    ev.preventDefault();
    ev.stopPropagation();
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
    if (activeTool === 'none' || pendingPoints.length === 0) return;
    const pt = coordFromEvent(ev);
    if (pt) {
      previewCursor = pt;
      renderDrawings();
    }
  });

  // Public API called from Flutter
  window.setProChartData = function(nextCfg) {
    cfg = nextCfg || cfg;
    clearChartSeries();

    const ind = cfg.indicators || {};
    let baseLinePts = [];

    if (cfg.mode === 'p2p') {
      const pts = Array.isArray(cfg.points) ? cfg.points : [];
      if (pts.length > 0) {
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

        const last = pts[pts.length - 1];
        if (cfg.style === 'candles' && cfg.side !== 'both') {
          const cs = chart.addCandlestickSeries({
            upColor: '#0ECB81', downColor: '#F6465D',
            borderUpColor: '#0ECB81', borderDownColor: '#F6465D',
            wickUpColor: '#0ECB81', wickDownColor: '#F6465D',
            autoscaleInfoProvider: walletAvgAutoscale,
          });
          const cData = pts.map((p) => cfg.side === 'buy' ? { time: p.t, open: p.bo, high: p.bh, low: p.bl, close: p.bc } : { time: p.t, open: p.so, high: p.sh, low: p.sl, close: p.sc });
          cs.setData(cData);
          const lv = cfg.side === 'buy' ? last.bc : last.sc;
          mainSeriesList.push({ key: cfg.side, label: cfg.side === 'buy' ? (cfg.labels.buy || 'Buy') : (cfg.labels.sell || 'Sell'), color: cfg.side === 'buy' ? '#0ECB81' : '#F6465D', series: cs, live: lv, isPrimary: true });
          primarySeries = cs;
          primaryLive = lv;
          baseLinePts = cData.map((x) => ({ time: x.time, value: x.close }));
        } else {
          if (cfg.side !== 'sell') {
            const bs = chart.addAreaSeries({ lineColor: '#0ECB81', topColor: 'rgba(14,203,129,0.22)', bottomColor: 'rgba(14,203,129,0.01)', lineWidth: 2.3, autoscaleInfoProvider: walletAvgAutoscale });
            const bData = pts.map((p) => ({ time: p.t, value: p.bc }));
            bs.setData(bData);
            mainSeriesList.push({ key: 'buy', label: cfg.labels.buy || 'Buy', color: '#0ECB81', series: bs, live: last.bc, isPrimary: true });
            primarySeries = bs; primaryLive = last.bc;
            baseLinePts = bData;
          }
          if (cfg.side !== 'buy') {
            const ss = chart.addLineSeries({ color: '#F6465D', lineWidth: 2.2, autoscaleInfoProvider: !primarySeries ? walletAvgAutoscale : undefined });
            const sData = pts.map((p) => ({ time: p.t, value: p.sc }));
            ss.setData(sData);
            mainSeriesList.push({ key: 'sell', label: cfg.labels.sell || 'Sell', color: '#F6465D', series: ss, live: last.sc, isPrimary: !primarySeries });
            if (!primarySeries) { primarySeries = ss; primaryLive = last.sc; baseLinePts = sData; }
          }
        }
        if (cfg.showSpread) {
          const hs = chart.addHistogramSeries({ priceScaleId: 'spread', priceFormat: { type: 'price', precision: 2, minMove: 0.01 } });
          hs.priceScale().applyOptions({ scaleMargins: { top: 0.80, bottom: 0 } });
          hs.setData(pts.map((p) => ({ time: p.t, value: Math.max(0, p.bc - p.sc), color: 'rgba(240,185,11,0.4)' })));
          auxSeriesList.push(hs);
        }
        renderDefaultLegend(last.t);
      }
    } else if (cfg.mode === 'compare') {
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
          mainSeriesList.push({ key: s.key, label: s.label, color: s.color, series: ls, live: lv, isPrimary: !primarySeries });
          if (!primarySeries) {
            primarySeries = ls;
            primaryLive = lv;
            baseLinePts = solidPts;
          }
        }
        for (const seg of dashedSegs) {
          if (seg.length < 2) continue;
          const ds = chart.addLineSeries({
            color: s.color,
            lineWidth: 1.6,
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

    // Overlay technical indicators on primary series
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
          priceLines.push(primarySeries.createPriceLine({ price: hi, color: 'rgba(246,70,93,0.7)', lineWidth: 1, lineStyle: 2, axisLabelVisible: true, title: 'R' }));
          priceLines.push(primarySeries.createPriceLine({ price: mid, color: 'rgba(240,185,11,0.55)', lineWidth: 1, lineStyle: 3, axisLabelVisible: true, title: 'Pivot' }));
          priceLines.push(primarySeries.createPriceLine({ price: lo, color: 'rgba(14,203,129,0.7)', lineWidth: 1, lineStyle: 2, axisLabelVisible: true, title: 'S' }));
        }
      }
      ensureSubPanes(ind, baseLinePts);
    } else {
      ensureSubPanes({}, []);
    }

    // Wallet average buy price reference line (when toggled on)
    if (cfg.walletAvgBuy && Number.isFinite(cfg.walletAvgBuy.price) && cfg.walletAvgBuy.price > 0 && !cfg.percentMode && primarySeries) {
      const wb = cfg.walletAvgBuy;
      const title = wb.label || (cfg.isRtl ? 'متوسط الشراء' : 'Avg Buy');
      priceLines.push(primarySeries.createPriceLine({
        price: wb.price,
        color: '#0ECB81',
        lineWidth: 2,
        lineStyle: LightweightCharts.LineStyle.Dashed,
        axisLabelVisible: true,
        title: title,
      }));
    }

    if (cfg.autoFit !== false) {
      chart.timeScale().fitContent();
    }
    renderDrawings();
  };

  window.setProDrawings = function(list) {
    drawings = Array.isArray(list) ? list : [];
    renderDrawings();
  };

  window.setProTool = function(tool) {
    activeTool = tool || 'none';
    pendingPoints = [];
    previewCursor = null;
    const isDrawing = activeTool !== 'none';
    drawOverlay.style.display = isDrawing ? 'block' : 'none';
    chart.applyOptions({
      handleScroll: isDrawing ? false : { mouseWheel: true, pressedMouseMove: true, horzTouchDrag: true, vertTouchDrag: true },
      handleScale: isDrawing ? false : { axisPressedMouseMove: true, mouseWheel: true, pinch: true },
    });
    updateBanner();
    renderDrawings();
  };

  window.fitProChart = function() {
    chart.timeScale().fitContent();
    renderDrawings();
  };

  window.addEventListener('resize', resizeAll);
  resizeAll();
})();
</script>
</body>
</html>''';
}
