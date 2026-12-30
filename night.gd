extends Node3D
# night city: sky lighting, rooms behind windows, wet road, rain, lamps, contact shadows

var main: Node3D
var rain: MultiMeshInstance3D
var lamps := []
var lights := []
var is_night := true
const HASH := "float h(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float vn(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.0-2.0*f);return mix(mix(h(i),h(i+vec2(1,0)),f.x),mix(h(i+vec2(0,1)),h(i+vec2(1,1)),f.x),f.y);}
varying vec3 wp; varying vec3 wn;
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;wn=normalize(mat3(MODEL_MATRIX)*NORMAL);}
"

func _mat(code: String) -> ShaderMaterial:
	var s := Shader.new()
	s.code = "shader_type spatial;\n" + code
	var m := ShaderMaterial.new()
	m.shader = s
	return m

func setup(m: Node3D, traffic: Node3D) -> void:
	main = m
	var rooms := _mat(HASH + """void fragment(){
	ALBEDO=vec3(0.02,0.025,0.035);ROUGHNESS=0.04;METALLIC=0.4;
	if(abs(wn.y)<0.5){
		vec3 t=vec3(-wn.z,0.0,wn.x);vec3 v=normalize(wp-CAMERA_POSITION_WORLD);
		vec3 d=vec3(dot(v,t),v.y,max(-dot(v,wn),0.02));
		float u=dot(wp,t)/3.2;float fl=floor((wp.y-1.25)/3.2+0.1);
		vec3 o=vec3(fract(u)*3.2,clamp(wp.y-1.25-fl*3.2,0.0,1.5),0.0);
		vec2 id=vec2(floor(u),fl)+wn.xz*17.0;float r=h(id);
		float tx=((d.x>0.0?3.2:0.0)-o.x)/d.x,ty=((d.y>0.0?1.5:0.0)-o.y)/d.y,tz=3.0/d.z;
		float k=min(min(tx,ty),tz);vec3 q=o+d*k;
		vec3 lamp=mix(vec3(1.0,0.72,0.4),vec3(0.6,0.8,1.0),step(0.7,h(id+3.0)));
		vec3 c=lamp*(k==tz?0.55:(k==ty?(d.y>0.0?0.8:0.2):0.35));
		float shop=1.0-step(0.5,fl);
		if(shop>0.5&&k==tz){float item=step(0.25,fract(q.y*2.5));c=mix(c,vec3(h(floor(q.xy*vec2(6.0,2.5))+id),h(floor(q.xy*vec2(6.0,2.5))+id+1.0),0.5),item*0.7);}
		vec3 p=o+d*(1.5/d.z);
		if(shop<0.5&&h(id+7.0)>0.8&&((abs(p.x-1.6)<0.22&&p.y<0.85&&p.y>0.0)||length(p.xy-vec2(1.6,1.02))<0.15))c*=0.08;
		if(shop<0.5&&h(id+9.0)>0.6&&o.x<0.9)c=lamp*0.3*(0.8+0.2*sin(o.x*30.0));
		float lit=shop>0.5?1.0:step(0.45,r);
		c*=mix(0.03,1.1,lit);
		if(shop>0.5&&r<0.25)c=vec3(0.05)*(0.6+0.4*step(0.5,fract(o.y*9.0)));
		if(o.x<0.08||o.x>3.12)c=vec3(0.01);
		EMISSION=c;
	}
}""")
	var walls := _mat(HASH + """uniform vec3 base:source_color;
void fragment(){
	vec2 u=vec2(wp.x+wp.z,wp.y);
	float g=vn(u*9.0)*0.15+vn(u*0.7)*0.2;
	ALBEDO=base*(0.55+g)*mix(0.55,1.0,smoothstep(0.0,2.5,wp.y));ROUGHNESS=0.85;
}""")
	var road := _mat(HASH + """void fragment(){
	vec2 u=wp.xz;float fade=clamp(1.0-length(wp-CAMERA_POSITION_WORLD)/45.0,0.0,1.0);
	float pud=smoothstep(0.52,0.62,vn(u*0.18));
	float grain=vn(u*14.0);
	ALBEDO=vec3(0.035,0.037,0.045)*(0.7+0.6*mix(0.5,grain,fade))*(1.0-0.5*pud);
	ROUGHNESS=mix(0.45,0.04,pud);METALLIC=mix(0.1,0.6,pud);
	vec2 b=vec2(vn(u*14.0+vec2(0.3,0.0))-grain,vn(u*14.0+vec2(0.0,0.3))-grain)*(1.0-pud)*fade;
	vec2 c=floor(u*1.3);vec2 f=fract(u*1.3)-0.5;float age=fract(TIME*1.2+h(c));
	float ring=(1.0-smoothstep(0.0,0.05,abs(length(f)-age*0.45)))*(1.0-age)*pud*fade;
	b+=normalize(f+0.001)*ring*0.7;
	NORMAL=normalize((VIEW_MATRIX*vec4(normalize(vec3(b.x,1.0,b.y)),0.0)).xyz);
}""")
	var sky := Shader.new()
	sky.code = """shader_type sky;
void sky(){
	float y=EYEDIR.y;vec3 c=mix(vec3(0.07,0.06,0.13),vec3(0.008,0.012,0.035),clamp(y*2.5,0.0,1.0));
	c+=vec3(1.0,0.45,0.15)*pow(max(dot(normalize(EYEDIR),vec3(0,0.05,1)),0.0),12.0);
	float band=(1.0-smoothstep(0.0,0.05,abs(y-0.18)))*step(0.85,abs(EYEDIR.x));
	c+=(EYEDIR.x>0.0?vec3(1.0,0.1,0.6):vec3(0.1,0.7,1.0))*band*1.5;
	COLOR=c;
}"""
	var env: Environment
	for n in main.get_children():
		if n is WorldEnvironment:
			env = n.environment
		elif n is MultiMeshInstance3D:
			var box: PrimitiveMesh = n.multimesh.mesh
			var col: Color = box.material.albedo_color
			if col.is_equal_approx(Color(0.12, 0.18, 0.26)):
				box.material = rooms
			elif col.is_equal_approx(Color(0.16, 0.16, 0.18)):
				box.material = road
			elif col.is_equal_approx(Color(1.0, 0.93, 0.7)):
				box.material.emission_enabled = true
				box.material.emission = Color(1.0, 0.75, 0.4)
				box.material.emission_energy_multiplier = 3.0
				for i in n.multimesh.instance_count:
					lamps.append(n.multimesh.get_instance_transform(i).origin)
			else:
				for wall in [Color(0.45, 0.55, 0.65), Color(0.75, 0.68, 0.58), Color(0.62, 0.38, 0.3), Color(0.8, 0.8, 0.78)]:
					if col.is_equal_approx(wall):
						var w: ShaderMaterial = walls.duplicate()
						w.set_shader_parameter("base", wall)
						box.material = w
	var sm := ShaderMaterial.new()
	sm.shader = sky
	env.sky.sky_material = sm
	env.fog_light_color = Color(0.07, 0.06, 0.13)
	env.fog_density = 0.008
	env.fog_sun_scatter = 0.0
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_hdr_threshold = 1.0
	main.sun.light_energy = 0.12
	main.sun.light_color = Color(0.5, 0.6, 1.0)
	_cones()
	_rain()
	for i in 4:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.72, 0.4)
		l.omni_range = 14.0
		add_child(l)
		lights.append(l)
	var head := SpotLight3D.new()
	head.position = Vector3(0, 0.3, 2.5)
	head.rotation_degrees = Vector3(-6, 180, 0)
	head.spot_range = 35.0
	head.spot_angle = 32.0
	head.light_energy = 3.0
	main.car.add_child(head)
	_shadow(main.car, -0.45)
	for npc in traffic.npcs:
		_shadow(npc, 0.03)

func _multi(mesh: Mesh, count: int) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	for i in count:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.custom_aabb = AABB(Vector3(-400, -10, -400), Vector3(800, 60, 800))
	add_child(node)
	return node

func _cones() -> void:
	var cone := CylinderMesh.new()
	cone.top_radius = 0.2
	cone.bottom_radius = 2.4
	cone.height = 5.0
	cone.cap_top = false
	cone.cap_bottom = false
	cone.material = _mat("""render_mode unshaded,blend_add,depth_draw_never,cull_back;
void fragment(){ALBEDO=vec3(1.0,0.7,0.35);ALPHA=0.09*(1.0-UV.y*1.8)*pow(abs(dot(NORMAL,VIEW)),2.0);}""")
	var node := _multi(cone, lamps.size())
	for i in lamps.size():
		node.multimesh.set_instance_transform(i, Transform3D(Basis(), lamps[i] + Vector3(0, -2.5, 0)))

func _rain() -> void:
	var q := QuadMesh.new()
	q.size = Vector2(0.012, 0.35)
	q.material = _mat("""render_mode unshaded,cull_disabled,depth_draw_never;
varying float dist;
void vertex(){
	float i=float(INSTANCE_ID);
	vec3 s=fract(sin(vec3(i*12.9898,i*78.233,i*37.719))*43758.5453);
	vec3 p=vec3(s.x*30.0,s.y*14.0-TIME*14.0,s.z*30.0);
	p=mod(p-CAMERA_POSITION_WORLD+vec3(15,7,15),vec3(30,14,30))-vec3(15,7,15)+CAMERA_POSITION_WORLD;
	vec3 side=normalize(cross(vec3(0,1,0),p-CAMERA_POSITION_WORLD));
	dist=distance(p,CAMERA_POSITION_WORLD);
	POSITION=PROJECTION_MATRIX*VIEW_MATRIX*vec4(p+side*VERTEX.x+vec3(0,VERTEX.y,0),1.0);
}
void fragment(){if(dist<3.0)discard;ALBEDO=vec3(0.65,0.72,0.9);ALPHA=0.3;}""")
	rain = _multi(q, 2600)

func _shadow(owner_car: Node3D, y: float) -> void:
	var mi := MeshInstance3D.new()
	var p := PlaneMesh.new()
	p.size = Vector2(2.6, 5.4)
	p.material = _mat("""render_mode unshaded,depth_draw_never;
void fragment(){
	vec2 m=(UV-0.5)*vec2(2.6,5.4);
	float body=1.0-smoothstep(0.6,1.25,length(m*vec2(1.0,0.45)));
	float tyre=1.0-smoothstep(0.1,0.55,length(abs(m)-vec2(0.83,1.4)));
	ALBEDO=vec3(0.0);ALPHA=max(body*0.6,tyre*0.85);
}""")
	mi.mesh = p
	mi.position.y = y
	owner_car.add_child(mi)

func _process(_d: float) -> void:
	rain.visible = main.quality > 0 and is_night
	var at: Vector3 = main.car.global_position
	lamps.sort_custom(func(a, b): return a.distance_squared_to(at) < b.distance_squared_to(at))
	for i in mini(4, lamps.size()):
		lights[i].global_position = lamps[i] + Vector3(0, -0.4, 0)
		lights[i].light_energy = 2.0 * clampf((24.0 - at.distance_to(lamps[i])) / 12.0, 0.0, 1.0)
