#!/usr/bin/env python3
"""Runs a vision-language model served by Ollama on every image of a benchmark set, with the same prompt the AI chat
baseline got, and writes outputs/<id>.<system>.txt plus <system>-seconds.json (generation time per image, model load
excluded). Standard library only.

    python3 bench/vlm.py <data dir> <ollama model> <system name>     (OLLAMA_HOST picks another server)

VLM_PAUSE=15 waits that many seconds after each image, so a fanless Mac can cool down between them.

    python3 bench/vlm.py bench/data qwen3-vl:4b-instruct qwen3vl-4b

The system name goes in file names, so it can't contain a dot. Images already done are skipped, so a run can resume.
"""
import base64
import json
import os
import sys
import time
import urllib.request
from pathlib import Path

PROMPT = ("Transcribe the code in this image exactly. Do not fix bugs, complete cut-off code, rename anything or reformat. "
          "Preserve indentation with spaces exactly as displayed, and preserve blank lines. Do not include the editor's "
          "line numbers. Output only the code, with no Markdown fences or explanation.")  # as in bench/README.md


def main():
    data, model, system = Path(sys.argv[1]), sys.argv[2], sys.argv[3]
    host = os.environ.get("OLLAMA_HOST", "localhost:11434")
    host = host if "://" in host else f"http://{host}"
    assert "." not in system, "system name can't contain a dot"
    outputs = data / "outputs"
    outputs.mkdir(exist_ok=True)
    seconds_file = data / f"{system}-seconds.json"
    seconds = json.loads(seconds_file.read_text()) if seconds_file.exists() else {}

    for image in sorted((data / "images").glob("*.png")):
        out = outputs / f"{image.stem}.{system}.txt"
        if out.exists():
            continue
        body = {
            "model": model, "stream": False, "think": False, "keep_alive": "10m",
            "messages": [{"role": "user", "content": PROMPT, "images": [base64.b64encode(image.read_bytes()).decode()]}],
            "options": {"temperature": 0, "seed": 0, "num_predict": 2048},
        }
        request = urllib.request.Request(f"{host}/api/chat", json.dumps(body).encode(), {"Content-Type": "application/json"})
        start = time.perf_counter()
        with urllib.request.urlopen(request, timeout=600) as response:
            reply = json.load(response)
        wall = time.perf_counter() - start
        out.write_text(reply["message"]["content"], encoding="utf-8")
        # Ollama reports nanoseconds; total minus load is what a warm app would wait.
        seconds[image.stem] = {
            "wall": round(wall, 3),
            "warm": round((reply["total_duration"] - reply.get("load_duration", 0)) / 1e9, 3),
            "prompt_tokens": reply.get("prompt_eval_count"), "output_tokens": reply.get("eval_count"),
        }
        seconds_file.write_text(json.dumps(seconds, indent=2) + "\n")
        print(f"{image.stem}: {seconds[image.stem]['warm']} s", flush=True)
        time.sleep(float(os.environ.get("VLM_PAUSE", 0)))

    # Unload, so the model doesn't hold memory on a shared machine.
    unload = json.dumps({"model": model, "keep_alive": 0}).encode()
    urllib.request.urlopen(urllib.request.Request(f"{host}/api/generate", unload, {"Content-Type": "application/json"}))
    warm = sorted(s["warm"] for s in seconds.values())
    print(f"{system}: {len(warm)} images, median {warm[len(warm) // 2]} s, 95th percentile {warm[min(len(warm) - 1, int(len(warm) * 0.95))]} s")


if __name__ == "__main__":
    main()
