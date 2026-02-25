local M = {}
--
local app = require "controller.Application"
local util = require "lib.util"

local function getContentNormalizedPosition(x, y)
  local mX, mY = app.getPosition(x, y)
  local contentWidth = display.contentWidth
  local contentHeight = display.contentHeight
  local baseWidth, baseHeight = 1920, 1280

  if contentHeight > contentWidth then
    baseWidth, baseHeight = 1280, 1920
  end

  local xScale = contentWidth / baseWidth
  local yScale = contentHeight / baseHeight

  if type(mX) == "number" then
    mX = mX * xScale
  end
  if type(mY) == "number" then
    mY = mY * yScale
  end

  return mX, mY
end

function M:setProps(layerProps)
  self.imageWidth  = layerProps.width*0.25
  self.imageHeight = layerProps.height*0.25
  self.mX, self.mY = getContentNormalizedPosition(layerProps.x, layerProps.y)

  layerProps.mX, layerProps.mY = self.mX, self.mY
  layerProps.attachToEdge= ""
  if layerProps.alignment == "" then
    layerProps.alignment = nil
  end
  if layerProps.orientation == "" then
    layerProps.orientation = nil
  end
  if layerProps.contents == "" then
    layerProps.contents = nil
  end
  if layerProps.font == "" then
    layerProps.font = nil
  end
  --
  self.randXStart  = getContentNormalizedPosition(layerProps.randXStart)
  self.randXEnd    = getContentNormalizedPosition(layerProps.randXEnd)
  self.dummy, self.randYStart = getContentNormalizedPosition(0, layerProps.randYStart)
  self.dummy, self.randYEnd   = getContentNormalizedPosition(0, layerProps.randYEnd)
  --
  self.name = layerProps.name
  self.oriAlpha  = layerProps.alpha
  --
  if layerProps.type then
    -- self.imagePath = layerProps.name.."." .. layerProps.type
    self.imageName = "/"..layerProps.name.."." ..layerProps.type
  end
  --
  self.blendMode = layerProps.blendMode
  --
  self.infinity = layerProps.infinity
  --
  self.psdPage = layerProps.psdPage
  --
  self.layerProps = layerProps
end

-- for simple responsive
function M:setAttachToEdge(UI)
  ---[[
  local attachToEdge = layerProps.attachToEdge
  local w, h = 480, 320
  local safeWidth = display.safeActualContentWidth
  local safeHeight = display.safeActualContentHeight
  --
  if display.contentWidth < display.contentHeight then
     w, h = 320, 480
    if UI.editor then
      -- iPad Air 1536 x 2048
      safeHeight = 384
      safeWidth = 512
    end
  else
    if UI.editor then
      safeHeight = 512
      safeWidth = 384
    end
  end
  --
  --
  if attachToEdge == "left" then
      mX = mX - (safeWidth - w)/2
  elseif attachToEdge == "right" then
      mX = mX + (safeWidth - w)/2
  elseif attachToEdge == "top" then
      mY = mY - (safeHeight - h)/2
  elseif attachToEdge == "bottom" then
      mY = mY + (safeHeight - h)/2
  elseif attachToEdge == "topLeft" then
      mX = mX - (safeWidth - w)/2
      mY = mY - (safeHeight - h)/2
  elseif attachToEdge == "topRight" then
      mX = mX + (safeWidth - w)/2
      mY = mY - (safeHeight - h)/2
  elseif attachToEdge == "bottomLeft" then
      mX = mX - (safeWidth - w)/2
      mY = mY + (safeHeight - h)/2
  elseif attachToEdge == "bottomRight" then
      mX = mX + (safeWidth - w)/2
      mY = mY + (safeHeight - h)/2
  end

end

function M:setPropsFromDisplayObject(layerProps)
  self.imageWidth  = layerProps.width
  self.imageHeight = layerProps.height
  self.mX, self.mY   = layerProps.x, layerProps.y
  layerProps.mX, layerProps.mY = self.mX, self.mY
  --
  self.randXStart  = layerProps.randXStart
  self.randXEnd    = layerProps.randXEnd
  self.randYStart =  layerProps.randYStart
  self.randYEnd   = layerProps.randYEnd
  --
  self.name = layerProps.name
  self.oriAlpha  = layerProps.alpha
  --
  self.imagePath = name.."." .. layerProps.type
  self.imageName = "/"..layerProps.name.."." ..layerProps.type
  --
  self.blendMode = layerProps.blendMode
  self.layerProps = layerProps
end


function M:createImage(UI)
  local sceneGroup = UI.sceneGroup
  local obj = display.newImageRect(
    UI.props.imgDir..self.imagePath,
    UI.props.systemDir,
    self.imageWidth,
    self.imageHeight)
  if obj == nil then return nil end
  --
  obj.imagePath = self.imagePath
  obj.x         = self.mX
  obj.y         = self.mY
  obj.alpha     = self.oriAlpha
  obj.oldAlpha  = self.oriAlpha
  obj.blendMode = self.blendMode
  --
  obj.layerAsBg = self.layerAsBg
  obj.isSharedAsset = self.isSharedAsset
  ---
  obj.shapedWith = self.layerProps.shapedWith
  obj.randXStart  = self.layerProps.randXStart
  obj.randXEnd    = self.layerProps.randXEnd
  obj.randYStart  = self.layerProps.randYStart
  obj.randYEnd    = self.layerProps.randYEnd
  obj.type        = self.layerProps.type
  obj.kind        = self.layerProps.kind

  -- print("Image positioned: " .. self.name .. " at " .. obj.x .. ", " .. obj.y)
  --
  if type(self.randXStart) == "number" and self.randXStart > 0 then
     obj.x = math.random( self.randXStart, self.randXEnd)
  end
  if type(self.randYStart) == "number" and self.randYStart > 0  then
     obj.y = math.random( self.randYStart, self.randYEnd)
  end
  if type(self.xScale) == "number" then
    obj.xScale = self.xScale
  end
  if type(self.yScale)  == "number" then
    obj.yScale = self.yScale
  end
  if type(self.rotation)  == "number" then
    obj:rotate( self.rotation )
  end
  --
  obj.oriX = obj.x
  obj.oriY = obj.y
  obj.oriXs = obj.xScale
  obj.oriYs = obj.yScale
  obj.name = self.name
  -- obj.type = "image"
  --
  sceneGroup[self.name] = obj
  -- print("@@@@", self.name, obj)

  --
  if self.layerAsBg then
    sceneGroup:insert( 1, obj)
  else
    sceneGroup:insert( obj)
  end
  --
  return obj
end

function M:createRect(UI)
  local sceneGroup = UI.sceneGroup
  local obj = display.newRect(
    self.mX,
    self.mY,
    self.imageWidth,
    self.imageHeight)
  if obj == nil then return nil end
  --
  obj.imagePath = self.imagePath
  obj.x         = self.mX
  obj.y         = self.mY
  obj.alpha     = self.oriAlpha
  obj.oldAlpha  = self.oriAlpha
  obj.blendMode = self.blendMode
  --
  if self.randXStart > 0 then
    obj.x = math.random( self.randXStart, self.randXEnd)
  end
  if self.randYStart > 0 then
    obj.y = math.random( self.randYStart, self.randYEnd)
  end
  if self.xScale then
    obj.xScale = self.xScale
  end
  if self.yScale then
    obj.yScale = self.yScale
  end
  if self.rotation then
    obj:rotate( self.rotation )
  end
  --
  obj.oriX = obj.x
  obj.oriY = obj.y
  obj.oriXs = obj.xScale
  obj.oriYs = obj.yScale
  obj.name = self.name
  obj.type = "rect"
  --
  sceneGroup[self.name] = obj
  -- print("@@@@", self.name)
  --
  if self.layerAsBg then
    sceneGroup:insert( 1, obj)
  else
    sceneGroup:insert( obj)
  end
  --

  return obj

end

--
M.new = function()
	local instance = {}
	return setmetatable(instance, {__index=M})
end

return M