local M = {}

local json = require("json")
local lfs = require("lfs")
local widget = require("widget")

local function loadJsonFile(fullPath)
  if not fullPath or fullPath == "" then
    return nil
  end

  local file = io.open(fullPath, "r")
  if not file then
    return nil
  end

  local contents = file:read("*a")
  io.close(file)

  if not contents or contents == "" then
    return nil
  end

  return json.decode(contents)
end

function M.listJsonFiles(folderPath)
  local files = {}
  if type(folderPath) ~= "string" or folderPath == "" then
    return files
  end

  local stat = lfs.attributes(folderPath)
  if not stat or stat.mode ~= "directory" then
    return files
  end

  for fileName in lfs.dir(folderPath) do
    if fileName ~= "." and fileName ~= ".." then
      if fileName:lower():match("%.json$") then
        files[#files + 1] = fileName
      end
    end
  end

  table.sort(files)
  return files
end

function M.mergeLayouts(folderPath, selectedFiles)
  local merged = {
    canvas = { width = 1920, height = 1280 },
    images = {},
    groups = {},
  }
  local nextImageId = 1
  local nextGroupId = 1
  local loadedCount = 0

  for i = 1, #selectedFiles do
    local fileName = selectedFiles[i]
    local fullPath = folderPath .. "/" .. fileName
    local layout = loadJsonFile(fullPath)
    if type(layout) == "table" then
      loadedCount = loadedCount + 1
      if type(layout.canvas) == "table" and loadedCount == 1 then
        merged.canvas = {
          width = layout.canvas.width or merged.canvas.width,
          height = layout.canvas.height or merged.canvas.height,
        }
      end

      local imageIdMap = {}
      local sourceImages = layout.images or {}
      for j = 1, #sourceImages do
        local srcImage = sourceImages[j]
        if type(srcImage) == "table" then
          local imageCopy = {}
          for k, v in pairs(srcImage) do
            imageCopy[k] = v
          end
          local oldId = srcImage.id
          imageCopy.id = nextImageId
          nextImageId = nextImageId + 1
          imageIdMap[oldId] = imageCopy.id
          merged.images[#merged.images + 1] = imageCopy
        end
      end

      local sourceGroups = layout.groups or {}
      local groupIdMap = {}
      local groupCopies = {}

      for j = 1, #sourceGroups do
        local srcGroup = sourceGroups[j]
        if type(srcGroup) == "table" then
          local groupCopy = {}
          for k, v in pairs(srcGroup) do
            groupCopy[k] = v
          end
          local oldGroupId = srcGroup.id
          groupCopy.id = nextGroupId
          nextGroupId = nextGroupId + 1
          groupIdMap[oldGroupId] = groupCopy.id
          groupCopies[#groupCopies + 1] = groupCopy
        end
      end

      for j = 1, #groupCopies do
        local groupCopy = groupCopies[j]
        if type(groupCopy.imageIds) == "table" then
          for k = 1, #groupCopy.imageIds do
            local oldImageId = groupCopy.imageIds[k]
            groupCopy.imageIds[k] = imageIdMap[oldImageId] or oldImageId
          end
        end
        if type(groupCopy.childGroupIds) == "table" then
          for k = 1, #groupCopy.childGroupIds do
            local oldChildId = groupCopy.childGroupIds[k]
            groupCopy.childGroupIds[k] = groupIdMap[oldChildId] or oldChildId
          end
        end
        merged.groups[#merged.groups + 1] = groupCopy
      end
    end
  end

  return merged, loadedCount
end

local function createToggleButton(parentGroup, labelText, x, y, width, height, onTap, fontSize)
  local buttonGroup = display.newGroup()
  parentGroup:insert(buttonGroup)

  local rect = display.newRoundedRect(buttonGroup, x, y, width, height, 8)
  rect:setFillColor(0.18, 0.18, 0.22)
  rect.strokeWidth = 2
  rect:setStrokeColor(0.35, 0.35, 0.42)

  local label = display.newText({
    parent = buttonGroup,
    text = labelText,
    x = x,
    y = y,
    font = native.systemFont,
    fontSize = fontSize or 10,
  })
  label:setFillColor(0.95, 0.95, 0.95)

  local function tapHandler(event)
    if onTap then
      onTap(event)
    end
    return true
  end

  rect:addEventListener("tap", tapHandler)
  label:addEventListener("tap", tapHandler)
  return buttonGroup
end

function M.showSelector(UI, jsonFiles, onConfirm)
  local modalRoot = display.getCurrentStage()
  local modal = display.newGroup()
  modalRoot:insert(modal)
  modal:toFront()

  local selected = {}
  local rows = {}
  for i = 1, #jsonFiles do
    selected[jsonFiles[i]] = true
  end

  local sw = display.contentWidth
  local sh = display.contentHeight

  local overlay = display.newRect(modal, display.contentCenterX, display.contentCenterY, sw, sh)
  -- Keep original canvas appearance: use transparent blocker instead of dimming.
  overlay:setFillColor(0, 0, 0, 0.001)
  overlay:addEventListener("touch", function() return true end)
  overlay:addEventListener("tap", function() return true end)

  local panelW = math.max(224, math.floor((sw / 3) * 0.8))
  local panelH = math.max(260, math.floor(math.min(sh - 40, 500) * 0.8))
  local panelX = math.max(panelW / 2 + 16, math.floor(sw * 0.23))
  local panel = display.newRoundedRect(modal, panelX, display.contentCenterY, panelW, panelH, 14)
  panel:setFillColor(0.12, 0.12, 0.14, 0.78)
  panel.strokeWidth = 2
  panel:setStrokeColor(0.28, 0.28, 0.32)

  local title = display.newText({
    parent = modal,
    text = "Select layout JSON files",
    x = panel.x,
    y = panel.y - panelH / 2 + 20,
    font = native.systemFontBold,
    fontSize = 14,
  })
  title:setFillColor(1, 1, 1)

  local info = display.newText({
    parent = modal,
    text = "Checked files will be merged and imported",
    x = panel.x,
    y = title.y + 18,
    width = panelW - 30,
    align = "center",
    font = native.systemFont,
    fontSize = 11,
  })
  info:setFillColor(0.85, 0.85, 0.9)

  local scroll = widget.newScrollView({
    left = panel.x - panelW / 2 + 20,
    top = info.y + 14,
    width = panelW - 40,
    height = panelH - 132,
    horizontalScrollDisabled = true,
    isBounceEnabled = true,
    backgroundColor = {0.09, 0.09, 0.11, 0.35},
  })
  modal:insert(scroll)

  local contentGroup = display.newGroup()
  scroll:insert(contentGroup)

  for i = 1, #jsonFiles do
    local fileName = jsonFiles[i]
    local rowY = (i - 1) * 30 + 18

    local check = widget.newSwitch({
      style = "checkbox",
      x = 22,
      y = rowY,
      initialSwitchState = true,
      onPress = function(event)
        selected[fileName] = event.target.isOn
      end,
    })
    check:scale(0.5, 0.5)
    contentGroup:insert(check)

    local text = display.newText({
      parent = contentGroup,
      text = fileName,
      x = 54,
      y = rowY,
      width = (panelW - 90),
      align = "left",
      font = native.systemFont,
      fontSize = 11,
    })
    text.anchorX = 0
    text:setFillColor(0.95, 0.95, 0.95)

    rows[#rows + 1] = { name = fileName, check = check }
  end

  contentGroup.y = 0
  if #jsonFiles > 0 then
    scroll:setScrollHeight(#jsonFiles * 30 + 14)
  end

  local function closeModal()
    if modal and modal.removeSelf then
      modal:removeSelf()
      modal = nil
    end
  end

  local actionY = panel.y + panelH / 2 - 20
  local gap = 8
  local buttonW = math.max(62, math.floor((panelW - 44) / 3))
  local buttonH = 26
  local leftCenterX = panel.x - panelW / 2 + 12 + buttonW / 2

  createToggleButton(
    modal,
    "Toggle",
    leftCenterX,
    actionY,
    buttonW,
    buttonH,
    function()
      local shouldSelectAll = false
      for i = 1, #rows do
        if not selected[rows[i].name] then
          shouldSelectAll = true
          break
        end
      end

      for i = 1, #rows do
        selected[rows[i].name] = shouldSelectAll
        rows[i].check:setState({ isOn = shouldSelectAll })
      end
    end,
    12
  )

  createToggleButton(
    modal,
    "Cancel",
    leftCenterX + buttonW + gap,
    actionY,
    buttonW,
    buttonH,
    function()
      closeModal()
    end,
    12
  )

  createToggleButton(
    modal,
    "Import",
    leftCenterX + (buttonW + gap) * 2,
    actionY,
    buttonW,
    buttonH,
    function()
      local picked = {}
      for i = 1, #jsonFiles do
        local name = jsonFiles[i]
        if selected[name] then
          picked[#picked + 1] = name
        end
      end

      if #picked == 0 then
        native.showAlert("alert", "Please select at least one JSON file")
        return
      end

      closeModal()
      if onConfirm then
        onConfirm(picked)
      end
    end,
    12
  )

  modal:toFront()
end

return M
