#!/usr/bin/env python3
"""larp ai - a fully local AI coding & research copilot.

Runs on a local model through Ollama. Nothing leaves your machine: your
prompts, your code and the model all stay on this computer.

  larp ai setup            install Ollama + pull a small model (one-time, needs internet)
  larp ai <question>       ask anything, with your current project as context
  larp ai explain <file>   explain a file in your project
  larp ai fix              look at the last error and suggest a fix
  larp ai review <file>    review code and suggest improvements
  larp ai model <name>     choose which local model to use

The copilot knows your current project (files, packages, recent runs) and is
tuned for AI/ML engineering: PyTorch, data, training, LLMs, serving.
"""
import json, os, subprocess, sys, urllib.request, urllib.error

G="\033[1;32m"; C="\033[1;36m"; Y="\033[1;33m"; R="\033[1;31m"; D="\033[0;90m"; N="\033[0m"
OLLAMA = "http://127.0.0.1:11434"
CFG = os.path.expanduser("~/.larp/ai-model")
DEFAULT_MODEL = "llama3.2:3b"

SYSTEM = """You are LARP AI, an AI/ML engineering copilot built into the LARP operating system.
You help a developer working on machine-learning projects: data science, training models
(PyTorch, scikit-learn), LLM / GenAI apps (transformers, langchain, local models), and
serving (FastAPI, Docker). Be concise and practical. Give working code and exact commands.
When you explain a concept, keep it short and concrete. Prefer the tools installed on this
system. If you are unsure, say so rather than inventing APIs. Reason from the provided
project context when it is relevant."""


def model():
    if os.path.isfile(CFG):
        return open(CFG).read().strip() or DEFAULT_MODEL
    return DEFAULT_MODEL


def ollama_up():
    try:
        urllib.request.urlopen(f"{OLLAMA}/api/tags", timeout=3); return True
    except Exception:
        return False


def have_model(m):
    try:
        tags = json.load(urllib.request.urlopen(f"{OLLAMA}/api/tags", timeout=5))
        return any(t["name"] == m or t["name"].split(":")[0] == m.split(":")[0]
                   for t in tags.get("models", []))
    except Exception:
        return False


def context(extra_file=None):
    pdir = os.environ.get("LARP_PDIR"); proj = os.environ.get("LARP_PROJ", "")
    parts = [f"Project: {proj or 'none'}"]
    if pdir and os.path.isdir(pdir):
        # file tree (shallow)
        files = []
        for root, dirs, fs in os.walk(pdir):
            dirs[:] = [d for d in dirs if d not in ("venv", "__pycache__", ".git", "data", "models", ".ipynb_checkpoints")]
            for fn in fs:
                rel = os.path.relpath(os.path.join(root, fn), pdir)
                files.append(rel)
            if len(files) > 60: break
        parts.append("Files:\n" + "\n".join(sorted(files)[:40]))
        # README
        rd = os.path.join(pdir, "README.md")
        if os.path.isfile(rd):
            parts.append("README:\n" + open(rd).read()[:600])
        # installed packages (project venv)
        pipbin = os.path.join(pdir, "venv", "bin", "pip")
        if os.path.isfile(pipbin):
            try:
                r = subprocess.run([pipbin, "list"], capture_output=True, text=True, timeout=10)
                top = [l.split()[0] for l in r.stdout.splitlines()[2:] if l.strip()]
                parts.append("Key packages: " + ", ".join(top[:40]))
            except Exception:
                pass
        # latest run final metrics
        import glob
        runs = sorted(glob.glob(os.path.join(pdir, "runs", "*.jsonl")), key=os.path.getmtime)
        if runs:
            try:
                last = [json.loads(l) for l in open(runs[-1]) if l.strip()][-1]
                parts.append("Latest run metrics: " + json.dumps({k: v for k, v in last.items() if not k.startswith("_")}))
            except Exception:
                pass
    if extra_file:
        fp = extra_file if os.path.isabs(extra_file) else os.path.join(pdir or ".", extra_file)
        if os.path.isfile(fp):
            parts.append(f"=== {os.path.basename(fp)} ===\n" + open(fp).read()[:4000])
    return "\n".join(parts)


def ask(prompt, extra_file=None):
    if not ollama_up():
        print(f"{Y}[ai]{N} the local AI isn't running yet. Set it up once:  {C}larp ai setup{N}"); sys.exit(1)
    m = model()
    if not have_model(m):
        print(f"{Y}[ai]{N} model {C}{m}{N} isn't downloaded:  {C}larp ai setup{N}  (or: ollama pull {m})"); sys.exit(1)
    full = f"{SYSTEM}\n\n=== PROJECT CONTEXT ===\n{context(extra_file)}\n\n=== REQUEST ===\n{prompt}"
    body = json.dumps({"model": m, "prompt": full, "stream": True}).encode()
    req = urllib.request.Request(f"{OLLAMA}/api/generate", data=body,
                                 headers={"Content-Type": "application/json"})
    print(f"{D}  ({m}, local — nothing left your machine){N}\n")
    try:
        with urllib.request.urlopen(req, timeout=240) as resp:
            for line in resp:
                if line.strip():
                    sys.stdout.write(json.loads(line).get("response", "")); sys.stdout.flush()
            print()
    except urllib.error.URLError as e:
        print(f"{R}[ai]{N} could not reach the local model: {e}"); sys.exit(1)


def setup():
    print(f"{C}Setting up LARP AI (local, offline copilot){N}\n")
    if subprocess.run(["which", "ollama"], capture_output=True).returncode != 0:
        print(f"{G}1.{N} Installing Ollama...")
        if subprocess.run("curl -fsSL https://ollama.com/install.sh | sh", shell=True).returncode != 0:
            print(f"{R}[ai]{N} Ollama install failed. Check internet and retry."); sys.exit(1)
    subprocess.Popen(["ollama", "serve"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    import time; time.sleep(3)
    m = model()
    print(f"{G}2.{N} Downloading model {C}{m}{N} (a few GB, one time)...")
    subprocess.run(["ollama", "pull", m])
    print(f"\n{G}[ai]{N} ready. Try:  {C}larp ai \"write a pytorch training loop\"{N}")
    print(f"  {D}Runs fully offline from now on.{N}")


def main():
    args = sys.argv[1:]
    if not args:
        print("usage: larp ai <question> | setup | explain <file> | fix | review <file> | model <name>"); return
    cmd = args[0]
    if cmd == "setup": setup()
    elif cmd == "model":
        if len(args) < 2: print(f"current model: {C}{model()}{N}")
        else:
            os.makedirs(os.path.dirname(CFG), exist_ok=True); open(CFG, "w").write(args[1])
            print(f"{G}[ai]{N} model set to {C}{args[1]}{N}.  download:  ollama pull {args[1]}")
    elif cmd == "explain" and len(args) > 1:
        ask(f"Explain what {args[1]} does, clearly and concisely.", extra_file=args[1])
    elif cmd == "review" and len(args) > 1:
        ask(f"Review {args[1]} for bugs, clarity and ML best practices. Give specific suggestions.", extra_file=args[1])
    elif cmd == "fix":
        err = os.environ.get("LARP_LAST_ERR", "")
        ask("My last command failed. Based on the project context, what likely went wrong and how do I fix it? "
            + (f"Error:\n{err}" if err else "Ask me for the error text if you need it."))
    else:
        ask(" ".join(args))


if __name__ == "__main__":
    main()
