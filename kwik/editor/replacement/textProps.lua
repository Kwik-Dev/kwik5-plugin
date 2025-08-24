local current = ...
local parent, root = newModule(current)
local M = require(kwikGlobal.ROOT.."editor.parts.baseProps").new()
---------------------------
local assetTable = require(kwikGlobal.ROOT.."editor.asset.assetTable")
local layerTable = require(kwikGlobal.ROOT.."editor.parts.layerTable")
local libUtil    = require(kwikGlobal.ROOT.."lib.util")

M.name = "textProps"
M.class = "sync"
M.type = "line" -- sequenceData
local obj, sentenceDir

function M:setActiveProp(value)
  --print("setActiveProp", self.name)
  local UI = self.UI
  --
  assetTable:hide()
  layerTable:show()
  --
  local name =self.activeProp or ""
  for i,v in next, self.objs or {} do
    if v.text == name then -- should be _filename
      v.field.text = "sync/"..value
    elseif v.text == "sentenceDir" then
      sentenceDir = value:sub(1, value:len()-4)
      v.field.text = "sync/"..sentenceDir
    end
   -- print(v.text)
  end
  --print("Warning activeProp name is not found for", self.activeProp)

  --  update listbox by reading timecodes txt
  --    check word.mp3 in sentenceDir
  local listbox = require(parent.."listbox")
  local path = "App/" .. UI.book.."/assets/audios/sync/"..value
  local sentenceDirPath = "App/"..UI.book.."/assets/audios/sync/"..sentenceDir

  --print("@@@@ path" , path)
  --print("@@@@ sentenceDirPath" , sentenceDirPath)

  local entries = libUtil.readSyncText(path,sentenceDirPath )
  listbox:setValue(entries, self.type)
end

function M:getValue()
  local ret = {}
  for i, v in next, self.objs do
    local key, value = v.text,  v.field.text
    if key == "_filename" then
      key = "filename"
    elseif key:find("color") or key:find("Color") then
      if type(value) == "table" then
        value = {r= tonumber(value[1])/255, g=tonumber(value[2])/255, b=tonumber(value[3])/255, a=(tonumber(value[4]) or 1)}
      else
        local nums = libUtil.split(value, ',')
        value = {r= tonumber(nums[1])/255, g=tonumber(nums[2])/255, b=tonumber(nums[3])/255, a=(tonumber(nums[4]) or 1)}
      end

    end
    ret[key] = value
    print("", key, value)
  end
  return ret
end

function M:showThumnail()
end

return M