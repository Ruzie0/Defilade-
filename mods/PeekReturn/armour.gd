# PeekReturn 0.6.8 | Modified from Tactical Takeover 1.1.1 by Helldiver-Panda. See credits.
extends Node
# Opt-in, per vehicle. Native movement, fire, damage, guidance and ammunition stay in charge.
const LOW_SPEED=1.5
const STOCK_SPREAD_LIMIT=0.6
const PEEK_STOP=0.1
const PEEK_CRAWL=1.12
const PEEK_AIM_REMAIN=0.60
var game_source
const STOCK=0
const THREATS=1
const HULLS=2
const MEN=3
const POINT=1
const BEARING=2
const ARC=.8660254
const LABELS=["Game Default","Threat Vehicles First","All Vehicles First","Infantry First"]
var h
var plans={}
var panel
var title
var pick
const OUT=1
const FIRE=2
const BACK=3
const HOME=4
var face_box
var peek_box
var wait_box
var clear_btn
var bound
var masked=[]
var watch=[]

func setup(host):
 h=host
 process_physics_priority=-120
 var l=h
 panel=PanelContainer.new()
 h.style_panel(panel)
 h.add_child(panel)
 panel.name="ArmourOrders"
 var stack=VBoxContainer.new()
 stack.add_theme_constant_override("separation",3)
 panel.add_child(stack)
 title=h._heading(stack,"Smart Peek: right-click at least 5 m ahead. Shift + right-click enemy armour to track. Ctrl + left-drag for a route.")
 face_box=l._widget(title.get_parent(),Button.new())
 face_box.toggle_mode=true
 face_box.text="Hull ON"
 face_box.tooltip_text="Turn front armour toward tracked armour, an aim point or a firing target while stopped. Movement takes priority."
 face_box.toggled.connect(_toggle_hull)
 var row=h._actions(stack)
 pick=l._widget(row,OptionButton.new())
 pick.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 pick.size_flags_stretch_ratio=1.8
 for name_text in LABELS:pick.add_item(name_text)
 pick.tooltip_text="Choose which targets to engage first. Threats ranks combat vehicles above infantry, then support vehicles."
 pick.item_selected.connect(_mode)
 wait_box=l._widget(row,Button.new())
 wait_box.toggle_mode=true
 wait_box.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 wait_box.text="Wait Until Clear"
 wait_box.tooltip_text="Stop for matching threats. Resume when clear. Disables Smart Peek."
 wait_box.toggled.connect(_wait)
 row=h._actions(stack)
 peek_box=l._widget(row,Button.new())
 peek_box.toggle_mode=true
 peek_box.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 peek_box.text="Smart Peek"
 peek_box.tooltip_text="Right-click at least 5 m ahead. Shoot, reverse, reload and repeat. Disables Wait Until Clear."
 peek_box.toggled.connect(_peek)
 clear_btn=l._button(row,"Cancel Aim",_clear)
 clear_btn.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 l._button(row,"Stop Movement",_stop).size_flags_horizontal=Control.SIZE_EXPAND_FILL
 panel.hide()
 print("[Armour] adaptive PEEK 0.12.0")

func valid(d):
 if not h.enabled("armour"):return false
 return is_instance_valid(d) and not d.is_queued_for_deletion() and not d.dead and not d.net_puppet and h.owns(d) and (d.is_tank() or d.is_ifv() or d.is_apc() or (d.is_mrap() and d._mg!=null))

func _executing(d):
 return valid(d) or (h.guest!=null and h.guest.assigned(d))

func selected():
 if not is_instance_valid(h.cmd) or h.cmd.selected_vehicles.size()!=1 or not h.cmd.selected_men.is_empty():return null
 var d=h.cmd.selected_vehicles[0]
 return d if valid(d) and not h.ea.driving(d) else null

func state(d):
 var id=d.get_instance_id()
 if not plans.has(id):
  plans[id]={"d":d,"move_stamp":d.get_meta(&"his_alone_ms",-1),"native_move":false,"mode":STOCK,"wait":false,"aim":0,"track":null,"value":Vector3.ZERO,"later":[],"route":[],"index":1,"peek":false,"cycle":{},"face":Vector3.INF,"face_id":0,"face_grace":0.0,"threats":{},"rev":false,"held":false,"clear_t":0.0,"scan":0.0,"enemy":null,"defend":null,"hit":d.hit_by_ms}
 return plans[id]

func reset():
 after(0)
 for p in plans.values():_unface(p)
 plans.clear()
 bound=null
 panel.hide()
 pick.get_popup().hide()

func suspend_orders(all_orders):
 for p in plans.values():
  var d=p.d
  if not all_orders and not p.peek:continue
  p.peek=false
  if not is_instance_valid(d) or d.dead or d.is_queued_for_deletion():continue
  if not h.owns(d) or h.ea.driving(d):
   _forget(p,false)
   continue
  if not p.cycle.is_empty() or (all_orders and not p.route.is_empty() and not d.attacking()):
   stop(d)
  _release_picks(d)
 if all_orders:
  if is_instance_valid(h.cmd):
   for d in h.cmd.game.vehicles:
    if not is_instance_valid(d) or not d.has_meta(&"peekreturn_drawn") or not h.owns(d):continue
    if not h.ea.driving(d) and (d.on_road_run() or not d.route_queue.is_empty()):d.cancel_orders()
    d.remove_meta(&"peekreturn_drawn")
  reset()
 peek_box.set_pressed_no_signal(false)

func _mode(i):
 if not is_instance_valid(bound) or bound!=selected():return
 var p=state(bound)
 # Yield the package target selector only for a vehicle given a custom priority here.
 if i!=STOCK and int(bound.get_meta(&"community_fire_priority",0))!=0 and Engine.has_meta("community_gun_priority"):
  var assign=Engine.get_meta("community_gun_priority")
  if assign is Callable and assign.is_valid():assign.call(bound,0)
 if i!=STOCK and int(bound.get_meta(&"community_fire_priority",0))!=0:
  p.mode=STOCK
  p.enemy=null
  p.threats.clear()
  pick.select(STOCK)
  h._say("Clear the other targeting priority first.")
  return
 p.threats.clear()
 _unface(p)
 p.mode=i
 p.scan=0.0
 p.enemy=null
 _release_picks(bound)

func _wait(on):
 if not is_instance_valid(bound) or bound!=selected():return
 var p=state(bound)
 if on and p.peek:
  peek_box.set_pressed_no_signal(false)
  _peek(false)
 p.wait=on
 if on and p.route.is_empty():_native_order(p,true)
 if not on:
  _unface(p)
  p.threats.clear()
 p.scan=0.0

func _peek(on):
 if on and not h.enabled("peek"):return
 if not is_instance_valid(bound) or bound!=selected() or not bound.is_tank():return
 var p=state(bound)
 if p.peek==on:return
 if not p.cycle.is_empty():stop(bound)
 p.peek=on
 if on:
  wait_box.set_pressed_no_signal(false)
  _wait(false)
  if p.route.is_empty():
   _native_order(p,true)
   return
  if not p.route.is_empty():
   # Reuse the remaining outward stroke, even when planned in tactical pause.
   var route=[flat(bound.global_position)]+p.route.slice(p.index)
   var steps=p.later.duplicate(true)
   var offset=p.index-1
   if reverse(bound,route,route[-1]) or route[0].distance_to(route[-1])<5.0:
    stop(bound)
    h._say("Plot at least 5 m forward.")
    return
   path(bound,route)
   if not p.cycle.is_empty():
    for o in steps:o.i-=offset
    p.later=steps
    p.cycle.steps=steps.duplicate(true)

func _toggle_hull(on):
 if not is_instance_valid(bound) or bound!=selected():return
 var p=state(bound)
 p.front=on
 if not on:_unface(p)

func _clear():
 if not is_instance_valid(bound) or bound!=selected():return
 var p=state(bound)
 _unface(p)
 p.aim=0
 p.track=null
 p.later.clear()
 _save_aim(p)
 p.scan=0.0
 p.defend=null
 _release_picks(bound)

func _release_picks(d):
 d._pick_cd=0.0
 d._hull_pick_cd=0.0
 d._mg_hold=0.0
 d._struct_cd=0.0
 if d.apc_gun!=null:d.apc_gun._look_t=0.0

func _stop():
 if is_instance_valid(bound) and bound==selected():stop(bound)

# HullDirect.ordered stores the final waypoint and tick() tries to park there
# again once the vehicle brakes. Release only that parking request, just as
# Command._stop_hull does. Keep player control, smoke and shell orders intact.
func _clear_parking(d):
 if d.hull_direct!=null:d.hull_direct.spot=Vector3.INF

func _brake(d):
 d.stop()
 _clear_parking(d)

func stop(d):
 var p=state(d)
 _forget(p)
 d.cancel_orders()
 _clear_parking(d)
 d._lane_back=false

func _unface(p):
 if p.face!=Vector3.INF and is_instance_valid(p.d) and p.d.face_dir==p.face:
  p.d.face_dir=Vector3.INF
 p.face=Vector3.INF
 p.face_id=0
 p.face_grace=0.0

func _forget(p,release=true):
 _unface(p)
 if not p.cycle.is_empty():
  p.cycle={}
  p.hit=p.d.hit_by_ms
  p.enemy=null
  p.scan=0.0
  if release and is_instance_valid(p.d):_release_picks(p.d)
 p.route=[]
 p.native_move=false
 p.later.clear()
 p.held=false
 p.rev=false
 p.clear_t=0.0
 p.index=1
 p.threats.clear()

func _sync_priority(p):
 if p.mode==STOCK or int(p.d.get_meta(&"community_fire_priority",0))==0:return
 p.mode=STOCK
 p.threats.clear()
 p.enemy=null
 p.scan=0.
 if p.d==bound:pick.select(STOCK)

func ui():
 var d=selected()
 if not is_instance_valid(d) or h._menu() or h.ea.driving(d):
  panel.hide()
  pick.get_popup().hide()
  bound=null
  return
 var p=state(d)
 _sync_priority(p)
 if d!=bound:
  pick.get_popup().hide()
  bound=d
  pick.select(p.mode)
  wait_box.set_pressed_no_signal(p.wait)
 face_box.visible=d.is_tank() or d.is_ifv()
 face_box.set_pressed_no_signal(p.get("front",true))
 face_box.text="Hull ON" if face_box.button_pressed else "Hull OFF"
 peek_box.visible=d.is_tank() and h.enabled("peek")
 peek_box.set_pressed_no_signal(p.peek)
 var drive="Idle"
 if not p.route.is_empty():drive="Reverse" if p.rev else "Forward"
 elif d.has_orders():drive="Moving"
 if p.held:drive=("Wait Until Clear ×%d"%p.threats.size()) if is_instance_valid(p.enemy) and _matches(p,p.enemy) else "Wait Until Clear · Target lost"
 if p.peek:
  if p.cycle.is_empty():drive="Right-click ahead"
  else:
   drive=["","Peeking","Braking to aim","Reversing","Ready at start"][p.cycle.phase]
   if p.cycle.phase==OUT and p.cycle.crawl>0.:drive="Creeping"
   elif p.cycle.phase==OUT and p.cycle.range_left>0.:drive="Range check"
   if p.cycle.phase==HOME and d._reload_t>0:drive="Reload %.1f s"%d._reload_t
 if h.drag==h.RIG_PATH and h.drawing_rig==d and h.snap==null:
  drive=("Draw forward" if p.peek else "Reverse route") if reverse(d,h.stroke,h.tip) else "Forward route"
 var aim_text=["Free","Watch point","Fixed bearing"][p.aim]
 if p.track!=null:aim_text=p.track.label()
 if is_instance_valid(p.defend):aim_text="Return fire"
 if h.snap!=null and h.drawing_rig==d:aim_text="Release to track"
 title.text="%s  ·  %s  ·  %s"%[h.ea.model(d),drive,aim_text]
 clear_btn.disabled=p.aim==0 and p.later.is_empty()
 panel.show()
 title.tooltip_text=title.text+"\n"+title.get_parent().get_child(1).tooltip_text

func over(pos):
 return panel.visible and panel.get_global_rect().has_point(pos)

func flat(v):
 return Vector3(v.x,0,v.z)

func reverse(d,points,last):
 var dir=Vector3.ZERO
 for pt in points:
  dir=flat(pt-d.global_position)
  if dir.length()>=4.0:break
 if dir.length()<4.0 and last.is_finite():dir=flat(last-d.global_position)
 return dir.length()>.25 and flat(-d.global_transform.basis.z).normalized().dot(dir.normalized())<cos(Vehicle.REVERSE_ARC)

func path(d,route):
 if not _executing(d) or h.ea.driving(d) or (h.ea.modal() and not h.guest.assigned(d)):return
 var p=state(d)
 if not h.enabled("peek"):p.peek=false
 if p.peek and (reverse(d,route,route[-1]) or flat(route[-1]-route[0]).length()<5.0):
  h._say("Plot at least 5 m forward.")
  return
 _forget(p)
 p.move_stamp=d.get_meta(&"his_alone_ms",-1)
 p.route=Array(route)
 if p.peek:
  d.cancel_orders()
  _clear_parking(d)
  p.defend=null
  p.enemy=null
  p.cycle={"phase":HOME,"kind":p.aim,"track":p.track,"value":p.value,"steps":[],"trail":[],"time":0.0,"lost":0.0,"fire_at":Vector3.INF,"misses":[],"prepared":0.,"crawl":0.,"range_left":0.,"range_unit":null}
  if d._reload_t<=0.0:_out(p)
  return
 p.rev=reverse(d,route,route[-1])
 p.scan=0.0
 _issue(p)

# Terrace edges can be drivable but not valid parking spots. order_along
# refuses a route when order_to snaps its endpoint by more than half a metre.
# Look only along the last segment, with a clear corridor and no level jump.
# A short extension is a steering hint. The real route still controls the stop.
func _peek_anchor(d,goal,dir,back):
 if not Terraces.on or dir.length_squared()<.9:return goal
 if flat(Terraces.hull_ground(goal)).distance_to(goal)<=.49:return goal
 if not Terraces.near_ramp(goal,16.):return goal
 var road=d.game.map
 var y=Terraces.y_at(goal)
 var span=12 if back else 5
 for k in range(1,span+1):
  for sign_v in [1.,-1.]:
   if back and sign_v<0. and k>3:continue
   var q=goal+dir*(sign_v*k*.5)
   if not road.covers(q) or road.is_vehicle_blocked(q):continue
   if absf(Terraces.y_at(q)-y)>1.4 or not d._corridor_clear(goal,q):continue
   if flat(Terraces.hull_ground(q)).distance_to(q)<=.49:return q
 return goal

func _peek_height_shift(pos,offset):
 if Terraces.on:
  offset.y=Terraces.y_at(pos+offset)-Terraces.y_at(pos)
 return offset

func _issue(p):
 p.native_move=false
 _unface(p)
 var d=p.d
 if d.tracks_dead or d.factory_departing() or d.pit!=null:
  _forget(p)
  h._say("Clear cover, exit the factory or repair tracks first.")
  return
 var points=PackedVector3Array([flat(d.global_position)])
 for i in range(p.index,p.route.size()):points.append(p.route[i])
 if not p.cycle.is_empty() and points.size()>1:
  var edge=points[-1]
  var axis=points[-2].direction_to(edge)
  var hint=_peek_anchor(d,edge,axis,false)
  p.cycle.overrun=axis if (hint-edge).dot(axis)>.01 else Vector3.ZERO
  if hint!=edge:
   if (hint-edge).dot(axis)<0.:
    while points.size()>2 and (points[-2]-hint).dot(axis)>=-.05:points.remove_at(points.size()-1)
   points[-1]=hint
 p.threats.clear()
 p.held=false
 p.clear_t=0.0
 h.cmd._claim(d)
 d.order_along(points)
 if not p.cycle.is_empty() or p.wait:_clear_parking(d)
 if not d.has_orders() or not d.on_road_run():
  if not p.cycle.is_empty():stop(d)
  else:_forget(p)
  h._say("Route rejected. Check endpoint.")
  return
 if d.plan_owed:d._plan()
 p.dest=d.dest
 _gear(p)

func _gear(p):
 var d=p.d
 if not p.rev:return
 d._reversing=true
 d._lane_back=true
 d._lane_from=d.global_position

# A ground order from Command carries his_alone_ms. Observe the accepted order
# after the game has resolved attacks, buildings, formation slots and pit entry.
# Never mistake an AI repath, our own braking or a recoil retreat for a click.
func _native_order(p,existing=false):
 var d=p.d
 var stamp=d.get_meta(&"his_alone_ms",-1)
 if not existing and stamp==p.move_stamp:return
 p.move_stamp=stamp
 if not (p.wait or p.peek) or stamp<0:return
 if not d.has_orders():
  if not existing and not p.route.is_empty():_forget(p)
  return
 if d.attacking() or d.guiding_now() or d.way_back!=null or d.pit!=null or d.factory_departing() or d.tracks_dead:return
 if d.hull_direct!=null and d.hull_direct.shell_at!=Vector3.INF:return
 if h.ea.driving(d) or (h.ea.modal() and not h.guest.assigned(d)):return
 if not d.dest.is_finite():return
 # A new click supersedes a previously held route, even at the same point.
 _forget(p)
 if d.plan_owed:d._plan()
 if not d.has_orders() or d._route.is_empty():return
 var route=[flat(d.global_position)]
 for i in range(maxi(0,d._leg),d._route.size()):
  var pt=flat(d._route[i])
  if pt.is_finite() and pt.distance_to(route[-1])>.12:route.append(pt)
 if route.size()<2 or route[-1].distance_to(flat(d.dest))>2.7:return
 if d._then.is_finite() and not _extend_route(d,route,d._then):return
 for q in d.route_queue:
  if not _extend_route(d,route,q):return
 if p.peek:
  if route[0].distance_to(route[-1])<5.0 or reverse(d,route,route[-1]):
   h._say("Ordinary move. Peek needs at least 5 m forward.")
   return
  path(d,route)
 elif p.wait:
  # Keep the original drive intact until the first contact. The normal
  # route/hold logic takes over only for a resume or an appended waypoint.
  p.route=route
  p.dest=d.dest
  p.native_move=true
  p.rev=d._reversing
  p.scan=0.
  p.enemy=null
  if d._then.is_finite() or not d.route_queue.is_empty():_issue(p)

func _extend_route(d,route,point):
 if not point.is_finite():return false
 var goal=flat(Terraces.hull_ground(point)) if Terraces.on else flat(point)
 var last=route[-1]
 if last.distance_to(goal)<.5:return true
 if not d.game.map.covers(goal) or d.game.map.is_vehicle_blocked(goal):return false
 if not d._corridor_clear(last,goal):
  var det=d.game.map.find_vehicle_path(last,goal)
  if det.is_empty() or flat(det[-1]).distance_to(goal)>2.7:return false
  for pt in det:
   var v=flat(pt)
   if v.distance_to(route[-1])>.25:route.append(v)
 if goal.distance_to(route[-1])>.25:route.append(goal)
 return true

# Shift+click extends the outbound leg, never the retreat. Leave the home
# point, travelled trail, current threat set and scheduled aim changes intact.
func append_native(d,point):
 var p=state(d)
 if not p.wait and not p.peek:return false
 _native_order(p)
 if p.route.is_empty():
  h.cmd._queue_move(point)
  return true
 var more=[p.route[-1]]
 if p.route.size()>=160 or not _extend_route(d,more,point) or p.route.size()+more.size()>161:
  h._say("Cannot append waypoint.")
  return true
 if more.size()<2:return true
 var outbound=p.cycle.is_empty() or p.cycle.phase==OUT
 if outbound and not p.held:_progress(p)
 if p.route.is_empty():
  h.cmd._queue_move(point)
  return true
 p.route.append_array(more.slice(1))
 if outbound and not p.held:_issue(p)
 return true

func _progress(p):
 if p.route.is_empty():return
 var d=p.d
 if p.held:
  if d.has_orders() or d.attacking():_forget(p)
  else:_clear_parking(d)
  return
 if not d.has_orders() or (not p.native_move and not d.on_road_run()) or not d.dest.is_equal_approx(p.dest):
  if not d.has_orders() and flat(d.global_position-p.route[-1]).length()<3.6:_activate(p,p.route.size()-1)
  _forget(p)
  return
 # Get progress from the actual next leg, including native obstacle detours.
 if not d._route.is_empty():
  var remaining=d._route.size()-d._leg
  p.index=clampi(p.route.size()-remaining,p.index,p.route.size()-1)
 _activate(p,p.index-1)
 _gear(p)

func _activate(p,index):
 for step in p.later.duplicate():
  if step.i>index:continue
  p.hit=p.d.hit_by_ms
  p.defend=null
  if not p.cycle.is_empty():
   p.cycle.prepared=0.
   p.cycle.probe_in=0.
   p.cycle.range_left=0.
   p.cycle.range_unit=null
  p.aim=step.kind
  p.value=step.value
  p.track=step.track
  p.later.erase(step)
  p.scan=0.0

func aim(d,kind,from,to,track=null):
 if not _executing(d) or h.ea.driving(d) or (h.ea.modal() and not h.guest.assigned(d)):return
 if not from.is_finite() or not to.is_finite():return
 var p=state(d)
 var value=flat(to)
 if kind==BEARING:
  value=flat(to-from)
  if value.length()<.25:value=flat(to-d.global_position)
  if value.length()<.25:return
  value=value.normalized()
 var anchor=-1
 var best=2.5
 if flat(from-d.global_position).length()>3.0:
  for i in range(1 if not p.cycle.is_empty() else p.index,p.route.size()):
   var dist=flat(from-p.route[i]).length()
   if dist<best:
    best=dist
    anchor=i
 if anchor>=0:
  for old in p.later.duplicate():
   if old.i==anchor:p.later.erase(old)
  p.later.append({"kind":kind,"value":value,"i":anchor,"track":track})
  p.later.sort_custom(func(a,b):return a.i<b.i)
  if not p.cycle.is_empty():
   var steps=p.cycle.steps
   for o in steps.duplicate():
    if o.i==anchor:steps.erase(o)
   steps.append({"kind":kind,"value":value,"i":anchor,"track":track})
   steps.sort_custom(func(a,b):return a.i<b.i)
 else:
  p.hit=d.hit_by_ms
  p.defend=null
  p.aim=kind
  p.value=value
  p.track=track
  p.later.clear()
  p.scan=0.0
  _save_aim(p)

func _save_aim(p):
 if p.cycle.is_empty():return
 p.cycle.prepared=0.
 p.cycle.fire_at=Vector3.INF
 p.cycle.misses.clear()
 p.cycle.probe_in=0.
 p.cycle.range_left=0.
 p.cycle.range_unit=null
 p.cycle.kind=p.aim
 p.cycle.value=p.value
 p.cycle.track=p.track
 p.cycle.steps.clear()

func _contacts(p):
 if p.track!=null:p.value=flat(p.track.update())
 for o in p.later:
  if o.track!=null:o.value=flat(o.track.update())
 if p.cycle.is_empty():return
 var c=p.cycle
 if c.track!=null:c.value=flat(c.track.update())
 for o in c.steps:
  if o.track!=null:o.value=flat(o.track.update())

func _direction(p):
 if p.aim==0:return Vector3.ZERO
 if p.aim==BEARING:return p.value
 return flat(p.value-p.d.global_position).normalized()

func _show(cam,origin,kind,value,current=false):
 var end=value if kind==POINT else origin+value*10.0
 end.y=origin.y
 if current and origin.distance_to(end)>.1:
  var ray=origin.direction_to(end)*8.0
  var shade=Color(h.GOLD,.6)
  var prev=origin
  for i in range(11):
   var at=origin+ray.rotated(Vector3.UP,PI*(i-5)/30.0)
   h._line(cam,prev,at,shade,1.4)
   prev=at
  h._line(cam,prev,origin,shade,1.4)
 h._arrow(cam,origin,end,h.GOLD)
 if kind==POINT:
  var xy=h._project(cam,end)
  if xy.is_finite():h.screen.draw_arc(xy,6,0,TAU,20,h.GOLD,1.5,true)

func paint(cam,d):
 var p=state(d)
 var origin=d.global_position+Vector3.UP*.65
 if not p.cycle.is_empty():
  for i in range(1,p.route.size()):
   h._line(cam,p.route[i-1]+Vector3.UP*.5,p.route[i]+Vector3.UP*.5,Color(h.CYAN,.48),2.0)
  var xy=h._project(cam,p.route[0]+Vector3.UP*.5)
  if xy.is_finite():h.screen.draw_arc(xy,8,0,TAU,24,h.CYAN,2.5,true)
 elif p.held:
  var pos=origin
  for i in range(p.index,p.route.size()):
   var end=p.route[i]+Vector3.UP*.65
   h._line(cam,pos,end,h.CYAN)
   pos=end
 if p.aim!=0 and not (p.track!=null and h.get_meta(&"vfc_line_source",0)==d.get_instance_id()):_show(cam,origin,p.aim,p.value,true)
 if p.track!=null:h._mark(cam,p.track)
 for o in p.later:_show(cam,p.route[o.i]+Vector3.UP*.65,o.kind,o.value)
 if h.snap!=null and h.drawing_rig==d:
  h._arrow(cam,h.start+Vector3.UP*.65,h.snap.last+Vector3.UP*1.2,h.LIME)
 elif h.drag in [h.RIG_POINT,h.RIG_BEARING] and h.start.is_finite() and h.tip.is_finite():
  h._arrow(cam,h.start+Vector3.UP*.65,h.tip+Vector3.UP*.65,h.LIME)

func _support(enemy):
 return enemy.kind in [Vehicle.Kind.AMMO,Vehicle.Kind.TRUCK,Vehicle.Kind.BRIDGE,Vehicle.Kind.EXCAVATOR] or Ambulance.is_ambulance(enemy)

func rank(mode,enemy):
 if enemy is Soldier:return 0 if mode==MEN else 1
 if mode==MEN:return 1
 if mode==THREATS and _support(enemy):return 2
 return 0

func _matches(p,e):
 return p.mode==STOCK or rank(p.mode,e)==0

func _inside(p,enemy):
 if p.aim==0:return true
 if p.track!=null and p.track.unit==enemy and not p.track.seen:return false
 var dir=_direction(p)
 return dir==Vector3.ZERO or dir.dot(flat(enemy.global_position-p.d.global_position).normalized())>=ARC

func _alive(d,e):
 if not is_instance_valid(e) or not (e is Vehicle or e is Soldier) or e.team<0 or e.team==d.team or e.dead:return false
 if e is Soldier:return not e.downed and not e.surrendered and not e.below and e.carrier==null and not e.hidden_from(d.global_position)
 return e.heli==null

func _sight(d):
 if d.is_tank():return d._turret.global_position+Vector3.UP*.3
 return d._mg.global_position+Vector3.UP*(.5 if d.is_ifv() else .55)

func _can(d,e,sight,allow_stop=false):
 if not _alive(d,e):return false
 var belt=d.hull_ammo==null or d._mg_belt>0 or d.hull_ammo.stow>0
 if e is Soldier:
  if d.is_tank():
   if not d._turret_man_in_envelope(e):return false
   var main=d.hull_ammo==null or d.hull_ammo.may_main(false,false)
   if not ((main and d._gun_man_in_envelope(e)) or (belt and d._coax_man_in_envelope(e))):return false
   if Surrender.holds_fire(d.game,d.team,e.global_position,Vehicle.SHELL_BLAST+2.0):return false
   return Vehicle.HULL_GUNNERY.sees(d,sight,e) and not Vehicle.HULL_GUNNERY.near_friend_of(d,sight,e)
  return belt and d._mg_man_in_envelope(e) and d._can_see(sight,e)
 if d.is_tank():
  if d.hull_ammo!=null and not d.hull_ammo.can_main():return false
  if Surrender.holds_fire(d.game,d.team,e.global_position,Vehicle.SHELL_BLAST+2.0):return false
  return d._hull_aim_at(sight,e)!=Vector3.INF
 if d.is_ifv():
  var dist=d.global_position.distance_to(e.global_position)
  var cannon=belt and dist>=Vehicle.IFV_MIN_RANGE and dist<=d._mg_range()
  var missile=(d._tow_ready() if allow_stop else d._tow_can()) and dist>=Vehicle.TOW_MIN_RANGE and dist<=Vehicle.tow_reach()
  return (cannon or missile) and d._sees_hull(sight,e)
 return d.apc_gun!=null and Vehicle.APC_GUNS.can_hurt(d.kind,e) and d.apc_gun._in_reach(e) and d._sees_hull(sight,e)

func _choose(p):
 var d=p.d
 var sight=_sight(d)
 if p.cycle.is_empty() and p.aim!=0 and d.hit_by_ms!=p.hit:
  p.hit=d.hit_by_ms
  if _alive(d,d.hit_by):p.defend=d.hit_by
 if is_instance_valid(p.defend):
  if _can(d,p.defend,sight,p.wait and not p.route.is_empty()):return p.defend
  p.defend=null
 var best=null
 var key=INF
 # Only ask for visibility when the candidate could improve on the current one.
 var origin=d.global_position
 var reach=d.gun_range() if d.is_tank() else d._mg_range()
 for group in [0,1]:
  var infantry=(group==0)==(p.mode==MEN)
  if infantry and key<10000.0 and p.mode!=MEN:break
  if not infantry and key<10000.0 and p.mode==MEN:break
  var pool=d.game.enemies_near(d.team,origin,reach) if infantry else d.game.vehicles
  for e in pool:
   if not _alive(d,e) or not _inside(p,e):continue
   if not p.cycle.is_empty() and not _peek_target(p,e):continue
   var dist=origin.distance_to(e.global_position)
   var score=rank(p.mode,e)*10000.0+dist
   if not infantry:
    if d.is_tank():score-=d._hull_threat(e)*20.0
    elif e.is_tank():score-=20.0
   if p.enemy==e:score-=6.0
   if score>=key:continue
   if _can(d,e,sight,p.wait and not p.route.is_empty()):
    best=e
    key=score
 return best

func _apply(p):
 var d=p.d
 var e=p.enemy
 var man=e if e is Soldier else null
 var hull=e if e is Vehicle else null
 if d.is_tank():
  if d._target!=man or d._auto_hull!=hull:d._laid_t=0.0
  d._target=man
  d._auto_hull=hull
  d._hull_pick_cd=.32
  d._pick_cd=.32
  if p.aim!=0 or e!=null or not p.cycle.is_empty():
   d._auto_struct=null
   d._struct_cd=.32
 else:
  if d._mg_target!=man or (d.is_ifv() and d._ifv_hull!=hull):
   d._ifv_laid=0.0
   d._mg_left=0
  d._mg_target=man
  d._mg_hold=.32
  if d.is_ifv():
   d._ifv_hull=hull
   d._pick_cd=.32
  else:
   if d.apc_gun!=null:
    d.apc_gun.hull=hull
    d.apc_gun._look_t=.32
   # APCs run a separate infantry search before hull selection every tick.
   # Narrow only its query for this tick. Hull/AA reach and damage use independent data.
   if man==null and (hull!=null or p.aim!=0):
    masked.append([d,d._mg_reach])
    d._mg_reach=.01
 if p.aim!=0 and e==null:
  watch.append([p,d._turret_yaw if d.is_tank() else d._mg_yaw])

# Preserve manual steering and native movement. Only ask for orientation
# when the vehicle is stopped. Never set transforms, delay a shot or add orders.
func _front(p,focus=null):
 var d=p.d
 if not p.get("front",true) or not (d.is_tank() or d.is_ifv()) or d.has_orders() or absf(d._speed)>PEEK_STOP or d.guiding_now() or d.factory_departing() or d.tracks_dead or d.pit!=null or not d.can_face() or (d.crew!=null and not d.crew.can_drive()) or (d.hull_direct!=null and d.hull_direct.shell_at!=Vector3.INF):
  _unface(p)
  return
 if d.face_dir!=Vector3.INF and d.face_dir!=Vector3.ZERO and d.face_dir!=p.face:
  _unface(p)
  return
 var target=focus
 if p.track!=null and p.track.seen:target=p.track.unit
 var dir=Vector3.ZERO
 if is_instance_valid(target) and target is Vehicle and _alive(d,target) and target.is_visible_in_tree() and not target.is_queued_for_deletion():
  dir=flat(target.global_position-d.global_position)
 elif p.aim==POINT and p.track==null:
  dir=flat(p.value-d.global_position)
 if dir.length_squared()<0.25:
  _unface(p)
  return
 p.face=dir.normalized()
 d.face_dir=p.face

func _face_target(p,e):
 var d=p.d
 if not p.get("front",true):
  _unface(p)
  return
 if not d.can_face() or d.tracks_dead or d.pit!=null or (d.crew!=null and not d.crew.can_drive()):
  _unface(p)
  return
 p.face=flat(e.global_position-d.global_position).normalized()
 d.face_dir=p.face

# The native attack owns the target, path and firing solution. Only supply
# facing once it has actually stopped to engage. Never order a second stop.
func _ordered_face(p,dt):
 var d=p.d
 if not p.get("front",true):
  _unface(p)
  return
 var e=d.attack_hull if is_instance_valid(d.attack_hull) else d.attack_man
 if not p.wait:
  _front(p,e if e is Vehicle and _alive(d,e) and e.is_visible_in_tree() and d._attack_has_firing_solution() else null)
  return
 if d.has_orders() or not d.can_face() or d.pit!=null or d.tracks_dead or (d.crew!=null and not d.crew.can_drive()) or not _alive(d,e):
  _unface(p)
  return
 if d._attack_has_firing_solution():
  _face_target(p,e)
  p.face_id=e.get_instance_id()
  p.face_grace=5.0 if d.is_tank() else 3.0
  return
 # Briefly keep the last visible bearing through muzzle smoke, without
 # tracking an obscured target. A new order or loss of mobility overrides it.
 if p.face_id==e.get_instance_id() and p.face_grace>0.0 and d.face_dir==p.face:
  p.face_grace-=dt
  d._attack_drive=maxf(d._attack_drive,2.0*dt)
 else:_unface(p)

func _wait_for_clear(p,dt):
 var d=p.d
 if p.route.is_empty():return
 # Remember a contact through smoke, without feeding hidden positions to the gun.
 var match_now=p.wait and is_instance_valid(p.enemy) and _matches(p,p.enemy)
 if match_now:p.threats[p.enemy.get_instance_id()]=p.enemy
 for id in p.threats.keys():
  var e=p.threats[id]
  if not is_instance_valid(e) or e.is_queued_for_deletion() or e.dead or e.team==d.team or e.team<0 or (e is Soldier and (e.downed or e.surrendered or e.carrier!=null)):
   p.threats.erase(id)
 if p.wait and not p.threats.is_empty():
  p.clear_t=0.0
  if not p.held:
   _brake(d)
   p.held=true
  if match_now:_face_target(p,p.enemy)
  else:_unface(p)
 elif p.held:
  _unface(p)
  p.clear_t+=dt
  if not p.wait or p.clear_t>=.55:_issue(p)

# Shell.launch assigns the shooter and initial velocity while creating the
# shell mesh. Only touch a fresh tank round before its first physics tick.
func _physics_process(dt):
 if get_tree().paused or not is_instance_valid(h.cmd) or h._command()!=h.cmd:return
 for id in plans.keys():
  var p=plans[id]
  var d=p.d
  if not _executing(d):
   _unface(p)
   plans.erase(id)
   continue
  if h.ea.driving(d):
   # Discard only the mod's plan. The driver owns the vehicle's native orders.
   if p.face!=Vector3.INF or p.aim or not p.route.is_empty() or not p.cycle.is_empty() or p.face_id or p.held or not p.later.is_empty():
    _forget(p,false)
    p.aim=0
    p.track=null
   p.enemy=null
   p.defend=null
   p.hit=d.hit_by_ms
   continue
  _native_order(p)
  _sync_priority(p)
  _contacts(p)
  if not p.cycle.is_empty():
   _cycle_tick(p,dt)
   if not p.cycle.is_empty() and p.cycle.phase in [FIRE,HOME]:
    _front(p,p.cycle.get("focus") if p.cycle.phase==FIRE else null)
   else:_unface(p)
   continue
  _progress(p)
  if d.attacking():
   _ordered_face(p,dt)
   p.enemy=null
   p.scan=0.0
   continue
  if not p.held and p.face!=Vector3.INF:_unface(p)
  var custom=p.aim!=0 or p.mode!=STOCK
  if not custom and not p.held and (not p.wait or p.route.is_empty()):
   if d.is_tank():_front(p,d._auto_hull)
   elif d.is_ifv():_front(p,d._ifv_hull)
   continue
  if (d.hull_direct!=null and d.hull_direct.shell_at!=Vector3.INF) or d.guiding_now():
   p.enemy=null
   p.scan=0.0
   continue
  if (d.crew!=null and not d.crew.can_shoot()) or (d.is_tank() and d._turret==null) or (not d.is_tank() and d._mg==null) or (d.hull_ammo!=null and d.hull_ammo.dry()):
   p.enemy=null
   p.threats.clear()
   _wait_for_clear(p,dt)
   continue
  p.scan-=dt
  if p.scan>0 and p.enemy!=null:
   if not _can(d,p.enemy,_sight(d),p.wait and not p.route.is_empty()) or (p.enemy!=p.defend and not _inside(p,p.enemy)):p.scan=0.0
  if p.scan<=0:
   p.scan=.20
   p.enemy=_choose(p)
  _wait_for_clear(p,dt)
  if custom or p.held:_apply(p)
  if custom and not p.held:_front(p,p.enemy)

func after(dt):
 for pair in masked:
  if is_instance_valid(pair[0]):pair[0]._mg_reach=pair[1]
 masked.clear()
 for pair in watch:
  var p=pair[0]
  var d=p.d
  if not is_instance_valid(d) or d.dead or h.ea.driving(d) or d.attacking() or d.guiding_now() or is_instance_valid(d._mg_air):continue
  var dir=_direction(p)
  if dir.length_squared()<.1:continue
  var rel=wrapf(atan2(-dir.x,-dir.z)-d.global_rotation.y,-PI,PI)
  var step=d._mg_trav
  if d.is_tank():step=Vehicle.TRAVERSE*float(Veterancy.GUN_TRAVERSE_MUL[d.crew_grade])*d.kit_turret
  elif d.is_ifv():step=Vehicle.IFV_TRAVERSE
  elif d.hatch!=null:step*=d.hatch.traverse()
  var yaw=wrapf(pair[1]+clampf(wrapf(rel-pair[1],-PI,PI),-step*dt,step*dt),-PI,PI)
  if d.is_tank():
   d._turret_yaw=yaw
   d._turret.rotation.y=yaw
   d._turret_idle_t=0.0
  else:
   d._mg_yaw=yaw
   d._mg.rotation.y=yaw
 watch.clear()

# The original outward stroke stays immutable. Reverse the driven trace, not
# the unvisited end of the planned stroke. All motion goes through Vehicle.
func _out(p):
 var c=p.cycle
 c.phase=OUT
 c.time=0.0
 c.probe_in=0.
 c.crawl=0.
 c.range_left=0.
 c.range_unit=null
 c.probe_pos=flat(p.d.global_position)
 c.prepared=0.
 c.credited=false
 c.nudge=Vector3.INF
 c.nudge_unit=null
 for i in range(c.misses.size()-1,-1,-1):
  var miss=c.misses[i]
  miss.ttl-=1
  if miss.ttl<0 or not is_instance_valid(miss.unit) or miss.unit.dead:c.misses.remove_at(i)
 c.trail=[p.route[0]]
 c.last=flat(p.d.global_position)
 c.stall=0.0
 p.index=1
 p.rev=false
 p.aim=c.kind
 p.value=c.value
 p.track=c.track
 p.later=c.steps.duplicate(true)
 p.enemy=null
 p.scan=0.0
 p.hit=p.d.hit_by_ms
 _issue(p)

func _peek_target(p,e):
 if not _matches(p,e):return false
 if e is Soldier:
  var d=p.d
  return d._gun_man_in_envelope(e) and (d.hull_ammo==null or d.hull_ammo.may_main(false,false))
 return true

func _home(p):
 var d=p.d
 _brake(d)
 d._lane_back=false
 p.rev=false
 p.cycle.phase=HOME
 p.cycle.time=0.0
 p.enemy=null
 p.aim=p.cycle.kind
 p.value=p.cycle.value
 p.track=p.cycle.track
 p.later=p.cycle.steps.duplicate(true)

func _back(p):
 _unface(p)
 var d=p.d
 var c=p.cycle
 p.enemy=null
 p.scan=0.0
 var home=p.route[0]
 var pos=flat(d.global_position)
 if pos.distance_to(home)<1.1:
  _home(p)
  return
 var points=PackedVector3Array([pos])
 for i in range(c.trail.size()-1,0,-1):
  var pt=c.trail[i]
  if pt.distance_to(points[-1])>=1.4 and pt.distance_to(home)>3.5:points.append(pt)
 # Native arrival uses a 2.6 m radius. Compensate only on clear ground,
 # braking at the true start before reaching the extended waypoint.
 var dest=home
 var extra=home+points[-1].direction_to(home)*1.9
 if d.game.map.covers(extra) and not d.game.map.is_vehicle_blocked(extra) and d._corridor_clear(home,extra):dest=extra
 if dest.distance_to(pos)<Vehicle.ARRIVE:
  _home(p)
  return
 dest=_peek_anchor(d,dest,points[-1].direction_to(home),true)
 points.append(dest)
 d.order_along(points)
 _clear_parking(d)
 if not d.has_orders() or not d.on_road_run():
  stop(d)
  h._say("No return path. Tank stopped.")
  return
 if d.plan_owed:d._plan()
 p.dest=d.dest
 c.phase=BACK
 c.last=pos
 c.stall=0.0
 p.rev=true
 _gear(p)

# Read geometry only along the ordered stroke. Never use an unseen enemy's
# live coordinates to find the corner, and never change the opponent's AI.
func _peek_ahead(p,pos,meters):
 var at=pos
 for i in range(p.index,p.route.size()):
  var n=flat(p.route[i])
  var f=n-at
  if i==p.index and f.dot(flat(p.d.velocity))<-.01:continue
  if f.length()>=meters:return at+f.normalized()*meters
  meters-=f.length()
  at=n
 return at

func _peek_opening(p,offset):
 if offset.length_squared()<.09:return false
 var d=p.d
 var eye=_sight(d)
 var reach=minf(55.,d.gun_range())
 offset=_peek_height_shift(flat(d.global_position),offset)
 var ahead=eye+offset
 var y=d.global_position.y+1.2
 if p.aim==POINT and flat(p.value-d.global_position).length()>3.:
  var at=Vector3(p.value.x,y,p.value.z)
  if Terraces.on:at.y=Terraces.y_at(at)+1.2
  # Test the near cover, not a vehicle sitting at the far end of the ray.
  var gap=minf(5.,.22*eye.distance_to(at))
  return not d._sees_point(eye,at.move_toward(eye,gap)) and d._sees_point(ahead,at.move_toward(ahead,gap))
 # A fixed bearing is a parallel line of sight at the probe position.
 # Free search samples both sides of the travel line, not the enemy list.
 var rays=[_direction(p)] if p.aim!=0 else []
 if rays.is_empty():
  var f=offset.normalized()
  for a in [-90.,-45.,45.,90.]:rays.append(f.rotated(Vector3.UP,deg_to_rad(a)))
 for dir in rays:
  var end=eye+dir*reach
  end.y=y
  if not d._sees_point(eye,end) and d._sees_point(ahead,end+offset):return true
 return false

# Predict crossing the same range gate as Vehicle._hull_aim_at. This is a
# pacing hint only. It never supplies a target or grants a line of fire.
func _peek_range(p,pos,look,lead):
 var c=p.cycle
 var d=p.d
 var previous=c.range_unit
 var left=c.range_left
 c.range_unit=null
 c.range_left=0.
 if p.mode==MEN:return
 var step=_peek_ahead(p,pos,look)-pos
 if step.length_squared()<.01:return
 step=_peek_height_shift(pos,step)
 var base=d.hull_reach()
 for e in d.game.vehicles:
  # Follow uses this same visibility test. Never extrapolate a lost contact.
  if not is_instance_valid(e) or e==d or e.team==d.team or not e.is_visible_in_tree():continue
  if not _alive(d,e) or not _matches(p,e) or not _inside(p,e):continue
  var gap=e.global_position-d.global_position
  var reach=Vehicle.ANSWER_REACH.of(d,e,base)
  var remaining=gap.length()-reach
  # The native scan will take over once inside. Only bridge one short
  # scan interval here, so a masked target cannot keep the hull crawling.
  if remaining<-.65:continue
  var shift=flat(e.velocity)*lead
  var relative=step-shift
  if relative.length_squared()<.001 or gap.dot(relative)<=0.:continue
  # Carry a real braking approach through the shrinking lookahead as the
  # hull slows. Release if that contact turns away or the range changes.
  if e==previous and left>0. and remaining<=left+shift.length()+.75:
   c.range_left=left
   c.range_unit=e
   return
  if remaining>look+shift.length():continue
  var crossing=clampf(gap.dot(relative)/relative.length_squared(),0.,1.)
  if (gap-relative*crossing).length_squared()>reach*reach:continue
  c.range_left=step.length()+.65
  c.range_unit=e
  return

func _peek_pace(p,pos,dt):
 var d=p.d
 var c=p.cycle
 var v=maxf(0.,d._speed)
 var dist=pos.distance_to(c.probe_pos)
 c.probe_pos=pos
 c.crawl=maxf(0.,c.crawl-dist)
 c.range_left=maxf(0.,c.range_left-dist)
 c.probe_in-=dt
 # Allow for native traction and one more interval between geometry checks.
 if c.probe_in<=0.:
  c.probe_in=.1
  var brake=Vehicle.BRAKE[d.kind]
  var braking=clampf(1.25+v*.18+v*v/(1.6*brake),1.6,16.)
  _peek_range(p,pos,braking,clampf(.18+(v-PEEK_CRAWL)/brake,.25,1.6))
  var look=minf(braking,7.)
  var offset=_peek_ahead(p,pos,look)-pos
  if _peek_opening(p,offset):c.crawl=maxf(c.crawl,offset.length()+.65)
  if c.fire_at!=Vector3.INF and pos.distance_to(c.fire_at)<=look:
   c.crawl=maxf(c.crawl,1.2)
  for miss in c.misses:
   if pos.distance_to(miss.at)<=look:c.crawl=maxf(c.crawl,1.15)
  if pos.distance_to(p.route[-1])<=look:c.crawl=maxf(c.crawl,1.0)
 # Short-aim profiles leave less time for braking, especially on the ramp lip.
 var creep=minf(PEEK_CRAWL,maxf(.72,Vehicle.BRAKE[d.kind]*Vehicle.AIM_TIME*.32))
 if (c.crawl>0. or c.range_left>0.) and v>creep:
  # Per-hull, OUT only. The native driver still controls steering and braking.
  var rate=Vehicle.BRAKE[d.kind]+Vehicle.ACCEL[d.kind]*d.kit_pick
  d._speed=maxf(creep,v-rate*dt)

func _peek_aligned(d,dir):
 if dir.length_squared()<.01:return false
 var yaw=atan2(-dir.x,-dir.z)-d.global_rotation.y
 return absf(wrapf(yaw-d._turret_yaw,-PI,PI))<=Vehicle.LAY_TOLERANCE

func _peek_prepare(p,dt):
 var c=p.cycle
 var d=p.d
 if p.aim==0 or d._reload_t>0. or not _peek_aligned(d,_direction(p)):
  c.prepared=0.
  return
 c.prepared=minf(Vehicle.AIM_TIME,c.prepared+dt)

func _peek_credit(p,dt):
 var c=p.cycle
 var d=p.d
 var target=p.enemy
 if c.credited or c.prepared<=0. or p.aim==0 or not is_instance_valid(target) or d._reload_t>0.:return
 if not _peek_aligned(d,flat(target.global_position-d._turret.global_position)):return
 # Spend only actual time spent pointed in this direction, once per exposure.
 # Native checks still decide whether the breech, muzzle and line are clear.
 var grade=float(Veterancy.GUN_AIM_MUL[d.crew_grade])
 var credit=minf(c.prepared,maxf(0.,(Vehicle.AIM_TIME-PEEK_AIM_REMAIN)*grade))
 c.credited=true
 if credit<=0.:return
 d._laid_t=minf(maxf(0.,Vehicle.AIM_TIME*grade-2.*dt),d._laid_t+credit)

func _peek_gap(p,e,pos):
 var c=p.cycle
 var d=p.d
 # The same slit can open briefly every time the hull passes a window.
 # On the retry, avoid braking in that spot for that target only.
 for miss in c.misses:
  if miss.unit==e and pos.distance_to(miss.at)<.85 and flat(e.global_position).distance_to(miss.last)<3.:return true
 if p.aim==0:return false
 var lined=_peek_aligned(d,flat(e.global_position-d._turret.global_position))
 if lined and not d._sees_hull(d._muzzle_point(),e):return true
 # The target is already in sight. Reject a slit which closes during braking.
 var travel=clampf(.38+maxf(0.,d._speed-PEEK_CRAWL)*.26,.38,.85)
 var shift=_peek_ahead(p,pos,travel)-pos
 if shift.length_squared()<.01:return false
 # If the target is leaving our range while we brake, use the same short
 # forward nudge as for an opening. Never extend the player's route or
 # the native firing envelope. A close cover peek keeps its first shot.
 if d.is_tank() and not p.route.is_empty() and flat(e.velocity).length_squared()>.04:
  var base=d.hull_reach()
  if flat(e.global_position-p.route[0]).length_squared()>base*base:
   var gap=e.global_position-d.global_position
   var reach=Vehicle.ANSWER_REACH.of(d,e,base)
   var away=flat(e.velocity).dot(gap.normalized())
   var room=clampf(away*.55,0.,.30)
   if away>.08 and gap.length()>reach-room and shift.dot(gap.normalized())>shift.length()*.5:
    return true
 if not lined:return false
 shift=_peek_height_shift(pos,shift)
 var at=e.global_position+Vector3.UP*Vehicle.aim_height(e)
 return not d._sees_point(_sight(d)+shift,at,e) or not d._sees_point(d._muzzle_point()+shift,at,e)

func _cycle_tick(p,dt):
 var c=p.cycle
 var d=p.d
 var pos=flat(d.global_position)
 var manual=d.attacking() or (d.hull_direct!=null and d.hull_direct.shell_at!=Vector3.INF) or d.guiding_now()
 var moving=c.phase==OUT or c.phase==BACK
 # Native move / attack orders always take control.
 if manual or (d.has_orders() and (not moving or not d.on_road_run() or not d.dest.is_equal_approx(p.dest))):
  _forget(p)
  return
 # A selection change can re-enable direct control halfway down the stroke.
 # New orders have already been handled above.
 if d.hull_direct!=null and d.hull_direct.spot!=Vector3.INF:_clear_parking(d)
 if d.tracks_dead or d.pit!=null or d.factory_departing() or (d.crew!=null and not d.crew.can_drive()):
  stop(d)
  h._say("Peek ended. Vehicle immobilised.")
  return
 var ready=d._turret!=null and (d.crew==null or d.crew.can_shoot()) and (d.hull_ammo==null or d.hull_ammo.can_main())
 if not ready and c.phase==HOME:
  stop(d)
  h._say("Peek stopped. Check gunner and ammunition.")
  return
 c.time+=dt
 if moving:
  if pos.distance_to(c.last)>.45:
   c.last=pos
   c.stall=0.0
  else:c.stall+=dt
  if c.stall>9.0:
   stop(d)
   h._say("Path blocked. Peek stopped.")
   return
 if c.phase==HOME:
  if d._reload_t<=0.0 and absf(d._speed)<.1 and c.time>=.35:_out(p)
 elif c.phase==BACK:
  if pos.distance_to(p.route[0])<=.85:_home(p)
  elif not d.has_orders():
   if pos.distance_to(p.route[0])<=3.0:_home(p)
   else:_forget(p)
  else:_gear(p)
 elif c.phase==FIRE:
  # Check discharge before checking visibility. Muzzle smoke may obscure
  # the target on the same tick as the shot.
  var fired=d._reload_t>c.reload+.01 or (d.hull_ammo!=null and d.hull_ammo.shells<c.rounds)
  if fired:
   c.fire_at=pos
   for i in range(c.misses.size()-1,-1,-1):
    if pos.distance_to(c.misses[i].at)<.85:c.misses.remove_at(i)
  if fired or not ready or c.time>9.0:
   _back(p)
  elif not is_instance_valid(c.focus) or not _inside(p,c.focus) or not _peek_target(p,c.focus) or not _can(d,c.focus,_sight(d)):
   p.enemy=null
   c.prepared=0.
   c.lost+=dt
   if c.lost>.6:
    if is_instance_valid(c.focus) and c.focus is Vehicle and not c.focus.dead:
     if c.misses.size()>=3:c.misses.pop_front()
     c.misses.append({"at":c.brake_at,"unit":c.focus,"last":c.contact_at,"ttl":3})
    _back(p)
  else:
   c.lost=0.0
   # Start native traverse and laying during deceleration. Keep the last
   # tick of the lay until stopped, also when pre-aim credit is available.
   p.enemy=c.focus
   # A stationary gun that is still behind the crest cannot complete the shot.
   # Leave this slit after one native lay instead of waiting out the 9 s timer.
   if c.time>maxf(1.15,Vehicle.AIM_TIME+.55) and absf(d._speed)<PEEK_STOP and c.focus is Vehicle and _peek_aligned(d,flat(c.focus.global_position-d._turret.global_position)) and not d._sees_hull(d._muzzle_point(),c.focus):
    if c.misses.size()>=3:c.misses.pop_front()
    c.misses.append({"at":c.brake_at,"unit":c.focus,"last":c.contact_at,"ttl":3})
    _back(p)
    return
   if maxf(absf(d._speed),flat(d.velocity).length())>=PEEK_STOP:
    var required=Vehicle.AIM_TIME*float(Veterancy.GUN_AIM_MUL[d.crew_grade])
    d._laid_t=minf(d._laid_t,maxf(0.0,required-2.0*dt))
 else:
  if c.trail[-1].distance_to(pos)>=1.5:c.trail.append(pos)
  var end=not d.has_orders()
  var ahead=c.get("overrun",Vector3.ZERO)
  if not end and ahead!=Vector3.ZERO and pos.distance_to(p.route[-1])<2.8:
   var v=maxf(0.,d._speed)
   var margin=clampf(.15+v*dt+v*v/(2.*Vehicle.BRAKE[d.kind]),.2,2.5)
   if (p.route[-1]-pos).dot(ahead)<=margin:end=true
  if end and pos.distance_to(p.route[-1])>3.6:
   _forget(p)
   return
  if end:_activate(p,p.route.size()-1)
  elif not d._route.is_empty():
   p.index=clampi(p.route.size()-(d._route.size()-d._leg),p.index,p.route.size()-1)
   _activate(p,p.index-1)
  if ready:
   _peek_pace(p,pos,dt)
   _peek_prepare(p,dt)
  p.scan-=dt
  if not ready:_back(p)
  elif p.scan<=0 or end:
   p.scan=.05 if c.crawl>0. or c.range_left>0. else .12
   var e=_choose(p)
   if is_instance_valid(e) and not end and e is Vehicle and _peek_gap(p,e,pos):
    # Sight first, gun still masked. Inch ahead within the drawn path only.
    if c.nudge==Vector3.INF or c.nudge_unit!=e:
     c.nudge=pos
     c.nudge_unit=e
    if pos.distance_to(c.nudge)<.85:
     c.crawl=maxf(c.crawl,1.)
     e=null
   else:
    c.nudge=Vector3.INF
    c.nudge_unit=null
   if is_instance_valid(e):
    _brake(d)
    _unface(p)
    c.phase=FIRE
    c.brake_at=pos
    c.contact_at=flat(e.global_position)
    c.focus=e
    c.lost=0.0
    c.time=0.0
    c.rounds=d.hull_ammo.shells if d.hull_ammo!=null else 0
    c.reload=d._reload_t
   elif end:_back(p)
 if not p.cycle.is_empty() and d._turret!=null:
  # Reserve the infantry engagement for the main gun, even during lay.
  if is_instance_valid(p.enemy) and p.enemy is Soldier:d._mg_cd=maxf(d._mg_cd,dt*2.0)
  _apply(p)
  if c.phase==FIRE and p.enemy!=null:_peek_credit(p,dt)

# Tactical Takeover (Defilade MOD) by Helldiver-Panda（B站同名）
