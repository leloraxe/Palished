package.path = (arg[1] or "./") .. "Scripts/?.lua;" .. package.path
local Keys = require("minimap_keys")
local bound, zoom, warnings = {}, 0, 0
Key = {}
for i,k in ipairs(Keys.keys) do
    assert(not Key[k] and Keys.labels[i])
    Key[k] = i
end
function RegisterKeyBind(code, fn)
    assert(not bound[code], "binding added twice")
    bound[code] = fn
end
local change = Keys.bind(function(dir) zoom = zoom + dir end, function() warnings = warnings + 1 end)
change({})
bound[Key.OEM_PLUS]()
bound[Key.SUBTRACT]()
assert(zoom == 0)
local options = {minimapZoomIn="PAGE_UP", minimapZoomOut="PAGE_DOWN"}
change(options)
change(options)
bound[Key.OEM_PLUS]()
bound[Key.PAGE_DOWN]()
assert(zoom == 1, "old binding must do nothing")
options.minimapZoomIn,options.minimapZoomOut = "PAGE_DOWN","off"
change(options)
bound[Key.PAGE_DOWN]()
bound[Key.PAGE_UP]()
assert(zoom == 0)
options.minimapZoomOut = "PAGE_DOWN"
change(options)
bound[Key.PAGE_DOWN]()
assert(zoom == -1 and warnings == 1, "conflict resolves once")
change({minimapZoomIn="off",minimapZoomOut="off"})
bound[Key.PAGE_DOWN]()
assert(zoom == -1)
print("Zoom key registration, reassignment and conflicts passed")
