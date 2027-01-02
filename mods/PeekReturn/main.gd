extends Node
# Standalone PeekReturn 0.6.9, vehicle HUD v2
var driver

func _ready():
 call_deferred("_boot")

func note(msg):
 print("[PeekReturn 0.6.9] ",msg)
 var f=FileAccess.open("user://PeekReturn.log",FileAccess.WRITE)
 if f:f.store_line("0.6.9 | "+msg)

func _boot():
 var root=get_tree().root
 if root.has_node("BattlefieldOrders") or root.has_node("PeekReturnController"):
  note("Duplicate vehicle controller. Disable BattlefieldLoot or the duplicate and restart.")
  return
 var dir=get_script().resource_path.get_base_dir()
 var lib={}
 for id in ["controller","session","front","armour","flight","hud_layout"]:
  var script=load(dir.path_join(id+".gd"))
  if script==null or not script.can_instantiate():
   note("Could not load "+id+".gd. Check game version and Godot log.")
   return
  lib[id]=script
 driver=lib.controller.new()
 driver.hud_layout=lib.hud_layout.new()
 driver.name="PeekReturnController"
 driver.ea=lib.session.new()
 driver.front=lib.front.new()
 driver.armour=lib.armour.new()
 driver.air_peek=lib.flight.new()
 root.add_child(driver)
 if driver.initialized:note("Ready. Select a single tank or gunship in a live battle.")
 else:note("Controller did not finish setup.")

func _exit_tree():
 if is_instance_valid(driver):driver.queue_free()
