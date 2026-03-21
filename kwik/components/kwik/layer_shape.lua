local M = {}
local util = require(kwikGlobal.ROOT.."lib.util")
local app = require "controller.Application"
--
function M.createRectangle(layerProps)
  local anchorX = layerProps.anchorX or 0.5
  local anchorY = layerProps.anchorY or 0.5
  -- layerProps.x/y are page/design coords at the anchor point.
  -- Convert to sceneGroup-local, then shift to center for display.newRect.
  -- display.newRect(cx,cy,w,h) creates with center at (cx,cy); we offset
  -- so that after setting anchorX, obj.x == local position of anchor.
  local local_x, local_y = app.getPosition(layerProps.x, layerProps.y)
  local cx = local_x + layerProps.width  * (0.5 - anchorX)
  local cy = local_y + layerProps.height * (0.5 - anchorY)
  local obj = display.newRect(
    cx,
    cy,
    layerProps.width, layerProps.height)
  obj.xScale = layerProps.xScale
  obj.yScale = layerProps.yScale
  obj.anchorX = layerProps.anchorX or 0.5
  obj.anchorY = layerProps.anchorY or 0.5
  obj.rotation = layerProps.rotation or 0
  obj.oriX = layerProps.x
  obj.oriY = layerProps.y
  obj.oriAlpha = layerProps.alpha or 1

  obj.name = layerProps.name
  if layerProps.color then
    obj:setFillColor(unpack(layerProps.color))
  end
  obj.shapedWith = layerProps.shapedWith
  if layerProps.imageFile:len() > 0  then
    local fullpath = layerProps.imageFolder..layerProps.imageFile
    local splited = util.split(fullpath, '/')
    local filename = splited[#splited]
    local folder = fullpath:gsub(filename, "")
    obj.imageName = filename
    obj.imageFolder= folder
    filename = util.split(filename, ".")
    --
    local paint = {type= "image"}
    if display.imageSuffix == nil then
      paint.filename = fullpath
    else
      local is2x4x = util.isFile(filename[1]..display.imageSuffix.."."..filename[2])
      if is2x4x then
        paint.filename = filename[1]..display.imageSuffix.."."..filename[2]
      end
    end
    obj.fill =  paint
  end
  return obj
end

function M.createCircle(layerProps)
  -- self.imagePath = layerProps.name.."." .. (layerProps.type or ".png")
  -- -- local path = UI.props.imgDir..self.imagePath
  -- local path = system.pathForFile(UI.props.imgDir..self.imagePath, system.ResourceDirectory)
  -- local x, y = app.getCenter(layerProps.x, layerProps.y)
  local anchorX = type(layerProps.anchorX) == "number" and layerProps.anchorX or 0.5
  local anchorY = type(layerProps.anchorY) == "number" and layerProps.anchorY or 0.5
  local xScale = layerProps.xScale or 1
  local yScale = layerProps.yScale or 1
  local radius = layerProps.radius or 0
  -- layerProps.x/y are the ANCHOR POINT in design coords.
  -- Compute the visual center in content coords:
  --   anchor_local = app.getPosition(design_x)
  --   visual_center = anchor_local + (0.5 - anchorX) * width
  local local_x, local_y = app.getPosition(layerProps.x, layerProps.y)
  local width  = radius * 2 * xScale
  local height = radius * 2 * yScale
  local x = local_x + width  * (0.5 - anchorX)
  local y = local_y + height * (0.5 - anchorY)
  local obj = display.newCircle(
    x,
    y,
    layerProps.radius)
  if obj == nil then
    obj = display.newText(layerProps)
  end
  obj.name = layerProps.name
  obj:setFillColor(unpack(layerProps.color))
  obj.shapedWith = layerProps.shapedWith
  obj.anchorX = anchorX
  obj.anchorY = anchorY
  obj.rotation = layerProps.rotation or 0
  obj.xScale = xScale
  obj.yScale = yScale
  obj.oriX = layerProps.x
  obj.oriY = layerProps.y
  obj.oriAlpha = layerProps.alpha or 1
  return obj
end

function M.createImage(layerProps)
end

return M