import hashlib,json,os,struct,subprocess,tempfile,unittest
from pathlib import Path
from fixtures import create
PROJECT=Path(__file__).resolve().parents[1]
APP=PROJECT/'JermBubble Visualizer.app/Contents/MacOS/JermBubbleVisualizer'
FFMPEG=os.environ.get('VISUALIZER_TEST_FFMPEG')
class Integration(unittest.TestCase):
 @classmethod
 def setUpClass(cls):cls.temp=tempfile.TemporaryDirectory();cls.root=create(cls.temp.name)
 @classmethod
 def tearDownClass(cls):cls.temp.cleanup()
 def run_app(self,*args,ok=True):
  p=subprocess.run([str(APP),*map(str,args)],capture_output=True,text=True,timeout=180)
  if ok:self.assertEqual(p.returncode,0,p.stderr+'\n'+p.stdout)
  else:self.assertNotEqual(p.returncode,0)
  return json.loads(p.stdout)
 def test_input_immutable_and_spectra_distinct(self):
  p=self.root/'bass.wav';before=hashlib.sha256(p.read_bytes()).digest();a=self.run_app('--analyze',p);b=self.run_app('--analyze',self.root/'treble.wav')
  self.assertEqual(before,hashlib.sha256(p.read_bytes()).digest());self.assertEqual(a['frames'],240000)
  self.assertNotEqual(a['features'][2]['bands'],b['features'][2]['bands'])
  baseline=json.loads((PROJECT/'tests/reference/v1.2-analysis.json').read_text())
  for name,expected in baseline.items():self.assertEqual(self.run_app('--analyze',self.root/name),expected,'Original analysis changed: '+name)
 def test_output_is_the_song_and_has_headroom(self):
  p=self.root/'output.f32';a=self.run_app('--render-audio',self.root/'overs.wav',p)
  values=[x[0] for x in struct.iter_unpack('<f',p.read_bytes())]
  self.assertEqual(len(values),a['frames']*2);self.assertLessEqual(max(map(abs,values)),.891)
  self.assertGreater(max(map(abs,values)),.8)
 def test_clean_failures(self):
  for name in ('invalid.mp3','nan.wav','empty.wav','surround.wav'):
   self.assertIn('error',self.run_app('--analyze',self.root/name,ok=False))
 @unittest.skipUnless(FFMPEG,'test-only FFmpeg not configured')
 def test_mp3_aiff_and_caf(self):
  for ext,codec in [('mp3','libmp3lame'),('aiff','pcm_s16be'),('caf','pcm_f32le')]:
   p=self.root/('converted.'+ext)
   subprocess.run([FFMPEG,'-hide_banner','-loglevel','error','-y','-i',str(self.root/'bass.wav'),'-c:a',codec,str(p)],check=True)
   a=self.run_app('--analyze',p)
   self.assertAlmostEqual(a['duration'],5,delta=.12);self.assertAlmostEqual(a['dominant_hz'],93.75,delta=15)
 @unittest.skipUnless(os.environ.get('VISUALIZER_GUI_VALIDATION'),'GUI codec validation report not configured; run the native app validation for macOS codec services')
 def test_native_codecs_in_gui(self):
  report=json.loads(Path(os.environ['VISUALIZER_GUI_VALIDATION']).read_text())
  rows={r['format']:r for r in report['formats']}
  for ext in ('wav','mp3','m4a','aiff','flac','aac','caf'):
   self.assertTrue(rows[ext]['passed'],rows[ext]);self.assertAlmostEqual(rows[ext]['duration'],5,delta=.12)
   self.assertAlmostEqual(rows[ext]['dominant_hz'],93.75,delta=15)
if __name__=='__main__':unittest.main(verbosity=2)
