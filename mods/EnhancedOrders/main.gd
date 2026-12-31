extends Node
var api
var button
var enabled=false
var pending=false
var scene_id=0
func _mod_init(service):
 api=service
 var layer=CanvasLayer.new()
 layer.layer=25
 add_child(layer)
 button=Button.new()
 layer.add_child(button)
 button.hide()
 button.focus_mode=Control.FOCUS_NONE
 button.toggle_mode=true
 button.add_theme_font_size_override("font_size",14)
 button.tooltip_text="New Orders only. Enable once, then hold TAB over terrain. Disable before switching to Classic."
 button.toggled.connect(arm)
 reset()

func reset():
 enabled=false
 button.set_pressed_no_signal(false)
 button.text="TAB wheel  ·  OFF"

func arm(on):
 if not on or eligible()==null:
  reset()
  return
 enabled=true
 button.text="TAB wheel  ·  ON"

func eligible():
 if api==null or not api.has_method("is_online_mp") or api.is_online_mp():return null
 var g=api.get_game()
 if not is_instance_valid(g) or not is_instance_valid(g.get("sandbox")) or g.get("match_over")==true or g.get("_menu_in_match")==true or get_tree().paused:return null
 var sb=g.get("sandbox")
 if not sb.has_method("fighting") or not sb.call("fighting"):return null
 var c=g.get("command")
 if not is_instance_valid(c) or c.get("spectating")==true or c.get("build_mode")==true or c.get("_picking")!=null:return null
 var men=c.get("selected_men")
 var vehicles=c.get("selected_vehicles")
 if not men is Array or men.is_empty() or not vehicles is Array or not vehicles.is_empty():return null
 if not c.has_method("_open_wheel"):return null
 return c

func _process(_dt):
 if button==null:return
 var c=eligible()
 button.visible=c!=null
 if c==null:
  if not api.has_method("is_online_mp") or api.is_online_mp() or not is_instance_valid(api.get_game()) or api.get_game().get("match_over")==true:reset()
  return
 if c.get_instance_id()!=scene_id:
  scene_id=c.get_instance_id()
  reset()
 if enabled:
  var caption="TAB ON  ·  "+read_rule(c.get("selected_men"))
  if button.text!=caption:button.text=caption
 button.reset_size()
 button.position=get_viewport().get_visible_rect().size-button.size-Vector2(16,118)

func _input(e):
 if not enabled or pending or not e is InputEventKey or not e.pressed or e.echo:return
 if e.keycode!=KEY_TAB or e.ctrl_pressed or e.shift_pressed or e.alt_pressed or e.meta_pressed:return
 var c=eligible()
 if c==null or c.get_instance_id()!=scene_id or blocked():return
 pending=true
 call_deferred("attempt",c,c.get("selected_men").duplicate())

func blocked():
 var focus=get_viewport().gui_get_focus_owner()
 return focus is LineEdit or focus is TextEdit or button.get_global_rect().has_point(get_viewport().get_mouse_position())

func attempt(c,men):
 pending=false
 if not enabled or not is_instance_valid(c) or c!=eligible() or men!=c.get("selected_men") or blocked():return
 for info in c.get_method_list():
  if info.name=="_open_wheel" and info.args.size()==1 and info.args[0].type in [TYPE_NIL,TYPE_BOOL]:
   c.call("_open_wheel",true)
   return
 reset()
 button.text="TAB wheel unavailable"

func read_rule(men):
 var result=""
 for m in men:
  if not m is Object or not is_instance_valid(m):return "Mode unknown"
  var body=m.get("body")
  if not is_instance_valid(body):body=m
  if body.get("dead")==true:continue
  var code=body.get("fire_rule")
  if not code is int or code<0 or code>2:return "Mode unknown"
  var mode=["Fire Free","Return Fire","Hold Fire"][code]
  if result!="" and result!=mode:return "Mixed fire modes"
  result=mode
 return result if result!="" else "Mode unknown"
