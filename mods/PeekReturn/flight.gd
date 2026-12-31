# PeekReturn 0.6.4 | Modified from Tactical Takeover 1.1.1 by Helldiver-Panda. See credits.
extends Node
# A local command source. Flight integration, evasion, guidance, weapon release
# and all stores still belong to the stock helicopter.
const MODE=&"peekreturn_air"
const EDGE=1.9
const LIMIT=11.0
const HF=1
const POD=2
var h
var panel
var title
var toggle
var recall
var jobs={}

func setup(host):
 h=host
 process_physics_priority=-115
 set_physics_process(false)
 panel=PanelContainer.new()
 h.style_panel(panel)
 panel.name="AirPeekOrders"
 h.add_child(panel)
 var box=VBoxContainer.new()
 box.add_theme_constant_override("separation",3)
 panel.add_child(box)
 title=h._heading(box,"Right-click targets. Shift + right-click adds another. Returns after the last attack.")
 var row=h._actions(box)
 toggle=h._widget(row,Button.new())
 toggle.toggle_mode=true
 toggle.text="Range Peek"
 toggle.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 toggle.size_flags_stretch_ratio=1.45
 toggle.tooltip_text="Approach firing range and return after the last target."
 toggle.toggled.connect(_toggle)
 recall=h._button(row,"Return Now",_recall)
 recall.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 recall.tooltip_text="Cancel remaining attacks and return to the starting point."
 panel.hide()
 print("[AirPeek] range edge 0.12.0")

func reset():
 for j in jobs.values():
  if is_instance_valid(j.d) and is_instance_valid(j.d.heli) and not j.d.dead and _owns(j):_release(j)
 jobs.clear()
 set_physics_process(false)
 panel.hide()

func valid(d):
 if not h.enabled("air"):return false
 if not is_instance_valid(d) or not is_instance_valid(d.heli) or d.dead or d.net_puppet or d.is_queued_for_deletion():return false
 var a=d.heli
 return not a.unarmed and a.door_gun==null and (a.hellfires_max>0 or a.rockets_max>0) and a.state!=Helicopter.State.CRASHING and (h.owns(d) or (h.guest!=null and h.guest.assigned(d)))

func selected():
 if not is_instance_valid(h.cmd) or h.cmd.selected_vehicles.size()!=1 or not h.cmd.selected_men.is_empty():return null
 var d=h.cmd.selected_vehicles[0]
 return d if valid(d) and h.owns(d) and not h.ea.driving(d) and not h.guest.assigned(d) else null

func ui():
 var d=selected()
 if d==null or h._menu():
  panel.hide()
  return
 var j=jobs.get(d.get_instance_id())
 var on=d.has_meta(MODE)
 toggle.set_pressed_no_signal(on)
 recall.disabled=j==null or j.back
 var status="Right-click target" if on else "Normal flight"
 if j!=null:
  if j.back:status="Return  %d m"%roundi(_flat(d.global_position-j.home).length())
  else:
   var action="Missile" if j.kind==HF else "Rocket"
   if j.kind==POD and d.heli._ripple_left>0:action="Salvo"
   elif j.gap<=0.:action+="Aiming"
   elif j.slow:action+="Braking"
   status="%s  %d/%d  ·  %d m"%[action,j.index+1,j.targets.size(),roundi(j.gap+j.reach)]
 title.text="%s  ·  %s"%[h.ea.model(d),status]
 title.tooltip_text=title.text+"\n"+title.get_parent().get_child(1).tooltip_text
 panel.show()

func over(pos):
 return panel.visible and panel.get_global_rect().has_point(pos)

func _toggle(on):
 var d=selected()
 if d==null:return
 if on:d.set_meta(MODE,true)
 else:
  d.remove_meta(MODE)
  var j=jobs.get(d.get_instance_id())
  if j!=null:
   if _owns(j):_release(j)
   _drop(j)
 ui()

func _recall():
 var d=selected()
 if d==null:return
 var j=jobs.get(d.get_instance_id())
 if j!=null and _owns(j):_home(j)
 ui()

func input(e):
 if e.button_index!=MOUSE_BUTTON_RIGHT or e.alt_pressed or e.ctrl_pressed or e.meta_pressed:return false
 var d=selected()
 if d==null or not d.has_meta(MODE):return false
 var hit=h.get_viewport().gui_get_hovered_control()
 if hit!=null and hit.mouse_filter==Control.MOUSE_FILTER_STOP:return false
 var t=h.cmd._hover_attack_target()
 if not is_instance_valid(t) or not d.can_attack(t):return false
 if order(d,t,e.shift_pressed):
  if h.cmd._reticle!=null:h.cmd._reticle.fire(t)
  h.cmd._say(RadioChatter.Act.ATTACK)
 return true

func _flat(v):
 return Vector3(v.x,0.,v.z)

func _body(t):
 if not is_instance_valid(t):return null
 return t.host if t is StructureDamage.Target else t

func _weapon(a,t):
 if not is_instance_valid(t) or not a.can_attack(t):return 0
 # Mirror _tick_hellfire / _tick_rockets, including the last-pod fallback.
 if a.hellfires>0 and t is Vehicle and (not t.is_soft_skin() or a.rockets<=0):return HF
 if a.rockets>0 and a.pass_rockets>0 and a.rocket_max>Helicopter.ROCKET_MIN:return POD
 return 0

func _visible(t):
 var b=_body(t)
 if not is_instance_valid(b) or not b.is_inside_tree() or b.is_queued_for_deletion():return false
 if b is Soldier and (b.stowed() or b.surrendered or b.concealed):return false
 return b.is_visible_in_tree()

func _busy(d):
 var a=d.heli
 if a.state in [Helicopter.State.LANDING,Helicopter.State.ROPING] or a._rope_pending or a._lz!=Vector3.INF or a._land_at!=Vector3.INF:return true
 if a.barrage!=null and a.barrage.live():return true
 return false

# Forecast only on Shift append. No ammo is reserved. A dead or lost contact
# is skipped at execution, so keep the complete queue even if it looks long.
func _warn_capacity(j):
 var a=j.d.heli
 var hf=a.hellfires
 var pods=a.rockets
 var n=0
 for i in range(j.index,j.targets.size()):
  var t=j.targets[i]
  if not is_instance_valid(t) or not _visible(t) or not a.can_attack(t):continue
  if i==j.index and (a.hellfires_fired>j.hf or a.fired>j.pod):
   if a.fired>j.pod:pods=maxi(0,pods-a._ripple_left)
   continue
  if hf>0 and t is Vehicle and (not t.is_soft_skin() or pods<=0):
   hf-=1
  elif pods>0 and a.pass_rockets>0:
   pods=maxi(0,pods-a.pass_rockets)
  else:n+=1
 if n>0:h._say("Low ammunition. Up to %d targets may be skipped."%n)

func order(d,t,append,remote=false):
 if not valid(d) or h.ea.driving(d) or (not remote and h.ea.modal()) or not d.has_meta(MODE) or not _visible(t):return false
 if _busy(d):
  h._say("Finish current flight or fire tasks first.")
  return false
 var a=d.heli
 if _weapon(a,t)==0:
  h._say("No suitable missiles or rockets.")
  return false
 var id=d.get_instance_id()
 var j=jobs.get(id)
 if j!=null and not _owns(j):
  _drop(j)
  j=null
 if j!=null and append and not j.back:
  j.targets.append(t)
  if not remote:_warn_capacity(j)
  return true
 # Replacing or extending a live sortie never moves its original anchor.
 if j==null:
  j={"d":d,"id":id,"home":_flat(d.global_position),"land":a.state==Helicopter.State.GROUNDED,
   "dest":a.dest,"back":false,"targets":[],"index":0,"kind":0,"gap":0.,"reach":0.,
   "near":0.,"age":0.,"slow":false,"hf":0,"pod":0}
  jobs[id]=j
 else:_release(j)
 # A native salvo which was already in progress must never jump to the
 # newly clicked unit from beyond range.
 if a._ripple_left>0:
  a._ripple_left=0
  a._break_t=maxf(a._break_t,Helicopter.BREAK_TIME)
 h.cmd._claim(d)
 d.route_queue.clear()
 j.targets=[t]
 j.index=0
 j.back=false
 _next(j)
 set_physics_process(not jobs.is_empty())
 return true

func _next(j):
 var d=j.d
 var a=d.heli
 while j.index<j.targets.size():
  var t=j.targets[j.index]
  var k=_weapon(a,t)
  if k!=0 and _visible(t):
   var cool=a._break_t
   var took=d.attack(t)
   a._break_t=cool
   if took:
    HullDirect.attack_taken(d)
    a._hf_lay=0.
    j.kind=k
    j.hf=a.hellfires_fired
    j.pod=a.fired
    j.near=0.
    j.age=0.
    j.reach=Helicopter.HF_MAX if k==HF else a.rocket_max
    _approach(j,_body(t))
    return
  j.index+=1
 _return_start(j)

func _owns(j):
 var d=j.d
 var a=d.heli
 if not d.route_queue.is_empty() or a._going_home or a._land_at!=Vector3.INF or a._lz!=Vector3.INF or a._rope_pending:return false
 if a.barrage!=null and a.barrage.live():return false
 if a.dest!=j.dest:return false
 if j.back:return true
 var t=j.targets[j.index]
 if not is_instance_valid(t):return true
 return a.target_hull==t or a.target_man==t or a.target_struct==t or not a.can_attack(t)

func _drop(j):
 jobs.erase(j.id)
 if jobs.is_empty():set_physics_process(false)

func _release(j):
 var a=j.d.heli
 j.d.cancel_orders()
 a._told_target=false
 a._hf_lay=0.
 if a._ripple_left>0:
  if a.fired>j.pod:a._break_t=maxf(a._break_t,Helicopter.BREAK_TIME)
  a._ripple_left=0
 # Do not touch _hf_live. A missile retains its own guide_to after launch.

func _home(j):
 _release(j)
 _return_start(j)

func _return_start(j):
 j.back=true
 j.targets.clear()
 j.age=0.
 j.dest=j.home
 j.d.heli.dest=j.dest
 j.d.heli._look_t=maxf(j.d.heli._look_t,.2)

func _advance(j):
 _release(j)
 j.index+=1
 _next(j)

# Translate a desired closing speed into a short native flight waypoint.
# VEL_GAIN converts requested speed error to acceleration. SLOW_AT is the
# inverse of the stock distance throttle. The engine still integrates velocity,
# limits acceleration, banks, turns the nose, climbs and avoids threats.
func _steer(j,dir,error,feed):
 var d=j.d
 var a=d.heli
 var closing=_flat(a._vel).dot(dir)
 var wanted=signf(error)*(sqrt(3.5*3.5+1.60*a.accel_max*absf(error))-3.5)+feed
 # Back away slowly if already well inside the envelope. A large reverse
 # command here would turn the nose off the second target while reloading.
 if not j.back and error<0.:wanted=maxf(wanted,-3.)
 var speed=clampf(closing+(wanted-closing)*2.4/Helicopter.VEL_GAIN,-Helicopter.SLOW_SPEED,a.top_speed)
 var lead=speed*Helicopter.SLOW_AT/maxf(a.top_speed,.1)
 j.slow=speed<a.top_speed-.2
 j.dest=_flat(d.global_position)+dir*lead
 # Enter native hover for a short virtual waypoint. This keeps the
 # arrival handler from clearing dest if the current target dies.
 if a.state==Helicopter.State.CRUISE and absf(lead)<Helicopter.ARRIVE*1.4:
  a.stop()
 a.dest=j.dest
 a._look_t=maxf(a._look_t,.2)

func _approach(j,b):
 var delta=_flat(b.global_position-j.d.global_position)
 var dir=delta.normalized() if delta.length_squared()>.01 else _flat(-j.d.global_transform.basis.z).normalized()
 j.gap=delta.length()-j.reach
 var feed=0.
 if b is Vehicle or b is Soldier:
  feed=clampf(_flat(b.velocity).dot(dir),-12.,12.)
 _steer(j,dir,j.gap+EDGE,feed)

func _return_tick(j):
 var a=j.d.heli
 var delta=j.home-_flat(j.d.global_position)
 var dist=delta.length()
 if (dist<1.5 and _flat(a._vel).length()<1.2) or j.age>100.:
  _drop(j)
  if j.age>100.:
   a.order_to(j.home)
  elif j.land:
   a.land(j.home)
  else:
   a.stop()
   a._hold_at=j.home
  return
 _steer(j,delta.normalized(),dist,0.)

func _tick(j,dt):
 var d=j.d
 if not valid(d) or h.ea.driving(d) or _busy(d) or not _owns(j):
  _drop(j)
  return
 var a=d.heli
 j.age+=dt
 if j.back:
  _return_tick(j)
  return
 var t=j.targets[j.index]
 # Count a real launch, never a reticle, animation or an elapsed timer.
 if a.hellfires_fired>j.hf or (a.fired>j.pod and a._ripple_left<=0):
  _advance(j)
  return
 if not is_instance_valid(t) or not a.can_attack(t):
  _advance(j)
  return
 if not _visible(t):
  # Do not follow a hidden contact or draw its position through fog.
  _advance(j)
  return
 if a._ripple_left<=0 and _weapon(a,t)!=j.kind:
  _advance(j)
  return
 _approach(j,_body(t))
 var minimum=Helicopter.HF_MIN if j.kind==HF else Helicopter.ROCKET_MIN
 if minimum<=j.gap+j.reach and j.gap<4. and a.airborne():j.near+=dt
 if (j.near>LIMIT or j.age>90.) and a._ripple_left<=0:
  h._say("Unable to fire. Skipping target.")
  _advance(j)

func _physics_process(dt):
 if get_tree().paused or h.local_active:return
 if not is_instance_valid(h.cmd) or h._command()!=h.cmd:return
 for j in jobs.values():_tick(j,dt)

func paint(cam):
 if jobs.is_empty() or not panel.visible:return
 var d=selected()
 if d==null:return
 var j=jobs.get(d.get_instance_id())
 if j==null:return
 var canvas=h.screen
 var origin=h._project(cam,j.home)
 if origin.is_finite():
  canvas.draw_arc(origin,11.,0.,TAU,24,h.CYAN,2.,true)
  canvas.draw_circle(origin,3.,h.CYAN)
 if j.back:return
 var marks={}
 for i in range(j.index,j.targets.size()):
  var t=j.targets[i]
  if not _visible(t):continue
  var b=_body(t)
  if not marks.has(b):marks[b]=[]
  marks[b].append(i+1)
 for b in marks:
  var q=h._project(cam,b.global_position+Vector3.UP*1.4)
  if not q.is_finite():continue
  q+=Vector2(16.,-19.)
  var seq=marks[b]
  var col=h.GOLD if seq[0]==j.index+1 else h.CYAN
  canvas.draw_circle(q,12.,Color(.04,.07,.08,.9))
  canvas.draw_arc(q,12.,0.,TAU,24,col,1.6,true)
  canvas.draw_string(h.font,q+Vector2(-12,5),str(seq[0]),HORIZONTAL_ALIGNMENT_CENTER,24,13,col)
  if seq.size()>1:
   canvas.draw_string(h.font,q+Vector2(14,5),"×%d"%seq.size(),HORIZONTAL_ALIGNMENT_LEFT,-1,14,col)

# Tactical Takeover (Defilade MOD) by Helldiver-Panda（B站同名）
