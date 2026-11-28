local physics = require("physics")

local M = {
  properties = {
    orientation  = "landscapeLeft",
    invert       = false,
    scale        = 1,
    gravityX     = 0,
    gravityY     = 9.8,
    drawMode     = "Hybrid",
    walls        = { top=false, bottom=true, left=false, right=false },
  },
}

-- ---------------------------------------------------------------------------
-- Local helpers
-- ---------------------------------------------------------------------------

--- Build one static physics wall rect and insert it into parentGroup.
-- @param x, y   center position in content space
-- @param w, h   dimensions in content space
-- @param group  display group to insert into
-- @return display object
local function newWall(x, y, w, h, group)
  local r = display.newRect(x, y, w, h)
  r:setFillColor(0, 0, 1, 0.7)
  group:insert(r)
  return r
end

--- Compute wall layout parameters for the current scale and orientation.
-- Walls live in scene.view (unscaled, same parent as guides.lua) using
-- content-space coordinates scaled by kwikGlobal.scale — identical to
-- guides.lua's boundary lines.
--
-- Workaround for a Solar2D scale-dependent displacement in scene.view:
--   bugOffsetY = 128 * (scale-1)  →  0 at scale=1, 128 at scale=2
--   bugOffsetX = 192 * (scale-1)  →  0 at scale=1, 192 at scale=2
local function wallLayout()
  local scale      = (kwikGlobal and kwikGlobal.scale or 1)
  local isPortrait = system.orientation == "portrait"
  local areaW      = (isPortrait and 320 or 480) * scale
  local areaH      = (isPortrait and 480 or 320) * scale
  local cx         = display.contentCenterX
  local cy         = display.contentCenterY
  local thick      = 2 * scale
  local half       = thick / 2
  local bugY       = 128 * (scale - 1)
  local bugX       = 192 * (scale - 1)
  return {
    cx    = cx,   cy    = cy,
    areaW = areaW, areaH = areaH,
    thick = thick, half  = half,
    bugY  = bugY,  bugX  = bugX,
  }
end

-- ---------------------------------------------------------------------------
-- Lifecycle
-- ---------------------------------------------------------------------------

function M:init(UI)
  local props = self.properties
  physics.start()
  physics.setDrawMode(props.drawMode)
 physics.setGravity(props.gravityX, props.gravityY)
  -- physics.setGravity(-props.gravityY, props.gravityX)

end

function M:create(UI)
  local walls  = self.properties.walls
  if not walls then return end

  local L      = wallLayout()
  local parent = UI.scene.view

  if walls.top then
    self.wT = newWall(L.cx, L.cy - L.areaH/2 - L.half + L.bugY, L.areaW, L.thick, parent)
    physics.addBody(self.wT, "static")
  end
  if walls.bottom then
    self.wB = newWall(L.cx, L.cy + L.areaH/2 + L.half - L.bugY, L.areaW, L.thick, parent)
    physics.addBody(self.wB, "static")
  end
  if walls.left then
    self.wL = newWall(L.cx - L.areaW/2 - L.half + L.bugX, L.cy, L.thick, L.areaH, parent)
    physics.addBody(self.wL, "static")
  end
  if walls.right then
    self.wR = newWall(L.cx + L.areaW/2 + L.half - L.bugX, L.cy, L.thick, L.areaH, parent)
    physics.addBody(self.wR, "static")
  end
end

function M:didShow(UI)
  local props = self.properties
  if props.invert then
    local kOrientation, gx, gy = system.orientation, physics.getGravity()
    self.orientationHandler = function(event)
      if system.orientation == self.orientation and system.orientation ~= kOrientation then
        physics.setGravity(gx * -1, gy * -1)
      else
        physics.setGravity(gx, gy)
      end
      return true
    end
    Runtime:addEventListener("orientation", self.orientationHandler)
  end
end

function M:didHide()
  if self.orientationHandler then
    Runtime:removeEventListener("orientation", self.orientationHandler)
    self.orientationHandler = nil
  end
  physics.stop()
end

function M:destroy()
  if self.orientationHandler then
    Runtime:removeEventListener("orientation", self.orientationHandler)
    self.orientationHandler = nil
  end
  physics.stop()
end

-- ---------------------------------------------------------------------------

M.set = function(instance)
  return setmetatable(instance, { __index = M })
end

return M
