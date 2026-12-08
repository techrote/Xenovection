#!/usr/bin/env python3
import json,os,pathlib,re,signal,subprocess,sys,time
out=pathlib.Path('/tmp/xeno-lifecycle-pipelines')
p=subprocess.Popen(['/usr/local/bin/godot',*sys.argv[1:]],start_new_session=True)
started=time.monotonic();reason=None;rows=0;peak=0;seen=0
maps_file=(out/'memory-maps.jsonl').open('w')
def memory_maps(label,phase=None):
 try:
  mappings=[];current=None
  for line in pathlib.Path(f'/proc/{p.pid}/smaps').read_text().splitlines():
   if re.match(r'^[0-9a-f]+-[0-9a-f]+ ',line):
    pieces=line.split(None,5);current={'permissions':pieces[1],'path':pieces[5] if len(pieces)>5 else ''};mappings.append(current)
   elif current is not None:
    key,_,value=line.partition(':')
    if key in ('Size','Rss','Private_Dirty','Anonymous'):current[key+'_kB']=int(value.split()[0])
  groups={}
  for m in mappings:
   path=m['path'];executable='x' in m['permissions']
   category='heap' if path=='[heap]' else ('anonymous_executable' if executable else 'anonymous_other') if not path or path.startswith('[anon') else 'mapped_executable' if executable else 'mapped_other'
   g=groups.setdefault(category,{'mappings':0,'Size_kB':0,'Rss_kB':0,'Private_Dirty_kB':0,'Anonymous_kB':0});g['mappings']+=1
   for key in ('Size_kB','Rss_kB','Private_Dirty_kB','Anonymous_kB'):g[key]+=m.get(key,0)
  item={'label':label,'unix_time':time.time(),'elapsed_seconds':time.monotonic()-started,'phase':phase,'groups':groups,'largest_mappings':sorted(mappings,key=lambda m:m.get('Rss_kB',0),reverse=True)[:12]}
 except (FileNotFoundError,PermissionError,OSError) as e:item={'label':label,'error':str(e),'unix_time':time.time()}
 maps_file.write(json.dumps(item)+'\n');maps_file.flush()
with (out/'rss.jsonl').open('w') as f:
 while p.poll() is None:
  values={}
  try:
   for line in pathlib.Path(f'/proc/{p.pid}/status').read_text().splitlines():
    key,_,value=line.partition(':')
    if key in ['VmRSS','VmHWM','VmSize','RssAnon','RssFile']:values[key]=value.strip()
  except FileNotFoundError:pass
  values.update(unix_time=time.time(),elapsed_seconds=time.monotonic()-started)
  f.write(json.dumps(values)+'\n');f.flush();rows+=1
  rss=int(values.get('VmRSS','0 kB').split()[0]);peak=max(peak,rss)
  try:
   phases=[json.loads(x) for x in (out/'transitions.jsonl').read_text().splitlines()]
   fresh=phases[seen:];seen=len(phases)
   selected=[x for x in fresh if x['phase'] in ('before_cycles','before_free','after_free_initial','after_free_10_seconds') or (x['phase']=='transition' and x['index'] in (4,5,44))]
   if selected:memory_maps('selected_phase',selected[-1])
  except (FileNotFoundError,json.JSONDecodeError):pass
  if rss>2000000:reason='investigator_rss_budget_2000000_kB'
  if time.monotonic()-started>300:reason='investigator_deadline_300_seconds'
  if reason:
   memory_maps(reason)
   os.killpg(p.pid,signal.SIGTERM)
   try:p.wait(5)
   except subprocess.TimeoutExpired:os.killpg(p.pid,signal.SIGKILL);p.wait()
   break
  time.sleep(0.5)
maps_file.close()
result={'schema':'xenovection.native-process-exit.v1','exit_code':p.wait(),'termination_reason':reason,'elapsed_seconds':time.monotonic()-started,'samples':rows,'peak_rss_kB':peak}
(out/'process-exit.json').write_text(json.dumps(result,indent=2)+'\n')
print('NATIVE_LIFECYCLE_PROCESS_EXIT',json.dumps(result),flush=True)
sys.exit(0 if result['exit_code']==0 and reason is None else 1)
