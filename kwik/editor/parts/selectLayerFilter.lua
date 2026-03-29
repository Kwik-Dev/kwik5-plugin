local M = {}

local model= {
  {name="ALL"},
  {name="animation"},
  {name="audio"},
  {name="button"},
  {name="canvas"},
  {name="countdown"},
  {name="drag"},
  {name="dynamic text"},
  {name="group"},
  {name="mask"},
  {name="multiplier"},
  {name="parallax"},
  {name="particles"},
  {name="physics body"},
  {name="physics collision"},
  {name="physics env"},
  {name="physics force"},
  {name="physics joint"},
  {name="pinch"},
  {name="scroll"},
  {name="set lang"},
  {name="shake"},
  {name="spin"},
  {name="sprite"},
  {name="swipe"},
  {name="sync audio text"},
  {name="text"},
  {name="text input"},
  {name="timer"},
  {name="transition"},
  {name="variable"},
  {name="video"},
}

local shapes = require("shapes")
local widget = require( "widget" )
local util = require(kwikGlobal.ROOT.."lib.util")

local numberOfRows=#model
local halfW = display.contentCenterX
local halfH = display.contentCenterY

---------------------------
M.name = "class"
M.selectedText = nil
M.objs = {}
--

local option, newText = util.newTextFactory{
    width    = 0,
    height   = 16,
}

local function shiftLayerTable(rootGroup, deltaX)
  if rootGroup == nil or rootGroup.layerTable == nil then
    return
  end

  for i=1, #rootGroup.layerTable do
    local obj = rootGroup.layerTable[i]
    if obj and obj.translate then
      obj:translate(deltaX, 0)
    end
    if obj and obj.rect and obj.rect.translate then
      obj.rect:translate(deltaX, 0)
    end
  end
end

local function setScrollVisible(self, isVisible)
  if self.scrollView == nil then
    return
  end

  if self.scrollView.isVisible == isVisible then
    return
  end

  self.scrollView.isVisible = isVisible
  for i=1, #self.objs do
    local obj = self.objs[i]
    obj.isVisible = isVisible
  end

  if isVisible and M.scrollView then
    M.scrollView:toFront()
  end

  local deltaX = isVisible and M.scrollView.width or -M.scrollView.width
  shiftLayerTable(self.rootGroup, deltaX)
end
--
local function createTable(triangle, rootGroup)
  -- print("@@@@ createTable")
  local labelText = display.newText{
      parent = rootGroup,
      text = M.name,
      x = triangle.x+18,
      y = triangle.y,
    fontSize = 10,
  }
  labelText.alpha = 0
  labelText:setFillColor( 0 )
  M.labelText = labelText

  local selectedText = display.newText{
    parent = rootGroup,
    text = "ALL",
    x = triangle.contentBounds.xMax + 2,
    y = triangle.y,
    fontSize = 10,
  }
  selectedText:setFillColor( 0 )
  selectedText.anchorX = 0
  M.selectedText = selectedText

  --
  local scrollView = widget.newScrollView
  {
    top                      = triangle.contentBounds.yMax,
    left                     = triangle.contentBounds.xMax,
    width                    = 64,
    height                   = #model*12,
    scrollHeight             = #model*12,
    hideBackground           = false,
    backgroundColor          = {0.8},
    verticalScrollDisabled   = false,
    horizontalScrollDisabled = true,
    friction                 = 2,
  }
  --scrollView.x=labelText.x
  ---[[

  local index = 0
  local function createRow(entry)
    -- print("createRow")
    local group = display.newGroup()
    -- name
    option.parent = group
    option.text   =  entry.name
    option.x = option.width/2 + 2 -- scrollView.x  --labelText.contentBounds.xMin - 100
    option.y = index * option.height + 12
    -- print(option.x, option.y)
    --
    local obj = newText(option)
    obj.name = entry.name
    obj.anchorX = 0
    -- print(obj.x, obj.y)
    -- local test = display.newRect(obj.x, obj.y, obj.width, obj.height)
    -- test:setFillColor(1,0,0,0.5)
    -- --
    scrollView:insert(obj)
    index = index + 1
    M.objs[index] = obj
  end
  --
  for k, entry in pairs(model) do
    createRow(entry)
  end
  --
  --scrollView.isVisible = false
  rootGroup:insert(scrollView)
  M.scrollView = scrollView
  --scrollView.anchorY = 0
--]]

end
--
--
function M:init(UI)
end
--
function M:create(UI, x, y)
  -- if self.rootGroup then return end
  self.UI = UI
  self.rootGroup = UI.editor.rootGroup
  self.triangle = shapes.triangle.equi( x, y+4, 20 )
  self.triangle:rotate(180)
  self.triangle.tap = function(event)
    -- print("triangle tap")
    setScrollVisible(self, not self.scrollView.isVisible)
    return true
  end
  ---
  self.triangle.mouse = function(event )
    print(event.name, event.type, event.y)
    --for k, v in pairs(event) do print(k, v) end
    -- if event.type == "down" then
    --     if event.isPrimaryButtonDown then
    --         print( "Left mouse button clicked." )
    --     elseif event.isSecondaryButtonDown then
    --         print( "Right mouse button clicked." )
    --     end
    -- end
    if M.labelText.alpha == 0 then
      M.labelText.alpha = 1
      self.rootGroup.layerTable:translate(M.scrollView.width, 0)
      timer.performWithDelay( 1000, function()
        M.labelText.alpha = 0
        self.rootGroup.layerTable:translate(-M.scrollView.width, 0)
      end)
    end
  end
  --
  self.rootGroup:insert(self.triangle)
  createTable(self.triangle, self.rootGroup)
  return self.scrollView
end
--
function M:didShow(UI)
  local rootGroup = self.rootGroup
  self.scrollView.isVisible = false

  if UI and UI.editor and UI.editor.layerClassFilterStore and self.selectedText then
    local selectedClass = UI.editor.layerClassFilterStore:get()
    self.selectedText.text = selectedClass or "ALL"
  end

  -- print("objs", #self.objs)
  for i=1, #self.objs do
    local obj = self.objs[i]
    function obj:tap(e)
      -- print(e.target.name)
      local selectedName = e.target.name
      M.selectedText.text = selectedName

      if UI and UI.editor and UI.editor.layerClassFilterStore then
        if selectedName == "ALL" then
          UI.editor.layerClassFilterStore:set(nil)
        else
          UI.editor.layerClassFilterStore:set(selectedName)
        end
      end

      setScrollVisible(M, false)
      return true
    end
    obj:addEventListener("tap",obj)
  end
  self.triangle:addEventListener("tap", self.triangle)
  --self.triangle:addEventListener( "mouse", self.triangle )

end
--
function M:didHide(UI)
  -- print("didHide")
  for i=1, #self.objs do
    local obj = self.objs[i]
    obj:removeEventListener("tap", obj)
  end
  self.triangle:removeEventListener("tap", self.triangle)
  --self.triangle:removeEventListener("mouse", self.triangle)

end
--
function M:hide()
  -- print("hide")
  self.triangle.isVisible = false
  setScrollVisible(self, false)
  self.selectedText.isVisible = false
end
--
function M:show ()
  -- print("show")
  self.triangle.isVisible = true
  setScrollVisible(self, false)
  self.selectedText.isVisible = true

  if self.UI and self.UI.editor and self.UI.editor.layerClassFilterStore and self.selectedText then
    local selectedClass = self.UI.editor.layerClassFilterStore:get()
    self.selectedText.text = selectedClass or "ALL"
  end
end
--
function  M:destroy(UI)
  -- print("destroy")
  for i=1, #self.objs do
    self.objs[i]:removeSelf()
  end
  self.objs = {}
end
--
return M