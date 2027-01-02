extends Node
const CYAN=Color("55e4ea")
const GOLD=Color("ffc160")
const RED=Color("ff8189")
var canvas
var overlay
var panel
var stack
var header
var info
var status
var aa=""
var manual_aa={}
var fallback
var detected=""
var model_name=""
var next_probe=0
var unit
var camera
var bands=[]
var rows=[]
var choice={}
var switch_line
var contact
var active=-1
var conflict
var controller
var point=Vector3.INF
var pending={}
var timer=0.0
var last_id=0

var card_model=""
var card_state=""
var remembered
var source=""
var hud_nodes=[]
var refresh_hud=0
var slots=[]

func scan_hud(c,now):
 card_model=""
 card_state=""
 if now>=refresh_hud:
  refresh_hud=now+750
  hud_nodes.clear()
  var card=c.get("_dossier")
  var scope=card if card is Node and card.is_inside_tree() else get_tree().root
  for type in ["Label","RichTextLabel","Button"]:
   for node in scope.find_children("*",type,true,false):
    if not is_ancestor_of(node):hud_nodes.append(node)
  slots.clear()
  if local_test():
   for prop in unit.get_property_list():
    if prop.name in ["aa_target","_aa_target","air_target","_air_target","sam_target","_sam_target","radar_target","_radar_target","locked_target","_locked_target","aa_lock_target","_aa_lock_target"]:
     if prop.type in [TYPE_OBJECT,TYPE_NIL]:slots.append(prop.name)
 var size=get_viewport().get_visible_rect().size
 for node in hud_nodes:
  if not is_instance_valid(node) or not node.is_visible_in_tree():continue
  var pos=node.get_global_transform_with_canvas().origin
  if pos.x<0 or pos.x>size.x*0.33 or pos.y<size.y*0.50 or pos.y>=size.y:continue
  var word=(node.get_parsed_text() if node is RichTextLabel else node.text).strip_edges().to_upper()
  if word in ["LOCKED ON","LOCKING ON","ENGAGING","SEARCHING","RELOADING","IDLE","OUT OF AMMO"]:card_state=word.capitalize()
  if word in ["FLAKPANZER","GEPARD","FLAKPANZER GEPARD","KUB","2K12 KUB","2K12","SA-6 GAINFUL"]:card_model=air_defence(word)

var service
var pinned
var clear_button
var eat_release=false

func _mod_init(api):
 service=api

func local_test():
 return is_instance_valid(service) and service.has_method("is_online_mp") and not service.is_online_mp()

func clear_pin():
 pinned=null
 remembered=null
 timer=0
 if is_instance_valid(clear_button):clear_button.hide()
 if source=="Pinned":
  source=""
  contact=null
  overlay.queue_redraw()

func pick_at(c,pos):
 if not c.has_method("_hover_attack_target"):return null
 var old=c.stage_pointer
 c.stage_pointer=pos
 var found=c._hover_attack_target()
 c.stage_pointer=old
 return found

func pin_click(e):
 if e.button_index!=MOUSE_BUTTON_RIGHT:return false
 if not e.pressed:
  var consumed=eat_release
  eat_release=false
  return consumed
 eat_release=false
 if not e.shift_pressed or e.alt_pressed or e.ctrl_pressed or e.meta_pressed:return false
 if aa=="" or not panel.visible or not is_instance_valid(unit) or not is_instance_valid(camera):return false
 var g=get_tree().current_scene
 if selected(g)!=unit or get_tree().paused or g.get("_menu_in_match")==true:return false
 var c=g.command
 if c.get("build_mode")==true or c.get("_picking")!=null or c.get("_aiming")!=null or c.get("_drone_aim")==true:return false
 var focus=get_viewport().gui_get_focus_owner()
 if focus is LineEdit or focus is TextEdit:return false
 var ui=get_viewport().gui_get_hovered_control()
 if ui!=null and ui.mouse_filter!=Control.MOUSE_FILTER_IGNORE:return false
 if panel.get_global_rect().has_point(e.position):return false
 var candidate=pick_at(c,e.position)
 if not allowed(candidate):return false
 var same=is_instance_valid(pinned) and pinned==candidate
 clear_pin()
 if not same:pinned=candidate
 eat_release=true
 return true

func resolve_aa(c):
 if is_instance_valid(pinned):
  if live_contact(c,pinned):
   source="Pinned"
   return pinned
  clear_pin()
 else:pinned=null
 var hover=acquire(c)
 if local_test():return aa_contact(c,hover)
 source="Hover" if allowed(hover) else ""
 return hover if source!="" else null

func live_contact(c,target):
 if not allowed(target) or camera.is_position_behind(target.global_position):return false
 var screen=camera.unproject_position(target.global_position)
 if not get_viewport().get_visible_rect().has_point(screen):return false
 return pick_at(c,screen)==target

func aa_contact(c,hover):
 source=""
 if allowed(hover):
  remembered=hover
  source="Hover"
  return hover
 if not is_instance_valid(remembered):return null
 var matched=false
 for key in slots:
  var obj=unit.get(key)
  if not obj is Object or not is_instance_valid(obj):continue
  if obj==remembered or obj==remembered.get("heli") or obj.get("heli")==remembered:matched=true
  else:
   remembered=null
   return null
 if (not matched and (not slots.is_empty() or card_state not in ["Locked On","Engaging"])) or (card_state!="" and card_state not in ["Locked On","Engaging"]) or not live_contact(c,remembered):
  remembered=null
  return null
 source="Tracked" if matched else "Last hover"
 return remembered

var hud_layout

func dock_range(c):
 if is_instance_valid(controller) and controller.has_method("arrange_range"):
  controller.arrange_range(panel,c)
 else:
  hud_layout.place(c,null,panel)

func _ready():
 if Engine.has_meta("vfc020") and is_instance_valid(Engine.get_meta("vfc020")):
  set_process(false)
  set_process_input(false)
  return
 var layout_script=load(get_script().resource_path.get_base_dir().path_join("hud_layout.gd"))
 if layout_script==null or not layout_script.can_instantiate():
  set_process(false)
  set_process_input(false)
  push_error("Vehicle Fire Control: missing or invalid hud_layout.gd")
  return
 hud_layout=layout_script.new()
 Engine.set_meta("vfc020",self)
 canvas=CanvasLayer.new()
 canvas.layer=23
 add_child(canvas)
 overlay=Control.new()
 canvas.add_child(overlay)
 overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 overlay.mouse_filter=Control.MOUSE_FILTER_IGNORE
 overlay.draw.connect(paint)
 panel=PanelContainer.new()
 panel.hide()
 canvas.add_child(panel)
 _frame(panel)
 stack=VBoxContainer.new()
 panel.add_child(stack)
 stack.add_theme_constant_override("separation",2)
 var top=HBoxContainer.new()
 stack.add_child(top)
 header=Button.new()
 top.add_child(header)
 header.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 header.clip_text=true
 compact(header)
 header.toggle_mode=true
 header.button_pressed=true
 header.toggled.connect(fold)
 switch_line=Button.new()
 switch_line.toggle_mode=true
 compact(switch_line)
 switch_line.text="Line ON"
 switch_line.tooltip_text="Toggle target line"
 switch_line.button_pressed=true
 switch_line.toggled.connect(func(on):
  switch_line.text="Line ON" if on else "Line OFF"
  overlay.queue_redraw())
 clear_button=Button.new()
 compact(clear_button)
 clear_button.text="Unlock"
 clear_button.tooltip_text="Clear the local range marker"
 clear_button.pressed.connect(clear_pin)
 clear_button.hide()
 top.add_child(clear_button)
 top.add_child(switch_line)
 fallback=HBoxContainer.new()
 stack.add_child(fallback)
 for name_text in ["Gepard","Kub"]:
  var pick=Button.new()
  compact(pick)
  pick.size_flags_horizontal=Control.SIZE_EXPAND_FILL
  pick.text="Gepard 9–230 m" if name_text=="Gepard" else "Kub 44–260 m"
  pick.pressed.connect(_pick_aa.bind(name_text))
  fallback.add_child(pick)
 var automatic=Button.new()
 compact(automatic)
 automatic.text="Auto"
 automatic.pressed.connect(func():
  if is_instance_valid(unit):
   manual_aa.erase(unit.get_instance_id())
   next_probe=0
   timer=0)
 fallback.add_child(automatic)
 fallback.hide()
 info=label(Color("e0dacb"))
 for i in 3:
  var row=Button.new()
  compact(row)
  row.alignment=HORIZONTAL_ALIGNMENT_LEFT
  row.clip_text=true
  row.toggle_mode=true
  stack.add_child(row)
  row.toggled.connect(toggle.bind(i))
  row.tooltip_text="Select weapon range. Uncheck for automatic selection. No firing orders."
  rows.append(row)
 conflict=label(RED)
 conflict.text="Disable BattlefieldLoot for English PEEK"
 conflict.hide()
 status=label(Color("cfc7b5"))
 status.hide()
 print("[VFC] 0.3.6 ready")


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

func compact(b):
 _skin(b)

func label(tint):
 var l=Label.new()
 stack.add_child(l)
 l.modulate=tint
 l.clip_text=true
 l.add_theme_font_size_override("font_size",14)
 return l

func fold(on):
 info.visible=on
 status.visible=on and status.text!=""
 for i in rows.size():rows[i].visible=on and i<bands.size()
 overlay.queue_redraw()

func toggle(on,i):
 if i<bands.size() and is_instance_valid(unit):
  choice[unit.kind]=bands[i][0] if on else "Auto"
  timer=0
 overlay.queue_redraw()

func release_line():
 if is_instance_valid(controller) and controller.has_meta(&"vfc_line_source"):
  controller.remove_meta(&"vfc_line_source")

func _exit_tree():
 if Engine.has_meta("vfc020") and Engine.get_meta("vfc020")==self:Engine.remove_meta("vfc020")
 release_line()

func allowed(t):
 if not is_instance_valid(t) or not (t is Node3D) or not t.is_inside_tree() or t.is_queued_for_deletion() or not t.is_visible_in_tree():return false
 if t.get("dead")==true or t.get("team")==null or t.team<0 or t.team==unit.team:return false
 if aa=="":return t is Vehicle
 var heli=t.get("heli")
 if is_instance_valid(heli):return not heli.has_method("airborne") or heli.airborne()
 if t is Helicopter:return t.airborne()
 var script=t.get_script()
 if script==null:return false
 var tag=script.resource_path.get_file().get_basename().to_lower()
 if tag in ["jet","bomber","strike_plane","aircraft"]:return true
 return aa=="Gepard" and tag in ["fpv_drone","recon_drone","one_way_drone","quadcopter"]

func _pick_aa(model):
 if is_instance_valid(unit) and selected(get_tree().current_scene)==unit:
  manual_aa[unit.get_instance_id()]=model
  timer=0

func _utility(d):
 return d.kind in [Vehicle.Kind.AMMO,Vehicle.Kind.TRUCK,Vehicle.Kind.BRIDGE,Vehicle.Kind.EXCAVATOR]

func _generic_aa(d,title):
 if _utility(d):return false
 var names=[title,str(Vehicle.Kind.find_key(d.kind))]
 if d.has_method("label"):names.append(str(d.call("label")))
 for value in names:
  var key=value.to_upper().replace(" ","").replace("-","").replace("_","")
  if key in ["AA","AAA","AAGUN","AAMISSILE","AIRDEFENCE","AIRDEFENSE","ANTIAIR","ANTIAIRCRAFT","SAM","SPAA","SPAAG"]:return true
 return false

func _identify(d,title,c):
 var label_text=str(d.call("label")) if d.has_method("label") else ""
 var kind_key=str(Vehicle.Kind.find_key(d.kind))
 var names=[label_text,title,kind_key,str(d.name)]
 for candidate in names:
  var match_name=air_defence(candidate)
  if match_name!="":return match_name
 if _utility(d):return ""
 # Generic AA names sometimes share one kind. Read only the selected card.
 if not is_instance_valid(d.get("heli")) and not d.is_ifv() and not d.is_tank():
  var card=c.get("_dossier")
  if card is Control and card.is_visible_in_tree():
   for line in card.find_children("*","Label",true,false):
    if line.is_visible_in_tree():
     var match_name=air_defence(line.text)
     if match_name!="":return match_name
 return ""

func air_defence(title):
 title=str(title).to_upper().replace(" ","").replace("-","").replace("_","")
 if "GEPARD" in title or "FLAKPANZER" in title or "FLAKPZ" in title:return "Gepard"
 if "KUB" in title or "2K12" in title or "2P25" in title or "SA6GAINFUL" in title:return "Kub"
 return ""

func acquire(c):
 var hit=get_viewport().gui_get_hovered_control()
 if (hit==null or hit.mouse_filter==Control.MOUSE_FILTER_IGNORE) and c.has_method("_hover_attack_target"):
  var hovered=pick_at(c,get_viewport().get_mouse_position())
  if allowed(hovered):return hovered
 if aa!="":return null
 if is_instance_valid(controller) and controller.get("armour")!=null:
  var plan=controller.armour.plans.get(unit.get_instance_id(),{})
  if unit.get("net_puppet")==true and controller.get("guest")!=null:plan=controller.guest.views.get(controller.guest.selected_id,{})
  var follow=plan.get("track")
  if follow!=null and follow.seen and allowed(follow.unit):return follow.unit
 return null

func band(title,lo,hi,color,ref=false):
 if hi>lo and lo>=0:bands.append([title,lo,hi,color,ref])

func describe(d,title):
 bands.clear()
 if aa=="Gepard":
  band("AA guns",9,230,CYAN,true)
  return
 if aa=="Kub":
  band("Radar SAM",44,260,RED,true)
  return
 var air=d.get("heli")
 if is_instance_valid(air):
  if air.hellfires_max>0:band("Guided",Helicopter.HF_MIN,Helicopter.HF_MAX,RED)
  if air.rockets_max>0:band("Rockets",Helicopter.ROCKET_MIN,air.rocket_max,GOLD)
  if "APACHE" in title:band("Cannon",0,125,CYAN,true)
  elif "HIND" in title:band("Cannon",0,96,CYAN,true)
 elif d.is_ifv():
  band("Cannon",Vehicle.IFV_MIN_RANGE,d._mg_range(),CYAN)
  if "BMP" in title:band("100 mm",0,150,GOLD,true)
  band("ATGM",Vehicle.TOW_MIN_RANGE,Vehicle.tow_reach(),RED)
 elif d.is_tank():
  var reach=d.hull_reach()
  if contact is Vehicle:reach=Vehicle.ANSWER_REACH.of(d,contact,reach)
  band("Main vs armour",0,reach,GOLD)
 elif (d.is_apc() or d.is_mrap()) and is_instance_valid(d.get("_mg")):
  band("MG",0,d._mg_range(),CYAN)

func selected(g):
 if not is_instance_valid(g) or not (g is Game) or g.match_over:return null
 var c=g.command
 if not is_instance_valid(c) or c.spectating or g.cfg.spectator or g.cfg.backdrop:return null
 if c.selected_vehicles.size()!=1 or not c.selected_men.is_empty():return null
 var d=c.selected_vehicles[0]
 if not is_instance_valid(d) or d.dead or c.team!=d.team or not c._mine(d):return null
 return d

func _process(dt):
 timer-=dt
 if timer>0:return
 timer=0.05
 var g=get_tree().current_scene
 release_line()
 controller=get_tree().root.get_node_or_null("PeekReturnController")
 unit=selected(g)
 overlay.queue_redraw()
 if not is_instance_valid(unit):
  panel.hide()
  clear_pin()
  last_id=0
  pending.clear()
  return
 var id=unit.get_instance_id()
 if last_id!=id:
  pending.clear()
  status.text=""
  status.hide()
  clear_pin()
  refresh_hud=0
  last_id=id
  next_probe=0
  detected=""
 camera=g.view_camera()
 var names=Vehicle.KIND_NAME
 var title="VEHICLE"
 if names is Dictionary:title=str(names.get(unit.kind,"VEHICLE")).to_upper()
 elif unit.kind>=0 and unit.kind<names.size():title=str(names[unit.kind]).to_upper()
 var now_ms=Time.get_ticks_msec()
 if not _utility(unit) and not is_instance_valid(unit.get("heli")) and not unit.is_ifv() and not unit.is_tank():
  scan_hud(g.command,now_ms)
 else:
  card_model=""
  card_state=""
 if now_ms>=next_probe or title!=model_name:
  detected=_identify(unit,title,g.command)
  model_name=title
  next_probe=now_ms+500
 var before=aa
 aa=manual_aa.get(id,detected if detected!="" else card_model)
 if before!=aa:clear_pin()
 if not is_instance_valid(camera):
  clear_pin()
  contact=null
 elif aa!="":contact=resolve_aa(g.command)
 else:contact=acquire(g.command)
 clear_button.visible=is_instance_valid(pinned)
 describe(unit,title)
 var unknown=bands.is_empty()
 if unknown and not _generic_aa(unit,title):
  panel.hide()
  fallback.hide()
  active=-1
  contact=null
  point=Vector3.INF
  return
 var manual=manual_aa.has(id)
 fallback.visible=header.button_pressed and (unknown or manual)
 switch_line.visible=not unknown
 info.visible=header.button_pressed and not unknown
 panel.show()
 var caption=aa.to_upper() if aa!="" else title
 if aa=="Gepard":caption="GEPARD / FLAKPANZER"
 if manual:caption=aa.to_upper()+"  ·  MANUAL"
 header.text=("AA reference  ·  Choose model" if unknown else caption+"  /  RANGE")+"  "+("−" if header.button_pressed else "+")
 header.tooltip_text="Kind %s · %s"%[unit.kind,title]
 conflict.visible=get_tree().root.has_node("BattlefieldOrders")
 point=contact.global_position if is_instance_valid(contact) else Vector3.INF
 var dist=unit.global_position.distance_to(point) if point.is_finite() else INF
 info.text=("Target   %.1f m    ·    Distance only"%dist if point.is_finite() else ("Hover a visible air target" if aa!="" else "Hover or track an enemy vehicle"))
 if aa!="":
  var readout=card_state if card_state!="" else "Distance only"
  info.text=("%s %.1f m  ·  %s"%[source,dist,readout]) if point.is_finite() else "Shift + RMB to pin aircraft"
  info.tooltip_text="Shift + right-click a visible aircraft to pin its range. Repeat to clear. Pinned is a local marker only. Last hover follows the last visible aircraft, which may differ from the actual lock. Status is from the vehicle card."
 else:info.tooltip_text=""
 var preferred=choice.get(unit.kind,"Auto")
 active=-1
 for i in bands.size():
  var b=bands[i]
  if b[0]==preferred:active=i
 if active<0 and not unknown:
  active=0
  for i in bands.size():
   if dist>=bands[i][1] and dist<=bands[i][2]:
    active=i
    break
 if not unknown and aa=="" and is_instance_valid(controller):controller.set_meta(&"vfc_line_source",unit.get_instance_id())
 for i in rows.size():
  var row=rows[i]
  row.visible=i<bands.size() and header.button_pressed
  if i>=bands.size():continue
  var b=bands[i]
  var span=("%.0f–"%b[1] if b[1]>0 else "≤ ")+"%.0f m"%b[2]
  var gap=""
  if point.is_finite():
   if dist<b[1]:gap="too close"
   elif dist>b[2]:gap="+%.1f m"%(dist-b[2])
   else:gap="within"
  row.add_theme_font_size_override("font_size",13)
  row.text=("●  " if i==active else "○  ")+b[0]+"  "+span+(" [ref]" if b[4] else "")+"   "+gap
  row.tooltip_text=row.text+"\n"+("Skirmish reference. " if b[4] else "")+"Display only. Click again for auto."
  row.modulate=Color("cfe2e7") if b[3]==CYAN else (Color("f8dfa8") if b[3]==GOLD else Color("ffbfa6"))
  row.set_pressed_no_signal(i==active)
 dock_range(g.command)
 if not pending.is_empty() and Time.get_ticks_msec()>=pending.until:
  var now=flags(unit)
  var changes=[]
  for key in now:
   if pending.before.has(key) and pending.before[key]!=now[key]:changes.append(key+"="+str(now[key]))
  status.text="F observed  ·  %d flag changes"%changes.size()
  status.visible=header.button_pressed
  var msg=title+" | F | "+(", ".join(changes) if changes.size() else "No matching flag changes")
  print("[VFC] ",msg)
  var f=FileAccess.open("user://VehicleFireControl.log",FileAccess.WRITE)
  if f:f.store_line(msg)
  pending.clear()

func flags(d):
 var result={}
 for prop in d.get_property_list():
  if prop.type!=TYPE_BOOL and prop.type!=TYPE_NIL:continue
  var key=str(prop.name)
  for token in ["gun","fire","tow","missile","atgm","cannon","shoot","aim","weapon","hold","direct","_mg","shell"]:
   if token in key.to_lower():
    if d.get(key) is bool:result[key]=d.get(key)
    break
 return result

func _input(event):
 if event is InputEventMouseButton and pin_click(event):
  get_viewport().set_input_as_handled()
  return
 if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_F:
  if is_instance_valid(unit) and panel.visible and get_viewport().gui_get_focus_owner() is not LineEdit:
   pending={"before":flags(unit),"until":Time.get_ticks_msec()+350}

func paint():
 if not panel.visible or not switch_line.button_pressed or not is_instance_valid(unit) or not is_instance_valid(camera):return
 if not has_line():return
 var a=unit.global_position+Vector3.UP*0.65
 var b=contact.global_position+Vector3.UP*0.65
 if camera.is_position_behind(a) or camera.is_position_behind(b):return
 var x=camera.unproject_position(a)
 var y=camera.unproject_position(b)
 var weapon=bands[active]
 var dist=a.distance_to(b)
 if dist<weapon[1] or dist>weapon[2]:
  overlay.draw_dashed_line(x,y,weapon[3],1.0,6.0)
 else:overlay.draw_line(x,y,weapon[3],1.0,true)

func has_line():
 return switch_line.button_pressed and active>=0 and active<bands.size() and allowed(contact)
