// aimaan.js - Aimaan Khan - Sellers & quality tab (A7 scorecard + drill-down, A6 1-star categories, A5 underperformers).
(() => {
  const { fmt, C } = App;
  const ui = { minOrders: 20, color: "late", search: "", minReviews: 500, gap: 0.5 };
  const card = id => document.querySelector(`#view-sellers [data-query="${id}"]`);
  let sellers = [];
  const LATE_BINS = [
    { max: 5, label: "< 5% late", color: C.series[1] },
    { max: 15, label: "5-15% late", color: "#7A8096" },
    { max: 30, label: "15-30% late", color: "#F58A9A" },
    { max: 101, label: "30%+ late", color: C.series[0] },
  ];
  const binOf = v => LATE_BINS.findIndex(b => (v ?? 0) < b.max);

  // ---------- A7: seller scorecard scatter ----------
  async function drawScorecard() {
    const d = await App.api("aimaan/scorecard", { min_orders: ui.minOrders }, card("A7"));
    sellers = d.rows;
    renderScatter();
    const tiers = [[4.5, 6], [4, 4.5], [3, 4], [0, 3]].map(([lo, hi]) => {
      const s = sellers.filter(r => r.avg_score >= lo && r.avg_score < hi);
      return { n: s.length, late: s.length ? s.reduce((a, r) => a + (r.late_handoff_pct || 0), 0) / s.length : 0, rev: s.reduce((a, r) => a + r.revenue, 0) };
    });
    document.getElementById("a7Insight").innerHTML = sellers.length
      ? `${fmt.int(sellers.length)} sellers with ${ui.minOrders}+ orders. Sellers rated <b>4.5+</b> hand over late <b>${tiers[0].late.toFixed(1)}%</b> of the time; those under <b>3.0</b> are late <b>${tiers[3].late.toFixed(1)}%</b>. Bad ratings and late shipping travel together - a hand-off SLA is the fix.`
      : "No sellers match these filters.";
    App.footer(card("A7"), d, "Seller scorecard (view)");
  }

  function renderScatter() {
    const q = ui.search.trim().toLowerCase();
    const hit = r => !q || r.seller_id.includes(q) || (r.city || "").includes(q);
    const groups = ui.color === "late"
      ? LATE_BINS.map((b, i) => ({ name: b.label, color: b.color, rows: sellers.filter(r => binOf(r.late_handoff_pct) === i) }))
      : [{ name: "São Paulo state (SP)", color: C.series[0], rows: sellers.filter(r => r.state === "SP") },
         { name: "Other states", color: C.series[1], rows: sellers.filter(r => r.state !== "SP") }];
    const maxOrders = Math.max(...sellers.map(r => r.orders), 1);
    const ch = App.chart("a7Chart");
    ch.setOption({
      legend: { top: 0, right: 0 },
      grid: { left: 54, right: 24, top: 36, bottom: 44 },
      tooltip: { trigger: "item", formatter: p => {
        const r = p.data.r;
        return `<b>${r.city || "?"}, ${r.state}</b><br><span style="color:${C.text3}">${r.seller_id}</span><br>Revenue <b>${fmt.brl(r.revenue)}</b> · ${fmt.int(r.orders)} orders<br>Avg review <b>${r.avg_score}★</b> (${fmt.int(r.reviews)} reviews)<br>Late hand-off ${fmt.pct(r.late_handoff_pct)}<br><i>click for drill-down</i>`;
      } },
      xAxis: { type: "log", name: "revenue (log scale)", nameLocation: "middle", nameGap: 28, nameTextStyle: { color: C.text3 }, axisLabel: { formatter: v => fmt.brl(v) }, splitLine: { lineStyle: { color: C.grid } } },
      yAxis: { type: "value", min: 1, max: 5, name: "avg review ★", nameTextStyle: { color: C.text3 } },
      series: groups.map((g, gi) => ({
        name: g.name, type: "scatter",
        data: g.rows.map(r => ({ value: [r.revenue, r.avg_score], r,
          itemStyle: { opacity: hit(r) ? 0.85 : 0.08, borderColor: q && hit(r) ? "#fff" : C.card, borderWidth: q && hit(r) ? 2 : 1 } })),
        itemStyle: { color: g.color },
        emphasis: { scale: 1.6, itemStyle: { borderColor: "#fff", borderWidth: 2 } },
        markLine: gi === 0 ? { symbol: "none", silent: true, lineStyle: { color: C.text3, type: "dashed" },
          label: { color: C.text3, formatter: "4.0★" }, data: [{ yAxis: 4 }] } : undefined,
        symbolSize: (v, p) => 6 + 26 * Math.sqrt(p.data.r.orders / maxOrders),   // area ~ orders
      })),
    }, true);
    ch.off("click");
    ch.on("click", p => p.data?.r && openSeller(p.data.r));
    const found = q ? sellers.filter(hit).length : null;
    document.getElementById("a7Note").textContent = found != null ? `${found} match${found === 1 ? "" : "es"}` : "bubble size = orders";
  }

  async function openSeller(r) {
    const panel = document.getElementById("drill"), body = document.getElementById("drillBody");
    body.innerHTML = `<div class="qid"><b>A7</b> drill-down · uses idx_item_seller</div>
      <h3>${r.city || "Unknown city"}, ${r.state}</h3><div style="font-family:var(--mono);font-size:11px;color:var(--text-3)">${r.seller_id}</div>
      <div class="meta"><div><span>Revenue</span><strong>${fmt.brl(r.revenue)}</strong></div><div><span>Orders</span><strong>${fmt.int(r.orders)}</strong></div>
      <div><span>Avg review</span><strong>${r.avg_score}★</strong></div><div><span>Late hand-off</span><strong>${fmt.pct(r.late_handoff_pct)}</strong></div></div>
      <div class="chart short" id="drillRev"></div><div class="chart short" id="drillScore"></div>
      <div class="card-foot"><span id="drillMeta"></span><button class="ghost" id="drillSql">&lt;/&gt; SQL</button></div>`;
    panel.classList.add("open");
    const d = await App.api(`aimaan/seller/${r.seller_id}`);
    const rows = d.rows;
    document.getElementById("drillMeta").textContent = `${rows.length} months · ${d.cached ? "cached" : d.ms + " ms"}`;
    document.getElementById("drillSql").onclick = () => App.openSql("A7 drill-down", d.sql);
    const base = { grid: { left: 54, right: 12, top: 26, bottom: 24 }, xAxis: { type: "category", data: rows.map(x => x.ym), axisLabel: { formatter: v => fmt.ym(v).slice(0, 3) } } };
    const rc = echarts.init(document.getElementById("drillRev"), "g7");
    rc.setOption({ ...base, title: { text: "Monthly revenue", textStyle: { fontSize: 12, color: C.text2 } },
      tooltip: { trigger: "axis", valueFormatter: v => fmt.brl(v) }, yAxis: { type: "value", axisLabel: { formatter: v => fmt.brl(v) } },
      series: [{ type: "bar", data: rows.map(x => x.revenue), itemStyle: { color: C.series[0], borderRadius: [3, 3, 0, 0] } }] });
    const sc = echarts.init(document.getElementById("drillScore"), "g7");
    sc.setOption({ ...base, title: { text: "Average review by month", textStyle: { fontSize: 12, color: C.text2 } },
      tooltip: { trigger: "axis", valueFormatter: v => (v == null ? "-" : v + "★") }, yAxis: { type: "value", min: 1, max: 5 },
      series: [{ type: "line", data: rows.map(x => x.avg_score), connectNulls: true, itemStyle: { color: C.series[1] }, lineStyle: { width: 2 } }] });
  }

  // ---------- A6: 1-star share by category vs platform ----------
  async function drawOneStar() {
    const d = await App.api("aimaan/one_star", { min_reviews: ui.minReviews }, card("A6"));
    const rows = d.rows.slice(0, 22);
    const plat = d.rows[0]?.platform_one_star_pct ?? 0;
    const ch = App.chart("a6Chart");
    ch.setOption({
      grid: { left: 10, right: 44, top: 22, bottom: 10 },
      tooltip: { formatter: p => { const r = rows[p.dataIndex]; return `<b>${fmt.cat(r.category)}</b><br>${r.one_star_pct}% 1-star (platform ${plat}%)<br>avg ${r.avg_score}★ · ${fmt.int(r.reviews)} reviews`; } },
      xAxis: { type: "value", axisLabel: { formatter: "{value}%" } },
      yAxis: { type: "category", inverse: true, data: rows.map(r => fmt.short(fmt.cat(r.category))), axisLabel: { color: C.text } },
      series: [{ type: "bar", barWidth: 10,
        data: rows.map(r => ({ value: r.one_star_pct, itemStyle: { color: r.one_star_pct > plat ? C.series[0] : "#4A5064", borderRadius: [0, 4, 4, 0] } })),
        label: { show: true, position: "right", color: C.text, fontSize: 11, formatter: "{c}%" },
        markLine: { symbol: "none", lineStyle: { color: C.series[1], width: 2, type: "dashed" },
          label: { color: C.series[1], formatter: `platform avg ${plat}%`, position: "start", fontWeight: 700, distance: 4 }, data: [{ xAxis: plat }] } }],
    }, true);
    const above = d.rows.filter(r => r.one_star_pct > plat);
    document.getElementById("a6Insight").innerHTML = rows.length
      ? `<b>${above.length}</b> of ${d.rows.length} categories beat the platform's ${plat}% 1-star rate (crimson). Worst: <b>${fmt.cat(rows[0].category)}</b> at ${rows[0].one_star_pct}%. Bulky furniture and home goods disappoint most - packaging and shipping standards would help.`
      : "No categories with enough reviews.";
    App.footer(card("A6"), d, "1-star rate by category");
  }

  // ---------- A5: dumbbell of seller vs state average ----------
  async function drawUnder() {
    const d = await App.api("aimaan/underperformers", { gap: ui.gap }, card("A5"));
    const rows = d.rows.slice(0, 15);
    const labels = rows.map(r => `${fmt.short(r.city || "?")} ${r.state} · ${r.seller_id.slice(0, 5)}`);
    const ch = App.chart("a5Chart");
    ch.setOption({
      legend: { top: 0, right: 0, data: ["seller avg", "state seller avg"] },
      grid: { left: 170, right: 30, top: 30, bottom: 24 },
      tooltip: { trigger: "axis", axisPointer: { type: "shadow" }, formatter: ps => {
        const r = rows[ps[0].dataIndex];
        return `<b>${r.city}, ${r.state}</b><br><span style="color:${C.text3}">${r.seller_id}</span><br>seller ${r.avg_score}★ vs state ${r.state_seller_avg}★<br><b>${(r.state_seller_avg - r.avg_score).toFixed(2)}★ below</b> · ${fmt.int(r.reviews)} reviews`;
      } },
      xAxis: { type: "value", min: 1, max: 5, axisLabel: { formatter: "{value}★" } },
      yAxis: { type: "category", inverse: true, data: labels, axisLabel: { color: C.text, fontSize: 11 } },
      series: [
        { type: "bar", stack: "g", data: rows.map(r => r.avg_score), itemStyle: { color: "transparent" }, silent: true, barWidth: 4 },  // invisible offset up to the seller's score
        { type: "bar", stack: "g", data: rows.map(r => r.state_seller_avg - r.avg_score), itemStyle: { color: "#4A5064", borderRadius: 2 }, barWidth: 4, silent: true },
        { name: "seller avg", type: "scatter", data: rows.map(r => r.avg_score), symbolSize: 12, itemStyle: { color: C.series[0], borderColor: C.card, borderWidth: 2 } },
        { name: "state seller avg", type: "scatter", data: rows.map(r => r.state_seller_avg), symbolSize: 12, itemStyle: { color: C.series[1], borderColor: C.card, borderWidth: 2 } },
      ],
    }, true);
    ch.getZr().off("click");
    ch.getZr().on("click", e => {   // click anywhere on a row opens that seller's drill-down
      const [, idx] = ch.convertFromPixel({ seriesIndex: 2 }, [e.offsetX, e.offsetY]);
      const r = rows[Math.round(idx)];
      const s = r && sellers.find(x => x.seller_id === r.seller_id);
      if (s) openSeller(s);
    });
    const w = rows[0];
    document.getElementById("a5Insight").innerHTML = rows.length
      ? `<b>${d.rows.length}</b> sellers sit ${ui.gap}+ stars under their own state's average. Worst: ${w.city}, ${w.state} at <b>${w.avg_score}★</b> vs ${w.state_seller_avg}★. Same state, same delivery distance - so this is a seller problem, not geography.`
      : "No sellers this far below their state - lower the gap.";
    App.footer(card("A5"), d, "Below state average");
  }

  // controls
  const bind = (id, out, key, fn, cast = Number) => {
    const el = document.getElementById(id);
    el.oninput = () => (document.getElementById(out).textContent = el.value);
    el.onchange = () => { ui[key] = cast(el.value); fn(); };
  };
  bind("a7Min", "a7MinV", "minOrders", drawScorecard);
  bind("a6Min", "a6MinV", "minReviews", drawOneStar);
  bind("a5Gap", "a5GapV", "gap", drawUnder);
  document.querySelectorAll("#a7Color button").forEach(b => b.onclick = () => {
    document.querySelectorAll("#a7Color button").forEach(x => x.classList.toggle("on", x === b));
    ui.color = b.dataset.v; renderScatter();
  });
  let t; document.getElementById("a7Search").oninput = e => { clearTimeout(t); t = setTimeout(() => { ui.search = e.target.value; renderScatter(); }, 150); };

  App.view("sellers", { async load() { await Promise.all([drawScorecard(), drawOneStar(), drawUnder()]); } });
})();
