# graphics_setup.gd
# سكربت إعداد الإضاءة والبيئة والجرافيكس للمدينة الكبيرة
# ضعه على عقدة Node في جذر المشهد الرئيسي (مثلاً Main)
extends Node

## تفعيل SDFGI (مكلف على الأداء - فعّله فقط على الأجهزة القوية)
@export var enable_sdfgi: bool = false

## تفعيل SSAO
@export var enable_ssao: bool = true

## تفعيل SSR (انعكاسات الشاشة)
@export var enable_ssr: bool = false

## شدة الظلال
@export var shadow_quality: float = 1.0

func _ready() -> void:
	_setup_environment()
	_setup_directional_light()
	print("تم إعداد الجرافيكس والإضاءة بنجاح")


func _setup_environment() -> void:
	var world_env = get_node_or_null("WorldEnvironment")
	if world_env == null:
		world_env = WorldEnvironment.new()
		world_env.name = "WorldEnvironment"
		add_child(world_env)

	var env = Environment.new()

	# سماء واقعية
	var sky = Sky.new()
	var sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.15, 0.35, 0.65)
	sky_mat.sky_horizon_color = Color(0.7, 0.75, 0.85)
	sky_mat.ground_bottom_color = Color(0.2, 0.2, 0.25)
	sky_mat.ground_horizon_color = Color(0.55, 0.55, 0.6)
	sky_mat.sun_angle_max = 30.0
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky

	# Tonemap - ACES يعطي نتيجة سينمائية أفضل
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.tonemap_white = 6.0

	# Ambient Light
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.35

	# SSAO
	env.ssao_enabled = enable_ssao
	env.ssao_radius = 1.5
	env.ssao_intensity = 2.0
	env.ssao_power = 1.5

	# SSR (انعكاسات)
	env.ssr_enabled = enable_ssr
	env.ssr_max_steps = 32
	env.ssr_fade_in = 0.15
	env.ssr_fade_out = 2.0

	# SDFGI (إضاءة عالمية غير مباشرة - مكلفة)
	env.sdfgi_enabled = enable_sdfgi
	if enable_sdfgi:
		env.sdfgi_use_occlusion = true
		env.sdfgi_bounce_feedback = 0.5
		env.sdfgi_energy = 1.0

	# Glow خفيف
	env.glow_enabled = true
	env.glow_intensity = 0.4
	env.glow_bloom = 0.1
	env.glow_hdr_threshold = 1.0

	# Fog خفيف جداً للمسافات البعيدة
	env.fog_enabled = true
	env.fog_light_color = Color(0.7, 0.75, 0.85)
	env.fog_density = 0.0008
	env.fog_aerial_perspective = 0.5

	world_env.environment = env


func _setup_directional_light() -> void:
	var light = get_node_or_null("DirectionalLight3D")
	if light == null:
		light = DirectionalLight3D.new()
		light.name = "DirectionalLight3D"
		add_child(light)

	light.light_energy = 1.3
	light.light_color = Color(1.0, 0.95, 0.88)
	light.shadow_enabled = true
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS

	# توزيع الظلال لمدينة كبيرة (مهم جداً لتجنب تكسّر الظلال)
	light.directional_shadow_split_1 = 0.08
	light.directional_shadow_split_2 = 0.25
	light.directional_shadow_split_3 = 0.55
	light.directional_shadow_blend_splits = true
	light.shadow_blur = 1.0 * shadow_quality
	light.shadow_opacity = 0.85

	# زاوية الشمس
	light.rotation_degrees = Vector3(-45, 35, 0)
