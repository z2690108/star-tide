shader_type canvas_item;
render_mode unshaded;
uniform int source;
uniform int target;
uniform float crossfade;
uniform float phase;
uniform float detail;
varying vec2 local;
varying vec4 data;
varying vec2 normal0;
varying vec2 spin;
varying vec3 surface;
varying vec2 spot;

void vertex(){
	local=VERTEX;
	data=INSTANCE_CUSTOM;
	float angle=data.y;
	float step_angle=TAU/max(3.0,data.x);
	normal0=vec2(cos(angle),sin(angle));
	spin=vec2(cos(step_angle),sin(step_angle));
	surface=vec3(COLOR.r,COLOR.g,COLOR.b);
	spot=vec2(cos(TAU*COLOR.a),sin(TAU*COLOR.a));
}

float fleck(vec2 p) {
	vec3 q=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
	q+=dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}

vec3 stone(int id,vec2 p,float d,vec2 normal,float light,float spark,float near_hit,float center,float grain){
	float depth=smoothstep(0.0,13.0,d);
	float face=clamp(0.49-0.31*p.y-0.16*p.x,0.0,1.0);
	float v=surface.r*6.28;
	float wear=data.z;
	float impact=data.w;
	float recv=near_hit*impact;
	float edge=1.78;
	float spec=light*0.56+spark*0.44;
	float bevel=1.0-smoothstep(edge-0.35,edge+0.35,d);
	vec3 front;
	vec3 polish;
	if(id==1){
		// 烟晶的内切面和细小云母点仅在数字外侧可见。
		float facet=abs(dot(p,vec2(0.72,-0.69))+0.27*sin(v));
		float glint=smoothstep(0.987,1.0,grain)*0.33;
		vec3 haze=mix(vec3(.106,.088,.154),vec3(.32,.298,.43),face);
		front=haze+center*(0.036*step(facet,0.48)+detail*(grain*0.034+glint));
		front+=vec3(.56,.54,.75)*recv;
		polish=mix(vec3(.205,.186,.27),vec3(.75,.77,.89),spec);
		polish+=.085*step(.8,grain)*light;
	}else if(id==2){
		// 稀疏熔隙在石壳内部沿着折线分支，只在局部受热。
		vec2 dir=vec2(cos(v),sin(v));
		vec2 q=vec2(dot(p,dir),dot(p,vec2(-dir.y,dir.x)));
		float split=q.x+0.21*sin(v*7.0)+.12*abs(sin(8.0*q.y+v))+.04*sin(20.0*q.y);
		float crack=min(abs(split),abs(split+.56*(q.y-.6))+.08*step(q.y,.6));
		float seam=(1.0-smoothstep(.002,.046,crack))*center;
		float heat=seam*(.11+.85*wear+recv)*smoothstep(.2,.7,q.y);
		vec3 copper=vec3(.99,.39,.092);
		front=mix(vec3(.075,.064,.07),vec3(.235,.15,.138),face);
		front+=vec3(.046,.024,.011)*step(.62+.12*sin(v),dot(p,vec2(-.7,-.7)));
		front+=copper*(heat+recv*.74+grain*detail*.023);
		polish=mix(vec3(.235,.126,.096),vec3(.99,.545,.24),spec*spec);
	}else if(id==4){
		// 石墨保留暗面，金色只在迎光的窄切面上显现。
		float satin=0.015*detail*(grain-.5);
		front=mix(vec3(.093,.10,.116),vec3(.247,.249,.256),face)+satin;
		front+=vec3(.44,.36,.24)*recv;
		polish=mix(vec3(.206,.204,.197),vec3(.81,.718,.553),spec*.93);
		bevel*=.52+.48*(1.0-smoothstep(.55,1.4,d));
	}else{
		front=mix(vec3(.03,.11,.14),vec3(.12,.36,.38),face);
		polish=mix(vec3(.11,.23,.26),vec3(.57,.87,.85),spec);
	}
	if(data.x<.5){
		bevel*=1.0-smoothstep(.05,2.2,d);
		front+=.054*light*center*(1.0-depth);
	}
	front*=.91+.09*center;
	polish*=.85+.15*smoothstep(0.0,.8,d);
	return mix(front,polish,bevel);
}

void fragment(){
	vec2 p=local;
	float n=data.x;
	float r=n<1.0 ? 27.0 : 31.0;
	float d=r-length(p);
	vec2 normal=p/max(length(p),0.0001);
	if(n>0.5){
		// 以每条边所在半平面求最小距离，等距内切与旋转和边数无关。
		float apo=r*cos(PI/n);
		vec2 dir=normal0;
		d=100.0;
		for(int i=0;i<5;i++){
			if(float(i)>=n)break;
			float a=apo-dot(p,dir);
			if(a<d){d=a;normal=dir;}
			dir=vec2(dir.x*spin.x-dir.y*spin.y,dir.x*spin.y+dir.y*spin.x);
		}
	}
	float aa=max(.14,fwidth(d)*.6);
	float mask=smoothstep(-aa,aa,d);
	if(mask<=0.0)discard;
	vec2 pos=p/r;
	float center=smoothstep(.33,.73,length(pos));
	vec2 lamp=vec2(-.516,-.857);
	float light=max(0.0,dot(normal,lamp));
	float spark=pow(light,9.0);
	if(n<0.5){
		// 连续曲率让圆砖从高光过渡到球面，不另绘圆弧。
		light*=.68+.32*smoothstep(0.0,1.0,pos.x+1.0);
	}
	float hit=1.0-smoothstep(.05,.93,distance(pos,spot*.81));
	float grain=fleck(floor(p*1.35)+surface.r*57.0);
	vec3 rgb=stone(source,pos,d,normal,light,spark,hit,center,grain);
	if(crossfade>0.0&&target!=source){
		vec3 other=stone(target,pos,d,normal,light,spark,hit,center,grain);
		rgb=mix(rgb,other,crossfade);
		if(source==2 && target==3){
			float gray=dot(rgb,vec3(.27,.63,.10));
			rgb=mix(rgb,vec3(gray),sin(PI*crossfade));
		}
	}
	rgb+=surface.g*center*.055;
	COLOR=vec4(rgb,mask);
}
