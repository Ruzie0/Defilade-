# VehiclePath 0.1.6 via PeekReturn 0.6.2 | Modified from Tactical Takeover 1.1.1 by Helldiver-Panda. See credits.
extends RefCounted
func host_scope(g):
 if Net.role==Net.Role.OFF:return 1
 if Net.role!=Net.Role.HOST:return 0
 var coop=_coop_room(g,false)
 if coop!=0:return coop
 return 4 if local_seat(g) else 0

# Scope 4 is local host control only. Never register the cooperative channel here.
func local_seat(g):
 if Net.role not in [Net.Role.HOST,Net.Role.CLIENT]:return false
 if not is_instance_valid(g) or not g is Game or g.cfg==null or not is_instance_valid(g.arena) or not is_instance_valid(g.net_game):return false
 var s=Net.session
 if not is_instance_valid(s) or s.stage!=Net.Stage.LIVE or s.watching:return false
 if g.cfg.spectator or g.cfg.backdrop or g.cfg.tutorial or g.match_over:return false
 if g.sandbox!=null and not g.sandbox.fighting():return false
 if g.cfg.mode==MatchConfig.Mode.CAMPAIGN and (not is_instance_valid(g.campaign) or g.campaign.live<0 or g.campaign.deploying or g.campaign._folding):return false
 var c=g.command
 if not is_instance_valid(c) or c.spectating or c.team<0 or c.team>=g.cfg.teams or c.force<0:return false
 if c.team!=g.player_team or c.force!=g.player_force:return false
 if s.my_team>=0 and (s.my_team!=c.team or s.my_force!=c.force):return false
 return true

func native_client(g):
 return Net.role==Net.Role.CLIENT and Net.puppet() and local_seat(g)

func guest_seat(g):
 return Net.role==Net.Role.CLIENT and Net.puppet() and _coop_room(g,true)==3

func _coop_room(g,client):
 return _official(g,client)
func _active(_key):return null
# Helldiver-Panda | Defilade 0.1.283 | Native CO-OP
var _direct_confirmed=0
func _official(g,client,probe=false):
 if not is_instance_valid(g) or not g is Game or g.cfg==null or not is_instance_valid(g.arena):return 0
 var s=Net.session
 if not is_instance_valid(s) or s.stage!=Net.Stage.LIVE or s.watching or s.host_versus:return 0
 if s.has_meta("community_observer_room") or s.has_meta("community_training_room") or s.has_meta("vannilacat_solo_skirmish") or s.has_meta("community_allow_pause"):return 0
 if g.cfg.teams!=2 or g.cfg.versus or g.cfg.spectator or g.cfg.backdrop or g.cfg.tutorial or g.match_over or g.sandbox!=null:return 0
 if g.cfg.mode not in [MatchConfig.Mode.RTS,MatchConfig.Mode.HUNT,MatchConfig.Mode.CAMPAIGN]:return 0
 if g.cfg.mode==MatchConfig.Mode.HUNT and (not is_instance_valid(g.hunt) or not is_instance_valid(g.hunt.defend) or g.hunt.defend.kind not in [Defend.Kind.LINE,Defend.Kind.RING] or g.hunt.defend.phase==Defend.Phase.OVER):return 0
 if g.cfg.mode==MatchConfig.Mode.CAMPAIGN and (g.cfg.mission!="" or not is_instance_valid(g.campaign) or g.campaign.live<0 or g.campaign.deploying or g.campaign._folding):return 0
 var c=g.command
 if not is_instance_valid(c) or c.spectating or c.team not in [0,1] or c.force<0 or not is_instance_valid(g.net_game):return 0
 var t=c.team
 if t!=g.player_team or c.force!=g.player_force or g.human_team(1-t):return 0
 # Stock direct connect fills its initially empty seat tables on first sync.
 # Honor that placeholder only for an confirmed live co-op session.
 if client and (probe or _direct_confirmed==g.arena.get_instance_id()) and t==0 and c.force==0 and s.my_team==-1 and s.my_force==0 and s.human_sides==[false,false] and s.side_forces==[1,1] and s.ai_forces==[0,0]:return 3
 if not g.human_team(t):return 0
 # The direct-connect CO-OP fallback has no seats, all players share west 0.
 if s.human_sides.is_empty():
  if s.my_team!=-1 or not s.side_forces.is_empty() or not s.ai_forces.is_empty() or t!=0 or c.force!=0:return 0
  if not client and not s.has_live_clients():return 0
 else:
  if s.human_sides.size()!=2 or not s.human_sides[t] or s.human_sides[1-t] or s.my_team!=t or s.my_force!=c.force:return 0
  if s.side_forces.size()!=2 or s.side_forces[t]<=c.force or s.side_forces[1-t]<1:return 0
  if not s.ai_forces.is_empty():
   if s.ai_forces.size()!=2 or (int(s.ai_forces[t]) & (1<<c.force))!=0:return 0
 if client:return 3
 for id in s.clients:
  var peer=s.clients[id]
  if peer.get("stage",-1)!=Net.Stage.LIVE:continue
  if peer.get("watching",false) or g.net_game.team_of_peer(id)!=t:return 0
  if not s.human_sides.is_empty() and (not peer.has("team") or not peer.has("force")):return 0
  var seat=g.net_game.force_of_peer(id)
  if seat<0 or seat>=(1 if s.side_forces.is_empty() else int(s.side_forces[t])):return 0
  if not s.ai_forces.is_empty() and (int(s.ai_forces[t]) & (1<<seat))!=0:return 0
 return 2



func modal():
 if Engine.get_meta("lobby299_visible",false) or Engine.get_meta("vehicle_view304",false):return true
 var fp=_active("vehicle_first_person")
 if is_instance_valid(fp) and fp.get("_scope_active")==true:return true
 var service=_active("vehicle_service")
 if is_instance_valid(service) and service.get("_repair_aim")==true:return true
 var reverse=_active("vehicle_reverse")
 if is_instance_valid(reverse) and is_instance_valid(reverse.get("_aiming")):return true
 for key in ["ai_grace","vehicle_codex","china_armor_preview"]:
  var other=_active(key)
  if is_instance_valid(other):
   var widget=other.get("_root" if key=="vehicle_codex" else "_panel")
   if widget is CanvasItem and is_instance_valid(widget) and widget.is_visible_in_tree():return true
 return false

func driving(d):
 # A native F sight has a live HullAim. Ordinary hull_hand is also used by PEEK.
 if is_instance_valid(d) and d is Vehicle and (d.way_back!=null or HullAim.holds(d)):return true
 var fp=_active("vehicle_first_person")
 if not is_instance_valid(fp) or not is_instance_valid(d):return false
 if fp.get("_scope_active")==true and fp.get("_veh")==d:return true
 var locked=fp.get("_locked_ai")
 return locked is Dictionary and locked.has(d.get_instance_id())

static func possessed(s):
 return is_instance_valid(s) and s.has_meta(&"infantry_control305")

static func model(v):
 if v.has_meta(&"china_type") or v.variant in [12075,12871,12872,12873,12874]:return v.label()
 return Vehicle.KIND_NAME[v.kind]

