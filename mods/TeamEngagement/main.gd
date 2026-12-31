extends Node
var api
var ink
var chip
var heading
var detail
const ACCENT=Color("f2e8cf")
const PIN_COLOUR=Color("f9d98d")
var crew
var target
var kind=""
var colour
var solid=false
var lines=true
var delay=0.0
var pinned
var owner_selection=[]
var right_held=false
var roles={}
var ranges={}

var logged={}
func log_once(line):
 if logged.has(line) or logged.size()>=120:return
 logged[line]=true
 var path="user://TeamEngagement-profile.txt"
 var f=FileAccess.open(path,FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
 if f:
  f.seek_end()
  f.store_line(line)
  f.close()

func constants(o):
 if not is_instance_valid(o):return {}
 var sc=o.get_script()
 if sc==null:return {}
 if not ranges.has(sc):ranges[sc]=sc.get_script_constant_map()
 return ranges[sc]

func roof_factor(m,b):
 var lib=constants(m).get("ROOF_REACH")
 if not lib is Script: return 0.0
 for fn in lib.get_script_method_list():
  if fn.name!="reach_k":continue
  var desc=[]
  for arg in fn.args:desc.append(str(arg.name)+"/"+str(arg.class_name)+"/"+type_string(arg.type))
  log_once("reach_k("+", ".join(desc)+")")
  if not (fn.flags & METHOD_FLAG_STATIC):return 0.0
  var args=[]
  for arg in fn.args:
   var cls=str(arg.class_name)
   var key=str(arg.name).to_lower()
   if cls=="Soldier":args.append(b)
   elif cls=="SoldierBrain":args.append(m)
   elif cls=="Game":args.append(game())
   elif arg.type==TYPE_VECTOR3 and key in ["at","pos","position","from","here"]:args.append(b.global_position)
   elif arg.type==TYPE_NIL and key in ["s","soldier","body"]:args.append(b)
   elif arg.type==TYPE_NIL and key=="brain":args.append(m)
   else:return 0.0
  var factor=lib.callv("reach_k",args)
  if (factor is int or factor is float) and is_finite(factor) and factor>=1.0:return float(factor)
 return 0.0

func profile(b):
 if b.get("on_gun") is Object and is_instance_valid(b.get("on_gun")):return ""
 var k=role(b)
 return k if k in ["ROCKET","MANPADS","ATGM"] else ""

var trace_count=0
var last_gate=""
var fallback_seen=false
var first_frame=true
var last_mode=""
func trace(msg):
 if trace_count>=400:return
 var f=FileAccess.open("user://TeamEngagement-input-018.txt",FileAccess.READ_WRITE if FileAccess.file_exists("user://TeamEngagement-input-018.txt") else FileAccess.WRITE)
 if f:
  f.seek_end()
  f.store_line("%d pid=%d instance=%d %s"%[Time.get_ticks_msec(),OS.get_process_id(),get_instance_id(),msg])
  f.close()
  trace_count+=1

func gate(reason):
 if reason!=last_gate:
  trace(reason)
  last_gate=reason
 return null

const GROUP="team_engagement_controllers"
var primary=false
var cancel_pin

func elect():
 if not is_inside_tree():return
 var nodes=get_tree().get_nodes_in_group(GROUP)
 var winner=null
 for n in nodes:
  if n.is_queued_for_deletion():continue
  if winner==null:winner=n
  if is_instance_valid(n.api):
   winner=n
   break
 for n in nodes:
  n.set_primary(n==winner)

func set_primary(active):
 set_process(active)
 set_process_input(active)
 if primary==active:return
 primary=active
 trace("primary" if active else "duplicate suspended")
 if not active:
  release_pin("controller suspended")
  right_held=false
  target=null
  if is_instance_valid(chip):chip.hide()
  if is_instance_valid(ink):ink.queue_redraw()
 else:
  delay=0

func _exit_tree():
 if is_in_group(GROUP):
  remove_from_group(GROUP)
  for n in get_tree().get_nodes_in_group(GROUP):
   n.call_deferred("elect")
   break

func _ready():
 add_to_group(GROUP)
 elect()
 trace("0.1.8 ready")
 call_deferred("ensure_hud")

func _mod_init(service):
 trace("0.1.8 init")
 api=service
 elect()
 ensure_hud()

func ensure_hud():
 if not primary or is_instance_valid(chip):return
 var layer=CanvasLayer.new()
 layer.layer=24
 add_child(layer)
 ink=Control.new()
 layer.add_child(ink)
 ink.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 ink.mouse_filter=Control.MOUSE_FILTER_IGNORE
 ink.draw.connect(paint)
 chip=PanelContainer.new()
 layer.add_child(chip)
 chip.hide()
 chip.custom_minimum_size.x=340
 var frame=StyleBoxFlat.new()
 frame.bg_color=Color("191611d8")
 frame.border_color=Color("bca88180")
 frame.set_border_width_all(1)
 frame.set_content_margin_all(5)
 frame.set_corner_radius_all(5)
 chip.add_theme_stylebox_override("panel",frame)
 var stack=VBoxContainer.new()
 stack.add_theme_constant_override("separation",3)
 chip.add_child(stack)
 var top=HBoxContainer.new()
 top.custom_minimum_size.y=25
 top.add_theme_constant_override("separation",3)
 stack.add_child(top)
 heading=Label.new()
 heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 top.add_child(heading)
 cancel_pin=Button.new()
 top.add_child(cancel_pin)
 cancel_pin.text="Cancel Pin"
 cancel_pin.custom_minimum_size.y=25
 cancel_pin.focus_mode=Control.FOCUS_NONE
 cancel_pin.mouse_filter=Control.MOUSE_FILTER_STOP
 cancel_pin.add_theme_color_override("font_color",Color("eee9dc"))
 cancel_pin.add_theme_color_override("font_pressed_color",Color("ffe5a6"))
 cancel_pin.add_theme_color_override("font_hover_pressed_color",Color("fff0c8"))
 for state in ["normal","hover","pressed","hover_pressed"]:
  var down=state.contains("pressed")
  var skin=StyleBoxFlat.new()
  skin.bg_color=Color("50432cd9" if down else ("443b2fc9" if state=="hover" else "100e0b95"))
  skin.border_color=Color("c6af71" if down else "a89d825e")
  skin.set_border_width_all(1)
  skin.set_corner_radius_all(3)
  skin.set_content_margin_all(3)
  skin.content_margin_left=5
  skin.content_margin_right=5
  cancel_pin.add_theme_stylebox_override(state,skin)
 cancel_pin.pressed.connect(clear_pin)
 cancel_pin.hide()
 detail=Label.new()
 detail.add_theme_color_override("font_color",ACCENT)
 stack.add_child(detail)
 for item in [chip,stack,top,heading,detail]:
  item.mouse_filter=Control.MOUSE_FILTER_IGNORE
 for item in [heading,detail,cancel_pin]:
  item.add_theme_font_size_override("font_size",13)
 trace("HUD created")

const RETRY_MS=750
var retry_start=-1

func release_pin(reason):
 retry_start=-1
 if not owner_selection.is_empty():trace("pin cleared: "+reason)
 pinned=null
 owner_selection=[]

func clear_pin():
 release_pin("button")
 target=null
 delay=0
 chip.hide()
 ink.queue_redraw()


func game():
 if not is_inside_tree():return gate("outside scene tree")
 if get_tree().paused:return gate("paused")
 var service=api
 if not is_instance_valid(service):
  service=get_node_or_null("/root/DefiladeSE")
  if not is_instance_valid(service):return gate("no API and no DefiladeSE root")
  if not fallback_seen:
   trace("using DefiladeSE root")
   fallback_seen=true
 if not service.has_method("is_online_mp"):return gate("missing online check")
 if not service.has_method("get_game"):return gate("missing game lookup")
 if service.is_online_mp()!=false:return gate("online or unknown network status")
 var g=service.get_game()
 if not is_instance_valid(g) or g.get("match_over")==true or g.get("_menu_in_match")==true:return gate("no active game")
 var sb=g.get("sandbox")
 if not is_instance_valid(sb) or not sb.has_method("fighting") or not sb.fighting():return gate("outside Sandbox fight")
 var c=g.get("command")
 if not is_instance_valid(c) or c.get("spectating")==true or c.get("build_mode")==true or not c.selected_vehicles.is_empty() or c.selected_men.is_empty():return gate("command or infantry selection unavailable")
 gate("active")
 return g

func role(b):
 var cls=b.get("cls")
 if not is_instance_valid(cls):return ""
 var sc=cls.get_script()
 if sc==null:return ""
 if not roles.has(sc):roles[sc]=sc.get_script_constant_map().get("Kind",{})
 var kinds=roles[sc]
 if not kinds is Dictionary:return ""
 return str(kinds.find_key(cls.get("kind")))

func usable(b):
 return is_instance_valid(b) and b is Node3D and b.is_inside_tree() and not b.is_queued_for_deletion() and b.get("dead")!=true and b.get("downed")!=true and b.get("bay_hidden")!=true

func own(c,m):
 if not is_instance_valid(m) or not c.has_method("_mine") or not c._mine(m):return null
 var b=m.get("body")
 if not usable(b) or b.get("team")!=c.get("team"):return null
 return b

func reach(obj,t,air):
 if not is_instance_valid(obj):return 0.0
 for method in obj.get_method_list():
  if method.name!="reach_at" or method.args.size()!=1:continue
  var arg=method.args[0]
  var value=t if air else t.global_position
  if kind!="ATGM" and not air and arg.type==TYPE_NIL and str(arg.name) not in ["p","at","pos","to","point"]:continue
  if arg.type!=TYPE_NIL and arg.type!=typeof(value):continue
  if air and str(arg.class_name) not in ["","Object","Node3D","Vehicle"]:continue
  var r=obj.call("reach_at",value)
  if (r is float or r is int) and r>0:return float(r)
 return 0.0

func team_reach(team):
 if not is_instance_valid(team):return 0.0
 for method in team.get_method_list():
  if method.name=="reach" and method.args.is_empty():
   var value=team.call("reach")
   if (value is int or value is float) and is_finite(value) and value>0:return float(value)
 return 0.0

func pick(c,pos):
 if not c.has_method("_hover_attack_target"):return null
 var old=c.stage_pointer
 c.stage_pointer=pos
 var t=c._hover_attack_target()
 c.stage_pointer=old
 if not usable(t) or not t.is_visible_in_tree() or t.get("team")==null or t.team<0 or t.team==c.team or not t.has_method("is_tank"):return null
 return t

func pin_failure(c):
 if not usable(pinned):return "target unavailable"
 if not pinned.is_visible_in_tree():return "target hidden"
 if c.selected_men.is_empty():return "selection empty"
 for m in c.selected_men:
  if not is_instance_valid(m) or not owner_selection.has(m):return "selection changed"
 var cam=c.game.view_camera()
 if not is_instance_valid(cam):return "no camera"
 if cam.is_position_behind(pinned.global_position):return "behind camera"
 var pos=cam.unproject_position(pinned.global_position)
 if not get_viewport().get_visible_rect().has_point(pos):return "off screen"
 var now=Time.get_ticks_msec()
 if retry_start>=0 and now-retry_start>=RETRY_MS:return "recheck timeout"
 var found=pick(c,pos)
 if found!=pinned:
  if not is_instance_valid(pinned.get("heli")):return "native target recheck failed"
  if pinned.get("team")==null or pinned.team<0 or pinned.team==c.team:return "invalid enemy team"
  if retry_start<0:
   retry_start=now
   trace("recheck started: "+("no eligible pick" if found==null else "different vehicle"))
 elif retry_start>=0:
  trace("same target recovered after %d ms"%(now-retry_start))
  retry_start=-1
 return ""

# Sample horizontal world movement, including vehicles crossing the line of sight.
# These thresholds filter position noise and do not represent game AI thresholds.
var motion_id=0
var motion_origin=Vector2.ZERO
var motion_start=0
var motion_seen=0
var motion_state="Checking"

func vehicle_motion(t,now):
 var pos=Vector2(t.global_position.x,t.global_position.z)
 if motion_id!=t.get_instance_id() or now-motion_seen>250:
  motion_id=t.get_instance_id()
  motion_origin=pos
  motion_start=now
  motion_state="Checking"
 motion_seen=now
 if pos.distance_to(motion_origin)>=0.10:
  motion_state="Moving"
  motion_origin=pos
  motion_start=now
 elif now-motion_start>=400:
  motion_state="Stopped"
  motion_origin=pos
  motion_start=now
 return motion_state

func inspect_team(c):
 crew=null
 target=null
 kind=""
 var t=null
 if not owner_selection.is_empty():
  var reason=pin_failure(c)
  if reason=="":
   t=pinned
   if c.selected_men.size()!=owner_selection.size():
    trace("pin retained: selection %d -> %d"%[owner_selection.size(),c.selected_men.size()])
    owner_selection=c.selected_men.duplicate()
  else:release_pin(reason)
 if t==null:
  var over=get_viewport().gui_get_hovered_control()
  if over==null or over.mouse_filter==Control.MOUSE_FILTER_IGNORE:t=pick(c,get_viewport().get_mouse_position())
 var air=false
 if t!=null and is_instance_valid(t.get("heli")):
  if not t.heli.has_method("airborne") or not t.heli.airborne():
   release_pin("airborne check failed")
   t=null
  else:air=true
 var best=INF
 var member=null
 for m in c.selected_men:
  var b=own(c,m)
  if b==null:continue
  var k=profile(b)
  if k=="":continue
  if t!=null and air!=(k=="MANPADS"):continue
  var d=b.global_position.distance_to(t.global_position) if t!=null and retry_start<0 else 0.0
  var rank=d+(100000 if k in ["LMG","HMG","MG_TEAM","MOUNTED","MORTAR"] else 0)
  if rank>=best:continue
  best=rank
  member=m
  crew=b
  kind=k
  target=t
 if crew==null:
  release_pin("no eligible launcher")
  return ""
 if retry_start>=0:
  target=null
  heading.text="MANPADS"
  heading.add_theme_color_override("font_color",ACCENT)
  return "Rechecking target…"
 var factor=roof_factor(member,crew)
 var roof=" · Roof" if factor>1 else (" · Roof ?" if factor==0 else "")
 log_once("%s factor=%.3f fire_reach=%s"%[kind,factor,str(member.get("fire_reach"))])
 if target!=null:best=crew.global_position.distance_to(target.global_position)
 var name_text="RPG" if kind=="ROCKET" else kind
 heading.text=name_text
 heading.add_theme_color_override("font_color",ACCENT)
 if not lines:return "Line off"
 if target==null:return ("Hover over an enemy helicopter" if kind=="MANPADS" else "Hover over an enemy vehicle")+roof
 var low=0.0
 var high=0.0
 var suffix=""
 var ready=true
 var motion=""
 colour=Color("52ddea")
 if kind=="MANPADS":
  high=reach(crew.get("manpads"),target,true)
  log_once("MANPADS factor=%.2f reach_at=%.1f"%[factor,high])
 elif kind=="ATGM":
  colour=Color("ff7772")
  low=32.0
  var team=crew.get("atgm_team")
  var values=constants(team)
  var base=values.get("REACH_GROUND",200.0)
  var cap=values.get("RANGE",460.0)
  var at=reach(team,target,false)
  var local=team_reach(team)
  high=at if at>0 else local
  if high<=0:
   high=base
   suffix=" ref"
  if factor>1.0 and is_equal_approx(float(high),float(base)):
   if local>base:
    high=local
   else:
    high=minf(cap,base*factor)
    suffix=" est"
  log_once("ATGM factor=%.2f reach_at=%.1f reach=%.1f display=%.1f%s"%[factor,at,local,high,suffix])
  if is_instance_valid(team) and team.get("deployed")==false:
   suffix+=" · Packed"
   ready=false
  if is_instance_valid(team) and team.get("missiles")==0:
   suffix+=" · Empty"
   ready=false
 elif kind=="ROCKET":
  colour=Color("ffa446")
  motion=vehicle_motion(target,Time.get_ticks_msec())
  var values=constants(member)
  low=values.get("ROCKET_MIN_RANGE",11.0)
  # Observed AT team estimates. Roof is an absolute estimate, applied once.
  high=180.0 if factor>1.0 else (90.0 if motion=="Stopped" else 58.0)
  suffix=" · "+motion+roof
  if crew.get("rockets")==0:
   suffix+=" · Empty"
   ready=false
 if kind!="ROCKET":suffix+=roof
 if is_instance_valid(pinned):
  if kind!="ROCKET" or motion!="Checking" or factor>1.0:
   observe(member,crew,target,best,high,suffix)
  heading.add_theme_color_override("font_color",PIN_COLOUR)
  name_text+="   ·   PINNED"
 heading.text=name_text+"     %.1f m"%best
 if high<=0:
  target=null
  return "Range unknown"+roof
 if is_instance_valid(pinned) and matched:colour=Color.GOLD
 solid=ready and best>=low and best<=high
 if kind=="ROCKET":
  if motion=="Checking" and factor<=1.0:
   solid=false
   return "Checking movement…"+roof+(" · Empty" if not ready else "")
  return "Est. %.0f–%.0f m"%[low,high]+suffix
 return "Range   %s%.1f m%s"%[("%.0f–"%low if low>0 else "≤ "),high,suffix]

func _input(e):
 if not primary:return
 if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_RIGHT:
  if not e.pressed:
   if right_held:get_viewport().set_input_as_handled()
   right_held=false
   return
  if not e.shift_pressed or e.ctrl_pressed or e.alt_pressed or e.meta_pressed or not lines:return
  trace("Shift+RMB received")
  var match_game=game()
  if match_game==null:
   trace("blocked: "+last_gate)
   return
  if match_game.command.get("_aiming")!=null:
   trace("aiming")
   return
  var over=get_viewport().gui_get_hovered_control()
  if over!=null and over.mouse_filter!=Control.MOUSE_FILTER_IGNORE:
   trace("UI under pointer")
   return
  var candidate=pick(match_game.command,e.position)
  if candidate==null:
   trace("no eligible vehicle at pointer")
   return
  var air=is_instance_valid(candidate.get("heli"))
  if air and (not candidate.heli.has_method("airborne") or not candidate.heli.airborne()):
   trace("not airborne")
   return
  for m in match_game.command.selected_men:
   var b=own(match_game.command,m)
   if b==null:continue
   var k=profile(b)
   if (air and k=="MANPADS") or (not air and k!="" and k!="MANPADS"):
    if pinned==candidate:
     release_pin("Shift+RMB")
    else:
     retry_start=-1
     pinned=candidate
     owner_selection=match_game.command.selected_men.duplicate()
     trace("pin set target=%d selection=%d"%[candidate.get_instance_id(),owner_selection.size()])
    right_held=true
    delay=0
    get_viewport().set_input_as_handled()
    return
  trace("no matching launcher")
  return
func _process(dt):
 if not primary:return
 if first_frame:
  trace("processing")
  first_frame=false
 if chip==null:ensure_hud()
 delay-=dt
 if delay>0:return
 delay=0.05
 var g=game()
 ink.queue_redraw()
 target=null
 if g==null:
  chip.hide()
  release_pin(last_gate)
  return
 var c=g.command
 var txt=inspect_team(c)
 var mode=kind+(" target" if target!=null else " idle")+" visible="+str(txt!="")
 if mode!=last_mode:
  trace(mode)
  last_mode=mode
 if txt=="":
  chip.hide()
  return
 show_range(txt,get_viewport().get_visible_rect().size,c)

func reserve(areas,widget):
 if is_instance_valid(widget) and widget is Control and widget.is_visible_in_tree():
  var box=widget.get_global_rect()
  if box.has_area():areas.append(box.grow(8))

func occupied(c,screen):
 # Reserve the map and the lower-right orders toggle even when drawn directly.
 var areas=[Rect2(screen.x-430,0,430,clampf(screen.y*0.26,230,320)),
  Rect2(screen.x-240,screen.y-170,240,170)]
 for key in ["_minimap","_mini_map","_build_panel","_build_menu","_unit_panel","_structure_panel","_base_panel","_dossier","_unit_roster","_squad_bar"]:
  var w=c.get(key)
  if is_instance_valid(w) and w is Control and w.size.x<screen.x*0.95:reserve(areas,w)
 for pair in [["vfc020","panel"],["vehicle_path_driver","box"]]:
  if Engine.has_meta(pair[0]):
   var driver=Engine.get_meta(pair[0])
   if is_instance_valid(driver):reserve(areas,driver.get(pair[1]))
 var peek=get_node_or_null("/root/PeekReturnController")
 if is_instance_valid(peek):
  for key in ["armour","air_peek"]:
   var driver=peek.get(key)
   if is_instance_valid(driver):reserve(areas,driver.get("panel"))
  for child in peek.get_children():
   if child is PanelContainer:reserve(areas,child)
 return areas

func dock(screen,dims,areas):
 var right=floor(screen.x-16-dims.x)
 var bottom=floor(screen.y-76-dims.y)
 var xs=[right]
 var ys=[bottom,64.0]
 for box in areas:
  xs.append(floor(box.position.x-dims.x))
  xs.append(ceil(box.end.x))
  ys.append(floor(box.position.y-dims.y))
  ys.append(ceil(box.end.y))
 xs.append(floor((screen.x-dims.x)/2))
 xs.sort()
 ys.sort()
 xs.reverse()
 ys.reverse()
 for x in xs:
  if x<8 or x>right:continue
  for y in ys:
   if y<64 or y>bottom:continue
   var candidate=Rect2(Vector2(x,y),dims)
   var clear=true
   for box in areas:
    if candidate.intersects(box):
     clear=false
     break
   if clear:return candidate.position
 return Vector2.INF

func show_range(txt,screen,c):
 detail.text=txt
 cancel_pin.visible=is_instance_valid(pinned)
 chip.show()
 chip.reset_size()
 var pos=dock(screen,chip.size,occupied(c,screen))
 if pos.is_finite():chip.position=pos
 else:chip.hide()

func paint():
 if not primary:return
 var g=game()
 if g==null:return
 var cam=g.view_camera()
 if not is_instance_valid(cam):return
 if not lines or not usable(crew) or not usable(target) or not target.is_visible_in_tree():return
 if cam.is_position_behind(crew.global_position) or cam.is_position_behind(target.global_position):return
 var p=cam.unproject_position(crew.global_position)
 var q=cam.unproject_position(target.global_position)
 if solid:ink.draw_line(p,q,colour,1,true)
 else:ink.draw_dashed_line(p,q,colour,1,5)

var matched=false
var last_state=""
var next_sample=0
var samples=0
var last_pin=0
var last_operator=0
func observe(m,b,t,d,limit,suffix):
 var state="unknown"
 matched=false
 if "attack_hull" in m:
  var hull=m.get("attack_hull")
  if hull==null:state="none"
  elif hull is Object and is_instance_valid(hull):
   matched=hull==t
   state="match" if matched else "other"
 var now=Time.get_ticks_msec()
 var order=m.get("order_kind")
 var info=kind+" hull="+state+" order="+(str(order) if order is int else "?")
 if kind=="ROCKET":
  info+=" estimated"+suffix
  suffix=""
 if kind=="MANPADS" and b.get("rockets") is int:info+=" body_rockets="+str(b.get("rockets"))
 var weapon=b.get("manpads" if kind=="MANPADS" else "atgm_team") if kind!="ROCKET" else b
 if is_instance_valid(weapon):
  for key in ["rockets","missiles","deployed"]:
   var v=weapon.get(key)
   if v is int or v is bool:info+=" "+key+"="+str(v)
 if samples<1800 and (now>=next_sample or last_state!=info or last_pin!=t.get_instance_id() or last_operator!=b.get_instance_id()):
  var file=FileAccess.open("user://TeamEngagement.txt",FileAccess.WRITE if samples==0 else FileAccess.READ_WRITE)
  if file:
   file.seek_end()
   if samples==0:file.store_line("TeamEngagement 0.1.8 | elapsed game process ms")
   if last_pin!=t.get_instance_id() or last_operator!=b.get_instance_id():file.store_line("New target or operator")
   file.store_line("%d %s %.1fm limit=%.1f%s"%[now,info,d,limit,suffix])
   file.close()
   samples+=1
   last_pin=t.get_instance_id()
   last_operator=b.get_instance_id()
   next_sample=now+250
   last_state=info
 return "Hull "+state
