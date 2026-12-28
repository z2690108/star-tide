shader_type canvas_item;
render_mode unshaded, blend_add;
uniform float phase;
uniform float detail = 1.0;
uniform float height_px;
uniform vec2 span=vec2(0.,480.);
uniform vec3 audio;
uniform float charge;
uniform float bloom;
uniform float sweep;
uniform int source;
uniform int index;
uniform float weight;
float share(int id){
	return (source==id ? 1.0-weight : 0.0)+(index==id ? weight : 0.0);
}
uniform vec4 water : source_color;
uniform vec4 foam : source_color;
uniform vec2 impact;
varying float blur;
void vertex(){
	// 每条经线沿同一片折叠曲面移动。深度改变透视、点径和焦外衰减。
	vec4 seed = INSTANCE_CUSTOM;
	bool thread = seed.z>0.58 && seed.z<0.74;
	float step_size = seed.w;
	float u = seed.x;
	float v = seed.y;
	float layer = seed.z;
	float t = phase * (0.58 + layer * 0.13);
	float x = fract(u + t*(0.018+0.007*layer) + 0.019*sin(v*5.0+t));
	// 整段丝带共用回绕后的中心，避免四边形跨越两个屏幕边沿。
	if(thread) x += VERTEX.x*step_size;
	float a = 6.2831853*x;
	float w = 6.2831853*v;
	float h = min(height_px,1050.0);
	float twist = a*1.17 + 0.72*sin(a*1.5-t*0.53)+0.41*t;
	float z = cos(w + twist);
	float spread = (0.52+0.4*sin(a*1.42-t*0.51+1.8)) * (1.0+charge*0.57+audio.x*0.17);
	float bend = sin(a*1.14+t*0.42+0.6)*0.059+cos(2.0*a-t*0.28)*0.026;
	float veil = sin(w+twist)*spread + 0.23*cos(2.0*w-a+t*0.37);
	float y = 0.345 + bend + 0.112*veil + 0.015*sin(a*3.0+w+t);
	// 连续切换褶皱、烟流、极光幕和静水的空间形状。
	float aurora=share(3);
	float ember=share(2);
	float calm=share(4);
	float ripple=.009*sin(w*2.0+t+a*0.6);
	y = mix(y,0.35+0.04*sin(a+w+t*0.3)+0.03*cos(a*0.5-t),calm*0.83);
	y += ripple*(share(1)+2.0*ember+3.0*aurora+0.68*calm);
	y += aurora*(0.087*sin(w*2.0+t)+0.025*cos(a*3.0+w));
	y -= ember*0.053*sin(a*2.0+w+t*0.8);
	float exposure = 0.68;
	float size = 1.0;
	float jitter = thread ? 0.0 : seed.w-0.5;
	if (layer < 0.25){
		y = 0.35 + 0.11*sin(a*0.8-0.9+t*0.22) + 0.10*cos(w+a*0.4)+0.025*jitter;
		exposure=0.18; size=0.76;
	} else if (layer > 0.75){
		y += 0.17*jitter+0.04*sin(a+w*3.0);
		exposure=0.42; size=1.7;
	} else {
		y += jitter*0.006;
	}
	// 在曲面投影后再注入接触波，近层的视差更明显。
	float lens = 1.0/(1.0-0.064*z);
	vec2 pos = vec2(240.0,h*0.35)+vec2((x-0.5)*568.0,(y-0.35)*h)*lens;

	pos.x = span.x + pos.x * span.y / 480.0;
	pos.y += 18.0*bloom*sin(3.0*a+w+t);

	float d = distance(pos,impact);
	float front = exp(-abs(d-560.0*sweep)*0.028)*(1.0-sweep);
	pos.y += (front*12.0+charge*5.0)*sin(a*2.0+w-t);
	pos += normalize(pos-vec2(240.0,h*0.35)+vec2(0.001))*bloom*(24.0+32.0*z);
	float focus = 0.5+0.5*z;
	float spark = pow(max(0.0,cos(w*3.0+a*2.0-t*1.6)),12.0);
	float fade = smoothstep(94.0,174.0,pos.y)*(1.0-smoothstep(0.43,0.67,pos.y/h));
	blur = 0.4+focus*0.54;
	float radius=(1.18+focus*0.98+spark*0.85+audio.z*0.38)*size*lens*(1.0+0.38*(1.0-detail));
	VERTEX = pos + (thread ? vec2(0.0,VERTEX.y*1.2) : VERTEX*radius);
	if(thread) blur=-1.0;
	vec3 tint = mix(water.rgb,foam.rgb,focus*0.55+spark*0.42);
	float pulse = 0.74+0.2*sin(2.0*a-t*2.3+w)+0.2*audio.y;
	float light = exposure*fade*(0.33+0.64*focus)*pulse*(1.0+charge*0.4+front+spark*audio.z+bloom*0.45);
	COLOR=vec4(tint,(1.0-exp(-1.5*light))*(thread ? 0.52 : 1.02));
}
void fragment(){
	vec2 p = UV*2.0-1.0;
	float l = max(0.0,1.0-dot(p,p));
	COLOR.a *= blur<0.0 ? 1.0-p.y*p.y : l*mix(l,1.0,blur);
}
