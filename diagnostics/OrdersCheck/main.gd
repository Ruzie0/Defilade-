extends Node
# Sandbox metadata only. No commands, input capture, game property writes or networking.
const REPORT="user://OrdersCheck-0.3.1.txt"
const TERMS=["rpg","anti_tank","antitank","warhead","backblast","arming_distance","launch_min","launch_max","hmg","machine_gun","mortar","barrage","creep","range","reach","rotate","angle","direction","bearing","axis","pattern","spread","radius","atgm","sam_","manpad","stinger","spike","launcher","guided","missile","aircraft","weapon","rocket","javelin","fire_arc","_aim","azimuth","team_weapon","wheel","order","radial","classic","layout","command","formation","stance","rescu","reviv","medic","casual","supply","resup","crate","rearm","re_arm","ammo","grenade","smoke","suppress","bound","breach","posture","hold_fire","fire_mode","get_him","treat","heal","wound","squad","context","action_bar","ammo_box","replenish","pickup","pick_up","tactical","fire_rule","drop","unload","deploy","issue","stock","cargo","logistic","hand_out","dispense","deliver","fetch","carry","carried","transfer","load_box","munition","distribut","disembark","follow","attack","assault","secure","clear_build","blow_wall","return_fire","advance","flank","move","charge","retreat","cover","direct_control","special_order"]
const LABELS=["drop","drop ammo","drop crate","drop ammo crate","drop crates","drop supplies","drop ammunition","deploy crate","deploy ammo","unload","unload ammo","unload crate","unload crates","issue","issuing","issue ammo","distribute","rearm","re-arm","auto re-arm","preserve ammo","resupply","supply","follow","dismount","get him","revive","rescue","attack","assault","suppress","hold","return","return fire","fire free","bound","clear building","breach","secure","blow wall","smoke","grenade","rocket","tactical retreat","direct","field","go code","lens","crouch","stand","prone","free","advance"]
var last_selection=""
var pending_selection=""
var ui_seen={}

var api
var recorded={}
var clock=0.0
var delay=-1.0
var samples=0
var last_session=0
var event_name=""

func _mod_init(service):
 api=service

func _mod_unload():
 api=null

func sandbox_game():
 if api==null or not api.has_method("is_online_mp") or api.is_online_mp():return null
 var g=api.get_game()
 if not is_instance_valid(g) or g.get("sandbox")==null or g.get("match_over")==true:return null
 if not is_instance_valid(g.get("command")):return null
 return g

func _input(event):
 if event is InputEventKey and event.keycode==KEY_TAB and event.pressed and not event.echo:
  if sandbox_game()!=null:
   delay=0.16
   event_name="after TAB"
 if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
  var g=sandbox_game()
  if g!=null and not g.command.selected_men.is_empty():
   delay=0.28
   event_name="after left press"

func matches(value):
 var key=str(value).to_lower()
 for term in TERMS:
  if term in key:return true
 return false

func summarize(obj,role,out):
 if not is_instance_valid(obj):return
 var script=obj.get_script()
 if script==null:return
 var file=script.resource_path.get_file()
 var tag=role+" / "+file
 if recorded.has(tag):
  out.append("See earlier "+tag)
  return
 recorded[tag]=true
 out.append("\n["+tag+"]")
 for method in script.get_script_method_list():
  if matches(method.name):
   var args=[]
   for a in method.args:args.append(str(a.name))
   out.append("  "+str(method.name)+"("+", ".join(args)+")")
 for field in script.get_script_property_list():
  if matches(field.name):out.append("  field "+str(field.name))

func selection(c):
 var ids=[]
 for key in ["selected_vehicles","selected_men"]:
  var arr=c.get(key)
  if arr is Array:
   for u in arr:
    if is_instance_valid(u):ids.append(u.get_instance_id())
 return str(ids)

func button_info(n,out):
 if not n.is_visible_in_tree():return
 var label=n.text.strip_edges().to_lower().replace("_"," ")
 var tags=[]
 if label in LABELS:tags.append(label)
 elif label.begins_with("drop ") or label.begins_with("unload "):
  tags.append("drop/unload candidate")
 var callbacks=[]
 for link in n.get_signal_connection_list("pressed"):
  var cb=link["callable"]
  var method=str(cb.get_method())
  if matches(method):callbacks.append(method)
 if tags.is_empty() and callbacks.is_empty():return
 var line="Visible button | "+("disabled" if n.disabled else "enabled")+" | "+", ".join(tags)+" | "+", ".join(callbacks)
 if not ui_seen.has(line):
  out.append(line)
  ui_seen[line]=true

func scan_ui(parent,out,depth):
 if depth>16:return
 for n in parent.get_children():
  if n is Node3D or n==self:continue
  if n is Button:button_info(n,out)
  var script=n.get_script()
  if script!=null and matches(script.resource_path.get_file()):
   var key=script.resource_path
   if not ui_seen.has(key):
    summarize(n,"UI",out)
    ui_seen[key]=true
   if n is CanvasItem and n.is_visible_in_tree() and not ui_seen.has("on/"+key):
    out.append("Visible UI script "+script.resource_path.get_file())
    ui_seen["on/"+key]=true
  scan_ui(n,out,depth+1)

func inspect_vehicle(v,out):
 var model="unidentified"
 if v is Vehicle:
  var names=Vehicle.KIND_NAME
  if names is Dictionary:model=str(names.get(v.kind,model))
  elif v.kind>=0 and v.kind<names.size():model=str(names[v.kind])
 out.append("Selected vehicle type | "+model)
 summarize(v,"Vehicle",out)
 for prop in v.get_property_list():
  var key=str(prop.name)
  if prop.type!=TYPE_OBJECT or not matches(key):continue
  var obj=v.get(key)
  if obj is Object and is_instance_valid(obj):summarize(obj,"Component "+key,out)

func details(item,tag,out):
 if not item is Object or not is_instance_valid(item):return
 var sc=item.get_script()
 if sc==null:return
 summarize(item,tag,out)
 var constants=sc.get_script_constant_map()
 for k in constants:
  var value=constants[k]
  if k=="Kind" and value is Dictionary and item.get("kind") is int:
   out.append(tag+" kind "+str(value.find_key(item.get("kind"))))
  if not matches(k):continue
  if typeof(value) in [TYPE_FLOAT,TYPE_INT,TYPE_BOOL]:
   out.append(tag+" constant "+str(k)+"="+str(value))
  elif value is Script:
   var nested=value.get_script_constant_map()
   for key in nested:
    var v=nested[key]
    if matches(key) and typeof(v) in [TYPE_FLOAT,TYPE_INT]:
     out.append(str(k)+"."+str(key)+"="+str(v))
   for method in value.get_script_method_list():
    if matches(method.name):out.append(str(k)+"."+str(method.name))
 for prop in sc.get_script_property_list():
  var key=str(prop.name)
  if not matches(key) and key!="kind":continue
  var val=item.get(key)
  if typeof(val) in [TYPE_BOOL,TYPE_FLOAT,TYPE_INT]:
   out.append(tag+" "+key+"="+str(val))
  elif val is Dictionary:
   out.append(tag+" "+key+" keys "+str(val.keys().filter(func(a):return a is String or a is StringName)))
  elif val is Object and is_instance_valid(val) and key!="body" and key!="squad":
   summarize(val,tag+"."+key,out)

func teams(c,out):
 details(c,"Command",out)
 var men=c.get("selected_men")
 if not men is Array:return
 for i in men.size():
  var m=men[i]
  if not m is Object or not is_instance_valid(m):continue
  var body=m.get("body")
  if not body is Object or not is_instance_valid(body):continue
  out.append("Member "+str(i+1))
  details(m,"Crew",out)
  details(body,"Soldier",out)
  details(body.get("cls"),"Class",out)
  if i==0:details(m.get("squad"),"Squad",out)

func capture(g,stage):
 var c=g.get("command")
 var out=["\nOrders Check 0.3.1 | "+stage+" | "+Time.get_datetime_string_from_system()]
 if last_session!=g.get_instance_id():
  recorded.clear()
  last_session=g.get_instance_id()
 for action in InputMap.get_actions():
  if matches(action) and not recorded.has("action/"+str(action)):
   recorded["action/"+str(action)]=true
   out.append("Action "+str(action))
  for binding in InputMap.action_get_events(action):
   if binding is InputEventKey and (binding.keycode==KEY_TAB or binding.physical_keycode==KEY_TAB):
    out.append("TAB binding "+str(action))
 teams(c,out)
 summarize(g,"Game",out)
 for key in ["_wheel","_order_wheel","_command_wheel","_orders","_radial","_squad_bar","_dossier","_unit_roster"]:
  var item=c.get(key)
  if item is Node:summarize(item,key,out)
 var vehicles=c.get("selected_vehicles")
 if vehicles is Array and vehicles.size()==1 and is_instance_valid(vehicles[0]):inspect_vehicle(vehicles[0],out)
 var men=c.get("selected_men")
 if men is Array and not men.is_empty() and men[0] is Object:
  var member=men[0]
  summarize(member,"Selected infantry",out)
  for field in ["body","squad","brain"]:
   var item=member.get(field)
   if item is Object:summarize(item,field,out)
 ui_seen.clear()
 scan_ui(g,out,0)
 if c is Node and c!=g and not g.is_ancestor_of(c):scan_ui(c,out,0)
 last_selection=selection(c)
 pending_selection=last_selection
 var f=FileAccess.open(REPORT,FileAccess.READ_WRITE if FileAccess.file_exists(REPORT) else FileAccess.WRITE)
 if f:
  f.seek_end()
  f.store_line("\n".join(out))
  f.close()
  print("[Orders Check] ",ProjectSettings.globalize_path(REPORT))
  samples+=1

func _process(dt):
 if api==null or samples>=40:return
 clock-=dt
 if delay>=0:
  delay-=dt
  if delay>0:return
  delay=-1.0
  var game=sandbox_game()
  if game!=null:capture(game,event_name)
  return
 if clock>0:return
 clock=0.35
 var g=sandbox_game()
 if g==null:return
 if last_session!=g.get_instance_id():
  capture(g,"Sandbox")
  return
 var sig=selection(g.get("command"))
 if sig!=pending_selection:
  pending_selection=sig
 elif sig!=last_selection:
  if sig=="[]":last_selection=sig
  else:capture(g,"selection settled")
