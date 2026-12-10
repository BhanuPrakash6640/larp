"""larplog - one-line live metric logging for LARP.

In your training loop:

    from larplog import log
    log(epoch=epoch, loss=loss, accuracy=acc)

When run via `larp train`, metrics stream to the project's runs/ folder and
show up live in `larp dashboard`. Works standalone too (writes runs/latest.jsonl).
"""
import json, os, time

_RUN = os.environ.get("LARP_RUN") or os.path.join("runs", "latest.jsonl")
_START = time.time()
_STEP = 0


def _ensure():
    d = os.path.dirname(_RUN)
    if d and not os.path.isdir(d):
        os.makedirs(d, exist_ok=True)


def log(**metrics):
    """Append one row of metrics. Any numeric keyword args are recorded."""
    global _STEP
    _ensure()
    _STEP += 1
    row = {"_step": _STEP, "_t": round(time.time() - _START, 2)}
    for k, v in metrics.items():
        try:
            row[k] = float(v)
        except (TypeError, ValueError):
            row[k] = v
    with open(_RUN, "a") as f:
        f.write(json.dumps(row) + "\n")
    return row


def log_params(**params):
    """Record static run parameters (lr, batch size, model name, ...)."""
    _ensure()
    path = _RUN.replace(".jsonl", ".params.json")
    try:
        existing = json.load(open(path)) if os.path.isfile(path) else {}
    except Exception:
        existing = {}
    existing.update({k: (str(v)) for k, v in params.items()})
    json.dump(existing, open(path, "w"), indent=2)
