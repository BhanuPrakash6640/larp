#!/usr/bin/env python3
"""larp dashboard - a live local view of the current ML project.

Serves a page on http://127.0.0.1:7373 that auto-refreshes and shows:
live training curves (loss, accuracy, ...), system resources (CPU/RAM/GPU),
and the run history. Reads the project's runs/*.jsonl. Fully local.
"""
import json, os, glob, time, subprocess
from http.server import BaseHTTPRequestHandler, HTTPServer

PORT = 7373
PDIR = os.environ.get("LARP_PDIR", "")
PROJ = os.environ.get("LARP_PROJ", "")
_last_cpu = [0, 0]


def cpu_pct():
    try:
        with open("/proc/stat") as f:
            p = f.readline().split()[1:8]
        idle = int(p[3]) + int(p[4]); total = sum(int(x) for x in p)
        di = idle - _last_cpu[0]; dt = total - _last_cpu[1]
        _last_cpu[0], _last_cpu[1] = idle, total
        return round(100 * (1 - di / dt), 1) if dt else 0.0
    except Exception:
        return 0.0


def mem():
    try:
        m = {}
        for l in open("/proc/meminfo"):
            k, v = l.split(":"); m[k] = int(v.strip().split()[0])
        total = m["MemTotal"] / 1048576; avail = m["MemAvailable"] / 1048576
        return round(total - avail, 1), round(total, 1)
    except Exception:
        return 0, 0


def gpu():
    try:
        r = subprocess.run(["nvidia-smi", "--query-gpu=name,utilization.gpu,memory.used,memory.total",
                            "--format=csv,noheader,nounits"], capture_output=True, text=True, timeout=3)
        if r.returncode == 0 and r.stdout.strip():
            name, util, used, tot = [x.strip() for x in r.stdout.strip().split(",")]
            return {"name": name, "util": float(util), "used": float(used), "total": float(tot)}
    except Exception:
        pass
    return None


def runs():
    out = []
    files = sorted(glob.glob(os.path.join(PDIR, "runs", "*.jsonl")), key=os.path.getmtime, reverse=True) if PDIR else []
    for fp in files[:20]:
        rows = []
        try:
            for line in open(fp):
                line = line.strip()
                if line: rows.append(json.loads(line))
        except Exception:
            continue
        if not rows: continue
        name = os.path.basename(fp).replace(".jsonl", "")
        metrics = [k for k in rows[-1].keys() if not k.startswith("_")]
        out.append({"name": name, "rows": rows, "metrics": metrics,
                    "mtime": os.path.getmtime(fp), "n": len(rows)})
    return out


def state():
    used, total = mem()
    r = runs()
    active = None
    if r and (time.time() - r[0]["mtime"] < 15):
        active = r[0]["name"]
    return {"project": PROJ, "device": "GPU" if gpu() else "CPU",
            "cpu": cpu_pct(), "mem_used": used, "mem_total": total, "gpu": gpu(),
            "active": active, "runs": r}


PAGE = r"""<!doctype html><html><head><meta charset="utf-8"><title>LARP · dashboard</title>
<style>
:root{--bg:#0f1117;--bg2:#171a23;--surf:#1e222e;--line:#2a2f3d;--fg:#e4e7ec;--dim:#8a92a6;--accent:#7c6cff;--accent2:#a78bfa;--green:#34d399;--amber:#fbbf24;--blue:#60a5fa}
*{box-sizing:border-box}
body{margin:0;background:var(--bg);color:var(--fg);font:14px/1.5 Inter,system-ui,sans-serif}
.wrap{max-width:1200px;margin:0 auto;padding:24px}
header{display:flex;align-items:center;gap:16px;flex-wrap:wrap;margin-bottom:22px}
.logo{font-size:24px;font-weight:700;background:linear-gradient(90deg,var(--accent),var(--accent2));-webkit-background-clip:text;background-clip:text;color:transparent;letter-spacing:-.5px}
.pill{background:var(--bg2);border:1px solid var(--line);border-radius:999px;padding:5px 14px;font-size:13px;color:var(--dim)}
.pill b{color:var(--fg)}
.live{margin-left:auto;display:flex;align-items:center;gap:7px;color:var(--dim);font-size:12px}
.dot{width:8px;height:8px;border-radius:50%;background:var(--green);box-shadow:0 0 8px var(--green);animation:p 1.5s infinite}
.dot.idle{background:var(--dim);box-shadow:none;animation:none}
@keyframes p{0%,100%{opacity:1}50%{opacity:.35}}
.sys{display:grid;grid-template-columns:repeat(3,1fr);gap:14px;margin-bottom:22px}
.stat{background:var(--bg2);border:1px solid var(--line);border-radius:14px;padding:16px 18px}
.stat .l{font-size:12px;color:var(--dim);text-transform:uppercase;letter-spacing:.5px}
.stat .v{font-size:26px;font-weight:600;margin-top:4px}
.stat .v small{font-size:14px;color:var(--dim);font-weight:400}
.bar{height:5px;background:var(--surf);border-radius:3px;margin-top:10px;overflow:hidden}
.bar>i{display:block;height:100%;background:linear-gradient(90deg,var(--accent),var(--accent2));border-radius:3px;transition:width .4s}
h2{font-size:13px;color:var(--dim);text-transform:uppercase;letter-spacing:.5px;margin:26px 0 12px;font-weight:600}
.charts{display:grid;grid-template-columns:1fr 1fr;gap:16px}
.chart{background:var(--bg2);border:1px solid var(--line);border-radius:14px;padding:16px 18px}
.chart .top{display:flex;justify-content:space-between;align-items:baseline;margin-bottom:6px}
.chart .name{font-weight:600;text-transform:capitalize}
.chart .cur{font-size:22px;font-weight:700;color:var(--accent2)}
svg{width:100%;height:120px;display:block}
.empty{color:var(--dim);background:var(--bg2);border:1px dashed var(--line);border-radius:14px;padding:28px;text-align:center}
table{width:100%;border-collapse:collapse;font-size:13px}
td,th{text-align:left;padding:8px 10px;border-bottom:1px solid var(--surf)}
th{color:var(--dim);font-weight:500;font-size:11px;text-transform:uppercase}
.mono{font-family:"JetBrains Mono",monospace;font-size:12px;color:var(--accent2)}
.muted{color:var(--dim)}
</style></head><body><div class="wrap">
<header>
  <span class="logo">larp</span>
  <span class="pill">project <b id="proj">—</b></span>
  <span class="pill">device <b id="dev">—</b></span>
  <span class="live"><span class="dot idle" id="dot"></span> <span id="livetxt">idle</span></span>
</header>
<div class="sys">
  <div class="stat"><div class="l">CPU</div><div class="v"><span id="cpu">0</span><small>%</small></div><div class="bar"><i id="cpubar"></i></div></div>
  <div class="stat"><div class="l">Memory</div><div class="v"><span id="memv">0</span><small> / <span id="memt">0</span> GB</small></div><div class="bar"><i id="membar"></i></div></div>
  <div class="stat" id="gpustat"><div class="l">GPU</div><div class="v" id="gpuv">—</div><div class="bar"><i id="gpubar"></i></div></div>
</div>
<h2>Training</h2>
<div id="charts"></div>
<h2>Runs</h2>
<div id="runs"></div>
</div>
<script>
const COL=['#7c6cff','#a78bfa','#60a5fa','#34d399','#fbbf24'];
function spark(rows,key,i){
  const xs=rows.map(r=>r._step), ys=rows.map(r=>r[key]).filter(v=>typeof v==='number');
  if(ys.length<2) return '<svg></svg>';
  const mn=Math.min(...ys),mx=Math.max(...ys),W=380,H=120,pad=8;
  const sx=(W-2*pad)/(xs.length-1||1), sy=(H-2*pad)/((mx-mn)||1);
  const pts=ys.map((v,j)=>`${pad+j*sx},${H-pad-(v-mn)*sy}`).join(' ');
  const c=COL[i%COL.length];
  const area=`${pad},${H-pad} ${pts} ${pad+(ys.length-1)*sx},${H-pad}`;
  return `<svg viewBox="0 0 ${W} ${H}" preserveAspectRatio="none">
    <defs><linearGradient id="g${i}" x1="0" x2="0" y1="0" y2="1">
      <stop offset="0" stop-color="${c}" stop-opacity=".25"/><stop offset="1" stop-color="${c}" stop-opacity="0"/></linearGradient></defs>
    <polygon points="${area}" fill="url(#g${i})"/>
    <polyline points="${pts}" fill="none" stroke="${c}" stroke-width="2" stroke-linejoin="round"/></svg>`;
}
async function tick(){
  let d; try{d=await (await fetch('/api/state')).json()}catch(e){return}
  proj.textContent=d.project||'none'; dev.textContent=d.device;
  cpu.textContent=d.cpu; cpubar.style.width=d.cpu+'%';
  memv.textContent=d.mem_used; memt.textContent=d.mem_total;
  membar.style.width=(d.mem_total?100*d.mem_used/d.mem_total:0)+'%';
  if(d.gpu){gpuv.innerHTML=d.gpu.util+'<small>%</small>';gpubar.style.width=d.gpu.util+'%';gpustat.querySelector('.l').textContent='GPU · '+d.gpu.name;}
  else{gpuv.innerHTML='CPU only';gpubar.style.width='0%';}
  const live=!!d.active;
  dot.className='dot'+(live?'':' idle'); livetxt.textContent=live?'training live':'idle';
  const act=d.runs.find(r=>r.name===d.active)||d.runs[0];
  if(act&&act.metrics.length){
    charts.className='charts';
    charts.innerHTML=act.metrics.map((m,i)=>{
      const last=act.rows[act.rows.length-1][m];
      return `<div class="chart"><div class="top"><span class="name">${m}</span><span class="cur">${typeof last==='number'?(+last).toFixed(3):last}</span></div>${spark(act.rows,m,i)}</div>`;
    }).join('');
  }else{charts.className='';charts.innerHTML='<div class="empty">No runs yet — run <b>larp train train.py</b> and the curves appear here live.</div>';}
  runs.innerHTML=d.runs.length?`<table><tr><th>Run</th><th>Steps</th><th>Final metrics</th></tr>`+d.runs.map(r=>{
    const last=r.rows[r.rows.length-1];
    const fm=r.metrics.map(m=>`${m}=${typeof last[m]==='number'?(+last[m]).toFixed(3):last[m]}`).join('  ');
    return `<tr><td class="mono">${r.name}</td><td>${r.n}</td><td class="muted">${fm}</td></tr>`;
  }).join('')+`</table>`:'<div class="empty muted">no runs yet</div>';
}
tick(); setInterval(tick,2000);
</script></body></html>"""


class H(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_GET(self):
        if self.path.startswith("/api/state"):
            body = json.dumps(state()).encode()
            self.send_response(200); self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body))); self.end_headers()
            self.wfile.write(body)
        else:
            body = PAGE.encode()
            self.send_response(200); self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(body))); self.end_headers()
            self.wfile.write(body)


if __name__ == "__main__":
    cpu_pct()  # prime the CPU delta
    print(f"LARP dashboard: http://127.0.0.1:{PORT}  (Ctrl+C to stop)")
    try:
        HTTPServer(("127.0.0.1", PORT), H).serve_forever()
    except KeyboardInterrupt:
        pass
