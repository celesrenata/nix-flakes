import importlib.util, io, json, pathlib, tempfile, threading, time, unittest
spec=importlib.util.spec_from_file_location('workers', str(pathlib.Path(__file__).resolve().parents[1] / 'home/programs/omniroute-workers.py'));w=importlib.util.module_from_spec(spec);spec.loader.exec_module(w)
w.STATE=pathlib.Path(tempfile.mkdtemp(prefix='worker-test-'))
# run_task shells out to curl via subprocess.Popen and reads a streaming SSE
# body from process.stdout, so the fake must emulate a Popen context manager
# whose stdout yields "data: {...}" lines. Mocking urllib.request.urlopen (as
# this test originally did) never intercepted anything once run_task moved to
# curl. The payload (and thus the model name) is written to stdin only AFTER
# Popen.__enter__, so model parsing and concurrency tracking happen on the
# first pull from the stdout generator, not in __enter__.
guard=threading.Lock();active={};peak={};seen=[]
class _Stdin(io.BytesIO):
 # run_task closes stdin before reading stdout; keep the buffer readable so the
 # fake stream can still recover the payload afterwards.
 def close(self):
  pass
class FakeProcess:
 def __init__(self, command, **kwargs):
  self.command=command
  self.stdin=_Stdin()
  self.stdout=iter(self._chunks())
  self.stderr=io.BytesIO()
 def _model(self):
  return json.loads(self.stdin.getvalue().decode()).get("model","unknown")
 def _track(self):
  self.model=self._model()
  with guard:
   active[self.model]=active.get(self.model,0)+1
   peak[self.model]=max(peak.get(self.model,0),active[self.model]);seen.append((time.monotonic(),dict(active)))
 def _chunks(self):
  self._track()
  time.sleep(.15)
  yield ('data: '+json.dumps({'model':self.model,'choices':[{'delta':{'content':'ok'},'finish_reason':None}]})+'\n').encode()
  yield b'data: [DONE]\n'
 def __enter__(self):
  return self
 def __exit__(self,*_):
  with guard:active[self.model]-=1
 def read(self):
  return b''
 def wait(self):
  return 0
 def terminate(self):
  pass
def wait(batch):
 for _ in range(400):
  result=w.get_batch(batch['batch_id'])
  if result['done']:return result
  time.sleep(.01)
 raise AssertionError('workers did not finish')
class Tests(unittest.TestCase):
 def setUp(self):
  # active/peak/seen are module-level; reset them so tests do not depend on
  # execution order (unittest sorts alphabetically, but be explicit).
  with guard:
   active.clear();peak.clear();seen.clear()
 def test_concurrent_hosts_and_per_host_caps(self):
  # Patch subprocess.Popen, the layer run_task actually uses (curl), not urllib.
  old=w.subprocess.Popen;w.subprocess.Popen=lambda command, **kw:FakeProcess(command, **kw)
  try:
   # The code lane cap is 4 (esnixi 5090). Submit 5 code tasks so the cap is
   # actually exercised: 4 run concurrently and the 5th must queue behind them.
   # MAX_BATCH is 6, so only one other lane fits alongside the 5 code tasks;
   # fast covers the gremlin-1 4070ti host. (The stabulous long lane is not
   # covered here - fitting 5 code + fast + long would exceed MAX_BATCH.)
   tasks=[{'id':str(i),'lane':lane,'prompt':'test'} for i,lane in enumerate(['code','code','code','code','code','fast'])]
   result=wait(w.start_batch(tasks))
   self.assertTrue(all(t['state']=='completed' for t in result['tasks']), result['tasks'])
   self.assertEqual(peak['local/5090'],4)
   self.assertEqual(peak['local/4070ti'],1)
   self.assertTrue(any(state.get('local/5090',0)==4 for _,state in seen))
   self.assertGreaterEqual(result['tasks'][4]['queue_ms'],100)
  finally:w.subprocess.Popen=old
 def test_invalid_batch_has_no_side_effects(self):
  before=len(w.BATCHES)
  with self.assertRaises(ValueError):w.start_batch([{'id':'x','lane':'code','prompt':'x'},{'id':'x','lane':'long','prompt':'x'}])
  self.assertEqual(before,len(w.BATCHES))
 def test_incomplete_stream_is_failure(self):
  class BrokenProcess(FakeProcess):
   def _chunks(self):
    self._track()
    yield b'data: {"choices":[]}\n'
  old=w.subprocess.Popen;w.subprocess.Popen=lambda command, **kw:BrokenProcess(command, **kw)
  try:
   result=wait(w.start_batch([{'id':'broken','lane':'fast','prompt':'test'}]))
   self.assertEqual(result['tasks'][0]['state'],'failed')
  finally:w.subprocess.Popen=old
if __name__=='__main__':unittest.main()
