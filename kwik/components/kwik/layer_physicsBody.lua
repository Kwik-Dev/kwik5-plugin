local physics = require("physics")

local function getParentContentScale(obj)
  if not obj or not obj.parent or not obj.parent.localToContent then
    return 1, 1
  end

  local parent = obj.parent
  local x0, y0 = parent:localToContent(0, 0)
  local x1, y1 = parent:localToContent(1, 0)
  local x2, y2 = parent:localToContent(0, 1)

  local sx = math.sqrt((x1 - x0) * (x1 - x0) + (y1 - y0) * (y1 - y0))
  local sy = math.sqrt((x2 - x0) * (x2 - x0) + (y2 - y0) * (y2 - y0))

  if sx == 0 then sx = 1 end
  if sy == 0 then sy = 1 end

  return sx, sy
end

local function getAnchoredBounds(obj, sx, sy)
  local scaledW = obj.width * sx
  local scaledH = obj.height * sy
  local anchorX = obj.anchorX or 0.5
  local anchorY = obj.anchorY or 0.5
  local left = -anchorX * scaledW
  local right = (1 - anchorX) * scaledW
  local top = -anchorY * scaledH
  local bottom = (1 - anchorY) * scaledH
  local centerX = (left + right) * 0.5
  local centerY = (top + bottom) * 0.5
  local halfW = scaledW * 0.5
  local halfH = scaledH * 0.5

  return {
    left = left,
    right = right,
    top = top,
    bottom = bottom,
    centerX = centerX,
    centerY = centerY,
    halfW = halfW,
    halfH = halfH,
    scaledW = scaledW,
    scaledH = scaledH,
  }
end

local function getParentTransformOffset(obj)
  if not obj or not obj.localToContent then
    return 0, 0, obj and obj.x or 0, obj and obj.y or 0, obj and obj.x or 0, obj and obj.y or 0
  end

  local anchorX = obj.anchorX or 0.5
  local anchorY = obj.anchorY or 0.5
  local centerParentX = obj.x + (0.5 - anchorX) * obj.width
  local centerParentY = obj.y + (0.5 - anchorY) * obj.height
  local centerContentX, centerContentY = obj:localToContent(0, 0)

  local offsetX = centerContentX - centerParentX
  local offsetY = centerContentY - centerParentY

  return offsetX, offsetY, centerContentX, centerContentY, centerParentX, centerParentY
end

local function getLocalCenterOffset(obj, sx, sy)
  local anchorX = obj.anchorX or 0.5
  local anchorY = obj.anchorY or 0.5
  return (0.5 - anchorX) * obj.width * sx, (0.5 - anchorY) * obj.height * sy
end

local function scaleShapePath(path, sx, sy, ox, oy)
  if type(path) ~= "table" then
    return path
  end

  local scaled = {}
  for i = 1, #path, 2 do
    scaled[i] = path[i] * sx + ox
    scaled[i + 1] = path[i + 1] * sy + oy
  end
  return scaled
end

local function debugBody(self, obj, props, parentScaleX, parentScaleY, details)
  local bx, by = obj:localToContent(0, 0)
  print(
    "[physicsBody]",
    self.name,
    props.shape,
    "type=" .. tostring(props.type),
    "anchor=" .. tostring(obj.anchorX) .. "," .. tostring(obj.anchorY),
    "objWH=" .. tostring(obj.width) .. "," .. tostring(obj.height),
    "objXY=" .. tostring(obj.x) .. "," .. tostring(obj.y),
    "objContent=" .. tostring(bx) .. "," .. tostring(by),
    "parentScale=" .. tostring(parentScaleX) .. "," .. tostring(parentScaleY),
    details or ""
  )
end

local M = {
  -- name = NIL, -- must be a layer name
  -- properties = {
  --   bounce = 0,
  --   density = 0,
  --   friction = 0,
  --   gravityScale = NIL,
  --   isFixedRotation = false,
  --   isSensor = false,
  --   radius = NIL,
  --   shape   = "rectangle", -- circle -- rectangle,  path
  --   type = "dynamic", -- dynamic, kinematic, static
  -- },
  -- dataPath = "", -- physicsEdtior(CodeAndWeb)
  -- dataShape = {}
}
--

function M:create(UI)
  local sceneGroup  = UI.sceneGroup
  local layer       = UI.layer
  local curPage = UI.curPage
  local props = self.properties

  local obj = sceneGroup[self.name]
  if not obj then
    return
  end

  local parentScaleX, parentScaleY = getParentContentScale(obj)
  local averageScale = (parentScaleX + parentScaleY) * 0.5
  local bounds = getAnchoredBounds(obj, parentScaleX, parentScaleY)
  local offsetX, offsetY, centerContentX, centerContentY, centerParentX, centerParentY = getParentTransformOffset(obj)
  local localCenterOffsetX, localCenterOffsetY = getLocalCenterOffset(obj, parentScaleX, parentScaleY)
  local fixtureOffsetX = offsetX + localCenterOffsetX
  local fixtureOffsetY = offsetY + localCenterOffsetY
  --
  -- print("@@@@", self.name, props.shape)
  if props.shape == "circle" then
    local radius = props.radius
    if (props.radius == nil or props.radius == 0) then
      radius =  obj.width/2
    end
    radius = radius * averageScale
    -- debugBody(self, obj, props, parentScaleX, parentScaleY,
    --   "radius=" .. tostring(radius) .. " localCenter=0,0" ..
    --   " parentOffset=" .. tostring(offsetX) .. "," .. tostring(offsetY) ..
    --   " localCenterOffset=" .. tostring(localCenterOffsetX) .. "," .. tostring(localCenterOffsetY) ..
    --   " fixtureOffset=" .. tostring(fixtureOffsetX) .. "," .. tostring(fixtureOffsetY) ..
    --   " centerParent=" .. tostring(centerParentX) .. "," .. tostring(centerParentY) ..
    --   " centerContent=" .. tostring(centerContentX) .. "," .. tostring(centerContentY))
    physics.addBody(obj, props.type, {
      density=props.density,
      friction=props.friction,
      bounce=props.bounce,
      radius=radius,
      -- x=(0.5 - (obj.anchorX or 0.5)) * obj.width,
      -- y=(0.5 - (obj.anchorY or 0.5)) * obj.height
    })
  elseif props.shape == "rectangle" then
    local rectOffsetX = localCenterOffsetX
    local rectOffsetY = localCenterOffsetY
    -- debugBody(self, obj, props, parentScaleX, parentScaleY,
    --   "centeredBounds=" .. tostring(-bounds.halfW) .. "," .. tostring(-bounds.halfH) .. " -> " .. tostring(bounds.halfW) .. "," .. tostring(bounds.halfH) ..
    --   " parentOffset=" .. tostring(offsetX) .. "," .. tostring(offsetY) ..
    --   " localCenterOffset=" .. tostring(localCenterOffsetX) .. "," .. tostring(localCenterOffsetY) ..
    --   " appliedRectOffset=" .. tostring(rectOffsetX) .. "," .. tostring(rectOffsetY) ..
    --   " centerParent=" .. tostring(centerParentX) .. "," .. tostring(centerParentY) ..
    --   " centerContent=" .. tostring(centerContentX) .. "," .. tostring(centerContentY))
    physics.addBody(obj, props.type, {
      density=props.density,
      friction=props.friction,
      bounce=props.bounce,
      box={
        halfWidth = bounds.halfW,
        halfHeight = bounds.halfH,
        x = rectOffsetX,
        y = rectOffsetY,
        angle = 0
      }
    })
  elseif props.shape == "path" then
    -- debugBody(self, obj, props, parentScaleX, parentScaleY,
    --   "pathPoints=" .. tostring(#(self.dataShape or {})) .. " offset=" .. tostring(fixtureOffsetX) .. "," .. tostring(fixtureOffsetY) ..
    --   " parentOffset=" .. tostring(offsetX) .. "," .. tostring(offsetY) ..
    --   " localCenterOffset=" .. tostring(localCenterOffsetX) .. "," .. tostring(localCenterOffsetY) ..
    --   " centerParent=" .. tostring(centerParentX) .. "," .. tostring(centerParentY) ..
    --   " centerContent=" .. tostring(centerContentX) .. "," .. tostring(centerContentY))
    physics.addBody(obj, props.type, {
      density=props.density,
      friction=props.friction,
      bounce=props.bounce,
      shape=scaleShapePath(self.dataShape, parentScaleX, parentScaleY, fixtureOffsetX, fixtureOffsetY)
    })
  else -- physicsEditor data
    if self.dataPath ~= NIL then
      -- debugBody(self, obj, props, parentScaleX, parentScaleY, "physicsDataScale=" .. tostring(averageScale) .. " dataPath=" .. tostring(self.dataPath))
      local physicsData = require(self.dataPath).physicsData(averageScale)
      physics.addBody(obj, physicsData:get(self.name))
    end
  end
  --
  if obj then
    obj.isSensor = props.isSensor
    obj.isFixedRotation = props.isFixedRotation
    --
    if props.gravityScale then
        obj.gravityScale = props.gravityScale
    end
  end
end

M._create = M.create
--
M.set = function(model)
  return setmetatable( model, {__index=M})
end

return M