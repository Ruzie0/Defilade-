# PeekReturn 0.6.4 | Modified from Tactical Takeover 1.1.1 by Helldiver-Panda. See credits.
extends RefCounted
# All modes that share Campaign pass through here. Never attach to missions,
# an opening deployment, an abstract sector, or a world being restored.
func live(g):
 if g.cfg.mode!=MatchConfig.Mode.CAMPAIGN or g.cfg.teams!=2 or g.cfg.versus or g.cfg.mission!="":return false
 if g.cfg.front_defend and not FrontDefend.on:return false
 var c=g.campaign
 if not is_instance_valid(c) or c.game!=g or c.is_queued_for_deletion() or not is_instance_valid(g.arena) or not is_instance_valid(g.supply):return false
 if c.deploying or c._waiting or c._folding or c.live<0 or c.live!=c.built or SaveGame.busy or not SaveGame.pending.is_empty():return false
 var side=g.command.team
 if side not in [0,1] or side!=c.player_side or g.command.force!=c.player_force:return false
 return c.war!=null and bool(c.war.human_sides[side]) and c._collapse==null

func field(g):
 if g.cfg.mode!=MatchConfig.Mode.CAMPAIGN:return true
 var c=g.campaign
 return is_instance_valid(c) and c._panels_on and not (c.descent!=null and c.descent.busy()) and not g.get_tree().root.disable_3d

func mine(cmd,b):
 if b.force!=cmd.force or not cmd._mine(b):return false
 var id=int(b.get_meta(&"campaign_unit",-1))
 if id<0:return true
 var c=cmd.game.campaign
 if not is_instance_valid(c):return false
 var u=c.war.unit(id)
 return u!=null and u.live and u.side==cmd.team and u.force==cmd.force

