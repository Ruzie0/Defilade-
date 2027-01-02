# Vehicle HUD v2. Keep identical standalone copies in PeekReturn and VehicleFireControl.
extends RefCounted

const ICON_GAP = 14.0
const PANEL_GAP = 8.0
const LEFT = 20.0
var _last_report = ""
var _reports = 0
var _next_sample = 0
var _sample_key = []
var _icons = Rect2()
var _obstacles = []

# Use viewport coordinates even when a native HUD layer is scaled. Some
# wrappers cover the entire screen, while only their children contain icons.
func _collect(node, viewport_size, icons, depth = 0):
 if not is_instance_valid(node) or not node is Node or not node.is_inside_tree():return
 if node is CanvasItem and not node.is_visible_in_tree():return
 if node is CanvasLayer and not node.visible:return
 if node is Control:
  var bounds = node.get_global_transform_with_canvas() * Rect2(Vector2.ZERO,node.size)
  bounds = bounds.intersection(Rect2(Vector2.ZERO,viewport_size))
  if bounds.has_area() and bounds.size.x < viewport_size.x * 0.8 and bounds.size.y < viewport_size.y * 0.8:
   if icons and bounds.position.x < viewport_size.x * 0.5 and bounds.position.y < viewport_size.y * 0.55:
    _icons = _icons.merge(bounds) if _icons.has_area() else bounds
   else:
    _obstacles.append(bounds.grow(PANEL_GAP))
   return
 if depth < 3:
  for child in node.get_children():_collect(child,viewport_size,icons,depth+1)

func _sample(c, size, sandbox):
 var now = Time.get_ticks_msec()
 var key = [c.get_instance_id(),size,sandbox]
 if key == _sample_key and now < _next_sample:return
 _sample_key = key
 _next_sample = now + 100
 _icons = Rect2()
 _obstacles.clear()
 for prop in ["_unit_roster","_squad_bar"]:
  _collect(c.get(prop),size,true)
 for prop in ["_dossier","_unit_panel","_structure_panel","_base_panel","_build_panel","_build_menu","_minimap","_mini_map"]:
  _collect(c.get(prop),size,false)

func _fits(pos, extent, size):
 if pos.x+extent.x > size.x-8 or pos.y+extent.y > size.y-8:return false
 var rect = Rect2(pos,extent)
 for obstacle in _obstacles:
  if rect.intersects(obstacle):return false
 return true

func _origin(size, extent, sandbox):
 # Sandbox has a separate spawn palette to the left of the group icons.
 var x = ceilf(size.x*0.19)+PANEL_GAP if sandbox else LEFT
 var y = size.y*(0.16 if sandbox else 0.254)
 if _icons.has_area():
  y = maxf(size.y*0.07,_icons.end.y+ICON_GAP)
  if sandbox:x = maxf(x,_icons.position.x)
 var pos = Vector2(x,y).ceil()
 if _fits(pos,extent,size):return pos
 # If a tall roster reaches the selected-unit card, shift the entire pair
 # alongside the roster. Keep clear of the top centre and bottom action bar.
 var side = maxf(x,ceilf(size.x*0.20)+PANEL_GAP)
 if _icons.has_area():side = maxf(side,_icons.end.x+PANEL_GAP)
 for column in [side,maxf(x,ceilf(size.x*0.20)+PANEL_GAP)]:
  var candidate = Vector2(column,ceilf(size.y*0.16)).ceil()
  if _icons.has_area() and Rect2(candidate,extent).intersects(_icons.grow(PANEL_GAP)):continue
  if _fits(candidate,extent,size):return candidate
 # Constrained windows: retain access to the controls even if no clear slot fits.
 return Vector2(clampf(x,0,maxf(0,size.x-extent.x-8)),clampf(y,0,maxf(0,size.y-extent.y-8))).floor()

func place(c, orders, ranges):
 var has_orders = is_instance_valid(orders) and orders.is_visible_in_tree()
 var has_range = is_instance_valid(ranges) and ranges.is_visible_in_tree()
 if not has_orders and not has_range:return
 var widget = orders if has_orders else ranges
 var size = widget.get_viewport().get_visible_rect().size
 var sandbox = is_instance_valid(c.game) and c.game.sandbox != null
 _sample(c,size,sandbox)
 var extent = Vector2.ZERO
 if has_orders:
  orders.reset_size()
  extent = orders.size
 var offset = extent.y+PANEL_GAP if has_orders else 0.0
 if has_range:
  ranges.reset_size()
  extent = Vector2(maxf(extent.x,ranges.size.x),offset+ranges.size.y)
 var origin = _origin(size,extent,sandbox)
 if has_orders:orders.position = origin
 if has_range:ranges.position = origin+Vector2(0,offset)
 if _reports < 16:
  var msg = "viewport=%s sandbox=%s anchor=%s origin=%s stack=%s" % [size,sandbox,str(_icons) if _icons.has_area() else "fallback",origin,extent]
  if msg != _last_report:
   _last_report = msg
   _reports += 1
   print("[VehicleHUD v2] ",msg)
