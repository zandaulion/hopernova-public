class_name SoftGlow
extends Control

## A soft, dark halo behind a piece of HUD text, so it reads over bright planets, rings and
## nebulae. It sits just before its target in the same parent (so it is drawn underneath),
## hugs the text actually shown (not the label's whole box; for a container, all the text
## inside it), and follows the target's visibility, fades and pops.
##
## Drawn by a small shader: a rounded box at full strength round the text, fading smoothly
## to nothing over `feather` pixels.

const TINT := Color(0.0, 0.012, 0.06)
## Buttons, pills and panels get the same halo from their own style box (see glow_box()).
const BOX_ALPHA := 0.6
const BOX_FEATHER := 22

const SHADER_CODE := """
shader_type canvas_item;
uniform vec4 tint : source_color;
uniform vec2 box_size;
uniform float feather;
void fragment() {
	vec2 half_box = box_size * 0.5;
	vec2 p = UV * (box_size + vec2(feather * 2.0)) - (half_box + vec2(feather));
	float r = min(feather, min(half_box.x, half_box.y));
	vec2 q = abs(p) - (half_box - vec2(r));
	float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
	float a = 1.0 - smoothstep(0.0, feather, d);
	COLOR = vec4(tint.rgb, tint.a * a * a);
}
"""
static var _shader: Shader

var target: Control
var alpha: float = 0.5
var pad := Vector2(6.0, 0.0)
var feather: float = 44.0
var _mat := ShaderMaterial.new()
var _last := Rect2()


## Puts a glow behind `target`. Its parent must be a plain Control (not a container, which
## would lay the glow out as one of its rows).
static func attach(p_target: Control, p_alpha: float = 0.5, p_pad := Vector2(6.0, 0.0), feather: int = 44) -> SoftGlow:
	var g := SoftGlow.new()
	g.target = p_target
	g.alpha = p_alpha
	g.pad = p_pad
	g.name = "%sGlow" % p_target.name
	g.feather = feather
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER_CODE
	g._mat.shader = _shader
	g._mat.set_shader_parameter("tint", Color(TINT, p_alpha))
	g._mat.set_shader_parameter("feather", float(feather))
	g.material = g._mat
	var parent := p_target.get_parent()
	parent.add_child(g)
	parent.move_child(g, p_target.get_index()) # just before it: drawn underneath
	return g


## Gives a button's or panel's style box the same soft halo round its edge.
static func glow_box(sb: StyleBoxFlat, strength: float = 1.0) -> void:
	sb.shadow_color = Color(TINT, BOX_ALPHA * strength)
	sb.shadow_size = BOX_FEATHER
	sb.shadow_offset = Vector2.ZERO


func _process(_delta: float) -> void:
	if not is_instance_valid(target):
		queue_free()
		return
	var r := _content_rect()
	var show := target.visible and r.size.x > 1.0
	visible = show
	if not show:
		return
	modulate = target.modulate
	r = r.grow_individual(pad.x, pad.y, pad.x, pad.y)
	if r != _last:
		_last = r
		_mat.set_shader_parameter("box_size", r.size)
		var outer := r.grow(feather)
		position = outer.position
		size = outer.size
		queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color.WHITE)


## The text on screen, in the parent's coordinates.
func _content_rect() -> Rect2:
	var out := Rect2()
	var first := true
	# A label or a container: its text. Anything else (the minimap): its whole box.
	var rects: Array = _text_rects(target) if (target is Label or target is Container) else [target.get_global_rect()]
	for r in rects:
		out = r if first else out.merge(r)
		first = false
	if first:
		return Rect2()
	var to_parent := (get_parent() as CanvasItem).get_global_transform().affine_inverse()
	return to_parent * out


## Global rects of the visible text inside `c` (the label itself, or every label in a container).
func _text_rects(c: Control) -> Array:
	var out: Array = []
	if not c.visible:
		return out
	if c is Label:
		var lbl := c as Label
		if lbl.text.strip_edges() == "" or lbl.modulate.a < 0.02:
			return out
		var g := lbl.get_global_rect()
		var sc := lbl.get_global_transform().get_scale()
		var w := minf(lbl.get_minimum_size().x * sc.x, g.size.x)
		var x := g.position.x
		match lbl.horizontal_alignment:
			HORIZONTAL_ALIGNMENT_CENTER:
				x += (g.size.x - w) * 0.5
			HORIZONTAL_ALIGNMENT_RIGHT:
				x += g.size.x - w
		var h := minf(lbl.get_minimum_size().y * sc.y, g.size.y)
		out.append(Rect2(x, g.position.y + (g.size.y - h) * 0.5, w, h))
		return out
	if c is Container:
		for ch in c.get_children():
			if ch is Control:
				out.append_array(_text_rects(ch as Control))
	return out
