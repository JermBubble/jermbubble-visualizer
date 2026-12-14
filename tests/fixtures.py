"""Original synthetic audio fixtures; no recordings or downloaded music."""
import math, random, struct, wave, sys
from pathlib import Path

def create(root):
 root=Path(root);root.mkdir(parents=True,exist_ok=True)
 def wav(name,rate,channels,sample,seconds=5):
  with wave.open(str(root/name),'wb') as f:
   f.setnchannels(channels);f.setsampwidth(2);f.setframerate(rate)
   chunk=bytearray()
   for i in range(int(seconds*rate)):
    values=sample(i/rate,i)
    if not isinstance(values,tuple):values=(values,)*channels
    chunk.extend(struct.pack('<'+'h'*channels,*[round(max(-.999,min(.999,v))*32767) for v in values]))
    if len(chunk)>65536:f.writeframesraw(chunk);chunk.clear()
   if chunk:f.writeframesraw(chunk)
 def bass(t,i):return .55*math.sin(2*math.pi*93.75*t)*(.60+.40*math.sin(2*math.pi*.7*t)**2)
 wav('bass.wav',48000,2,bass)
 wav('treble.wav',48000,2,lambda t,i:.55*math.sin(2*math.pi*8000*t)*(.65+.35*math.cos(2*math.pi*1.1*t)**2))
 wav('quiet.wav',48000,2,lambda t,i:bass(t,i)*.001)
 wav('mono.wav',48000,1,lambda t,i:.4*math.sin(2*math.pi*468.75*t))
 wav('anti.wav',48000,2,lambda t,i:(.4*math.sin(2*math.pi*468.75*t),-.4*math.sin(2*math.pi*468.75*t)))
 wav('stereo-split.wav',48000,2,lambda t,i:(.4*math.sin(2*math.pi*93.75*t),.4*math.sin(2*math.pi*8000*t)))
 wav('pan-sweep.wav',48000,2,lambda t,i:(.4*math.sin(2*math.pi*468.75*t)*math.cos(t/5*math.pi/2),.4*math.sin(2*math.pi*468.75*t)*math.sin(t/5*math.pi/2)))
 wav('silence.wav',48000,2,lambda t,i:0)
 wav('empty.wav',48000,2,lambda t,i:0,0)
 wav('surround.wav',48000,3,lambda t,i:.1*math.sin(2*math.pi*220*t),.1)
 wav('short.wav',48000,1,lambda t,i:.2*math.sin(2*math.pi*1000*t),.03)
 for rate in (44100,96000,192000): wav(f'rate-{rate}.wav',rate,2,lambda t,i:.3*math.sin(2*math.pi*1000*t),1)
 rng=random.Random(57)
 def drums(t,i):
  phase=t%.5
  kick=math.sin(2*math.pi*(65*phase+40*(1-math.exp(-phase*30))))*math.exp(-phase*28)
  hat=(rng.random()*2-1)*math.exp(-(t%.125)*110)*.18
  return .65*kick+hat
 wav('drums.wav',48000,2,drums)
 wav('low-kicks.wav',48000,2,lambda t,i:.65*math.sin(2*math.pi*70*(t%.5))*math.exp(-(t%.5)*27)*(1-math.exp(-(t%.5)*700)))
 wav('sustained-bass.wav',48000,2,lambda t,i:.35*math.sin(2*math.pi*80*t))
 wav('high-hats.wav',48000,2,lambda t,i:.5*math.sin(2*math.pi*8000*t)*math.exp(-(t%.125)*80)*(1-math.exp(-(t%.125)*800)))
 wav('transition.wav',48000,2,lambda t,i:0 if t<1 or t>4 else (.4*math.sin(2*math.pi*(93.75 if t<2.5 else 8000)*t)))
 def float_wav(name,value):
  rate=48000;count=rate
  data=b''.join(struct.pack('<ff',value(i),value(i)) for i in range(count))
  fmt=struct.pack('<HHIIHH',3,2,rate,rate*8,8,32)
  (root/name).write_bytes(b'RIFF'+struct.pack('<I',36+len(data))+b'WAVEfmt '+struct.pack('<I',16)+fmt+b'data'+struct.pack('<I',len(data))+data)
 float_wav('overs.wav',lambda i:2*math.sin(2*math.pi*1000*i/48000))
 float_wav('nan.wav',lambda i:float('nan') if i==500 else 0)
 (root/'invalid.mp3').write_bytes(b'not an MP3')
 return root
if __name__=='__main__':create(sys.argv[1])
