# Vehicle Path 0.1.2. Modified from Helldiver-Panda's Tactical Takeover via PeekReturn.
extends Node
var seat
var layer
var screen
var box
var toggle
var indicator
var hint
var drag_unit
var points=PackedVector3Array()
var tip=Vector3.INF
var feedback=""
var until=0
var marker=Vector3.INF
var marked_id=0
var enabled=false
var backing={}
const CYAN=Color("59e6e1")
const GOLD=Color("ffbd63")

func _ready():
 set_process(false)
 set_process_input(false)
 call_deferred("_install")

func _install():
 if not is_inside_tree():return
 if Engine.has_meta("vehicle_path_driver") and is_instance_valid(Engine.get_meta("vehicle_path_driver")):return
 var lib=load(get_script().resource_path.get_base_dir().path_join("session.gd"))
 if not lib:return
 seat=lib.new()
 Engine.set_meta("vehicle_path_driver",self)
 layer=CanvasLayer.new()
 layer.layer=24
 add_child(layer)
 screen=Control.new()
 layer.add_child(screen)
 screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 screen.mouse_filter=Control.MOUSE_FILTER_IGNORE
 screen.draw.connect(_draw_path)
 box=PanelContainer.new()
 layer.add_child(box)
 box.hide()
 _frame(box)
 var row=HBoxContainer.new()
 box.add_child(row)
 hint=Label.new()
 hint.custom_minimum_size.x=136
 hint.clip_text=true
 hint.modulate=Color("e0dacb")
 hint.add_theme_font_size_override("font_size",13)
 row.add_child(hint)
 toggle=Button.new()
 toggle.focus_mode=Control.FOCUS_NONE
 toggle.toggle_mode=true
 toggle.custom_minimum_size.x=144
 toggle.text="Reverse to Cursor"
 toggle.add_theme_font_size_override("font_size",13)
 toggle.tooltip_text="Click to enable or disable. When ON, point at terrain and tap R to reverse there."
 _skin(toggle)
 row.add_child(toggle)
 indicator=Label.new()
 indicator.custom_minimum_size.x=40
 indicator.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
 indicator.add_theme_font_size_override("font_size",13)
 indicator.mouse_filter=Control.MOUSE_FILTER_IGNORE
 row.add_child(indicator)
 toggle.toggled.connect(_switch)
 _switch(false)
 set_process(true)
 set_process_input(true)
 print("[Vehicle Path] 0.1.2 ready")

func _exit_tree():
 if Engine.get_meta("vehicle_path_driver",false)==self:Engine.remove_meta("vehicle_path_driver")

func _switch(on):
 enabled=on
 indicator.text="ON" if on else "OFF"
 indicator.modulate=Color("f6d592") if on else Color("bcb5a8")
 toggle.modulate=Color.WHITE

func _peek():
 return get_tree().root.get_node_or_null("PeekReturnController")

func _selected():
 var g=get_tree().current_scene
 if not (g is Game) or g.match_over or get_tree().paused or ReplayPlay.active or ReplayPlay.running or SoloSplit.is_child:return null
 if g.cfg.spectator or g.cfg.backdrop or seat.host_scope(g)==0:return null
 if g.sandbox!=null and not g.sandbox.fighting():return null
 var pause=TacticalPause.i
 if is_instance_valid(pause) and (pause._menu_up() or pause._note_up() or pause._help_up()):return null
 var c=g.command
 if not is_instance_valid(c) or c.spectating or c.build_mode or c._picking!=null or g._menu_in_match:return null
 if ChatBox.typing or PlayLog.typing or seat.modal() or HullAimTool.up(c) or is_instance_valid(FpvPilot.current):return null
 if is_instance_valid(g._unit_cam) and g._unit_cam.active():return null
 if c.selected_vehicles.size()!=1 or not c.selected_men.is_empty():return null
 var d=c.selected_vehicles[0]
 if not is_instance_valid(d) or d.dead or d.net_puppet or d.team!=c.team or not c._mine(d) or is_instance_valid(d.heli) or seat.driving(d):return null
 if Net.role!=Net.Role.OFF and d.force!=c.force:return null
 if not d.has_method("order_along"):return null
 return d

func _cancel():
 drag_unit=null
 points.clear()
 tip=Vector3.INF
 if is_instance_valid(screen):screen.queue_redraw()

func _notification(what):
 if what==NOTIFICATION_APPLICATION_FOCUS_OUT:_cancel()

func _notice(msg):
 marker=Vector3.INF
 feedback=msg
 until=Time.get_ticks_msec()+2100

func maintain():
 if backing.is_empty():return
 var g=get_tree().current_scene
 if not (g is Game) or g.match_over or seat.host_scope(g)==0 or ReplayPlay.active or ReplayPlay.running or get_tree().root.has_node("BattlefieldOrders"):
  backing.clear()
  return
 for id in backing.keys():
  var job=backing[id]
  var d=job.vehicle
  if not is_instance_valid(d) or d.game!=g or d.dead or d.net_puppet or not is_instance_valid(g.command) or not g.command._mine(d) or seat.driving(d) or d.tracks_dead or d.get_meta(&"his_alone_ms",-1)!=job.stamp or not d.has_orders() or not d.on_road_run() or not d.dest.is_equal_approx(job.goal):
   backing.erase(id)
   continue
  d._reversing=true
  d._lane_back=true
  d._lane_from=d.global_position

func _process(_dt):
 maintain()
 var d=_selected()
 if drag_unit!=null and (not is_instance_valid(drag_unit) or drag_unit!=d):_cancel()
 var conflict=get_tree().root.has_node("BattlefieldOrders")
 box.visible=is_instance_valid(d)
 screen.queue_redraw()
 if not box.visible:return
 toggle.disabled=conflict
 if conflict:hint.text="BattlefieldLoot on"
  
 elif is_instance_valid(drag_unit):hint.text="Esc cancels"
 elif Time.get_ticks_msec()<until:hint.text=feedback
 elif enabled:hint.text="R  •  Reverse here"
 else:hint.text="Ctrl + drag  •  Path"
 box.reset_size()
 var size=get_viewport().get_visible_rect().size
 var bottom=size.y-76
 if Engine.has_meta("vfc020"):
  var vfc=Engine.get_meta("vfc020")
  if is_instance_valid(vfc) and is_instance_valid(vfc.get("panel")) and vfc.panel.visible:bottom=minf(bottom,vfc.panel.position.y-5)
 box.position=Vector2(maxf(4,size.x-box.size.x-16),maxf(4,bottom-box.size.y))

func _over_ui():
 var view=get_viewport()
 var h=view.gui_get_hovered_control()
 return h is BaseButton or (h!=null and h.mouse_filter==Control.MOUSE_FILTER_STOP) or (box.visible and box.get_global_rect().has_point(view.get_mouse_position()))

func flat(v):
 return Vector3(v.x,0,v.z)

func ground(c,xy):
 var old=c.stage_pointer
 c.stage_pointer=xy
 var p=c._ground_under_mouse()
 c.stage_pointer=old
 if not p.is_finite() or not c.game.map.covers(p):return Vector3.INF
 return flat(p)

func _sample(c,xy):
 tip=ground(c,xy)
 if not tip.is_finite():return
 if points.is_empty() or points[-1].distance_to(tip)>=1.4:
  if points.size()>=160:
   var shorter=PackedVector3Array()
   for i in range(0,points.size(),2):shorter.append(points[i])
   points=shorter
  points.append(tip)

func _input(e):
 if not (e is InputEventKey or e is InputEventMouseButton or (e is InputEventMouseMotion and is_instance_valid(drag_unit))):return
 if get_tree().root.has_node("BattlefieldOrders"):return
 var focus=get_viewport().gui_get_focus_owner()
 if focus is LineEdit or focus is TextEdit:return
 var d=_selected()
 if not is_instance_valid(d):
  _cancel()
  return
 var c=d.game.command
 var view=get_viewport()
 if is_instance_valid(drag_unit) and enabled and e is InputEventKey and e.keycode==KEY_R and e.pressed and not e.echo and not e.is_command_or_control_pressed() and not e.alt_pressed and not e.shift_pressed:_cancel()
 if is_instance_valid(drag_unit):
  if d!=drag_unit:
   _cancel()
   return
  if e is InputEventKey:
   if e.pressed and e.keycode==KEY_ESCAPE:
    _cancel()
    view.set_input_as_handled()
   return
  if e is InputEventMouseMotion:_sample(c,e.position)
  elif e.button_index==MOUSE_BUTTON_RIGHT and e.pressed:_cancel()
  elif e.button_index==MOUSE_BUTTON_LEFT and not e.pressed:
   _sample(c,e.position)
   if not _over_ui():issue(d,tip,false)
   _cancel()
  view.set_input_as_handled()
  return
 if e is InputEventKey:
  if not enabled or not e.pressed or e.keycode!=KEY_R or e.ctrl_pressed or e.alt_pressed or e.shift_pressed or e.meta_pressed:return
  view.set_input_as_handled()
  if e.echo:return
  if _over_ui():
   _notice("Point at terrain")
   return
  issue(d,ground(c,view.get_mouse_position()),true)
  return
 if not (e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT and e.ctrl_pressed and not e.alt_pressed and not e.meta_pressed):return
 if _over_ui():return
 var h=_peek()
 if is_instance_valid(h) and h.initialized and h.cmd==c and h.armour.selected()==d:return
 drag_unit=d
 points.clear()
 _sample(c,e.position)
 view.set_input_as_handled()

func issue(d,goal,back):
 var g=d.game
 var road=g.map
 var start=flat(d.global_position)
 if d.tracks_dead or d.factory_departing() or d.pit!=null:
  _notice("Vehicle immobilised")
  return false
 if not goal.is_finite() or not road.covers(goal) or road.is_vehicle_blocked(goal):
  _notice("Invalid destination")
  return false
 if start.distance_to(goal)<maxf(0.5,Vehicle.ARRIVE):
  _notice("Too close")
  return false
 var path=PackedVector3Array([start])
 if back:
  if not d._corridor_clear(start,goal):
   if not road.has_method("find_vehicle_path"):
    _notice("Path blocked")
    return false
   var detour=road.find_vehicle_path(start,goal)
   if detour.is_empty() or flat(detour[-1]).distance_to(goal)>2.7:
    _notice("No reverse path")
    return false
   for p in detour:
    if not p.is_finite():return false
    if flat(p).distance_to(path[-1])>0.5:path.append(flat(p))
 else:
  for p in points:
   if p.distance_to(path[-1])>=1.35:path.append(p)
 if path.size()>1 and path[-1].distance_to(goal)<1.35:path.remove_at(path.size()-1)
 path.append(goal)
 var reverse=back
 if not back:
  var dir=goal-start
  for p in path:
   if p.distance_to(start)>=4.0:
    dir=p-start
    break
  reverse=flat(-d.global_transform.basis.z).normalized().dot(dir.normalized())<cos(Vehicle.REVERSE_ARC)
 var h=_peek()
 if is_instance_valid(h) and h.initialized and h.cmd==g.command and h.armour.selected()==d:
  var plan=h.armour.state(d)
  h.armour._forget(plan)
  plan.peek=false
  plan.wait=false
  if h.armour.bound==d:h.armour.wait_box.set_pressed_no_signal(false)
  plan.move_stamp=d.get_meta(&"his_alone_ms",-1)
 backing.erase(d.get_instance_id())
 g.command._claim(d)
 d.order_along(path)
 if d.plan_owed:d._plan()
 if not d.has_orders() or not d.on_road_run() or flat(d.dest).distance_to(goal)>2.7:
  _notice("Route rejected")
  return false
 d._reversing=reverse
 d._lane_back=reverse
 if reverse:
  d._lane_from=d.global_position
  backing[d.get_instance_id()]={"vehicle":d,"goal":d.dest,"stamp":d.get_meta(&"his_alone_ms",-1)}
 _notice(("Reverse" if reverse else "Route")+"   %.1f m"%start.distance_to(goal))
 marker=goal
 marked_id=d.get_instance_id()
 return true

func _draw_path():
 if not box.visible:return
 var g=get_tree().current_scene
 if not (g is Game):return
 var cam=g.view_camera()
 if not is_instance_valid(cam):return
 var preview=is_instance_valid(drag_unit)
 var goal=tip if preview else marker
 if not preview and (Time.get_ticks_msec()>=until or g.command.selected_vehicles.size()!=1 or not is_instance_valid(g.command.selected_vehicles[0]) or g.command.selected_vehicles[0].get_instance_id()!=marked_id):return
 if not goal.is_finite():return
 if preview:
  var previous=drag_unit.global_position
  for p in points:
   var v=p+Vector3.UP*.5
   if not cam.is_position_behind(previous) and not cam.is_position_behind(v):screen.draw_line(cam.unproject_position(previous),cam.unproject_position(v),CYAN,1.5,true)
   previous=v
 if not cam.is_position_behind(goal):screen.draw_arc(cam.unproject_position(goal),6,0,TAU,24,CYAN if preview else GOLD,1.6,true)

func _frame(p):
 var bg=StyleBoxFlat.new()
 bg.bg_color=Color("191611d8")
 bg.border_color=Color("bca88180")
 bg.set_border_width_all(1)
 bg.set_corner_radius_all(5)
 bg.set_content_margin_all(5)
 p.add_theme_stylebox_override("panel",bg)
 p.custom_minimum_size.x=340

func _skin(b):
 b.add_theme_font_size_override("font_size",13)
 b.focus_mode=Control.FOCUS_NONE
 b.add_theme_color_override("font_color",Color("eee9dc"))
 b.add_theme_color_override("font_pressed_color",Color("ffe5a6"))
 b.add_theme_color_override("font_hover_pressed_color",Color("fff0c8"))
 b.add_theme_color_override("font_disabled_color",Color("aaa398"))
 for state in ["normal","hover","pressed","hover_pressed","disabled"]:
  var active="pressed" in state
  var style=StyleBoxFlat.new()
  style.bg_color=Color("50432cd9") if active else (Color("443b2fc9") if state=="hover" else Color("100e0b95"))
  style.set_border_width_all(1)
  style.border_color=Color("c6af71") if active else Color("a89d825e")
  style.set_corner_radius_all(3)
  style.set_content_margin_all(3)
  style.content_margin_left=5
  style.content_margin_right=5
  b.add_theme_stylebox_override(state,style)
