shader_type canvas_item;
render_mode unshaded;
uniform int source;
uniform int target;
uniform float crossfade;
uniform float phase;
uniform float detail;
uniform vec4 foam : source_color;
uniform vec4 prize : source_color;
uniform bool still;
varying float breath;
varying vec2 local;
varying vec4 data;
varying vec2 normal0;
varying vec2 spin;
varying vec3 surface;
varying vec2 spot;

void vertex(){
	// 只扩大道具的着色区域，实体半径不变。呼吸强度按实例在顶点阶段计算。
	if(COLOR.b>.1) VERTEX*=1.25;
	local=VERTEX;
	breath=still ? .38 : .5+.5*sin(phase*(3.0+.68*COLOR.r)+TAU*COLOR.r);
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
		float heat=seam*(.11+.43*wear+recv*.6)*smoothstep(.2,.7,q.y);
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
		if(id==0){
			// 水面下的两个折射层横向错动，焦散收束在玻璃边缘。
			float wave=p.y+.16*sin(3.7*p.x+v+phase*.62)+.06*sin(7.*p.x-phase);
			float ray=1.-smoothstep(.01,.14,abs(wave+.5));
			float pool=1.-smoothstep(.04,.42,abs(wave-.62));
			front=mix(vec3(.025,.078,.15),vec3(.064,.247,.325),face);
			front+=vec3(.04,.34,.34)*center*(.26*pool+.48*ray*detail+.16*(1.-depth));
			front+=vec3(.32,.8,.83)*recv;
			polish=mix(vec3(.067,.2,.26),vec3(.38,.88,.89),spec);
		}else{
			// 缎面干涉带纵向偏折，接触处的位移随受击时间衰减。
			float curtain=p.x+.13*p.y+.26*sin(phase*.49+v)+.25*recv;
			float silk=1.-smoothstep(.01,.57,abs(curtain+.53));
			float iris=1.-smoothstep(.0,.39,abs(curtain-.63));
			front=mix(vec3(.034,.108,.101),vec3(.095,.285,.226),face);
			front+=center*(vec3(.105,.17,.146)*silk+vec3(.055,.075,.116)*iris*detail);
			front+=vec3(.33,.72,.55)*recv;
			polish=mix(vec3(.104,.253,.21),vec3(.58,.85,.754),.8*light+.2*spark);
		}
	}
	if(data.x<.5){
		bevel*=1.0-smoothstep(.05,2.2,d);
		front+=.054*light*center*(1.0-depth);
	}
	front*=.91+.09*center;
	polish*=.85+.15*smoothstep(0.0,.8,d);
	return mix(front,polish,bevel);
}

// 在切面内侧生长的折线。起点只依赖原始材质，升行或换章不跳变。
float fissure(vec2 p,vec2 axis,float d,float length_px,float aa){
	float side=dot(p,vec2(-axis.y,axis.x));
	float zig=abs(mod(.94*d+.2,5.6)-2.8)-1.4+.37*d;
	float line=1.-smoothstep(.31,.76+aa,abs(side-zig));
	return line*step(0.,dot(p,axis))*(1.-smoothstep(length_px-.8,length_px+.2,d));
}

void fragment(){
	vec2 p=local;
	float n=data.x;
	bool item=surface.b>.1;
	float r=item ? 26.0 : (n<1.0 ? 27.0 : 31.0);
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
	if(mask<=0.0 && (!item || d< -13.0))discard;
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
	if(!item && (data.z>0. || data.w>0.)){
		float wear=clamp(data.z,0.,1.);
		float a=surface.r*TAU;
		// 三角形尖角较深，将材质方向对齐最近的角，留足空间让细裂延伸。
		if(n==3.){
			float corner=data.y+PI/3.;
			a=corner+round((a-corner)/(TAU/3.))*(TAU/3.);
		}
		vec2 axis=vec2(cos(a),sin(a));
		float depth=mix(5.2,11.4,sqrt(wear));
		float marks=fissure(p,axis,d,depth,aa);
		if(wear>.24){
			vec2 branch=n==3. ? vec2(cos(a+TAU/3.),sin(a+TAU/3.)) : vec2(-axis.y,axis.x);
			marks=max(marks,smoothstep(.24,.43,wear)*fissure(p,branch,d,depth*.82,aa));
		}
		if(wear>.60) marks=max(marks,smoothstep(.60,.78,wear)*fissure(p,n==3. ? vec2(cos(a-TAU/3.),sin(a-TAU/3.)) : -axis,d,depth*.87,aa));
		float pulse=data.w*fissure(p,spot,d,7.5,aa);
		// 留出中心读数区；小三角形的短边只容纳短裂光。
		float safe=max(1.-smoothstep(2.2,3.45,d),smoothstep(.54,.73,length(pos)));
		if(n==3. || surface.b>.05){
			// 字形安全内距为 3.5。三角形仅在尖角延伸，宽数字在上下方保留裂纹。
			float free_area=n==3. ? smoothstep(.73,.90,length(pos)) : smoothstep(9.,13.,abs(p.y));
			safe=max(1.-smoothstep(2.45,3.5,d),free_area);
		}
		float strength=max(marks*(.56+.29*wear),pulse*.96);
		rgb=mix(rgb,mix(foam.rgb,vec3(1.),.28),strength*safe*smoothstep(.25,1.3,d));
	}
	if(item){
		bool dashed=surface.b<.5;
		vec3 tint=surface.b>(dashed ? .3 : .7) ? prize.rgb : foam.rgb;
		// 能量从同质切面逸出。亮度与扩散距离同时变化，图标和耐久保持稳定。
		float quietness=mix(source==4 ? .70 : 1.,target==4 ? .70 : 1.,crossfade);
		float intensity=(.16+.22*breath+.14*data.w)*quietness;
		// 与八段虚线同相，外光在缺口处收窄，避免远看变成实线。
		if(dashed && d<9.){
			float start=still ? 0. : phase*.72;
			float arc=mod(atan(p.y,p.x)-start,PI*.25);
			float gap=smoothstep(.13,.38,abs(arc-.26));
			intensity*=1.-gap*(.90-.69*smoothstep(0.,5.,-d));
		}
		float outside=max(0.,-d);
		float aura=intensity*exp(-outside/(2.4+1.8*breath))*(1.-smoothstep(8.,13.,outside));
		vec3 inside=rgb*.86+tint*intensity*.44*exp(-max(0.,d)*.28);
		rgb=mix(tint,inside,mask);
		mask=mix(aura,1.,mask);
	}
	COLOR=vec4(rgb,mask);
}
