from pathlib import Path
import ast, hashlib, json, subprocess, time
root = Path.cwd()
out = root / 'build/living-worlds-004/phase-three-source'
head = subprocess.check_output(['git','rev-parse','HEAD'], text=True).strip()
tree = ast.parse((root/'tools/package_evaluator.py').read_text())
programs = []
for node in ast.walk(tree):
    if isinstance(node, ast.For) and isinstance(node.iter, ast.Tuple):
        values = [x.value for x in node.iter.elts if isinstance(x, ast.Constant) and isinstance(x.value, str)]
        if '../tests/test_core.gd' in values: programs = values
assert len(programs) == 41, programs
assert not subprocess.check_output(["git","status","--porcelain"], text=True).strip(), "Source tree must be clean"
result = {'schema':'xenovection.local-source-campaign.v1','source_sha':head,'tree_sha':subprocess.check_output(['git','rev-parse','HEAD^{tree}'],text=True).strip(),'engine':subprocess.check_output(['godot','--version'],text=True).strip(),'scope':'Committed Linux source tests; Windows exported executable qualification is separate.','stages':[]}
errors = ('SCRIPT ERROR:', 'Parse Error:', 'Shader compilation failed', 'ERROR:', 'ObjectDB instances leaked', 'resources still in use', 'RIDs of type')
for program in programs:
    start=time.monotonic()
    process=subprocess.run(['godot','--headless','--path','app','--script',program],stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True,encoding='utf-8',errors='replace',timeout=600)
    name=Path(program).name.removesuffix('.gd')
    log=out/(name+'.log')
    log.write_text(process.stdout)
    ok=process.returncode == 0 and not any(token in process.stdout for token in errors)
    row={'script':program,'status':'PASS' if ok else 'FAIL','exit':process.returncode,'seconds':round(time.monotonic()-start,3),'log_sha256':hashlib.sha256(log.read_bytes()).hexdigest()}
    result['stages'].append(row)
    (out/'receipt.json').write_text(json.dumps(result,indent=2)+'\n')
    print(json.dumps(row),flush=True)
    if not ok:
        print(process.stdout[-8000:],flush=True)
        raise SystemExit(1)
assert subprocess.check_output(['git','rev-parse','HEAD'],text=True).strip() == head, 'Source changed during campaign'
assert not subprocess.check_output(['git','status','--porcelain'],text=True).strip(), 'Working source changed during campaign'
result['status']='PASS'
result['stage_count']=len(result['stages'])
(out/'receipt.json').write_text(json.dumps(result,indent=2)+'\n')
print('LOCAL_SOURCE_CAMPAIGN_PASS',len(result['stages']),head,flush=True)
