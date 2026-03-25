local name = ...
local parent, root = newModule(name)
local toolbar = require(kwikGlobal.ROOT.."editor.parts.toolbar")
local util = require(kwikGlobal.ROOT.."editor.util")

local instance =
  require("commands.kwik.baseCommand").new(
  function(params)
    local UI = params.UI
    local props = params.props
    -- printKeys(params)
    -- for i, v in next, UI.editor.selections do
    --   print("", v.text)
    -- end
    --
    if UI.editor.selections and #UI.editor.selections > 1 then
      -- use selection to load the props and if saved, apply it to the selected layers
      -- how to tell multiple editor to save button' event?
      --
      -- first check, obj's class are all the same or not. if not show them an alert
      local class = nil
      for i, obj in next, UI.editor.selections do
        if i == 1 then
          class = obj.class
        end
        if obj.class ~= class then
          util.alert("You can not edit multiple objects with different classes.")
          return
        end
      end

        local path = util.getParent(props)
        UI.scene.app:dispatchEvent {
          name = "editor.selector.selectLayer",
          UI = UI,
          path = path,
          isIndex = props.isIndex,
          layer = props.layer
        }

    else
      -- edit one layer
      -- local layer = UI.editor.selections[1]
      if props.class and props.class:len() > 0 then
        if props.class == "audio" then
          -- print(props.audio)
          UI.scene.app:dispatchEvent {
            name = "editor.selector.selectAudio",
            UI = UI,
            class = props.class,
            subclass = props.subclass,
            isNew = false,
            audio = props.audio
            -- toogle = true -- <========
          }
        elseif props.class == "timer" then
          -- print(props.timer)
          UI.scene.app:dispatchEvent {
            name = "editor.selector.selectTimer",
            UI = UI,
            class = props.class,
            isNew = false,
            timer = props.timer
            -- toogle = true -- <========
          }
        elseif props.class == "variable" then
          -- print(props.variable)
          UI.scene.app:dispatchEvent {
            name = "editor.selector.selectVariable",
            UI = UI,
            class = props.class,
            isNew = false,
            variable = props.variable
            -- toogle = true -- <========
          }
        elseif props.class == "joint" then
          -- print(props.joint)
          UI.scene.app:dispatchEvent {
            name = "editor.selector.selectJoint",
            UI = UI,
            class = props.class,
            isNew = false,
            joint = props.joint
            -- toogle = true -- <========
          }
        else
          UI.scene.app:dispatchEvent {
            name = "editor.selector.selectTool",
            UI = UI,
            class = props.class,
            isNew = false,
            layer = props.layer
            -- toogle = true -- <========
          }
        end
      elseif UI.editor.currentType == "group" then
        UI.scene.app:dispatchEvent {
          name = "editor.selector.selectGroup",
          UI = UI,
          class = "group",
          group = props.layer
        }
      else
        local path = util.getParent(props)
        UI.scene.app:dispatchEvent {
          name = "editor.selector.selectLayer",
          UI = UI,
          path = path,
          isIndex = props.isIndex,
          layer = props.layer
        }
      end
    end

    -- local props = UI.useClassEditorProps()
    -- for k, v in pairs(props) do
    --   print("", k, v)
    -- end

    -- toolbar:toogleToolMap()

    --
    -- TBI
    --  show layerProps table for editor with save/cancel buttons
    --
  end
)
--
return instance
