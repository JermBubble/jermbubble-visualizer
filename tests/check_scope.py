"""The user's locked scenes and their shared helpers must retain v1.2 code."""
from pathlib import Path
import re,hashlib,json
ROOT=Path(__file__).resolve().parents[1]
def body(source,name):
 m=re.search(r'\b'+re.escape(name)+r'\s*\([^;]*?\)\s*\{',source)
 if not m:raise AssertionError('Missing function '+name)
 start=m.start();i=m.end();depth=1
 while depth:
  depth+=(source[i]=='{')-(source[i]=='}');i+=1
 return source[start:i]
def check():
 old=(ROOT/'tests/reference/v1.2-Visualizer.metal').read_text();new=(ROOT/'macos/Visualizer.metal').read_text()
 names=['fullScreen','hash21','noise2','fbm','band','shapeBand','wave','palette','pointGlow','dust','lineAA','signal','retro','over','pc','solar']
 for name in names:assert body(old,name)==body(new,name),'Locked code changed: '+name
 previous=(ROOT/'tests/reference/v1.3-Visualizer.metal').read_text()
 assert body(previous,'araw')==body(new,'araw'),'Araw changed outside requested scope'
 before=body(old,'visualize').replace('default:c=snow(imageUV,p,art,samp);break;','default:c=float3(0);break;')
 assert before==body(new,'visualize'),'Dispatch changed beyond Snow removal'
 catalog=(ROOT/'macos/Renderer.swift').read_text()
 assert catalog.count('.init(title:')==9 and 'title:"Snow"' not in catalog,'Snow still selectable'
 assert 'float3 snow(' not in new and 'snow solar-plasma' not in (ROOT/'macos/build.sh').read_text(),'Snow still bundled'
 return {'passed':True,'functions':names+['araw'],'dispatch_scope_passed':True,'protected_styles':[1,3,4,5,6],'style_count':9}
if __name__=='__main__':print(json.dumps(check(),indent=2))
