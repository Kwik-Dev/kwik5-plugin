local M = require(kwikGlobal.ROOT.."components.kwik.layer_base").new()
local util = require(kwikGlobal.ROOT.."lib.util")
local media_staging = require(kwikGlobal.ROOT.."lib.media_staging")

--
function M:isSingleton(layerName)
  for i = 1, #self.singleNames do
    if layerName == self.singleNames[i] then
      return true
    end
  end
  return false
end

--
function M:create(UI)
  local sceneGroup = UI.sceneGroup
  local layerName  = self.properties.target
  local props = self.properties
  local layerProps = self.layerProps
  local targetObj = sceneGroup[layerName]
  local obj
  --
  --
  local gx, gy = targetObj:localToContent(0, 0)
  local options = {}
  options.x = gx + (props.paddingX or 0)
  options.y = gy + (props.paddingY or 0)
  if layerProps.shapedWith then
    options.width = layerProps.width
    options.height = layerProps.height
  else
    options.width = layerProps.width/4
    options.height = layerProps.height/4
  end

    --
  -- because video is native object, it interfares with editor UI
  --
  if UI.props.turnOffNativeVideo then
    print(" ----- KWIK EDITOR: native vide is turned off ---")
    print(" ----- KWIK EDITOR: because video is native object, it interfares with editor UI ---")
    print(" -----    you can eanble it by turnOffNativeVideo = false -----")
    return
  end
  -- a bundled `.mp4` cannot be read on Android (there is no resource directory inside the APK), so
  -- the file the rest of this function loads is resolved first: a `.txt` twin is staged once and the
  -- staged copy is what gets checked and played (kwik5-plugin#41). On iOS, in the Simulator, and for
  -- a download this returns the caller's own path unchanged.
  local localUrl, localBase
  if props.isLocal then
    localUrl, localBase = media_staging.resolve(UI.props.assetDir .. props.url, UI.props.systemDir)
    -- check video file exists or not
    local videoPath = system.pathForFile(localUrl, localBase)
    if not util.isFile(videoPath) then
        print ("ERROR: video file not found :", UI.props.assetDir .. props.url)
        return
    end
  end
  --
  if self:isSingleton(layerName) then
    obj = sceneGroup[layerName]
    if obj == nil or obj.play == nil then
      print("singleton:newVideo")
      obj = native.newVideo(options.x, options.y, options.width, options.height)
      obj.isLoaded = false
    end
  else
    -- local circle = display.newCircle( options.mX, options.mY ,100 )
    --  obj = native.newVideo(0, 0, 100, 100)
    obj = native.newVideo(options.x, options.y, options.width, options.height)
    -- print(obj.x, obj.y)
  end


  --
  if obj and self:isSingleton(layerName) then
    if not obj.isLoaded then
      if self.isLocal then
        obj:load(localUrl or (UI.props.assetDir .. props.url), localBase or UI.props.systemDir)
      else
        obj:load(props.url, media.RemoteSource)
      end
      obj.isLoaded = true
    else
      obj:seek(0) --rewind video after play
      obj:pause()
    end
  else
      if props.isLocal then
        -- print("isLocal")
        obj:load(localUrl or (UI.props.assetDir .. props.url), localBase or UI.props.systemDir)
      else
        -- print("not isLocal")
        obj:load(props.url, media.RemoteSource)
      end
  end

  if props.autoPlay then
    -- print("@@@", UI.props.assetDir .. props.url, UI.props.systemDir)
    obj:play()
  end

  -- if self.classProps.paused then
  --   obj:pause()
  -- else
  --   obj:play()
  -- end

  self:setLayerProps(obj)
  --
  if props.keepImage  then
    obj.isVisible = false
    obj.name = layerName.."_video"
    obj.type = "video"
    obj.originalObj = sceneGroup[layerName]
    --sceneGroup:insert(obj)
    -- local origin = sceneGroup[layerName]
    -- if origin then
    --   obj.layerIndex = origin.layerIndex
    --   origin:removeSelf()
    -- else
    --   obj.layerIndex = obj.layerIndex + 1
    -- end
    -- sceneGroup[obj.name] = obj
    sceneGroup:insert(obj)
  else
    obj.name = layerName
    obj.type = "video"
    --sceneGroup:insert(obj)
    -- local origin = sceneGroup[layerName]
    -- if origin then
    --   obj.layerIndex = origin.layerIndex
    --   origin:removeSelf()
    -- else
    --   obj.layerIndex = obj.layerIndex + 1
    -- end
    if sceneGroup[layerName] and sceneGroup[layerName].removeSelf then
      sceneGroup[layerName]:removeSelf()
    end
    -- sceneGroup[layerName] = obj
    sceneGroup:insert(obj)
    -- UI.layers[obj.layerIndex] = obj
    ---
  end
  UI.videos[layerName.."_video"] = obj
  self.obj = obj

end
--
function M:didShow (UI)

  if self.loop or self.rewind then
    self.listener = function(event)
      if event.phase == "ended" then
        if self.rewind then
          self.obj:seek(0) --rewind video after play
        end
        if self.loop then
          self.obj:play()
        end
        if self.actions.onComplete then
          UI.scene:dispatchEvent({name = self.actions.onComplete, layer = self.obj})
        end
      end
    end
    obj:addEventListener("video", self.listener)
  end
end
--
function M:didHide(UI)
  local sceneGroup = UI.sceneGroup
  local layer = UI.layer
  if self.obj ~= nil then
    if self.loop or self.rewind then
      if self.obj ~= nil and self.listener ~= nil then
        self.obj:removeEventListener("video", self.listener)
        self.listener = nil
      end
    end
    --
    if self:isSingleton(layerName) then
      for i = 1, 32 do
        if audio.isChannelActive(i) then
        --   print('channel '..i..' is active')
        -- audio.setVolume( 0.01, {channel=i}  )
        end
      end
    else
      if self.obj then
        sceneGroup[self.obj.name] = nil
        self.obj:pause()
        self.obj:removeSelf()
        self.obj = nil
      end
    end
  end
end

---------------------------
M.set = function(instance)
  -- print(instance.x, instance.y, instance.width, instance.height)
  return setmetatable(instance, {__index = M})
end
--
return M
