#!/usr/bin/env python3
"""Watch only this diagnostic's Godot child with explicit memory/time limits."""
import hashlib
import json
import os
from pathlib import Path
import signal
import subprocess
import sys
import time

folder = Path(os.environ['XENO_MEMORY_OUTPUT']).resolve()
folder.mkdir(parents=True, exist_ok=True)
library = Path(__file__).with_name('allocator_probe.so').resolve()
environment = dict(os.environ)
environment.update(LD_PRELOAD=str(library), XENO_ALLOCATOR_PROBE_DIR=str(folder),
                   XENO_ALLOCATOR_MODE=os.environ['XENO_MEMORY_MODE'],
                   XDG_DATA_HOME=str(folder / 'user-data'), XDG_CACHE_HOME=str(folder / 'cache'),
                   MESA_SHADER_CACHE_DIR=str(folder / 'mesa-cache'))
process = subprocess.Popen(['/usr/local/bin/godot', *sys.argv[1:]], env=environment, start_new_session=True)
start = time.monotonic()
reason = None
peak = 0
samples = 0
with (folder / 'rss.jsonl').open('w') as output:
    while process.poll() is None:
        values = {}
        try:
            for line in Path(f'/proc/{process.pid}/status').read_text().splitlines():
                key, _, value = line.partition(':')
                if key in ['VmRSS', 'VmHWM', 'VmSize', 'RssAnon', 'RssFile']:
                    values[key] = value.strip()
        except FileNotFoundError:
            pass
        values.update(unix_time=time.time(), elapsed_seconds=time.monotonic()-start)
        output.write(json.dumps(values)+'\n'); output.flush(); samples += 1
        rss = int(values.get('VmRSS', '0 kB').split()[0]); peak = max(peak, rss)
        if rss > 1700000:
            reason = 'investigator_rss_budget_1700000_kB'
        if time.monotonic()-start > 120:
            reason = 'investigator_deadline_120_seconds'
        if reason:
            os.killpg(process.pid, signal.SIGTERM)
            try:
                process.wait(3)
            except subprocess.TimeoutExpired:
                os.killpg(process.pid, signal.SIGKILL); process.wait()
            break
        time.sleep(.1)
result = {'schema': 'xenovection.small-allocator-process.v1', 'exit_code': process.wait(),
          'termination_reason': reason, 'elapsed_seconds': time.monotonic()-start,
          'samples': samples, 'peak_rss_kB': peak, 'mode': os.environ['XENO_MEMORY_MODE'],
          'preload_sha256': hashlib.sha256(library.read_bytes()).hexdigest(),
          'cache_scope': 'Fresh per-run XDG_DATA_HOME, XDG_CACHE_HOME and MESA_SHADER_CACHE_DIR requested; no shared-cache or production policy change'}
(folder/'process-exit.json').write_text(json.dumps(result, indent=2)+'\n')
print('ALLOCATOR_SMALL_PROCESS', json.dumps(result), flush=True)
raise SystemExit(0 if result['exit_code'] == 0 and reason is None else 1)
