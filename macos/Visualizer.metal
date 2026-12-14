#include <metal_stdlib>
using namespace metal;
struct Params {
    float2 resolution; float phase; float seconds;
    float energy,bass,mid,treble,onset,intensity,motion,style,centroid,width,hasAudio,pad;
    float fall,wind,beat,pan; float flowEnergy,flowBass,flowMid,flowTreble;
    float bands[64]; float wave[128]; float peaks[64];
    float left[8]; float right[8]; float bandTravel[64]; float shapes[64];
    float kick,thump,lowAccent,liquidPhase; float kickAge,kickStrength,extraPad0,extraPad1;
};
struct VertexOut {float4 position [[position]];float2 uv;};
vertex VertexOut fullScreen(uint id [[vertex_id]]) {
    float2 points[3]={float2(-1,-1),float2(3,-1),float2(-1,3)};
    VertexOut o;o.position=float4(points[id],0,1);o.uv=float2(points[id].x*.5+.5,.5-points[id].y*.5);return o;
}
float hash21(float2 p){p=fract(p*float2(123.34,456.21));p+=dot(p,p+45.32);return fract(p.x*p.y);}
float noise2(float2 p){float2 i=floor(p),f=fract(p);f=f*f*(3-2*f);return mix(mix(hash21(i),hash21(i+float2(1,0)),f.x),mix(hash21(i+float2(0,1)),hash21(i+1),f.x),f.y);}
float fbm(float2 p){float v=0,a=.5;for(int i=0;i<4;i++){v+=a*noise2(p);p=p*2.03+17.7;a*=.5;}return v;}
float band(constant Params&p,float x){float f=clamp(x,0.0f,.9999f)*63;int i=int(f);return clamp(mix(p.bands[i],p.bands[min(63,i+1)],fract(f))*p.intensity,0.0f,1.6f);}
float shapeBand(constant Params&p,float x){float f=clamp(x,0.0f,.9999f)*63;int i=int(f);return clamp(mix(p.shapes[i],p.shapes[min(63,i+1)],fract(f))*p.intensity,0.0f,1.6f);}
float wave(constant Params&p,float x){float f=clamp(x,0.0f,.99999f)*127;int i=int(f);return mix(p.wave[i],p.wave[min(127,i+1)],fract(f));}
float3 palette(float x){return mix(float3(.12,1,.68),float3(.77,.46,1),smoothstep(.05f,.95f,x));}
float pointGlow(float2 d,float radius){return exp(-dot(d,d)/(radius*radius));}
float3 dust(float2 uv,float t,float density,float amount,float3 color){
    float2 g=uv*float2(density,density*.58)+float2(t*.3,-t*.65),cell=floor(g),f=fract(g);float value=0;
    for(int y=-1;y<=1;y++)for(int x=-1;x<=1;x++){
        float2 id=cell+float2(x,y);float r=hash21(id);if(r>.70){float2 pos=float2(hash21(id+17),hash21(id+51));float2 d=(float2(x,y)+pos-f);value+=pointGlow(d,.025+.04*r);}
    }return color*value*amount;
}
float3 signal(float2 uv,constant Params&p){
    float3 c=float3(.012,.02,.055);float x=(uv.x-.04)/.92;float baseline=.70;
    if(x>=0 && x<1){int i=min(63,int(x*64));float cx=(float(i)+.5)/64;float b=clamp(p.bands[i]*p.intensity,0.0f,1.45f);float h=.39*b;
        float dx=abs(x-cx)*64;float inside=(1-smoothstep(.30f,.42f,dx))*(1-smoothstep(.0f,.004f,uv.y-baseline))*smoothstep(baseline-h-.005,baseline-h+.005,uv.y);
        float3 color=palette(x);c+=color*inside*.85;
        float y=baseline-clamp(p.peaks[i]*p.intensity,0.0f,1.45f)*.39-.025;
        float2 d=float2((x-cx)*p.resolution.x/p.resolution.y,uv.y-y);c+=color*pointGlow(d,.004)*1.4;
        if(uv.y>baseline){float f=exp(-(uv.y-baseline)*17);float ry=baseline-(uv.y-baseline);float r=(1-smoothstep(.30f,.42f,dx))*smoothstep(baseline-h-.004,baseline-h+.004,ry);c+=color*r*f*.25;}
    }
    c+=dust(uv,p.phase,28,band(p,.8)*.4,palette(uv.x));return c;
}
float lineAA(float distance,float halfWidth) {
    float aa=max(.0005f,fwidth(distance));
    return 1-smoothstep(halfWidth-aa,halfWidth+aa,distance);
}
float3 retro(float2 uv,constant Params& p) {
    float t=p.phase,aspect=p.resolution.x/p.resolution.y;
    float3 c=mix(float3(.022,.004,.065),float3(.13,.006,.18),uv.y);
    float2 sun=(uv-float2(.57,.215))*float2(aspect,1);
    float radius=.135+.012*p.flowBass*p.intensity;
    float sunMask=lineAA(length(sun),radius);
    float stripe=fract(uv.y*70);
    float bars=smoothstep(.12f,.18f,stripe)*(1-smoothstep(.82f,.88f,stripe));
    float3 sunColor=mix(float3(1,.015,.72),float3(1,.62,.09),clamp((uv.y-.08)*4.6,0.0f,1.0f));
    c+=sunColor*sunMask*bars*.95;
    c+=sunColor*exp(-length(sun)*9)*.10;
    // Crisp spectrum blocks retain the retro design without a low-resolution canvas.
    float bx=uv.x*48;int index=clamp(int(bx),0,47);
    float activity=band(p,(float(index)+.5)/48),height=.30*activity;
    float xMask=lineAA(abs(fract(bx)-.5),.34);
    float segment=fract(uv.y*85);
    float segments=smoothstep(.08f,.14f,segment)*(1-smoothstep(.82f,.88f,segment));
    float tower=xMask*segments*smoothstep(.60-height-.002,.60-height+.002,uv.y)*(1-smoothstep(.596f,.602f,uv.y));
    float3 blockColor=mix(float3(.1,1,.72),float3(1,.02,.78),(1-smoothstep(.25f,.60f,uv.y)));
    c+=blockColor*tower*(.7+.4*p.energy*p.intensity);
    float mountain=.59-.04*sin(uv.x*16+.2)-.026*sin(uv.x*35+1.2)-.018*cos(uv.x*61);
    mountain-=.015*shapeBand(p,uv.x);
    if(uv.y>mountain && uv.y<.67)c=mix(c,float3(.008,.025,.075),.94);
    c+=float3(.03,.78,.88)*exp(-abs(uv.y-mountain)*550)*1.1;
    c+=float3(.03,.52,.72)*exp(-abs(uv.y-mountain)*85)*.14;
    if(uv.y>.65) {
        float d=uv.y-.61;
        float z=1/max(.04f,d);
        float worldX=(uv.x-.5)*z*3.2;
        float ripple=.14*sin(worldX*.5+t*.5)+.10*sin(z*.9-t*.8);
        float gx=abs(fract(worldX)-.5),gy=abs(fract(z+t*.48+ripple)-.5);
        float aaX=max(.003f,fwidth(worldX)),aaY=max(.004f,fwidth(z+t*.48+ripple));
        float grid=(1-smoothstep(.012,.012+aaX,gx))+(1-smoothstep(.018,.018+aaY,gy));
        c+=float3(.90,.015,.87)*grid*.75*smoothstep(.65f,.9f,uv.y);
        c+=float3(.33,.005,.42)*exp(-min(gx,gy)*35)*.18;
    }
    c+=dust(uv,t*.4,29,.18+.25*p.treble*p.intensity,float3(.9,.24,.85));
    return c;
}
float3 solar(float2 uv,constant Params& p,texture2d<float> plasma) {
    constexpr sampler material(coord::normalized,address::mirrored_repeat,filter::linear);
    float2 q=(uv-.5)*float2(p.resolution.x/p.resolution.y,1);
    float r=length(q),a=atan2(q.y,q.x),t=p.phase;
    float en=clamp(p.energy*p.intensity,0.0f,1.5f);
    float radius=.266+.009*p.flowBass*p.intensity;
    float3 c=float3(.0003,.00045,.001);
    if(r<radius) {
        float2 xy=q/radius;float z=sqrt(max(.0001f,1-dot(xy,xy)));
        float u=.5+atan2(xy.x,z)/(2*M_PI_F)+t*.006;
        float v=.5+asin(clamp(xy.y,-1.0f,1.0f))/M_PI_F;
        float2 turbulence=float2(noise2(xy*4+t*.035),noise2(xy*5-t*.045));
        float3 surface=pow(plasma.sample(material,float2(u,v)+turbulence*.016).rgb,float3(2.2));
        float f=band(p,fract((a+M_PI_F)/(2*M_PI_F)));
        float edge=pow(clamp(r/radius,0.0f,1.0f),3.0f);
        float light=.18+en*en*1.7+f*f*.80;
        // Spherical limb emission and the detailed reference plasma material.
        c+=pow(surface,float3(1.15,.9,.85))*light*(.75+.45*edge);
        c+=float3(1,.55,.025)*edge*edge*(.15+.55*en);
    }
    float radial=r-radius;
    if(radial>0 && radial<.28) {
        float angular=(a+M_PI_F)/(2*M_PI_F)*100;
        int center=int(floor(angular));
        for(int j=-3;j<=3;j++) {
            int id=(center+j+100)%100;float fi=float(id);
            float b=shapeBand(p,(fi+.5)/100),flash=band(p,(fi+.5)/100);
            float length=.045+.16*clamp(b,0.0f,1.3f)+.018*sin(fi*2.3+t*.17);
            float u=clamp(radial/length,0.0f,1.0f);
            float base=(fi+.5)/100*2*M_PI_F-M_PI_F;
            float curl=.11*sin(fi*1.91+t*.23+u*2.8)*sin(u*M_PI_F)+.035*(noise2(float2(fi*.7,u*3+t*.04))-.5)*u;
            float path=base+curl;
            float da=atan2(sin(a-path),cos(a-path));
            float width=.0008+.0024*(1-u);
            float filament=exp(-pow(da*r/width,2.0f));
            float branch=exp(-pow((da*r-.005*sin(u*14+fi))/max(.0007f,width*.32),2.0f));
            float life=1-smoothstep(.78f,1.0f,u);
            float gain=.10+1.30*flash*flash+.28*en;
            float3 color=mix(float3(1,.74,.13),float3(1,.19,.008),u);
            c+=color*(filament+branch*.35)*life*gain;
            c+=color*exp(-abs(da*r)*120)*life*gain*.055;
            float tip=fract(t*.065+hash21(float2(fi,7)));
            float tipAngle=base+.11*sin(fi*1.91+t*.23+tip*2.8)*sin(tip*M_PI_F);
            float2 point=float2(cos(tipAngle),sin(tipAngle))*(radius+length*tip);
            c+=float3(1,.58,.09)*pointGlow(q-point,.0016+.0008*flash)*sin(tip*M_PI_F)*gain*.7;
        }
    }
    c+=float3(1,.62,.045)*exp(-abs(radial)*250)*(.35+en*1.6);
    c+=float3(.8,.19,.007)*exp(-abs(radial)*24)*en*.16;
    for(int i=0;i<3;i++) {
        float ring=radius+.075+float(i)*.065;
        c+=float3(.45,.12,.01)*exp(-abs(r-ring)*700)*(.04+.06*en);
    }
    return 1-exp(-c*1.25);
}

float3 araw(float2 uv, constant Params& p) {
    float2 q=(uv-.5)*float2(p.resolution.x/p.resolution.y,1);
    q/=max(.80f,1+.20*p.thump*p.intensity);
    float r=length(q),a=atan2(q.y,q.x),en=clamp(p.energy*p.intensity,0.0f,1.4f);
    float rad=.155+.012*p.bass*p.intensity;
    float3 gold=float3(1,.72,.31),c=float3(.014,.012,.009);
    float sector=round(a/(M_PI_F/4)),d=a-sector*(M_PI_F/4);
    float b=band(p,fract((sector+8)/8));
    float fill=clamp(en*.45+b*b*.9+p.onset*.12,0.0f,2.0f);
    float coreMask=1-smoothstep(rad-.002,rad+.002,r);
    float coreFill=clamp(en*.75+p.mid*p.intensity*.12+p.treble*p.intensity*.13,0.0f,1.4f);
    float litRadius=rad*clamp(.10+coreFill*.94,.1f,1.18f);
    float interior=1-smoothstep(litRadius-.06,litRadius+.015,r);
    float grain=fbm(q*25+float2(p.phase*.08,-p.phase*.05));
    c+=gold*coreMask*p.kick*.16;
    c+=gold*coreMask*(.01+interior*(.10+1.75*coreFill*coreFill)*(.72+.28*grain));
    c+=gold*exp(-abs(r-rad)*350)*(.28+.75*en);
    float len=.09+.115*shapeBand(p,fract((sector+8)/8));
    if(r>rad && r<rad+len) {
        float along=(r-rad)/len;
        float spread=.14*(1-along);
        for(int j=-1;j<=1;j++) {
            float angle=d-float(j)*spread;
            float ray=1-smoothstep(.002,.006,abs(angle*r));
            c+=gold*ray*(1-along*.65)*(.035+fill*1.45);
        }
    }
    c+=gold*exp(-r*r/(.13+.05*en))*.13*en;
    c+=gold*exp(-pow((r-rad)/.055,2.0f))*.24*en;
    for(int i=0;i<3;i++) {
        float rr=rad+.06+float(i)*.045;
        c+=gold*exp(-abs(r-rr)*500)*(.025+.06*en+.03*b);
    }
    return c/(1+c*.22);
}
float segmentDistance(float2 q,float2 a,float2 b) {
    float2 v=b-a;float h=clamp(dot(q-a,v)/max(1e-8f,dot(v,v)),0.0f,1.0f);
    return length(q-a-v*h);
}
float3 ribbonLayer(float2 uv,int index,constant Params& p,texture2d<float> glass) {
    float x=uv.x,t=p.phase*.45,fi=float(index);
    constexpr sampler material(coord::normalized,address::mirrored_repeat,filter::linear);
    float activity=shapeBand(p,(fi+.6)/4);
    float taper=.22+.78*pow(clamp(1-x,0.0f,1.0f),1.4f);
    float theta=x*(7.1+fi*.35)+fi*1.55-t*(.36+fi*.025);
    float amp=(.22+.035*activity)*(.55+.45*(1-x));
    float center=.46+sin(theta)*amp+sin(x*3.8+fi*.9-t*.22)*.035;
    float twist=x*7.3+fi*1.9+t*.23;
    float halfWidth=(.045+.055*abs(sin(twist))+.025*activity)*taper;
    float transverse=(uv.y-center)/halfWidth;
    float aa=max(.0008f,fwidth(uv.y-center));
    float coverage=1-smoothstep(halfWidth-aa,halfWidth+aa,abs(uv.y-center));
    float3 color=float3(0);
    if(coverage>0) {
        float v=clamp(transverse,-.999f,.999f),root=sqrt(max(.001f,1-v*v));
        float slope=cos(theta)*amp*(7.1+fi*.35);
        float3 n=normalize(float3(-slope*.23,sin(twist)*root+v*.75,cos(twist)*root));
        float fresnel=pow(1-abs(n.z),3.0f);
        float spectrum=.5+.5*sin(fi*1.6+x*2.7+v*1.4);
        float3 tint=mix(float3(.08,.75,.98),float3(.72,.28,.95),spectrum);
        float3 iridescence=pow(glass.sample(material,float2(x*.85+t*.008,transverse*.32+.5+fi*.16)).rgb,float3(2.2));
        tint=mix(tint,iridescence,.70);
        tint=mix(tint,float3(1,.62,.27),pow(.5+.5*sin(x*7+fi+v),8.0f)*.65);
        float caustic=pow(.5+.5*sin(v*8+x*12+t*.4+sin(x*9+fi)),5.0f);
        float spec=pow(max(0.0f,dot(reflect(-normalize(float3(-.4,.7,1)),n),float3(0,0,1))),38.0f);
        float edge=pow(abs(v),16.0f);
        float brightness=.25+.65*p.energy*p.intensity+.15*band(p,x);
        color=tint*(.035+.19*caustic+.42*fresnel+.50*edge)*brightness;
        color+=float3(.78,.94,1)*spec*.75;
        color+=tint*exp(-pow((v+.58)/.12,2.0f))*.11;
        color*=coverage;
    }
    float edgeDistance=abs(abs(uv.y-center)-halfWidth);
    float3 edgeColor=mix(float3(.2,.92,1),float3(.95,.6,1),.5+.5*sin(fi+x*3));
    color+=edgeColor*exp(-edgeDistance*700)*(.32+.34*p.energy*p.intensity);
    color+=edgeColor*exp(-edgeDistance*100)*.045;
    return color;
}
float3 prism(float2 uv,constant Params& p,texture2d<float> glass) {
    float3 c=mix(float3(.00015,.0003,.0009),float3(.0003,.0006,.0015),uv.y);
    // Broad twisted sheets, layered by depth, with caustics and a reflective floor.
    for(int i=0;i<4;i++)c+=ribbonLayer(uv,i,p,glass);
    if(uv.y>.71) {
        float2 reflection=float2(uv.x,1.48-uv.y+.007*sin(uv.x*17+p.phase*.25));
        float falloff=exp(-(uv.y-.71)*10)*smoothstep(.71f,.76f,uv.y);
        for(int i=0;i<4;i++)c+=ribbonLayer(reflection,i,p,glass)*falloff*.65;
    }
    for(int i=0;i<25;i++) {
        float fi=float(i),u=fract(fi/25+p.phase*.008);
        float y=.34+.075*sin(u*10-p.phase*.15)-.06*sin(u*3);
        float size=(.0018+.009*pow(hash21(float2(fi,17)),3.0f))*sin(u*M_PI_F);
        float2 d=(uv-float2(u,y))*float2(p.resolution.x/p.resolution.y,1);
        float r=length(d);
        if(r<size*1.6 && size>.0001) {
            float nr=r/size;
            float inside=1-smoothstep(.92f,1.02f,nr);
            float3 tint=mix(float3(.2,.9,1),float3(.9,.4,1),hash21(float2(fi,22)));
            float rim=exp(-abs(nr-.85)*18);
            float glint=pointGlow(d/size-float2(-.33,-.4),.18);
            c+=tint*(rim*.6+inside*.07)+float3(.9,1,1)*glint*.85;
        }
    }
    for(int i=0;i<3;i++) {
        float fi=float(i),activity=band(p,uv.x);
        float y=.46+sin(uv.x*(8.3+fi*.9)-p.phase*.22+fi*1.5)*(.13+.018*activity);
        y+=(activity-.45)*.032*sin(uv.x*22+fi*2);
        float distance=abs(uv.y-y);
        float3 color=i==0?float3(.13,.65,.95):(i==1?float3(.70,.26,.92):float3(.95,.58,.23));
        c+=color*(exp(-distance*1050)*.42+exp(-distance*190)*.055)*activity;
    }
    float impact=clamp((p.kick*.65+max(0.0f,p.thump)*.45)*p.intensity,0.0f,1.5f);
    for(int i=0;i<4;i++) {
        float fi=float(i),theta=uv.x*(7.8+fi*.55)-p.phase*.22+fi*1.14;
        float y=.47+sin(theta)*(.13+fi*.018+impact*.060);
        y+=sin(uv.x*(13+fi*1.7)+fi)*impact*.018;
        float distance=abs(uv.y-y),level=impact*(.35+.65*band(p,.08+fi*.045));
        float3 tint=mix(float3(.16,.80,1),float3(.88,.45,1),fi/3);
        c+=tint*(exp(-distance*950)*.75+exp(-distance*160)*.055)*level;
    }
    return 1-exp(-c*1.15);
}

// Ray-traced, multi-directional water surface; no ocean image is sampled.
struct SeaRig {float4 waves[8];float4 accents[3];float bound;};
float seaHeight(float2 q,thread const SeaRig& rig,int detail) {
    float height=0;
    // A continuous domain warp breaks up evenly spaced, synthetic-looking crests.
    q+=float2(sin(q.y*.37+.4*sin(q.x*.22)),sin(q.x*.29))*.22;
    for(int i=0;i<detail;i++) {
        float4 w=rig.waves[i];float phase=dot(w.xy,q)+w.w;
        float cosine;float sine=sincos(phase,cosine);
        float harmonic2=2*sine*cosine,harmonic3=3*sine-4*sine*sine*sine;
        height+=w.z*(sine+.28*harmonic2+.055*harmonic3);
    }
    float foreground=exp(-.015*pow(q.y-1,2.0f));
    for(int i=0;i<3;i++) {
        float4 w=rig.accents[i];
        height+=foreground*w.z*sin(dot(w.xy,q)+w.w);
    }
    return height;
}
float3 seaSky(float3 rd,float t) {
    float vertical=clamp(rd.y,0.0f,1.0f);
    float3 color=mix(float3(.30,.39,.46),float3(.035,.105,.20),pow(vertical,.40f));
    float3 sunDir=normalize(float3(-.45,.40,-.8));
    float cosine=max(0.0f,dot(rd,sunDir));
    color+=float3(1,.89,.71)*(pow(cosine,14000.0f)*3.5+pow(cosine,50.0f)*.055);
    if(rd.y>.015) {
        float2 q=rd.xz/(rd.y+.20)*.75+float2(t*.005,0);
        float cloud=fbm(q*1.5)+noise2(q*6.2)*.09;
        float shape=smoothstep(.48f,.76f,cloud)*smoothstep(.015f,.12f,rd.y);
        float silver=pow(max(0.0f,cosine),12.0f);
        color=mix(color,float3(.39,.43,.47)+silver*.13,shape*.60);
    }
    return color;
}
float3 ocean(float2 uv,constant Params& p) {
    float aspect=p.resolution.x/p.resolution.y,t=p.phase;
    SeaRig rig;rig.bound=.03;
    for(int i=0;i<8;i++) {
        float fi=float(i),angle=i<3?(1.15+fi*.64):(fi*1.91+.25);
        float frequency=.44*pow(1.69f,fi)+.027*sin(fi*2.7);
        float amplitude=.23*pow(.58f,fi)*(.65+.75*shapeBand(p,fi/8));
        rig.waves[i]=float4(cos(angle)*frequency,sin(angle)*frequency,amplitude,-t*sqrt(frequency)*1.22+fi*2.1);
        rig.bound+=amplitude*1.335;
    }
    for(int i=0;i<3;i++) {
        float f=float(i),frequency=.88+f*.55,angle=1.35+f*.23;
        float activity=band(p,.13+f*.32);
        float amplitude=.06*shapeBand(p,.13+f*.32)+.06*activity*activity+.035*max(0.0f,p.thump);
        rig.accents[i]=float4(cos(angle)*frequency,sin(angle)*frequency,amplitude,-t*(1.4+f*.3)+f*2.1);
        rig.bound+=amplitude;
    }
    float3 ro=float3(0,1.25,4.5);
    float3 rd=normalize(float3((uv.x-.5)*aspect,(.32-uv.y)*.92,-1.15));
    float3 sky=seaSky(rd,t);
    if(rd.y>=-.001)return sky;
    float nearT=max(0.0f,(ro.y-rig.bound)/(-rd.y));
    float farT=min(600.0f,(ro.y+rig.bound)/(-rd.y));
    float lo=nearT,hi=farT;bool found=false;
    // Search the bounded water slab in order, then refine the first surface crossing.
    // A single distant bracket can otherwise skip a near crest and leave broken edges.
    for(int i=1;i<=40;i++) {
        float distance=mix(nearT,farT,float(i)/40);
        float3 point=ro+rd*distance;
        if(point.y<=seaHeight(point.xz,rig,8)){hi=distance;found=true;break;}
        lo=distance;
    }
    if(!found)return sky;
    for(int i=0;i<8;i++) {
        float distance=(lo+hi)*.5;float3 point=ro+rd*distance;
        if(point.y>seaHeight(point.xz,rig,8))lo=distance;else hi=distance;
    }
    float distance=(lo+hi)*.5;float3 point=ro+rd*distance;
    float e=.018+distance*.0002;
    float h=seaHeight(point.xz,rig,8);
    float hx=seaHeight(point.xz+float2(e,0),rig,8);
    float hz=seaHeight(point.xz+float2(0,e),rig,8);
    float3 normal=normalize(float3(h-hx,e,h-hz));
    // Wind-scale normals are filtered by distance to avoid sparkling aliases.
    float2 slope=float2(0);
    for(int i=0;i<5;i++) {
        float fi=float(i),frequency=12*pow(1.85f,fi),angle=fi*2.39+.35;
        float2 direction=float2(cos(angle),sin(angle));
        float phase=dot(point.xz,direction)*frequency-t*(1.3+fi*.28);
        phase+=1.2*noise2(point.xz*(frequency*.16)+float2(t*.13,-t*.09));
        float filter=exp(-frequency*distance/max(1.0f,p.resolution.y)*2);
        slope+=direction*cos(phase+sin(phase*.23)*.4)*(.023*pow(.74f,fi))*filter;
    }
    normal=normalize(normal+float3(slope.x,0,slope.y));
    float facing=max(0.0f,dot(normal,-rd));
    float fresnel=.0204+.9796*pow(1-facing,5.0f);
    float3 reflected=reflect(rd,normal);
    float3 reflection=mix(seaSky(reflected,t),float3(.25,.34,.41),.08);
    float3 lightDir=normalize(float3(-.45,.40,-.8));
    float diffuse=max(0.0f,dot(normal,lightDir));
    float transmission=pow(max(0.0f,1-normal.y),.8f)*smoothstep(-.05f,.50f,h);
    float3 water=float3(.002,.024,.036)+float3(.004,.043,.052)*diffuse;
    water+=float3(.006,.080,.066)*transmission;
    float3 halfway=normalize(lightDir-rd);
    float spec=pow(max(0.0f,dot(normal,halfway)),220.0f)*.32;
    float broadSpec=pow(max(0.0f,dot(normal,halfway)),32.0f)*.025;
    float3 c=mix(water,reflection,fresnel)+float3(1,.90,.74)*(spec+broadSpec);
    float crest=smoothstep(.19f,.49f,h)*smoothstep(.045f,.19f,1-normal.y);
    float foamNoise=fbm(point.xz*13+float2(t*.32,-t*.20));
    float foam=smoothstep(.26f,.70f,crest*(.4+foamNoise));
    foam*=.45+.55*noise2(point.xz*53+float2(t*.44,-t*.29));
    c=mix(c,float3(.60,.70,.72),foam*.43);
    float fog=1-exp(-distance*.010);
    return mix(c,seaSky(normalize(float3(rd.x,.005,rd.z)),t),fog*.82);
}

float3 over(float3 background,float4 layer) { return mix(background,layer.rgb,layer.a); }
float3 pc(float2 uv,constant Params& p,texture2d<float> art,texture2d<float> glyphs,texture2d<float> head,texture2d<float> body,sampler s) {
    float3 c=art.sample(s,uv).rgb;
    c=over(c,body.sample(s,uv));
    // Rigid head rotation around the neck: the room, computer and torso stay fixed.
    float swayTime=p.seconds*p.motion;
    float angle=(.027*sin(swayTime*1.03)+.007*sin(swayTime*.47+.6))*clamp(p.flowEnergy*p.intensity,0.0f,1.25f);
    float2 pivot=float2(.285,.535),q=(uv-pivot)*float2(1.7777778,1);
    float co=cos(angle),si=sin(angle);
    q=float2(co*q.x+si*q.y,-si*q.x+co*q.y);
    float2 headUV=q/float2(1.7777778,1)+pivot-float2(.0012*sin(swayTime*1.03),.0008*cos(swayTime*1.03))*p.flowEnergy;
    c=over(c,head.sample(s,headUV));
    float vguess=clamp((uv.y-.23)/.32,0.0f,1.0f);
    float left=mix(.515f,.502f,vguess),right=mix(.712f,.700f,vguess),x=(uv.x-left)/(right-left);
    float top=mix(.252f,.217f,x),bottom=mix(.548f,.553f,x),y=(uv.y-top)/(bottom-top);
    if(x>.035 && x<.965 && y>.045 && y<.965) {
        float edge=smoothstep(.035f,.085f,x)*(1-smoothstep(.915f,.965f,x))*smoothstep(.045f,.10f,y)*(1-smoothstep(.91f,.965f,y));
        float cx=(x-.05)/.9,cy=(y-.065)/.64;
        if(cx>=0 && cx<1 && cy>=0 && cy<1) {
            float column=floor(cx*24),b=band(p,column/23);
            int index=min(63,int(column/23*63));
            float scroll=p.bandTravel[index]*2.5;
            float row=floor(cy*14-scroll);
            float2 within=float2(fract(cx*24),fract(cy*14-scroll));
            int glyph=1+int(hash21(float2(column,row))*94);
            float2 atlas=float2((float(glyph%16)+within.x)/16,(float(glyph/16)+within.y)/6);
            float ink=glyphs.sample(s,atlas).a;
            float tail=fract(p.bandTravel[index]*.18+hash21(float2(column,11))-cy+1);
            float brightness=exp(-tail*4)*(.4+.95*b+.4*p.beat);
            float3 color=mix(float3(.03,.78,.29),float3(.7,1,.86),exp(-tail*70));
            c+=color*ink*brightness*edge*(.35+1.6*p.energy*p.intensity);
        }
        if(y>.76 && y<.91) {
            float bx=fract(x*32),b=band(p,x);
            float bar=(1-smoothstep(.31f,.43f,abs(bx-.5)))*smoothstep(.9-.105*b,.904-.105*b,y);
            c+=float3(.05,.8,.28)*bar*edge*.6;
        }
        float trace=.76+wave(p,(x-.08)/.84)*.023;
        c+=float3(.1,1,.57)*exp(-abs(y-trace)*200)*edge*(.15+.45*p.energy);
    }
    // Speaker cones expand independently with low-frequency activity.
    for(int i=0;i<2;i++) {
        float2 center=i==0?float2(.43,.566):float2(.787,.62);
        float2 d=(uv-center)/float2(.022,.052);
        float r=length(d),radius=.72+.10*p.bass*p.intensity+.08*p.beat;
        float cone=1-smoothstep(radius,radius+.05,r);
        float3 coneColor=float3(.015,.025,.025)+float3(.10,.19,.16)*pow(max(0.0f,1-r),2.0f);
        c=mix(c,coneColor,cone*.75);
        c+=float3(.05,.65,.24)*exp(-abs(r-radius)*38)*(.10+.50*p.bass*p.intensity);
    }
    float crtGlow=exp(-dot((uv-float2(.61,.45))*float2(4,5),(uv-float2(.61,.45))*float2(4,5)));
    c+=float3(.006,.075,.02)*crtGlow*p.energy*p.intensity;
    float led=pointGlow((uv-float2(.834,.314))*float2(1,1.7778),.008);
    c+=float3(.2,1,.3)*led*(p.beat+p.treble)*p.intensity;
    return c;
}

constant float2 lanterns[7]={float2(.17,.35),float2(.265,.66),float2(.346,.215),float2(.517,.494),float2(.689,.204),float2(.798,.57),float2(.893,.359)};
constant float lanternRadii[7]={.085,.10,.072,.14,.071,.097,.071};
float lanternActivity(int i,constant Params& p) {
    // Each fixed lantern listens to a frequency range, preserving L/R energy.
    int group[7]={0,2,4,3,5,1,6};
    int g=group[i];float x=lanterns[i].x;
    float l=0,r=0;
    for(int b=0;b<7;b++){l+=p.left[b]*p.left[b];r+=p.right[b]*p.right[b];}
    float stereo=mix(p.left[g]*.75+sqrt(l/3)*.30,p.right[g]*.75+sqrt(r/3)*.30,x);
    return clamp(stereo*p.intensity,0.0f,1.6f);
}
int lanternOwner(float2 uv) {
    int owner=0;float best=1e5;
    for(int i=0;i<7;i++) {
        float2 d=(uv-lanterns[i])*float2(1,.5625);
        float distance=length(d)/lanternRadii[i];
        if(uv.y<lanterns[i].y-.06 && abs(uv.x-lanterns[i].x)<.006)distance=-1;
        if(distance<best){best=distance;owner=i;}
    }
    return owner;
}
float3 parol(float2 uv,constant Params& p,texture2d<float> art,sampler s) {
    float3 c=mix(float3(.004,.022,.028),float3(.006,.035,.038),.5+.5*sin(uv.x*3+uv.y*2));
    for(int i=0;i<7;i++) {
        float fi=float(i),activity=lanternActivity(i,p),power=activity*activity;
        float angle=.0028*sin(p.seconds*p.motion*.34+fi*1.83)*clamp(p.flowEnergy,0.0f,1.2f);
        float2 pivot=float2(lanterns[i].x,0),d=(uv-pivot)*float2(1.7777778,1);
        float co=cos(angle),si=sin(angle);
        float2 source=float2(co*d.x+si*d.y,-si*d.x+co*d.y)/float2(1.7777778,1)+pivot;
        float2 glowDelta=(source-lanterns[i])*float2(1,.5625);
        float radius=lanternRadii[i],r=length(glowDelta);
        float3 tint=mix(float3(1,.40,.11),float3(1,.84,.43),float(i%3)*.45);
        c+=tint*exp(-r*r/(radius*radius*1.7))*power*.10;
        if(lanternOwner(source)!=i)continue;
        float4 layer=art.sample(s,source);
        // A small alpha threshold removes fringe from the extracted layer.
        float alpha=smoothstep(.16f,.85f,layer.a);
        float3 lit=layer.rgb*(.35+power*1.7);
        lit+=tint*exp(-r*r/(radius*radius*.31))*power*.45;
        c=mix(c,lit,alpha);
    }
    return clamp(c/(1+c*.35),0.0f,.85f)*.91;
}

// Smooth union of independently moving fluid volumes. No image or tendril mesh.
float smin(float a,float b,float k) {
    float h=max(k-abs(a-b),0.0f)/k;
    return min(a,b)-h*h*k*.25;
}
float ellipsoid(float3 q,float3 radii) {
    float k0=length(q/radii),k1=length(q/(radii*radii));
    return k0*(k0-1)/max(.001f,k1);
}
struct FluidRig { float4 spikes[7];float4 drops[6];float t;float energy;float curves[7];float archA;float archB;float stretch[6];float kick; };
float roundCone(float3 q,float r1,float r2,float height) {
    float b=clamp((r1-r2)/height,-.99f,.99f),a=sqrt(1-b*b);
    float2 v=float2(length(q.xz),q.y);float k=dot(v,float2(-b,a));
    if(k<0)return length(v)-r1;
    if(k>a*height)return length(v-float2(0,height))-r2;
    return dot(v,float2(a,b))-r1;
}
float fluidDistance(float3 q,thread const FluidRig& rig) {
    float radius=length(q.xz/float2(1.55,.93));
    float ripple=0;
    if(abs(q.y+.64)<.15)ripple=((.014+.006*rig.kick)*sin(length(q.xz)*23-rig.t*1.4)+.008*sin(q.x*11+q.z*7+rig.t*.48))*exp(-length(q.xz)*.35)*(.3+.7*rig.energy);
    float d=max((radius-1)*.45,abs(q.y+.64-ripple)-.045)-.015;
    for(int i=0;i<7;i++) {
        float4 spike=rig.spikes[i];
        float3 v=q-float3(spike.x,-.60,spike.y);
        float along=clamp(v.y/spike.z,0.0f,1.0f);
        v.x-=rig.curves[i]*(along*(1-along)*3+along*.4);
        d=smin(d,roundCone(v,spike.w,.015,spike.z),.14);
    }
    // Two flattened curling arches give the reference's broad liquid-ribbon silhouette.
    float3 a=q-float3(-.76,-.15,.20);
    a.x+=rig.archA*a.y;
    float loop=(length(float2(a.x/(.64+rig.archA*.30),a.y/(.46+rig.archB*.30)))-1)*.46;
    a.z-=a.x*a.y*.07;
    float ribbon=(length(float2(loop/.095,a.z/.055))-1)*.055;
    d=smin(d,max(ribbon,-a.y-.17),.13);
    float3 stem=q-float3(-1.28,-.62,.20);
    d=smin(d,roundCone(stem,.13,.08,.32),.14);
    float3 stem2=q-float3(-.14,-.62,.20);
    stem2.x+=stem2.y*.24;
    d=smin(d,roundCone(stem2,.12,.07,.31),.14);
    float3 b=q-float3(.64,.035,-.36);
    b.y-=rig.archB*b.x;
    float loop2=(length(float2(b.x/(.76+rig.archB*.40),b.y/(.32+rig.archA*.20)))-1)*.32;
    b.z+=b.x*b.y*.08;
    float ribbon2=(length(float2(loop2/.080,b.z/.047))-1)*.047;
    d=smin(d,ribbon2,.10);
    for(int i=0;i<6;i++) {
        float4 drop=rig.drops[i];
        float elongation=rig.stretch[i];
        float lateral=drop.w/sqrt(elongation);
        d=smin(d,ellipsoid(q-drop.xyz,float3(lateral,drop.w*elongation,lateral)),.055);
    }
    return d;
}
float3 studio(float3 direction) {
    // Broad area sources and continuous fill produce rounded polished-metal reflections.
    float hemi=.5+.5*direction.y;
    float3 c=mix(float3(.018,.024,.035),float3(.16,.20,.25),hemi*hemi);
    float key=exp(-pow((direction.x+.42)/.26,4.0f))*smoothstep(-.55f,.38f,direction.y);
    float strip=exp(-pow((direction.x+.40)/.052,2.0f))*smoothstep(-.20f,.55f,direction.y);
    float copper=exp(-pow((direction.x-.55)/.16,2.0f))*smoothstep(-.60f,.25f,direction.y);
    float blue=exp(-pow((direction.z+.03)/.23,2.0f))*(.35+.65*hemi);
    float overhead=exp(-pow((direction.y-.91)/.16,2.0f));
    c+=float3(.80,.89,1)*(key*.85+strip*1.15);
    c+=float3(1,.58,.30)*copper*.80+float3(.06,.22,.64)*blue*.65;
    c+=float3(.80,.89,1)*overhead*.75;
    return c;
}
float3 magnetic(float2 uv,constant Params& p) {
    float t=p.liquidPhase,aspect=p.resolution.x/p.resolution.y;
    FluidRig rig;rig.t=t;rig.energy=p.flowEnergy;rig.archA=.09*sin(t*.34);rig.archB=.065*sin(t*.36);rig.kick=p.kick;
    for(int i=0;i<7;i++) {
        float fi=float(i),x=-1.12+fi*.37;
        float b=shapeBand(p,(fi+.5)/7);
        float central=exp(-pow((x-.30)/.46,2.0f));
        float height=(.25+1.15*central)*(.48+.48*p.flowEnergy)+.40*b+.035*p.flowEnergy*sin(t*.45+fi);
        float z=.03+.32*sin(fi*2.2);
        rig.spikes[i]=float4(x+.030*sin(t*.32+fi),z,height,.10+.05*b+.025*central);
        rig.curves[i]=.22*sin(t*.28+fi);
    }
    for(int i=0;i<6;i++) {
        float fi=float(i),cycle=fract(t*(.12+fi*.008)+fi*.17);
        float arc=sin(cycle*M_PI_F),b=shapeBand(p,(fi+.5)/6);
        float x=sin(fi*4.2)*1.16+.17*arc*cos(fi*2);
        float z=cos(fi*2.3)*.44;
        float y=-.59+(1.05+.45*b)*arc;
        float radius=.012+(.035+.025*b)*pow(max(0.0f,arc),1.15f);
        rig.drops[i]=float4(x,y,z,radius);
        rig.stretch[i]=1.05+.95*abs(cos(cycle*M_PI_F));
    }
    float3 ro=float3(0,1.35,4.4),target=float3(0,.12,0),forward=normalize(target-ro);
    float3 right=normalize(cross(forward,float3(0,1,0))),up=cross(right,forward);
    float3 rd=normalize(forward+right*(uv.x-.5)*aspect*.56+up*(.5-uv.y)*.56);
    float3 c=float3(.0004,.0008,.0018);
    float3 inv=1/(rd+1e-7);
    float3 t0=(float3(-1.8,-.85,-1.2)-ro)*inv,t1=(float3(1.8,1.8,1.2)-ro)*inv;
    float3 nearV=min(t0,t1),farV=max(t0,t1);
    float nearT=max(nearV.x,max(nearV.y,nearV.z)),farT=min(farV.x,min(farV.y,farV.z));
    float distance=max(0.0f,nearT);bool hit=false;
    if(farT>distance) {
        for(int i=0;i<96;i++) {
            float d=fluidDistance(ro+rd*distance,rig);
            if(d<.0011){hit=true;break;}
            distance+=max(.0006f,d*.65);if(distance>farT)break;
        }
    }
    if(hit) {
        float3 q=ro+rd*distance;float e=.0025;
        float3 a=float3(1,-1,-1),b=float3(-1,-1,1),cc=float3(-1,1,-1),dd=float3(1,1,1);
        float3 n=normalize(a*fluidDistance(q+a*e,rig)+b*fluidDistance(q+b*e,rig)+cc*fluidDistance(q+cc*e,rig)+dd*fluidDistance(q+dd*e,rig));
        float3 reflection=studio(reflect(rd,n));
        float fresnel=pow(1-max(0.0f,dot(n,-rd)),5.0f);
        float nearAO=max(0.0f,(.06-fluidDistance(q+n*.06,rig))/.06);
        float farAO=max(0.0f,(.18-fluidDistance(q+n*.18,rig))/.18);
        float ao=clamp(1-nearAO*.52-farAO*.28,.28f,1.0f);
        c=reflection*(.82+.18*fresnel)*ao+float3(.012,.017,.023)*max(0.0f,n.y);
        c+=float3(.025,.14,.34)*pow(1-max(0.0f,dot(n,-rd)),4.0f)*.35;
    } else if(rd.y<-.01) {
        float d=(-.77-ro.y)/rd.y;float3 q=ro+rd*d;
        float radial=length(q.xz/float2(1.62,1.01));
        float plinth=1-smoothstep(.99f,1.015f,radial);
        c=mix(c,float3(.002,.0035,.006),plinth);
        c+=float3(.02,.19,1)*exp(-abs(radial-1)*200)*.8;
        c+=float3(.012,.04,.09)*exp(-length(q.xz)*.9);
    }
    // Six vertical instrument-range threads; no isolated-stem claim is implied.
    for(int i=0;i<6;i++) {
        float fi=float(i),bin=.34+fi*.088;
        float activity=band(p,bin)*.70+band(p,bin+.035)*.30;
        float height=.23+.24*shapeBand(p,bin);
        float fromBase=.82-uv.y;
        if(fromBase>0 && fromBase<height) {
            float u=fromBase/height;
            float x=.22+fi*.108+(.007+.017*activity)*sin(u*12-t*.7+fi*2);
            x+=.006*sin(u*29+t*.4+fi);
            x+=(band(p,.30+u*.48)-.5)*.018*sin(u*M_PI_F);
            float distance=abs(uv.x-x)*aspect;
            float light=activity*.78*sin(u*M_PI_F);
            c+=float3(.06,.32,1)*(exp(-distance*1250)*1.2+exp(-distance*185)*.16)*light;
            c+=float3(.65,.86,1)*exp(-distance*2100)*light*.35;
        }
    }
    return 1-exp(-c*1.15);
}

fragment float4 visualize(VertexOut in [[stage_in]],constant Params& p [[buffer(0)]],texture2d<float> art [[texture(0)]],texture2d<float> glyphs [[texture(1)]],texture2d<float> head [[texture(2)]],texture2d<float> body [[texture(3)]],texture2d<float> plasma [[texture(4)]],texture2d<float> glass [[texture(5)]]) {
    constexpr sampler samp(coord::normalized,address::clamp_to_edge,filter::linear);
    float2 uv=in.uv,imageUV=uv;float3 c;int mode=int(p.style+.1);
    float aspect=p.resolution.x/p.resolution.y;
    if(aspect>1.7777778)imageUV.y=.5+(uv.y-.5)*1.7777778/aspect;else imageUV.x=.5+(uv.x-.5)*aspect/1.7777778;
    switch(mode) {
        case 0:c=signal(uv,p);break;
        case 1:c=ocean(uv,p);break;
        case 2:c=retro(uv,p);break;
        case 3:c=pc(imageUV,p,art,glyphs,head,body,samp);break;
        case 4:c=solar(uv,p,plasma);break;
        case 5:c=araw(uv,p);break;
        case 6:c=prism(uv,p,glass);break;
        case 7:c=parol(imageUV,p,art,samp);break;
        case 8:c=magnetic(uv,p);break;
        default:c=float3(0);break;
    }
    if(mode==1 || mode==2 || mode==4 || mode==5 || mode==6 || mode==8)c=pow(max(c,float3(0)),float3(1.0/2.2));
    c*=1-.12*dot(uv-.5,uv-.5);
    return float4(clamp(c,0.0f,1.0f),1);
}
