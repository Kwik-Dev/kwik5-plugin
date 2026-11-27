local exports = {}

local lustache = require("lustache")
local json     = require("json")

local lfs = require( "lfs" )

local archInfo = system.getInfo("architectureInfo")
local isWindows = archInfo == "x86" or archInfo == "x64" or
                 archInfo == "IA64" or archInfo == "ARM"

-- Common key-event handler shared by all editor tables that track
-- altDown / controlDown / shiftDown on a target object (self or M).
function exports.onKeyEvent(target, event)
  target.altDown    = false
  target.controlDown = false
  target.shiftDown  = false
  if isWindows then
    if event.phase == "down" then
      target.altDown = event.isCtrlDown and event.isShiftDown
      if event.keyName == "leftControl" or event.keyName == "rightControl" then
        target.controlDown = true
      elseif event.keyName == "leftShift" or event.keyName == "rightShift" then
        target.shiftDown = true
      end
    end
  else
    if (event.keyName == "leftAlt" or event.keyName == "rightAlt") and event.phase == "down" then
      target.altDown = true
    elseif (event.keyName == "leftControl" or event.keyName == "rightControl") and event.phase == "down" then
      target.controlDown = true
    elseif (event.keyName == "leftShift" or event.keyName == "rightShift") and event.phase == "down" then
      target.shiftDown = true
    end
  end
end

function exports.pwd(path)
  return path:match("(.-)[^%.]+$")
end

function exports.root(path)
  local parent = exports.pwd(path)
  return parent:sub(1, parent:len()-1):match("(.-)[^%.]+$")
end


function exports.pairsByKeys (t, f)
	local a = {}
	for n in pairs(t) do table.insert(a, n) end
	table.sort(a, f)
	local i = 0      -- iterator variable
	local iter = function ()   -- iterator function
		i = i + 1
		if a[i] == nil then return nil
		else return a[i], t[a[i]]
		end
	end
	return iter
end


function exports.PATH (path)
	local ret = path
	if isWindows then
			ret = ret:gsub('/','\\')
	end
	return ret
end

function exports.isFile(name)
	if type(name)~="string" then return false end
	if not exports.isDir(name) then
		-- io.open(r) works on read-only filesystems (iOS bundle, Android APK assets)
		-- os.rename requires write permission and fails on device resource dirs
		local f = io.open(name, "r")
		if f then io.close(f); return true end
		return false
	end
	return false
end

function exports.isFileOrDir(name)
	if type(name)~="string" then return false end
	local f = io.open(name, "r")
	if f then io.close(f); return true end
	return exports.isDir(name)
end

function exports.isDir(name)
	if type(name)~="string" then return false end
	local cd = lfs.currentdir()
	local is = lfs.chdir(name) and true or false
	lfs.chdir(cd)
	return is
end
--------
---
function exports.jsonFile(filename )
  local path = system.pathForFile(filename, system.ResourceDirectory )
  local contents
  local file = io.open( path, "r" )
  if file then
     contents = file:read("*a")
     io.close(file)
     file = nil
  end
  return contents
end

function exports.renderer (tmpltPath, outPath, model)
	--- .lua
	local file, errorString = io.open( tmpltPath..".lua", "r" )
	if not file then
		print( "File error: " .. errorString )
	else
		local contents = file:read( "*a" )
		io.close( file )
		local output = lustache:render(contents, model)

		local scenePath = outPath:gsub("models/", "")
		local file, errorString = io.open( scenePath..".lua", "w+" )
		if not file then
			print( "File error: " .. errorString )
		else
			output = string.gsub(output, "\r\n", "\n")
			file:write( output )
			io.close( file )
		end
	end
	-- .json
	local file, errorString = io.open( outPath..".json", "w+" )
	if not file then
		print( "File error: " .. errorString )
	else
		local output = json.encode(model)
		file:write( output )
		io.close( file )
	end
end

-- Calculates anchor points
function exports.repositionAnchor(object, newAnchorX, newAnchorY)
    local origX = object.x;
    local origY = object.y
    if object.repositionDone == nil then
        object.repositionDone = true;
        if newAnchorX ~= 0.5 or newAnchorY ~= 0.5 then
            local width = object.width;
            local height = object.height
            local xCoord = width * (newAnchorX - .5)
            local yCoord = height * (newAnchorY - .5)
            object.x = origX + xCoord;
            object.y = origY + yCoord
            object.oriX = object.x;
            object.oriY = object.y
        end
    end
end

function exports.readWeight(path)
  local weight = 0
  --local path = _path.."/"..file
         -- Open the file handle
  local file, errorString = io.open( path, "r" )

  if not file then
      -- Error occurred; output the cause
      print( "File error: " .. errorString )
  else
      -- Output lines
      for line in file:lines() do
          if line:find(".weight") then
              local pos = line:find("=")
              weight = line:sub(pos + 1)
             -- print( line, weight )
              break
          end
      end
      -- Close the file handle
      io.close( file )
  end
  file = nil
  return tonumber(weight) or 0
end

function exports.newLineswithWeight(_path, file, weight)
  local weight = 0
  local path = _path.."/"..file
         -- Open the file handle
  local file, errorString = io.open( path, "r" )
  if not file then
      -- Error occurred; output the cause
      print( "File error: " .. errorString )
  else
     local lines = file:lines()
      -- Output lines
      for i, line in next, lines do
          if line:find(".weight") then
              lines[i] = "$.weight="..weight
             -- print( line, weight )
              io.close( file )
              return lines
          end
      end
      table.insert(lines, 1, "$.weight="..weight)
      io.close( file )
      -- Close the file handle
      return lines
  end
  return nil
end

function exports.getLayer(UI, name)
  for i, v in next, UI.layers do
    if v.name == name then
      return v
    end
  end
end

function exports.split(str, sep)
  local out = {}
  for m in string.gmatch(str, "[^" .. sep .. "]+") do
    out[#out + 1] = m
  end
  return out
end


function exports.swapLangSuffix(name, lang)
  local t =name:split("/")
  return  t[1].."/".. lang
end

function exports.swapLangPrefix(name, lang)
  local t = name:split("/")
  -- print(name, t[1], t[2])
  return "sync/"..lang.."/".. t[3]
end

function exports.readSyncText(path, sentenceDirPath)
  local fullPath = system.pathForFile(path, system.ResourceDirectory)
  local file = io.open(fullPath, "r")
  if not file then
      print("Error opening file: " .. fullPath)
      return {}
  end

  local contents = file:read("*a")
  io.close(file)

  -- Remove carriage returns
  contents = contents:gsub("\r", "")
  -- Insert newline markers before every timestamp group.
  -- This assumes that each row starts with a number like "0.185760"
  contents = contents:gsub("(%d+%.%d+)[\t%s]+(%d+%.%d+)[\t%s]+", "\n%1\t%2\t")
  -- Remove any leading newline
  contents = contents:gsub("^%s*\n", "")

  local data = {}

  for line in contents:gmatch("([^\n]+)") do
    line = line:gsub("^%s*(.-)%s*$", "%1") -- trim whitespace
    local startTime, endTime, text = line:match("^([%d%.]+)[\t%s]+([%d%.]+)[\t%s]+(.*)$")
    if startTime and endTime and text then
      local newline = false
      if text:find("/n") then
        newline = true
        text = text:gsub("/n", "")
      end
      table.insert(data, {
        start = string.format("%.3f", tonumber(startTime)),
        out = string.format("%.3f", tonumber(endTime)),
        name = text,
        file = text:lower()..".mp3",
        action = "",
        newline = newline
      })
      -- print("Parsed: " .. startTime .. " - " .. endTime .. " - " .. text)
    else
      print("Invalid line format: '" .. line .. "'")
    end
  end

  -- print("Total parsed entries: " .. #data)
  for i, v in ipairs(data) do
    if system.pathForFile(sentenceDirPath.."/"..v.file, system.ResourceDirectory) == nil then
      print("checking each mp3 for each word. You may ignore Warning above for", sentenceDirPath.."/"..v.file)
      v.file = ""
    end
  end

  return data
end

----------------------------------
--
local function newText(option)
  local obj = display.newText(option)
  obj:setFillColor(0)
  return obj
end

local appFont = native.systemFont
-- if ( "android" == system.getInfo( "platform" ) or isWindows ) then
--   appFont = native.systemFont
-- else
--   -- appFont = "HelveticaNeue-Light"
--   appFont = "HelveticaNeue"
-- end
---
function exports.newTextFactory(_option) -- this is global
  local option = {
    text = "",
    x    = 0,
    y    = 0,
    width    = 0,
    height   = 20,
    font     = appFont,
    fontSize = 10,
    align    = "left"
  }
  if _option then
    for k,v in pairs(_option) do
      option[k] = v
    end
    if _option.anchorX then
      return option, function(option)
        local obj = display.newText(option)
        obj:setFillColor(0)
        obj.anchorX = _option.anchorX
        return obj
      end
    elseif _option.setFillColor then
      return option, function(option)
        local obj = display.newText(option)
        obj:setFillColor(_ootion.setFillColor)
        return obj
      end
    end
  end
  return option, newText
end

function exports.newTextField(option)
  		-- Create native text field
      local textField = native.newTextField( option.x, option.y, option.width, option.height )
      textField.font = native.newFont( appFont,option.fontSize )
      --textField:resizeFontToFitHeight()
      --textField:setReturnKey( "done" )
      --textField.placeholder = "Enter text"
      textField:addEventListener( "userInput", function()
        -- print("userInput")
      end )
      --native.setKeyboardFocus( textField )
      if type(option.text) == "string" then
        textField.text = option.text
      else
        textField.text = ""
        -- print(debug.traceback("textField.text is not a string"))
      end
      if option.parent then
        option.parent:insert(textField)
      end
      return textField
end

function exports.download(url, filename, dir)
  local function networkListener( event )
    if ( event.isError ) then
        print( "Network error - download failed: ", event.response )
    elseif ( event.phase == "began" ) then
        print( "Progress Phase: began" )
    elseif ( event.phase == "ended" ) then
        print( "Displaying response image file" )
        -- myImage = display.newImage( event.response.filename, event.response.baseDirectory, 60, 40 )
        -- myImage.alpha = 0
        -- transition.to( myImage, { alpha=1.0 } )
    end
  end

  local params = {}
  params.progress = true

  network.download(
    url,
    "GET",
    networkListener,
    params,
    filename,
    dir or system.TemporaryDirectory
  )
end


-- https://stackoverflow.com/questions/7526223/how-do-i-know-if-a-table-is-an-array

local function isArray(t)
  return #t > 0 and next(t, #t) == nil
end

function exports.flattenKeys(_parentKey, v)
  -- print(_parentKey)
  local ret = {}
  local parentKey = _parentKey or ""
  if type(v) == "table" then
    for key, value in pairs(v) do
      if type(value) ~="table" or isArray(value) then
        if key ~="_proxy" then
          flatten_key = parentKey .."_"..key
          ret[flatten_key] = value
        end
      elseif (key~="target" and key~="UI" and key ~= "__index" and key~="_class" and key ~="_functionListeners" and key~="_tableListeners" and key~="_proxy" and kye ~="screenHandler") then
        local _ret = exports.flattenKeys(parentKey .."_"..key, value)
        for kk, vv in pairs(_ret) do
          ret[kk] = vv
        end
      else
        ret[parentKey .."_"..key] = value
      end
    end
  else
    ret[parentKey] = v
  end
  return ret
end

exports.isArray = isArray


function exports.toBoolean(str)
  if type(str) == 'boolean' then
      return str
  end
  return str and string.lower(str) == "true" and true or false
end

function exports.toNumber (var)
  if type(var) == "string" then
    print("1")
    return tonumber(var)
  elseif type(var) == "table" then
    return 0
  end
  print("2", type(var))
  return tonumber(var)
end

local function compare(a,b)
  return a.name < b.name
end

function exports.sortProps(tbl)
  table.sort(tbl,compare)
end

-- ---------------------------------------------------------------------------
-- Editor / boundary helpers
-- ---------------------------------------------------------------------------

--- Compute design-space → screen-space offset when running inside the editor.
local function editorOffset()
  local offsetX, offsetY = 0, 0
  if kwikGlobal and kwikGlobal.editor then
    local editorScale = (kwikGlobal.scale or 1)
    local designWidth  = 480 * editorScale
    local designHeight = 320 * editorScale
    if display.contentHeight > display.contentWidth then
      designWidth  = 320 * editorScale
      designHeight = 480 * editorScale
    end
    offsetX = display.contentCenterX - designWidth  * 0.5
    offsetY = display.contentCenterY - designHeight * 0.5
  end
  return offsetX, offsetY
end

--- Convert a design-space (x, y) coordinate to screen-space.
-- In the editor, design coords are scaled and offset; at runtime they are 1:1.
-- @param x  design-space x
-- @param y  design-space y
-- @return   sx, sy in screen/content space
function exports.designToScreen(x, y)
  local editorScale = (kwikGlobal and kwikGlobal.scale or 1)
  local offsetX, offsetY = editorOffset()
  return x * editorScale + offsetX, y * editorScale + offsetY
end

--- Convert design-space coordinates to LOCAL coordinates within a sceneGroup.
-- obj.x / obj.y inside a group are LOCAL, not content-space.  This function
-- computes the local value that places the object at the correct on-screen
-- position for the given design coordinate, regardless of editor scale.
-- Design space: x in [0,480], y in [0,320] (or swapped for portrait).
-- @param design_x   design x coordinate
-- @param design_y   design y coordinate
-- @param sceneGroup the parent display group of the object
-- @return local_x, local_y  (values to assign to obj.x / obj.y)
function exports.designToLocal(design_x, design_y, sceneGroup)
  local editorScale = (kwikGlobal and kwikGlobal.scale or 1)
  local isPortrait = display.contentHeight > display.contentWidth
  local baseHalfW = isPortrait and 160 or 240  -- half of design width  (480/2)
  local baseHalfH = isPortrait and 240 or 160  -- half of design height (320/2)
  -- Step 1: design → content space (centered on contentCenter, scaled by editorScale)
  local contentX = display.contentCenterX + (design_x - baseHalfW) * editorScale
  local contentY = display.contentCenterY + (design_y - baseHalfH) * editorScale
  -- Step 2: content → sceneGroup local space (invert group transform)
  if sceneGroup then
    local sxScale = sceneGroup.xScale
    local syScale = sceneGroup.yScale
    if not sxScale or sxScale == 0 then sxScale = 1 end
    if not syScale or syScale == 0 then syScale = 1 end
    return (contentX - sceneGroup.x) / sxScale,
           (contentY - sceneGroup.y) / syScale
  end
  return contentX, contentY
end

--- Populate `options.xBounds` / `options.yBounds` from a design-space boundaries table.
-- @param options      table to mutate
-- @param boundaries   table with fields xMin, xMax, yMin, yMax (design-space)
-- @return options
function exports.applyBoundsOptions(options, boundaries)
  local editorScale = (kwikGlobal and kwikGlobal.scale or 1)
  local offsetX, offsetY = editorOffset()
  if type(boundaries.xMin) == "number" then
    options.xBounds = { boundaries.xMin * editorScale + offsetX, boundaries.xMax * editorScale + offsetX }
  end
  if type(boundaries.yMin) == "number" then
    options.yBounds = { boundaries.yMin * editorScale + offsetY, boundaries.yMax * editorScale + offsetY }
  end
  return options
end

--- Convert a Solar2D contentBounds table (screen space) to design-space boundaries.
-- @param b        table with xMin, xMax, yMin, yMax in content space
-- @param padding  optional numeric padding (default 0)
-- @return table with xMin, xMax, yMin, yMax in design space
function exports.contentToDesignBounds(b, padding)
  padding = padding or 0
  local editorScale = (kwikGlobal and kwikGlobal.scale or 1)
  local designWidth  = 480 * editorScale
  local designHeight = 320 * editorScale
  if display.contentHeight > display.contentWidth then
    designWidth  = 320 * editorScale
    designHeight = 480 * editorScale
  end
  local offsetX = display.contentCenterX - designWidth  * 0.5
  local offsetY = display.contentCenterY - designHeight * 0.5
  return {
    xMin = (b.xMin - offsetX) / editorScale - padding,
    xMax = (b.xMax - offsetX) / editorScale + padding,
    yMin = (b.yMin - offsetY) / editorScale - padding,
    yMax = (b.yMax - offsetY) / editorScale + padding,
  }
end

--- Draw a red debug rectangle representing a design-space boundary in screen space.
-- Only draws when kwikGlobal.editor is truthy and both axes are present.
-- @param boundaries  table with fields xMin, xMax, yMin, yMax (design-space)
-- @param parent      optional display group to insert into; when provided the rect
--                    is drawn in the parent's LOCAL coordinate space (design coords)
--                    so the parent's own transform handles placement.  When nil the
--                    rect is drawn in a new root-level group using screen-space coords.
-- @return displayGroup or nil
function exports.drawDebugBoundsRect(boundaries, parent)
  if not (kwikGlobal and kwikGlobal.editor
      and type(boundaries.xMin) == "number" and type(boundaries.yMin) == "number") then
    return nil
  end
  local xMin, xMax, yMin, yMax
  if parent then
    -- Convert design-space boundaries to the parent's local coordinate space.
    local x1, y1 = exports.designToLocal(boundaries.xMin, boundaries.yMin, parent)
    local x2, y2 = exports.designToLocal(boundaries.xMax, boundaries.yMax, parent)
    xMin, xMax = x1, x2
    yMin, yMax = y1, y2
  else
    -- Draw in root screen space: convert design coords using editorScale + offset.
    local editorScale = (kwikGlobal.scale or 1)
    local designWidth  = 480 * editorScale
    local designHeight = 320 * editorScale
    if display.contentHeight > display.contentWidth then
      designWidth  = 320 * editorScale
      designHeight = 480 * editorScale
    end
    local offsetX = display.contentCenterX - designWidth  * 0.5
    local offsetY = display.contentCenterY - designHeight * 0.5
    xMin = boundaries.xMin * editorScale + offsetX
    xMax = boundaries.xMax * editorScale + offsetX
    yMin = boundaries.yMin * editorScale + offsetY
    yMax = boundaries.yMax * editorScale + offsetY
  end
  local debugGroup = display.newGroup()
  if parent then parent:insert(debugGroup) end
  local top    = display.newLine(xMin, yMin, xMax, yMin)
  local bottom = display.newLine(xMin, yMax, xMax, yMax)
  local left   = display.newLine(xMin, yMin, xMin, yMax)
  local right  = display.newLine(xMax, yMin, xMax, yMax)
  for _, line in ipairs({ top, bottom, left, right }) do
    line:setStrokeColor(1, 0, 0, 0.8)
    line.strokeWidth = 2
    debugGroup:insert(line)
  end
  return debugGroup
end

--<PATH_TO_HOME>/Documents/GitHub/kwik5/sandbox/Ps/react-uxp-styles/Project/Solar2D/templates/components/layer_props.lua
--<PATH_TO_HOME>/Documents/GitHub/kwik5/sandbox/Ps/react-uxp-styles/Project/Solar2D/src/App/../templates/components/layer_props.lua: No such file or directory
return exports