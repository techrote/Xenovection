#!/usr/bin/env python3
import json,os,pathlib,signal,subprocess,sys,time
out=pathlib.Path('/tmp/xeno-allocator-diagnostic')
environment=dict(os.environ, LD_PRELOAD='/tmp/xeno-allocator-diagnostic/allocator_probe.so', XENO_ALLOCATOR_PROBE_DIR='/tmp/xeno-allocator-diagnostic')
p=subprocess.Popen(['/usr/local/bin/godot',*sys.argv[1:]],start_new_session=True,env=environment)
started=time.monotonic(); reason=None; rows=0; peak=0
with (out/'rss.jsonl').open('w') as f:
 while p.poll() is None:
  values={}
  try:
   for line in pathlib.Path(f'/proc/{p.pid}/status').read_text().splitlines():
    key,_,val=line.partition(':')
    if key in ['VmRSS','VmHWM','VmSize','RssAnon','RssFile']:values[key]=val.strip()
  except FileNotFoundError: pass
  values.update(unix_time=time.time(),elapsed_seconds=time.monotonic()-started)
  f.write(json.dumps(values)+'\n');f.flush();rows+=1
  rss=int(values.get('VmRSS','0 kB').split()[0]);peak=max(peak,rss)
  if rss>2000000:reason='investigator_rss_budget_2000000_kB'
  if time.monotonic()-started>180:reason='investigator_deadline_180_seconds'
  if reason:
   os.killpg(p.pid,signal.SIGTERM)
   try:p.wait(5)
   except subprocess.TimeoutExpired:os.killpg(p.pid,signal.SIGKILL);p.wait()
   break
  time.sleep(0.25)
result={'schema':'xenovection.native-process-exit.v1','exit_code':p.wait(),'termination_reason':reason,'elapsed_seconds':time.monotonic()-started,'samples':rows,'peak_rss_kB':peak}
(out/'process-exit.json').write_text(json.dumps(result,indent=2)+'\n')
print('NATIVE_LIFECYCLE_PROCESS_EXIT',json.dumps(result),flush=True)
sys.exit(0 if result['exit_code']==0 and reason is None else 1)
