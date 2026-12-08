import os, subprocess, sys, time
if sys.argv[1] == 'wrapper':
    child = subprocess.Popen([sys.executable, __file__, 'leaf'], start_new_session=True)
    print('wrapper exits 0; leaf PID ' + str(child.pid), flush=True)
    raise SystemExit(0)
print('leaf holding inherited pipes', flush=True)
time.sleep(3)
print('leaf closes inherited pipes', flush=True)
