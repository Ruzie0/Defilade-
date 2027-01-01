# PeekReturn 0.6.8 | Modified from Tactical Takeover 1.1.1 by Helldiver-Panda. See credits.
extends CanvasLayer
# Orders are submitted on the main thread. The optional elite controller owns its weapon separately.
const CYAN=Color("5de1d6")
const GOLD=Color("ffc668")
const LIME=Color("bbec91")
const MAX_POINTS=80
const NONE=0
const POINT=1
const BEARING=2
const DISENGAGE=3.0
var cmd
var active
var orders={}
const RIG_PATH=4
const RIG_POINT=5
const RIG_BEARING=6
var armour
var local_active=false
var center
var air_peek
# A PEEK cycle shares its last visible contact across copies of the plan.
class Follow:
 extends RefCounted
 var unit
 var side
 var last
 var seen=true
 func _init(v):
  unit=v
  side=v.team
  last=v.global_position
 func update():
  seen=false
  if not is_instance_valid(unit) or unit.is_queued_for_deletion() or not unit.is_inside_tree() or unit.team!=side or unit.dead:
   unit=null
  elif unit.visible and unit.is_visible_in_tree():
   seen=true
   last=unit.global_position
  return last
 func label():
  if unit==null:return "Point lock"
  return "Tracking armour" if seen else "Last contact"

var snap
var snap_at=Vector2.INF
var drawing_rig
var drag=0
var queue_start=Vector2.INF
var start=Vector3.INF
var tip=Vector3.INF
var stroke=[]
var screen
var font
var suppressed_button=0
var initialized=false
var front
var front_scene=0
var guest
var _seat_access=0
func scope():
 if SoloSplit.is_child or ReplayPlay.active or ReplayPlay.running:return 0
 if Net.role==Net.Role.OFF:return 1
 if not is_inside_tree():return 0
 return ea.host_scope(get_tree().current_scene)

func single_field():
 return scope()==1

func _actions(parent):
 var row=HBoxContainer.new()
 row.add_theme_constant_override("separation",3)
 parent.add_child(row)
 return row

func _heading(stack,guide):
 var row=_actions(stack)
 var n=Label.new()
 _style(n)
 n.clip_text=true
 n.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
 n.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 n.mouse_filter=Control.MOUSE_FILTER_PASS
 n.custom_minimum_size.x=120
 row.add_child(n)
 var help=Label.new()
 _style(help)
 help.text="  ?  "
 help.mouse_filter=Control.MOUSE_FILTER_STOP
 help.mouse_default_cursor_shape=Control.CURSOR_HELP
 help.tooltip_text=guide
 help.add_theme_color_override("font_color",GOLD)
 row.add_child(help)
 n.tooltip_text=guide
 return n

# Defend uses the Hunt controller. Check the actual rules and local human
# seat, so ordinary Hunt and spectators stay out.
func defence_seat(g):
 if not is_instance_valid(g) or g.cfg.mode!=MatchConfig.Mode.HUNT or g.cfg.teams!=2:return null
 var round_mgr=g.hunt
 if not is_instance_valid(round_mgr) or not is_instance_valid(round_mgr.defend):return null
 var battle=round_mgr.defend
 if battle.kind not in [Defend.Kind.LINE,Defend.Kind.RING] or battle.phase==Defend.Phase.OVER:return null
 var seat=round_mgr.me()
 if seat==null or not seat.human() or seat.side!=g.command.team or seat.force!=g.command.force:return null
 return seat

func _command():
 if scope()==0:return null
 var g=get_tree().current_scene
 if not is_instance_valid(g) or not (g is Game) or g.match_over or not is_instance_valid(g.command):return null
 if g.command.spectating or g.cfg.spectator or g.cfg.backdrop:return null
 if g.sandbox!=null:
  if not g.sandbox.fighting():return null
 elif g.cfg.mode==MatchConfig.Mode.CAMPAIGN:
  if not front.live(g):return null
 elif g.cfg.mode!=MatchConfig.Mode.RTS and defence_seat(g)==null and scope()!=4:return null
 return g.command

func owns(b):
 if not is_instance_valid(cmd) or not is_instance_valid(b) or b.team!=cmd.team:return false
 if Net.role!=Net.Role.OFF and (b is Soldier or b is Vehicle) and int(b.force)!=cmd.force:return false
 if cmd.game.cfg.mode==MatchConfig.Mode.CAMPAIGN:return front.mine(cmd,b)
 return cmd._mine(b)
func _menu():
 if local_active or ea.modal() or (is_instance_valid(cmd) and HullAimTool.up(cmd)) or (is_instance_valid(center) and center.visible):return true
 if not is_instance_valid(cmd) or not is_instance_valid(cmd.game):return true
 var g=cmd.game
 if not front.field(g):return true
 var pause=TacticalPause.i
 if is_instance_valid(pause) and (pause._menu_up() or pause._note_up() or pause._help_up()):return true
 if g._menu_in_match or ChatBox.typing or PlayLog.typing or cmd.build_mode or cmd._picking!=null:return true
 if is_instance_valid(FpvPilot.current) or (is_instance_valid(g._unit_cam) and g._unit_cam.active()):return true
 if get_tree().paused and not TacticalPause.held_on(g):return true
 return false

func _cancel_drag():
 queue_start=Vector2.INF
 snap=null
 snap_at=Vector2.INF
 drawing_rig=null
 drag=0
 stroke.clear()
 start=Vector3.INF
 tip=Vector3.INF

func _sample_contact(e):
 if drag not in [1,2,RIG_PATH,RIG_POINT]:return
 if drag==RIG_PATH and (armour==null or not armour.valid(drawing_rig)):return
 # The target can move away between the last motion and button-up.
 # Keep the preview in that case instead of ordering a drive at the target.
 if snap!=null and snap_at.distance_to(e.position)<=2.0:
  snap.update()
  return
 snap=null
 var before=cmd.stage_pointer
 cmd.stage_pointer=e.position
 var v=cmd._enemy_vehicle_under_mouse()
 if is_instance_valid(v) and not v.is_queued_for_deletion() and v.is_visible_in_tree() and not v.dead and v.team>=0 and v.team!=cmd.team and (v.is_tank() or v.is_ifv() or v.is_apc() or v.is_mrap()) and cmd._pointer_on_hull(v):
  snap=Follow.new(v)
  snap_at=e.position
 cmd.stage_pointer=before

func _mark(cam,tr,preview=false):
 var xy=_project(cam,tr.last+Vector3.UP*1.2)
 if not xy.is_finite():return
 var color=(LIME if preview else GOLD) if tr.seen else Color("a6afb4")
 screen.draw_arc(xy,14,0,TAU,32,color,2.1,true)
 for dir in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]:
  screen.draw_line(xy+dir*10,xy+dir*18,color,2.0,true)
func _rig_sample(e):
 _sample_contact(e)
 var prev=cmd.stage_pointer
 cmd.stage_pointer=e.position
 var p=cmd._ground_under_mouse()
 cmd.stage_pointer=prev
 if not p.is_finite() or not cmd.game.map.covers(p):return
 p.y=0
 tip=p
 if not start.is_finite():start=p
 if drag!=RIG_PATH:return
 if stroke.is_empty() or stroke[-1].distance_to(p)>=1.4:
  if stroke.size()>=160:
   # Keep the complete stroke and its turns on long drags.
   var reduced=[]
   for i in range(0,stroke.size(),2):reduced.append(stroke[i])
   stroke=reduced
  stroke.append(p)

func _rig_order(d):
 if not is_instance_valid(d) or d!=armour.selected() or not tip.is_finite():return
 if d.tracks_dead or d.factory_departing():
  _say("Vehicle cannot move.")
  return
 var route=PackedVector3Array([armour.flat(d.global_position)])
 for p in stroke:
  if p.distance_to(route[-1])>=1.35:route.append(p)
 if route.size()>1 and tip.distance_to(route[-1])<1.35:route.remove_at(route.size()-1)
 route.append(tip)
 if route.size()==2 and route[0].distance_to(tip)<.5:return
 if cmd.game.map.is_vehicle_blocked(tip):
  _say("Choose a clear endpoint.")
  return
 if armour!=null and armour.valid(d):
  armour.path(d,route)
func _rig_paint(cam,d):
 var begin=d.global_position+Vector3.UP*.5
 var preview=drag==RIG_PATH and drawing_rig==d and snap==null
 var color=CYAN
 var points=[]
 if preview:
  points=stroke.duplicate()
  if tip.is_finite():points.append(tip)
 elif d.has_orders():
  if d._route.is_empty():
   if d.on_road_run():points.append_array(Array(d._road_route).slice(1))
   else:points.append(d.dest)
  else:
   for i in range(maxi(0,d._leg),d._route.size()):points.append(d._route[i])
  points.append_array(d.route_queue)
 for i in points.size():
  var end=points[i]+Vector3.UP*.5
  _line(cam,begin,end,color,2.5)
  var px=_project(cam,end)
  if px.is_finite():screen.draw_circle(px,5.0 if i==points.size()-1 else 2.6,color)
  begin=end


var ea
var split_was_on=false
var local_host_opt_in=false
func enabled(k):
 return k in ["peek","armour","air"]

func _ready():
 if SoloSplit.is_child:
  queue_free()
  return
 local_host_opt_in=FileAccess.file_exists(get_script().resource_path.get_base_dir().path_join("LocalHost.enable"))
 split_was_on=SoloSplit.on and Net.role==Net.Role.OFF
 if split_was_on:SoloSplit.on=false
 layer=88
 process_mode=Node.PROCESS_MODE_ALWAYS
 process_priority=15
 process_physics_priority=150
 font=ThemeDB.fallback_font
 screen=Control.new()
 screen.mouse_filter=Control.MOUSE_FILTER_IGNORE
 add_child(screen)
 screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 screen.draw.connect(_paint)
 guest=CoopGuest.new()
 add_child(guest)
 guest.bind(self)
 add_child(armour)
 armour.setup(self)
 add_child(air_peek)
 air_peek.setup(self)
 initialized=true

func _exit_tree():
 if split_was_on:SoloSplit.on=true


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

func _style(n):
 n.add_theme_font_size_override("font_size",13)
 n.add_theme_color_override("font_color",Color("f2e8cf"))
 if n is BaseButton:
  _skin(n)
  n.custom_minimum_size.y=25

func style_panel(p):
 _frame(p)

func lit(b,on):
 b.modulate=Color("f9d98d") if on else Color.WHITE

func _widget(row,b):
 row.add_child(b)
 _style(b)
 return b

func _button(row,caption,action):
 var b=_widget(row,Button.new())
 b.text=caption
 b.pressed.connect(action)
 return b

func _say(message):
 if is_instance_valid(cmd):cmd._note_now(message)

# Reserve the same right and bottom margins as Vehicle Fire Control.
# Read the optional panels' live rectangles so collapsing VFC returns the space.
func _dock_obstacle(rects,widget):
 if is_instance_valid(widget) and widget is Control and widget.is_visible_in_tree():
  var r=widget.get_global_rect()
  if r.has_area():rects.append(r.grow(7.0))

func _dock_rects(c,size,skip=null):
 var rects=[]
 for pair in [["vfc020","panel"],["vehicle_path_driver","box"]]:
  if Engine.has_meta(pair[0]):
   var other=Engine.get_meta(pair[0])
   if is_instance_valid(other) and other.get(pair[1])!=skip:_dock_obstacle(rects,other.get(pair[1]))
 # Keep the upper-right map clear even when the HUD draws it directly.
 rects.append(Rect2(maxf(0.,size.x-430.),0.,430.,minf(320.,maxf(230.,size.y*.26))))
 for prop in ["_minimap","_mini_map","_build_panel","_build_menu","_unit_panel","_structure_panel","_base_panel","_dossier","_unit_roster","_squad_bar"]:
  var item=c.get(prop)
  if item is Control and item.size.x<size.x*.95:_dock_obstacle(rects,item)
 return rects

func _dock_slot(right,bottom,dimensions,rects):
 var slot=Rect2(Vector2(right,bottom)-dimensions,dimensions)
 for pass_id in rects.size()+1:
  if slot.position.x<8. or slot.position.y<64.:return Vector2.INF
  var previous=slot.position.y
  for r in rects:
   if slot.intersects(r):slot.position.y=r.position.y-dimensions.y
  if previous==slot.position.y:return slot.position
 return Vector2.INF

func dock_vehicle_path(widget,c):
 arrange(widget,c)

func arrange(p,c):
 var size=get_viewport().get_visible_rect().size
 p.reset_size()
 var right=size.x-16.
 var bottom=size.y-76.
 var rects=_dock_rects(c,size,p)
 var pos=_dock_slot(right,bottom,p.size,rects)
 # For short windows try beside the right-hand stack before hiding.
 if not pos.is_finite():
  var edge=-1.0
  for r in rects:
   if r.position.x>size.x*.45 and r.position.x<right and r.end.y>bottom-p.size.y:
    var candidate=_dock_slot(r.position.x-1.,bottom,p.size,rects)
    if candidate.is_finite() and candidate.x>edge:
     pos=candidate
     edge=pos.x
 if pos.is_finite():p.position=pos.floor()
 else:p.hide()

func _process(_dt):
 if not initialized:return
 if get_tree().root.has_node("BattlefieldOrders"):
  push_warning("PeekReturn: conflicting BattlefieldLoot installation. Deactivating.")
  queue_free()
  return
 var current=_command()
 var level=scope() if is_instance_valid(current) else 0
 if current!=cmd or level!=_seat_access:
  _cancel_drag()
  if guest.session!=null:guest.detach()
  armour.reset()
  air_peek.reset()
  cmd=current
  _seat_access=level
 if not is_instance_valid(cmd):return
 if _menu():_cancel_drag()
 if snap!=null:snap.update()
 armour.ui()
 air_peek.ui()
 if armour.panel.visible:arrange(armour.panel,cmd)
 if air_peek.panel.visible:arrange(air_peek.panel,cmd)
 screen.queue_redraw()

func _physics_process(dt):
 if initialized:armour.after(dt)

func _paint():
 if not initialized or not is_instance_valid(cmd) or _menu():return
 var cam=cmd.game.view_camera()
 if not is_instance_valid(cam):return
 air_peek.paint(cam)
 var d=armour.selected()
 if d!=null:
  _rig_paint(cam,d)
  armour.paint(cam,d)

func near_vehicle(c,b,pos):
 var cam=c.game.view_camera()
 return is_instance_valid(cam) and _project(cam,b.global_position+Vector3.UP).distance_to(pos)<=55.

func _input(e):
 if not initialized:return
 if e is InputEventKey and e.pressed and not e.echo and e.alt_pressed and e.keycode==KEY_I:
  var c=cmd if is_instance_valid(cmd) else guest.command()
  var msg="No eligible battle"
  var current=get_tree().current_scene
  if not is_instance_valid(c) and ea.native_client(current):
   msg="Client replica | local vehicle simulation unavailable"
   current.command._note_now("PeekReturn 0.6.8 | "+msg)
  if is_instance_valid(c):
   msg="Client linked" if guest.connected else ("Client waiting for host" if Net.role==Net.Role.CLIENT else "Ready | select one tank or gunship")
   c._note_now("PeekReturn 0.6.8 | "+msg)
  var file=FileAccess.open("user://PeekReturn.log",FileAccess.WRITE)
  if file:file.store_line("0.6.8 | "+msg)
  return
 if not is_instance_valid(cmd) or _command()!=cmd or _menu():return
 if e is InputEventMouseButton and not e.pressed and suppressed_button==e.button_index:
  suppressed_button=0
  get_viewport().set_input_as_handled()
  return
 var d=armour.selected()
 if e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE:
  if drag!=0:_cancel_drag()
  elif d!=null and not armour.state(d).route.is_empty():armour.stop(d)
  else:return
  get_viewport().set_input_as_handled()
  return
 if not e is InputEventMouse:return
 if drag!=0:
  if d==null or d!=drawing_rig:
   _cancel_drag()
   return
  if e is InputEventMouseMotion:
   if queue_start.distance_to(e.position)>5:queue_start=Vector2.INF
   _rig_sample(e)
  elif e is InputEventMouseButton and not e.pressed and e.button_index==(MOUSE_BUTTON_LEFT if drag==RIG_PATH else MOUSE_BUTTON_RIGHT):
   _rig_sample(e)
   if snap!=null:armour.aim(d,POINT,armour.flat(d.global_position),snap.last,snap)
   elif drag==RIG_PATH:_rig_order(d)
   elif drag==RIG_POINT and _short_queue(e) and armour.append_native(d,tip):pass
   elif start.is_finite() and tip.is_finite():armour.aim(d,POINT if drag==RIG_POINT else BEARING,start,tip)
   _cancel_drag()
  get_viewport().set_input_as_handled()
  return
 if not e is InputEventMouseButton or not e.pressed or e.alt_pressed or e.meta_pressed:return
 var over=get_viewport().gui_get_hovered_control()
 if armour.over(e.position) or air_peek.over(e.position) or over is BaseButton or (over!=null and over.mouse_filter==Control.MOUSE_FILTER_STOP):return
 if air_peek.input(e):
  suppressed_button=MOUSE_BUTTON_RIGHT
  get_viewport().set_input_as_handled()
  return
 if d==null:return
 if e.button_index==MOUSE_BUTTON_RIGHT and (e.ctrl_pressed or e.shift_pressed):
  drag=RIG_POINT if e.shift_pressed else RIG_BEARING
  if e.shift_pressed:queue_start=e.position
 elif e.button_index==MOUSE_BUTTON_LEFT and (e.ctrl_pressed or (armour.state(d).peek and near_vehicle(cmd,d,e.position))):
  drag=RIG_PATH
 else:return
 drawing_rig=d
 _rig_sample(e)
 get_viewport().set_input_as_handled()

func _short_queue(e):
 return queue_start.is_finite() and queue_start.distance_to(e.position)<=5. and snap==null and tip.is_finite() and cmd.game.map.covers(tip) and not cmd.build_mode
func _project(cam,v):
 if not v.is_finite() or cam.is_position_behind(v):return Vector2.INF
 return cam.unproject_position(v)

func _line(cam,a,b,color,width=2.0):
 var left=_project(cam,a)
 var right=_project(cam,b)
 if left.is_finite() and right.is_finite():screen.draw_line(left,right,color,width,true)

func _arrow(cam,a,b,color):
 _line(cam,a,b,color,2.5)
 var x=_project(cam,a)
 var y=_project(cam,b)
 if x.is_finite() and y.is_finite() and x.distance_to(y)>10:
  var d=x.direction_to(y)
  screen.draw_colored_polygon(PackedVector2Array([y,y-d*12+d.orthogonal()*5,y-d*12-d.orthogonal()*5]),color)


class CoopGuest:
 extends Node
 var host
 var drawing
 var stroke=[]
 var pressed=false
 var last_cmd=0
 var crew_id=0
 func bind(h):
  host=h
  process_priority=16
  h.screen.draw.connect(_paint)
  process_mode=Node.PROCESS_MODE_ALWAYS

 func command(probe=false):
  if Net.role!=Net.Role.CLIENT or SoloSplit.is_child or ReplayPlay.active or ReplayPlay.running:return null
  var g=get_tree().current_scene
  if not is_instance_valid(g) or not g is Game:return null
  if not host.ea.guest_seat(g) and not (probe and Net.puppet() and host.ea._official(g,true,true)==3):return null
  if g.cfg.mode==MatchConfig.Mode.CAMPAIGN and not host.front.field(g):return null
  return g.command
 func blocked(c):
  if get_tree().paused or (is_instance_valid(host.center) and host.center.visible) or host.ea.modal() or ChatBox.typing or PlayLog.typing or Hotkeys.page_up:return true
  if c.game._menu_in_match or c.build_mode or c._picking!=null or c._aiming!=null or c._drone_aim or not c._dropping.is_empty() or c._placing!=CommandLayer.Placing.NONE:return true
  if c._strike or c._nuke or c.sf_aiming() or c.jdam_aiming() or c.jet_aiming() or c.shahed_aiming() or c.out_watching or MatchFinale.holds_orders(c.game):return true
  var field=get_viewport().gui_get_focus_owner()
  if field is LineEdit or field is TextEdit or is_instance_valid(FpvPilot.current) or HullAimTool.up(c):return true
  if is_instance_valid(c.game._unit_cam) and c.game._unit_cam.active():return true
  var p=TacticalPause.i
  return is_instance_valid(p) and (p._menu_up() or p._note_up() or p._help_up())

 func mine(c,b):
  if not is_instance_valid(b) or not (b is Soldier or b is Vehicle) or b.is_queued_for_deletion() or b.dead or b.team!=c.team or b.force!=c.force:return false
  if b is Vehicle:
   if is_instance_valid(b.heli):return connected and (caps&CAN_FLY)!=0 and _airframe(b,true) and not host.ea.driving(b) and c._mine(b)
   return host.enabled("armour") and b.net_puppet and not is_instance_valid(b.heli) and not host.ea.driving(b) and (b.is_tank() or b.is_ifv() or b.is_apc() or b.is_mrap() or b.digger!=null) and c._mine(b)
  if not host.enabled("solo") or b.downed or b.surrendered or b.bay_hidden:return false
  var m=b.brain
  return is_instance_valid(m) and m.net_stub and not b.retired and not m.is_queued_for_deletion() and is_instance_valid(m.squad) and c._mine(m) and not c._aboard_aircraft(m)

 func chosen(c):
  if c.selected_men.size()+c.selected_vehicles.size()!=1:return null
  var b
  if not c.selected_men.is_empty():
   var m=c.selected_men[0]
   if not is_instance_valid(m):return null
   b=m.body
  else:b=c.selected_vehicles[0]
  return b if mine(c,b) else null

 func pick(c,px):
  var cam=c.game.view_camera()
  if not is_instance_valid(cam):return null
  var best=CommandLayer.PICK_PIXELS
  var unit=null
  for m in c.my_men():
   if not is_instance_valid(m) or not mine(c,m.body) or not c._on_this_storey(m):continue
   var head=m.body.global_position+Vector3.UP*.9
   if cam.is_position_behind(head):continue
   var dist=px.distance_to(cam.unproject_position(head))
   if dist<best:
    unit=m.body
    best=dist
  return unit

 func take(c,b):
  if command()!=c or not mine(c,b) or not (b is Soldier) or blocked(c):return false
  c.select_units([b.brain],[],false)
  if chosen(c)!=b:return false
  if connected:return request(c,b,TAKE)>0
  if not c.set_direct(true):return false
  crew_id=b.get_instance_id()
  c._note_now("Co-op control")
  return true

 func send(c,b,points):
  if command()!=c or blocked(c) or chosen(c)!=b or not is_instance_valid(b) or points.is_empty():return 0
  var out=[]
  var last=b.global_position
  for pt in points:
   if not pt.is_finite() or not c.game.map.covers(pt):return 0
   if Vector2(pt.x-last.x,pt.z-last.z).length()<.7:continue
   out.append(pt)
   last=pt
  if out.is_empty():return 0
  var cap=mini(SoldierBrain.WAYPOINTS_MAX+1,10)
  # Drop the least significant bend first and keep the destination.
  while out.size()>cap:
   var best=INF
   var idx=0
   for i in range(out.size()-1):
    var a=out[i-1] if i>0 else b.global_position
    var loss=a.distance_to(out[i])+out[i].distance_to(out[i+1])-a.distance_to(out[i+1])
    if loss<best:
     idx=i
     best=loss
   out.remove_at(idx)
  if b is Soldier and not b.brain.direct_on and not take(c,b):return 0
  var ng=c.game.net_game.command
  var start=ng.orders_sent
  if b is Vehicle:c._order_vehicles_to(out[0])
  else:c._order_men_to(out[0])
  if start==ng.orders_sent:return 0
  for i in range(1,out.size()):
   if not c._net_send("_queue_move",[out[i]]):break
  var sent=ng.orders_sent-start
  c._note_now("Sent %d waypoints"%sent)
  return sent

 func clear():
  hover_track=null
  drawing=null
  stroke.clear()
  pressed=false
  drag_type=0
  mouse_button=0
  host.screen.queue_redraw()

 func sample(c,e):
  _magnet(c,e.position)
  var prev=c.stage_pointer
  c.stage_pointer=e.position
  var v=c._ground_under_mouse() if drawing is Vehicle else c._floor_under_mouse()
  if drawing is Soldier and v.is_finite() and v.y>=0:v=c._storey_target(v,true)
  c.stage_pointer=prev
  if not v.is_finite() or not c.game.map.covers(v):return
  if not start.is_finite():start=v
  tip=v
  if drag_type!=PATH:
   host.screen.queue_redraw()
   return
  if stroke.is_empty() or stroke[-1].distance_to(v)>1.35:
   if stroke.size()>=96:
    var keep=[]
    for i in range(0,stroke.size(),2):keep.append(stroke[i])
    stroke=keep
   stroke.append(v)
  elif e is InputEventMouseButton and not e.pressed:stroke[-1]=v
  host.screen.queue_redraw()

 # Both endpoints register this independent cooperative control channel.
 const CHANNEL=96
 const SIGN=0x46545803
 const HELLO=1
 const READY=2
 const ORDER=3
 const STATE=4
 const DENY=5
 const TAKE=0
 const PATH=1
 const SLICE=2
 const FIXED=3
 const WAIT_ON=4
 const PEEK_ON=5
 const PRIORITY=6
 const STOP=7
 const UNFACE=8
 const RELEASE=9
 const APPEND=10
 const QUERY=11
 const AIR_ENABLE=12
 const AIR_NEW=13
 const AIR_MORE=14
 const AIR_HOME=15
 const PILOTS=16
 const FLIGHT=6
 const ROSTER=7
 const CAN_FLY=8
 const CAN_TRACK=16
 const CAN_PILOTS=32
 const MAX_QUEUE=64
 const LIMIT=80
 var session
 var arena_id=0
 var token=0
 var seq=0
 var caps=0
 var connected=false
 var next_attempt=0
 var attempts=0
 var accepted={}
 var plans={}
 var by_object={}
 var views={}
 var requests={}
 var status_tick=0
 var packet_count=0
 var refused=0
 var lobby
 var split_held=false
 var lobby_check=0
 func _restore_split():
  if split_held:
   MpSplit.on=true
   split_held=false

 # The dedicated battle process has no local mod UI. Keep the host authoritative
 # in the original process for a Steam lobby whose seats currently say CO-OP.
 func _lobby_changed():
  var use=is_instance_valid(lobby) and lobby.in_lobby() and lobby.i_am_host() and lobby.i_am_owner() and not lobby.sandbox() and not lobby.royale() and not lobby.hunt()
  # Original single-process host path. Other lobby types need explicit opt-in.
  if use:use=lobby.mode()=="CO-OP" or (str(lobby.mode())!="" and host.local_host_opt_in)
  if use:
   if MpSplit.on:
    MpSplit.on=false
    split_held=true
  else:_restore_split()

 func _lobby():
  if lobby!=NetLobby.i:
   if is_instance_valid(lobby) and lobby.changed.is_connected(_lobby_changed):lobby.changed.disconnect(_lobby_changed)
   lobby=NetLobby.i
   if is_instance_valid(lobby):lobby.changed.connect(_lobby_changed)
  _lobby_changed()

 func _exit_tree():
  _restore_split()
  if is_instance_valid(lobby) and lobby.changed.is_connected(_lobby_changed):lobby.changed.disconnect(_lobby_changed)
  detach(false)

 func _packet(kind,t):
  var w=Net.packet(CHANNEL)
  w.put_u32(SIGN)
  w.put_u8(kind)
  w.put_u32(t)
  return w

 func _new_token():
  return 1+int(Time.get_ticks_usec()%2147483646)

 func _caps():
  return (1 if host.enabled("solo") else 0) | (2 if host.armour!=null and host.enabled("armour") else 0) | (4 if host.enabled("peek") else 0) | (CAN_FLY if host.air_peek!=null and host.enabled("air") else 0) | CAN_TRACK | (CAN_PILOTS if host.enabled("solo") else 0)

 func _peer(id,g):
  if id<=1 or not is_instance_valid(session) or session!=Net.session or Net.role!=Net.Role.HOST or session.stage!=Net.Stage.LIVE:return -1
  var seat=session.clients.get(id,{})
  if seat.get("stage",-1)!=Net.Stage.LIVE or seat.get("watching",false):return -1
  if g.net_game.team_of_peer(id)!=g.player_team:return -1
  var f=g.net_game.force_of_peer(id)
  if f<0 or f>=(1 if session.side_forces.is_empty() else int(session.side_forces[g.player_team])):return -1
  if not session.ai_forces.is_empty() and int(session.ai_forces[g.player_team]) & (1<<f):return -1
  return f

 func _eligible(g,b,f):
  if not is_instance_valid(b) or not (b is Vehicle or b is Soldier) or b.is_queued_for_deletion() or not b.is_inside_tree():return false
  if b.dead or b.team!=g.player_team or b.force!=f or f<0:return false
  if b is Vehicle:
   if is_instance_valid(b.heli):return _airframe(b,false)
   return host.enabled("armour") and host.armour!=null and not b.net_puppet and not is_instance_valid(b.heli) and (b.is_tank() or b.is_ifv() or b.is_apc() or (b.is_mrap() and b._mg!=null))
  if not host.enabled("solo") or b.retired or b.downed or b.surrendered or b.bay_hidden or b.carrier!=null:return false
  var m=b.brain
  return is_instance_valid(m) and not m.net_stub and not m.suspended and is_instance_valid(m.squad) and DirectControl.can(m) and not host.ea.possessed(b)

 func assigned(b):
  if not is_instance_valid(b) or by_object.is_empty():return false
  var p=by_object.get(b.get_instance_id())
  if p==null or not is_instance_valid(host.cmd) or not is_instance_valid(session) or session!=Net.session:return false
  var g=host.cmd.game
  return is_instance_valid(g) and p.body==b and p.f==_peer(p.peer,g) and _eligible(g,b,p.f)

 func _drop(id,release=true):
  var x=plans.get(id)
  if x==null:return
  by_object.erase(x.iid)
  plans.erase(id)
  var b=x.body
  if x.get("air",false):
   _clear_flight(x,release)
   return
  if x.hull:
   if host.armour==null:return
   var p=host.armour.plans.get(x.iid)
   if p==null:return
   if is_instance_valid(b) and not b.dead:
    if release and b.force==x.f and b.team==x.team and not host.ea.driving(b) and not p.cycle.is_empty():host.armour.stop(b)
    host.armour._forget(p,false)
    host.armour._release_picks(b)
   host.armour.plans.erase(x.iid)

 func _leave(peer):
  for id in plans.keys():
   if plans[id].peer==peer:_drop(id)
  accepted.erase(peer)

 func detach(release=true):
  if is_instance_valid(session) and session.handlers.get(CHANNEL)==_receive:session.handlers.erase(CHANNEL)
  for id in plans.keys():_drop(id,release)
  accepted.clear()
  by_object.clear()
  views.clear()
  requests.clear()
  if is_instance_valid(panel):panel.hide()
  if is_instance_valid(host) and is_instance_valid(host.screen):clear()
  if is_instance_valid(host) and host.ea!=null:host.ea._direct_confirmed=0
  session=null
  arena_id=0
  connected=false
  token=0
  caps=0
  seq=0
  selected_id=0
  attempts=0
  next_attempt=0
  status_tick=0
  crew_id=0
  pilot_pending=0
  hover_track=null
  if is_instance_valid(flight_panel):flight_panel.hide()

 func _wire(c,server,now):
  var aid=0
  if is_instance_valid(c) and is_instance_valid(c.game.arena):aid=c.game.arena.get_instance_id()
  if session!=null and (aid==0 or session!=Net.session or aid!=arena_id or not is_instance_valid(session) or session.handlers.get(CHANNEL)!=_receive):detach()
  if aid==0:return
  if session==null:
   if Net.Msg.values().has(CHANNEL) or Net.session.handlers.has(CHANNEL):return
   session=Net.session
   arena_id=aid
   session.handlers[CHANNEL]=_receive
   token=_new_token()
  if server:
   if now<status_tick:return
   status_tick=now+120
   for peer in accepted.keys():
    if _peer(peer,c.game)!=accepted[peer].f:_leave(peer)
   for id in plans.keys():
    var p=plans[id]
    if not is_instance_valid(p.body) or not assigned(p.body) or (not p.hull and (not host.orders.has(p.mid) or not p.body.brain.direct_on)) or (p.hull and not p.get("air",false) and not host.armour.plans.has(p.iid)):
     if accepted.has(p.peer):_status(p.peer,id,0,true)
     _drop(id)
    else:_status(p.peer,id,0)
  elif not connected and attempts<8 and now>=next_attempt:
   session.send(_packet(HELLO,token),1)
   attempts+=1
   next_attempt=now+950

 func _receive(peer,buf):
  if not is_instance_valid(session) or session!=Net.session or session.stage!=Net.Stage.LIVE or ReplayPlay.running or ReplayPlay.active:return
  if buf.get_available_bytes()<9 or buf.get_u32()!=SIGN:return
  var kind=buf.get_u8()
  var stamp=buf.get_u32()
  if not stamp:return
  var n=buf.get_available_bytes()
  if Net.role==Net.Role.CLIENT:
   if peer!=1:return
   var c=command(kind==READY and not connected)
   if not is_instance_valid(c) or not is_instance_valid(c.game.arena) or c.game.arena.get_instance_id()!=arena_id:return
   if kind==READY and n==5 and not connected and stamp==token:
    token=buf.get_u32()
    caps=buf.get_u8()
    connected=token!=0
    if connected and session.my_team==-1 and not session.has_meta("community_observer_room"):host.ea._direct_confirmed=arena_id
    selected_id=0
    c._note_now("PeekReturn | Co-op linked")
    print("[ATMC] COOP linked mask=",caps)
   elif connected and stamp==token:
    if kind in [DENY,STATE]:_reply(c,kind,buf,n)
    elif kind==FLIGHT:_read_flight(c,buf,n)
    elif kind==ROSTER:_read_roster(c,buf,n)
   return
  if Net.role!=Net.Role.HOST or not is_instance_valid(host.cmd) or host._seat_access!=2 or host._command()!=host.cmd:return
  var g=host.cmd.game
  if not is_instance_valid(g.arena) or g.arena.get_instance_id()!=arena_id:return
  var f=_peer(peer,g)
  if f<0:return
  var a=accepted.get(peer)
  var now=Time.get_ticks_msec()
  if kind==HELLO and n==0:
   if a!=null and a.client!=stamp:
    if now-a.since<1500:return
    _leave(peer)
    a=null
   if a==null:
    a={"client":stamp,"key":_new_token(),"f":f,"last":0,"period":now,"count":0,"since":now}
    accepted[peer]=a
   if a.f!=f:return
   var w=_packet(READY,stamp)
   w.put_u32(a.key)
   w.put_u8(_caps())
   session.send(w,peer)
   return
  if kind!=ORDER or a==null or stamp!=a.key or a.f!=f or n<11 or n>11+LIMIT*12:return
  if now-a.period>=1000:
   a.count=0
   a.period=now
  a.count+=1
  if a.count>48:return
  var sn=buf.get_u32()
  var id=buf.get_u32()
  var act=buf.get_u8()
  var arg=buf.get_u8()
  var count=buf.get_u8()
  var ref=act in [AIR_NEW,AIR_MORE] or (act==SLICE and arg==1)
  if sn<=a.last or count>LIMIT or n!=11+12*count+(4 if ref else 0) or act>PILOTS:return
  a.last=sn
  if act==PILOTS:
   if id==0 and count==0 and arg<=1 and host.enabled("solo") and now-a.get("pilot_at",-1000)>=100:
    a.pilot_at=now
    _roster(peer,g,f,sn,arg==1)
   return
  if id<=0:return
  var b=g.net_game.obj(id)
  if not _eligible(g,b,f):
   _deny(peer,sn,id,1)
   return
  if plans.has(id) and (plans[id].body!=b or plans[id].peer!=peer):
   _deny(peer,sn,id,2)
   return
  if act==QUERY:
   _status(peer,id,sn,not plans.has(id))
   return
  if get_tree().paused or NetPause.holds() or (b is Vehicle and host.ea.driving(b)):
   _deny(peer,sn,id,3)
   return
  if (act==PATH and count<1) or (act in [SLICE,FIXED] and count!=2) or (act==APPEND and count!=1) or (act not in [PATH,SLICE,FIXED,APPEND] and count!=0):return
  if arg>(3 if act==PRIORITY else 1):return
  var pts=[]
  for j in count:
   var p=Vector3(buf.get_float(),buf.get_float(),buf.get_float())
   if not p.is_finite() or absf(p.y)>250. or not g.map.covers(p):
    _deny(peer,sn,id,4)
    return
   pts.append(p)
  var target_id=buf.get_u32() if ref else 0
  var reason=0
  if b is Vehicle and is_instance_valid(b.heli):
   reason=_air_order(peer,g,f,id,b,act,arg,target_id)
  elif act>QUERY:reason=5
  else:
   var track=null
   if ref:
    var contact=g.net_game.obj(target_id)
    if not _armoured_enemy(contact,b.team):
     _deny(peer,sn,id,9)
     return
    track=Follow.new(contact)
    pts[1]=track.last
   reason=_run(peer,f,id,b,act,arg,pts,track)
  if reason!=0:_deny(peer,sn,id,reason)
  else:
   packet_count+=1
   _status(peer,id,sn,not plans.has(id))

 func _deny(peer,sn,id,why):
  refused+=1
  if refused<=4:print("[ATMC] COOP rejected order ",sn," reason=",why)
  var w=_packet(DENY,accepted[peer].key)
  w.put_u32(sn)
  w.put_u32(id)
  w.put_u8(why)
  session.send(w,peer)

 func _status(peer,id,sn,remove=false):
  var x=plans.get(id)
  if not remove and x!=null and x.get("air",false):
   _flight_state(peer,id,sn,x)
   return
  var state=[0,0,0,0,0]
  if not remove and x!=null:
   var p=host.armour.plans.get(x.iid) if x.hull else host.orders.get(x.mid)
   if p!=null:
    state=[1 | (2 if p.wait else 0) | (4 if x.hull and p.peek else 0) | (8 if p.held else 0),p.mode if x.hull else 0,p.aim if x.hull else p.kind,p.cycle.get("phase",0) if x.hull else 0,mini(255,p.route.size())]
    if sn==0 and x.last==state:return
    x.last=state
  var w=_packet(STATE,accepted[peer].key)
  w.put_u32(sn)
  w.put_u32(id)
  for k in state:w.put_u8(k)
  session.send(w,peer)


 func _run(peer,f,id,b,act,arg,pts,track=null):
  var hull=b is Vehicle
  if act==RELEASE:
   _drop(id)
   return 0
  if not hull:return 5
  if hull and (act==TAKE or (act==PEEK_ON and (not b.is_tank() or not host.enabled("peek")))):return 5
  if act in [FIXED,SLICE] and pts[0].distance_to(pts[1])<.12:return 4
  if hull and act in [PATH,APPEND] and (b.tracks_dead or b.factory_departing() or b.game.map.is_vehicle_blocked(pts[-1])):return 4
  var mid=0 if hull else b.brain.get_instance_id()
  var iid=b.get_instance_id()
  if not plans.has(id):
   if plans.size()>=128:return 6
   if not hull and host.orders.has(mid):return 2
   if hull and host.armour.plans.has(iid):
    var existing=host.armour.plans[iid]
    if existing.peek or existing.wait or not existing.route.is_empty() or existing.aim!=0 or existing.mode!=0:return 2
   var x={"peer":peer,"f":f,"team":b.team,"iid":iid,"mid":mid,"body":b,"hull":hull,"last":[]}
   by_object[iid]=x
   plans[id]=x
  if hull:return _vehicle(b,act,arg,pts,track)
  return 5

 func _vehicle(d,act,arg,pts,track=null):
  var a=host.armour
  var p=a.state(d)
  match act:
   PATH:
    var route=[a.flat(d.global_position)]
    for q in pts:
     if a.flat(q-route[-1]).length()>=1.35:route.append(a.flat(q))
    if route.size()>1 and route[-1].distance_to(a.flat(pts[-1]))<1.35:route.pop_back()
    route.append(a.flat(pts[-1]))
    if route.size()==2 and route[0].distance_to(route[-1])<.5:return 4
    if p.peek and (a.reverse(d,route,route[-1]) or route[-1].distance_to(route[0])<5.):return 7
    a.path(d,route)
    if p.route.is_empty():return 4
   APPEND:
    if p.route.is_empty():return _vehicle(d,PATH,arg,pts)
    var more=[p.route[-1]]
    if p.route.size()>=160 or not a._extend_route(d,more,pts[0]) or p.route.size()+more.size()>161:return 4
    p.route.append_array(more.slice(1))
    if (p.cycle.is_empty() and not p.held) or p.cycle.get("phase",0)==a.OUT:a._issue(p)
   SLICE,FIXED:
    a.aim(d,a.POINT if act==SLICE else a.BEARING,pts[0],pts[1],track)
   WAIT_ON:
    if arg and p.peek:
     if not p.cycle.is_empty():a.stop(d)
     p.peek=false
    p.wait=arg==1
    if not p.wait:
     a._unface(p)
     p.threats.clear()
    elif p.route.is_empty():a._native_order(p,true)
    p.scan=0.0
   PEEK_ON:
    if p.peek==(arg==1):return 0
    if not p.cycle.is_empty():a.stop(d)
    p.peek=arg==1
    if p.peek:
     p.wait=false
     a._unface(p)
     p.threats.clear()
     if p.route.is_empty():a._native_order(p,true)
     else:
      var route=[a.flat(d.global_position)]+p.route.slice(p.index)
      if route.size()<2 or a.reverse(d,route,route[-1]) or route[-1].distance_to(route[0])<5.:
       a.stop(d)
       return 7
      a.path(d,route)
   PRIORITY:
    if arg!=0 and int(d.get_meta(&"community_fire_priority",0))!=0:return 8
    a._unface(p)
    p.mode=arg
    p.scan=0.
    p.enemy=null
    p.threats.clear()
    a._release_picks(d)
   STOP:a.stop(d)
   UNFACE:
    p.aim=0
    p.track=null
    p.later.clear()
    a._save_aim(p)
    p.scan=0.
    p.defend=null
    a._release_picks(d)
  return 0

 func request(c,b,act,arg=0,pts=[],ref=0):
  if not connected or command()!=c or not mine(c,b) or not is_instance_valid(session) or session!=Net.session or pts.size()>LIMIT:return 0
  if act!=QUERY and (chosen(c)!=b or blocked(c)):return 0
  var id=int(c.game.net_game.id_of(b))
  if id<=0:return 0
  return _send_request(id,act,arg,pts,ref)

 func _send_request(id,act,arg,pts,ref=0):
  if requests.size()>=40:return 0
  seq+=1
  var w=_packet(ORDER,token)
  w.put_u32(seq)
  w.put_u32(id)
  w.put_u8(act)
  w.put_u8(arg)
  w.put_u8(pts.size())
  for v in pts:
   if not v.is_finite():return 0
   w.put_float(v.x)
   w.put_float(v.y)
   w.put_float(v.z)
  if ref>0:w.put_u32(ref)
  requests[seq]={"id":id,"act":act,"ref":ref,"at":Time.get_ticks_msec(),"pts":pts.duplicate()}
  session.send(w,1)
  return seq

 func _reply(c,kind,w,n):
  if (kind==DENY and n!=9) or (kind==STATE and n!=13):return
  var sn=w.get_u32()
  var id=w.get_u32()
  var r=requests.get(sn)
  if sn and (r==null or r.id!=id):return
  requests.erase(sn)
  if kind==DENY:
   var errors=["Order not executed","Wrong seat","Unit already controlled","Paused or under direct control","Check path or unit","Feature unavailable","Too many units","Plot at least 5 m forward","Clear other priority","Target unavailable","Check flight or ammo","Enable Range Peek","Queue full (64)"]
   c._note_now("PeekReturn · "+errors[mini(errors.size()-1,w.get_u8())])
   return
  var flags=w.get_u8()
  if not flags:
   views.erase(id)
   return
  var x=views.get(id,{"pts":[],"aim":[],"kind":0})
  x.wait=bool(flags&2)
  x.peek=bool(flags&4)
  x.held=bool(flags&8)
  x.mode=w.get_u8()
  x.kind=w.get_u8()
  x.phase=w.get_u8()
  x.left=w.get_u8()
  if r!=null:
   if r.act==PATH:x.pts=r.pts
   if r.act==APPEND:x.pts.append(r.pts[0])
   if r.act in [SLICE,FIXED,UNFACE]:
    x.aim=r.pts
    x.track=null
    if r.act==SLICE and r.ref>0:
     var t=c.game.net_game.obj(r.ref)
     if _armoured_enemy(t,c.team):x.track=Follow.new(t)
   if r.act==UNFACE:x.aim=[]
  if not x.left:x.pts=[]
  views[id]=x


 var panel
 var title
 var wait_btn
 var peek_btn
 var modes
 var selected_id=0
 var mouse_button=0
 var drag_type=0
 var down_at=Vector2.ZERO
 var tip=Vector3.INF
 var start=Vector3.INF
 var syncing=false

 func _button(row,label,act):
  var b=Button.new()
  b.text=label
  row.add_child(b)
  b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
  host._style(b)
  b.pressed.connect(_click.bind(act))
  return b

 func _ui():
  panel=PanelContainer.new()
  panel.name="CoopRemoteOrders"
  host.style_panel(panel)
  host.add_child(panel)
  var s=VBoxContainer.new()
  ground_panel=s
  panel.add_child(s)
  title=host._heading(s,"Smart Peek: right-click at least 5 m ahead. Shift + right-click enemy armour to track. Ctrl + left-drag for a route.")
  modes=OptionButton.new()
  s.add_child(modes)
  host._style(modes)
  for label in ["Game Default","Threat Vehicles First","All Vehicles First","Infantry First"]:modes.add_item(label)
  modes.item_selected.connect(_priority)
  var row=host._actions(s)
  wait_btn=_button(row,"Wait Until Clear",WAIT_ON)
  peek_btn=_button(row,"Smart Peek",PEEK_ON)
  row=host._actions(s)
  _button(row,"Cancel Aim",UNFACE)
  _button(row,"Stop Movement",STOP)
  _button(row,"Release",RELEASE)
  _cockpit()
  panel.hide()

 func _priority(value):
  if not syncing:_click(PRIORITY,value)

 func _click(act,arg=0):
  var c=command()
  if not is_instance_valid(c) or blocked(c):return
  var b=chosen(c)
  if b==null or c.game.net_game.id_of(b)!=selected_id:return
  var state=views.get(selected_id,{})
  if act==AIR_ENABLE:arg=0 if state.get("air",false) else 1
  if act==WAIT_ON:arg=0 if state.get("wait",false) else 1
  if act==PEEK_ON:arg=0 if state.get("peek",false) else 1
  request(c,b,act,arg)

 func _update_ui(c):
  if panel==null:_ui()
  var b=chosen(c)
  var air=b is Vehicle and is_instance_valid(b.heli)
  if b==null or blocked(c) or not connected or (b is Soldier and not (caps&1)) or (b is Vehicle and not (caps&(CAN_FLY if air else 2))):
   panel.hide()
   selected_id=0
   return
  var id=c.game.net_game.id_of(b)
  if id<=0:
   panel.hide()
   return
  if id!=selected_id:
   selected_id=id
   request(c,b,QUERY)
  var state=views.get(id,{})
  ground_panel.visible=not air
  flight_panel.visible=air
  if air:
   _show_flight(state)
   _place(c)
   return
  var hull=b is Vehicle
  modes.visible=hull
  syncing=true
  if hull and not modes.get_popup().visible:modes.select(state.get("mode",0))
  syncing=false
  peek_btn.visible=hull and b.is_tank() and bool(caps&4) and host.enabled("peek")
  host.lit(wait_btn,state.get("wait",false))
  host.lit(peek_btn,state.get("peek",false))
  var note=["Idle","Peeking","Aiming","Returning","Reload"][clampi(state.get("phase",0),0,4)]
  if state.get("held",false):note="Wait Until Clear"
  elif state.get("phase",0)==0 and state.get("left",0)>0:note="Moving"
  elif state.get("phase",0)==0 and not state.is_empty():note="Active"
  var kind=[""," · Watch"," · Bearing"][clampi(state.get("kind",0),0,2)]
  title.text=("Armour" if hull else "Infantry")+" · Co-op  "+note+kind
  if state.get("track")!=null:
   state.track.update()
   title.text=("Armour" if hull else "Infantry")+" · "+note+" · "+state.track.label()
  _place(c)

 func _place(c):
  panel.show()
  host.arrange(panel,c)

 func _process(_delta):
  var now=Time.get_ticks_msec()
  if now>=lobby_check:
   lobby_check=now+200
   _lobby()
  var server=Net.role==Net.Role.HOST and host._seat_access==2
  var c=host.cmd if server else command()
  if server and (not is_instance_valid(c) or host._command()!=c):c=null
  # A slow join may receive the default force table before HELLO. Only
  # negotiate in this state. No UI or orders until the host confirms it.
  if c==null and not connected and Net.role==Net.Role.CLIENT:
   var probe=command(true)
   if is_instance_valid(probe):
    _wire(probe,false,now)
    return
  if c!=null or session!=null:_wire(c,server,now)
  if server:return
  if not is_instance_valid(c):
   if is_instance_valid(panel):panel.hide()
   if pressed:clear()
   return
  for sn in requests.keys():
   if now-requests[sn].at>5000:requests.erase(sn)
  if pressed and ((drawing!=null and (not is_instance_valid(drawing) or chosen(c)!=drawing)) or blocked(c)):clear()
  if connected:_update_ui(c)
  if pressed or (is_instance_valid(panel) and panel.visible):host.screen.queue_redraw()

 func _input(e):
  if Net.role!=Net.Role.CLIENT:return
  if suppress_right and e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_RIGHT:
   suppress_right=false
   if not e.pressed:
    get_viewport().set_input_as_handled()
    return
  if not (e is InputEventMouseButton or (pressed and e is InputEventMouseMotion) or (e is InputEventKey and e.pressed and not e.echo and e.keycode==KEY_ESCAPE)):return
  var c=command()
  if not is_instance_valid(c) or blocked(c):return
  var b=chosen(c)
  if e is InputEventKey:
   if pressed:clear()
   elif connected and b!=null and views.has(c.game.net_game.id_of(b)):request(c,b,RELEASE)
   else:
    if not b is Soldier or b.get_instance_id()!=crew_id or not c.set_direct(false):return
    crew_id=0
   get_viewport().set_input_as_handled()
   return
  if pressed:
   if e is InputEventMouseButton and e.button_index!=mouse_button:return
   if is_instance_valid(drawing) and b==drawing:
    sample(c,e)
    if e is InputEventMouseButton and not e.pressed:
     if hover_track!=null:_track_send(c,b)
     elif drag_type==PATH:
      if connected:request(c,b,PATH,0,stroke)
      else:send(c,b,stroke)
     elif drag_type==SLICE and hover_track==null and down_at.distance_to(e.position)<=5. and tip.is_finite():request(c,b,APPEND,0,[tip])
     elif start.is_finite() and tip.is_finite():request(c,b,drag_type,0,[start,tip])
   if e is InputEventMouseButton and not e.pressed:clear()
  elif e is InputEventMouseButton and e.pressed and not e.meta_pressed:
   var over=get_viewport().gui_get_hovered_control()
   if over is BaseButton or (is_instance_valid(over) and over.mouse_filter==Control.MOUSE_FILTER_STOP) or (is_instance_valid(panel) and panel.visible and panel.get_global_rect().has_point(e.position)):return
   if b is Vehicle and is_instance_valid(b.heli) and not e.alt_pressed:
    if _air_click(c,b,e):
     suppress_right=true
     get_viewport().set_input_as_handled()
    return
   if e.button_index==MOUSE_BUTTON_LEFT and e.alt_pressed and not e.ctrl_pressed and not e.shift_pressed:
    var pick_b=pick(c,e.position)
    if not take(c,pick_b):return
    pressed=true
   elif b!=null and not e.alt_pressed and (e.ctrl_pressed or e.shift_pressed or (connected and b is Vehicle and views.get(c.game.net_game.id_of(b),{}).get("peek",false))):
    if connected and b is Vehicle and not e.ctrl_pressed and not e.shift_pressed and views.get(c.game.net_game.id_of(b),{}).get("peek",false):
     if e.button_index==MOUSE_BUTTON_RIGHT:
      if is_instance_valid(c._hover_attack_target()):return
      drag_type=PATH
     elif e.button_index==MOUSE_BUTTON_LEFT and host.near_vehicle(c,b,e.position):drag_type=PATH
     else:return
    elif e.button_index==MOUSE_BUTTON_LEFT and e.ctrl_pressed and not e.shift_pressed:drag_type=PATH
    elif e.button_index==MOUSE_BUTTON_RIGHT and connected and e.ctrl_pressed!=e.shift_pressed:drag_type=SLICE if e.shift_pressed else FIXED
    else:return
    pressed=true
    drawing=b
    down_at=e.position
    start=Vector3.INF
    tip=Vector3.INF
    sample(c,e)
   else:return
   mouse_button=e.button_index
  else:return
  get_viewport().set_input_as_handled()

 func _paint():
  if not pressed and (not connected or not is_instance_valid(panel) or not panel.visible):return
  var c=command()
  if not is_instance_valid(c):return
  var b=chosen(c)
  var cam=c.game.view_camera()
  if not is_instance_valid(cam) or b==null:return
  var x=views.get(c.game.net_game.id_of(b),{})
  if b is Vehicle and is_instance_valid(b.heli):
   if x.get("air",false):_draw_flight(c,cam,x)
   return
  var from=b.global_position+Vector3.UP
  if pressed and hover_track!=null:
   var point=hover_track.update()
   host._arrow(cam,start if start.is_finite() else from,point+Vector3.UP,host.LIME)
   host._mark(cam,hover_track,true)
   return
  var path=stroke if pressed and drag_type==PATH else x.get("pts",[])
  var at=from
  for pt in path:
   host._line(cam,at,pt+Vector3.UP,host.CYAN,2.5)
   at=pt+Vector3.UP
  if pressed and drag_type in [FIXED,SLICE] and start.is_finite() and tip.is_finite():
   host._arrow(cam,start+Vector3.UP,tip+Vector3.UP,host.GOLD)
  elif x.get("track")!=null:
   var tracked=x.track.update()
   if host.get_meta(&"vfc_line_source",0)!=b.get_instance_id():host._arrow(cam,from,tracked+Vector3.UP,host.GOLD)
   host._mark(cam,x.track)
  elif x.has("aim") and x.aim.size()==2:
   var t=x.aim[1]+Vector3.UP if x.kind==1 else from+(x.aim[1]-x.aim[0]).normalized()*7.
   host._arrow(cam,from,t,host.GOLD)


 # Fireline cooperative extensions, Helldiver-Panda. Only reference units
 # registered in the current match. No client edits to flight or ammunition.
 func _airframe(d,client):
  if host.air_peek==null or not host.enabled("air") or d.net_puppet!=client:return false
  var a=d.heli
  return is_instance_valid(a) and not a.unarmed and a.door_gun==null and (a.hellfires_max>0 or a.rockets_max>0) and a.state!=Helicopter.State.CRASHING

 func _armoured_enemy(v,team):
  return is_instance_valid(v) and v is Vehicle and not v.is_queued_for_deletion() and v.is_inside_tree() and v.is_visible_in_tree() and v.team>=0 and v.team!=team and not v.dead and (v.is_tank() or v.is_ifv() or v.is_apc() or v.is_mrap())

 func _air_target(g,i,d):
  if i<=0:return null
  var t=g.net_game.obj(i)
  if not is_instance_valid(t) or not (t is Vehicle or t is Soldier or t is Facility or t is Fob):return null
  if t.team<0 or t.team==d.team or t.is_queued_for_deletion() or not t.is_inside_tree() or not t.is_visible_in_tree():return null
  if t is Vehicle or t is Soldier:
   if t.dead:return null
  else:
   if t.hp<=0:return null
   t=StructureDamage.Target.new(t)
  return t if host.air_peek._visible(t) and d.can_attack(t) else null

 func _clear_flight(x,release):
  var air=host.air_peek
  if air==null:return
  var j=air.jobs.get(x.iid)
  var d=x.body
  if is_instance_valid(d):
   if d.has_meta(air.MODE):d.remove_meta(air.MODE)
   if release and j!=null and not d.dead and is_instance_valid(d.heli) and d.team==x.team and d.force==x.f and not host.ea.driving(d) and not air._busy(d) and air._owns(j):air._release(j)
  if j!=null:air._drop(j)

 func _air_order(peer,g,f,id,d,act,arg,ref):
  var air=host.air_peek
  var iid=d.get_instance_id()
  var j=air.jobs.get(iid)
  if act==AIR_ENABLE and arg==1:
   if plans.has(id):return 0
   if plans.size()>=128:return 6
   if j!=null or d.has_meta(air.MODE):return 2
   var x={"peer":peer,"f":f,"team":d.team,"iid":iid,"mid":0,"body":d,"hull":true,"air":true,"last":[]}
   by_object[iid]=x
   plans[id]=x
   d.set_meta(air.MODE,true)
   return 0
  if not plans.has(id):return 11
  if act in [AIR_ENABLE,RELEASE]:
   _drop(id)
   return 0
  if act==AIR_HOME:
   if j==null or j.back or air._busy(d) or not air._owns(j):return 10
   air._home(j)
   return 0
  if act not in [AIR_NEW,AIR_MORE]:return 5
  if act==AIR_MORE and j!=null and not j.back and j.targets.size()>=MAX_QUEUE:return 12
  var t=_air_target(g,ref,d)
  if not is_instance_valid(t):return 9
  if air._busy(d) or air._weapon(d.heli,t)==0:return 10
  return 0 if air.order(d,t,act==AIR_MORE,true) else 10

 func _flight_state(peer,id,sn,x):
  var d=x.body
  var j=host.air_peek.jobs.get(x.iid)
  var home=Vector3.ZERO
  var phase=7 if d.heli.state==Helicopter.State.LANDING else (8 if host.air_peek._busy(d) else 1)
  var kind=0
  var index=0
  var gap=0
  var ids=[]
  if j!=null:
   home=j.home
   if j.back:
    phase=6
    gap=roundi(host.air_peek._flat(d.global_position-home).length())
   else:
    kind=j.kind
    index=j.index
    phase=5 if kind==host.air_peek.POD and d.heli._ripple_left>0 else (4 if j.gap<=0. else (3 if j.slow else 2))
    gap=roundi(j.gap+j.reach)
    for q in range(j.index,j.targets.size()):
     var item=j.targets[q]
     var body=host.air_peek._body(item)
     ids.append(host.cmd.game.net_game.id_of(body) if is_instance_valid(body) else 0)
  # Quantize range and send only changes to the issuing peer.
  var summary=[phase,kind,index,home,gap,ids]
  if sn==0 and x.last==summary:return
  x.last=summary
  var w=_packet(FLIGHT,accepted[peer].key)
  w.put_u32(sn)
  w.put_u32(id)
  w.put_float(home.x)
  w.put_float(home.z)
  w.put_u16(clampi(gap,0,65535))
  for item in [phase,kind,index,ids.size()]:w.put_u8(item)
  for i in ids:w.put_u32(i)
  session.send(w,peer)

 func _read_flight(c,w,n):
  if n<22 or n>22+4*MAX_QUEUE:return
  var sn=w.get_u32()
  var id=w.get_u32()
  var r=requests.get(sn)
  if sn and (r==null or r.id!=id):return
  var x={"air":true,"home":Vector3(w.get_float(),0.,w.get_float()),"gap":w.get_u16(),"phase":w.get_u8(),"weapon":w.get_u8(),"index":w.get_u8(),"ids":[]}
  var count=w.get_u8()
  if n!=22+4*count or count+x.index>MAX_QUEUE or x.phase<1 or x.phase>8 or not x.home.is_finite():return
  requests.erase(sn)
  for j in count:x.ids.append(w.get_u32())
  if mine(c,c.game.net_game.obj(id)):views[id]=x


 func _roster(_peer,_g,_f,_sn,_all):pass
 func _read_roster(_c,_w,_n):pass
 var pilot_pending=0
 var flight_panel
 var ground_panel
 var flight_title
 var flight_enable
 var flight_return
 var flight_extra
 var suppress_right=false
 var hover_track
 var hover_pixel=Vector2.INF

 func _cockpit():
  flight_panel=VBoxContainer.new()
  panel.add_child(flight_panel)
  flight_title=host._heading(flight_panel,"Right-click targets. Shift + right-click adds another.")
  flight_extra=Label.new()
  host._style(flight_extra)
  flight_extra.clip_text=true
  flight_panel.add_child(flight_extra)
  var row=host._actions(flight_panel)
  flight_enable=_button(row,"Range Peek",AIR_ENABLE)
  flight_return=_button(row,"Return Now",AIR_HOME)
  flight_panel.hide()

 func _show_flight(x):
  var on=x.get("air",false)
  var phase=x.get("phase",0)
  host.lit(flight_enable,on)
  flight_return.disabled=phase<=1 or phase>=6
  var status=["Normal flight","Right-click target","Approach","Braking","Aiming","Salvo","Return","Landing","Busy"][phase]
  flight_title.text="Gunship · Co-op  "+status
  if phase in [0,1]:
   flight_extra.text="Right-click a target. Shift adds more." if not on else "One missile or salvo per target."
  elif phase>=7:flight_extra.text="Complete the current task before retargeting."
  elif phase==6:flight_extra.text="Return point: %d m"%x.gap
  else:
   flight_extra.text="%s  |  Target %d / %d   %d m"%["Missile" if x.weapon==1 else "Rocket",x.index+1,x.index+x.ids.size(),x.gap]

 func _air_click(c,b,e):
  if e.button_index!=MOUSE_BUTTON_RIGHT or e.alt_pressed or e.ctrl_pressed:return false
  var id=c.game.net_game.id_of(b)
  if not views.get(id,{}).get("air",false):return false
  var prev=c.stage_pointer
  c.stage_pointer=e.position
  var t=c._hover_attack_target()
  c.stage_pointer=prev
  if not is_instance_valid(t):return false
  var body=host.air_peek._body(t)
  if not is_instance_valid(body) or not (body is Vehicle or body is Soldier or body is Fob or body is Facility):return false
  var ref=c.game.net_game.id_of(body)
  if ref<=0:
   c._note_now("Target not yet synced.")
   return true
  if request(c,b,AIR_MORE if e.shift_pressed else AIR_NEW,0,[],ref)>0 and c._reticle!=null:c._reticle.fire(t)
  return true

 func _draw_flight(c,cam,x):
  if x.phase<=1 or x.phase>=7:return
  var screen=host.screen
  var home=host._project(cam,x.home)
  if home.is_finite():
   screen.draw_arc(home,11.,0.,TAU,24,host.CYAN,2.)
   screen.draw_circle(home,3.,host.CYAN)
  var marks={}
  for j in x.ids.size():
   var body=c.game.net_game.obj(x.ids[j])
   if not is_instance_valid(body) or not body is Node3D or not body.is_inside_tree() or not body.is_visible_in_tree():continue
   if body is Vehicle or body is Soldier:
    if body.dead or not host.air_peek._visible(body):continue
   if not marks.has(body):marks[body]=[]
   marks[body].append(j+x.index+1)
  for b in marks:
   var xy=host._project(cam,b.global_position+Vector3.UP*1.4)
   if not xy.is_finite():continue
   var slots=marks[b]
   var color=host.GOLD if slots[0]==x.index+1 else host.CYAN
   xy+=Vector2(16,-19)
   screen.draw_circle(xy,12.,Color(.04,.07,.08,.9))
   screen.draw_arc(xy,12.,0.,TAU,24,color,1.6,true)
   screen.draw_string(host.font,xy+Vector2(-12,5),str(slots[0]),HORIZONTAL_ALIGNMENT_CENTER,24,13,color)
   if slots.size()>1:screen.draw_string(host.font,xy+Vector2(14,5),"×%d"%slots.size(),HORIZONTAL_ALIGNMENT_LEFT,-1,14,color)

 func _magnet(c,pixel):
  if not connected or not (caps&CAN_TRACK) or drag_type not in [SLICE,PATH]:return
  if hover_track!=null and hover_pixel.distance_to(pixel)<2.:
   hover_track.update()
   return
  hover_track=null
  var prev=c.stage_pointer
  c.stage_pointer=pixel
  var v=c._enemy_vehicle_under_mouse()
  if _armoured_enemy(v,c.team) and c._pointer_on_hull(v) and c.game.net_game.id_of(v)>0:
   hover_track=Follow.new(v)
   hover_pixel=pixel
  c.stage_pointer=prev

 func _track_send(c,b):
  hover_track.update()
  var base=b.global_position if not start.is_finite() or start.distance_to(hover_track.last)<1.0 else start
  if not hover_track.seen:
   return request(c,b,SLICE,0,[base,hover_track.last])
  var ref=c.game.net_game.id_of(hover_track.unit)
  if ref<=0:return 0
  return request(c,b,SLICE,1,[base,hover_track.last],ref)



