M = {}

M.menu = {
  {name = "Animation", icon = "toolAnim", commandClass = "animation"},
  {name = "Audio", icon = "addAudio", commandClass = "audio"},
  {name = "Image", icon = "toolLayer", commandClass = "image"},
  {name = "Layer", icon = "toolLayer", commandClass = "layer"},
  {name = "Page", icon = "toolPage", commandClass = "page"},
  {
    name = "Controls",
    icon = "actions",
    children = {
      {name = "Action", icon = "actions", commandClass = "action"},
      {name = "Condition", icon = "", commandClass = "condition"},
      {name = "Loop", icon = "", commandClass = "loop"},
      {
        name = "External Code",
        icon = "AddCode",
        commandClass = "externalcode"
      },
      {name = "Language", icon = "Lang", commandClass = "language"},
      -- {name = "Random", icon = "", commandClass = "random"},
      {name = "Timer", icon = "Timers", commandClass = "timer"},
      {
        name = "Variable",
        icon = "addVar",
        commandClass = "variable"
      }
    }
  },
  {
    name = "Interactions",
    icon = "toolInter",
    children = {
      {
        name = "Button",
        icon = "intButton",
        commandClass = "button"
      },
      -- {name = "App Rating", icon = "", commandClass = "app"},
      {
        name = "canvas",
        icon = "intCanvas",
        commandClass = "canvas"
      },
      {name = "Screenshot", icon = "", commandClass = "screenshot"},
      -- Buy Product / Restore Product. Uncommented for kwik5-plugin#47-adjacent work:
      -- the class and the renderer always existed (`purchase.buy` / `purchase.restore` in
      -- commands/pageX/actionX.lua), but the editor never offered it because this line was
      -- commented out. The project-side glue it requires is `components/store/{model,IAP}.lua`
      -- (shipped by kwik5-project-template; see the manual page "In-App Purchase").
      {name = "Purchase", icon = "", commandClass = "purchase"}
    }
  },
  {
    name = "Replacements",
    icon = "toolLayer",
    children = {
      {name = "Countdown", icon = "", commandClass = "countdown"},
      {
        name = "filter",
        icon = "animFilter",
        commandClass = "filter"
      },
      {
        name = "Multiplier",
        icon = "repMultiplier",
        commandClass = "multiplier"
      },
      {
        name = "Partciles",
        icon = "repParticles",
        commandClass = "particles"
      },
      {name = "ReadMe", icon = "repSync", commandClass = "readme"},
      {
        name = "Sprite",
        icon = "repSprite",
        commandClass = "sprite"
      },
      {name = "Video", icon = "repVideo", commandClass = "video"},
      {name = "Web", icon = "repWeb", commandClass = "web"}
    }
  },
  {name = "Physics", icon = "toolPhysics", commandClass = "physics"}
}

M.commands = {
  action = {
    play = {_target = "", params = ""},
    playRandom = {filter = "", playOnce = true},
    playSequential = {filter = "", playOnce = true}
  },

  animation = {
    pause = {_target = ""},
    resume = {_target = ""},
    play = {_target = ""},
    playRandom = {filter = "", playOnce = true},
    playSequential = {filter = "", playOnce = true}
  },
  audio = {
    record = {
      -- pageX/actionX.lua: AC.Audio:record(UI, {{duration}}, "{{filename}}",
      -- {{alpha}}, {{autoPlay}}, {{volume}}, "{{listener}}")
      duration = 0,
      filename = "",
      alpha = 1,
      autoPlay = false,
      volume = 1,
      listener = "",
    },
    muteUnmute = {},
    play = {
      _target = "",
      -- These five are bare placeholders in pageX/actionX.lua (:62), so an empty
      -- string is not a default at all: it renders
      -- `AC.Audio:play(UI, obj, , , , , "")`, which is not Lua. Values follow
      -- audioAction.lua:53-59 (`_channel or props.channel`).
      --   channel 0  - default Corona channel
      --   delay   0  - ms, `timer.performWithDelay(delay, ...)`, so 0 = now
      --   loops   0  - `audio.play{loops=}`, 0 = play once (-1 = forever)
      --   fadein  0  - ms, 0 = no fade-in
      --   volume  1  - 0..1, 1 = full volume
      channel = 0,
      delay = 0,
      loops = 0,
      fadein = 0,
      volume = 1,
      listener = ""
      -- timerName = "", -- timer id
    },
    rewind = {
      _target = "",
    },
    pause = {
      _target = "",
    },
    stop = {
      _target = "",
    },
    resume = {
      _target = "",
    },
    setVolume = {
      _target = "",
      -- audio.setVolume(volume, channel): 1 is full volume
      volume = 1,
    },
    setMasterVolume = {
      volume = 1,
    },
    fade = {
      _target = "",
      -- audio.fade{time=duration, volume=volume}: duration is ms, volume is the
      -- level to fade *to*, so 0 fades this channel out over a second
      duration = 1000,
      volume = 0
    },
    fadeOut = {
      _target = "",
      duration = 1000,
    },
  },

  button = {
    onOff = {_target = "", toggle = true, enable = true},
  },

  canvas = {
    brush = {
      size = NIL,
      color = NIL,
    },
    erase = {},
    undo  = {},
    redo = {}
  },

  condition = {
    -- actionX.lua:135 renders `if {{A1_}} {{A2_Operand}} {{A3_}} {{AB_Condition}}
    -- {{B1_}} {{B2_Operand}} {{B3_}} then`: the operands are source text, not
    -- arguments, so "" produced `if  ==  then`. 0 == 0 parses, and the B group is a
    -- second complete comparison joined by `and`, so the whole line reads
    -- `if 0 == 0 and 0 == 0 then`.
    __if = {
      A1_ = 0,
      A2_Operand = "==",
      A3_ = 0,
      AB_Condition = "and",
      B1_ = 0,
      B2_Operand = "==",
      B3_ = 0
    },
    _elseif = {
      A1_ = 0,
      A2_Operand = "==",
      A3_ = 0,
      AB_Condition = "and",
      B1_ = 0,
      B2_Operand = "==",
      B3_ = 0
    },
    -- `if {{expression}} then` - "false" parses and keeps the branch shut
    __if_ = {expression="false"},
    _elseif_={expression="false"},
    _else = {},
    _end = {}
  },

  countdown = {
    play = {_target =""},
    stop = { _target = ""},
    reset = { _target = ""}
  },

  externalcode = {
    -- inserted verbatim as a whole line (actionX.lua:179), so an empty value is an
    -- empty line - valid, but a row with nothing in it. A comment is valid whatever
    -- the surrounding block is, and reads as the placeholder it is.
    code = {line = "-- code"}
  },

  filter = {
    pause = {_target = ""},
    resume = {_target = ""},
    play = {_target = ""},
    cancel = {_target = ""},
  },

  image = {
    edit = {
      _target = "",
      -- Bare placeholders in `AC.Image:edit(obj, x, y, width, height, xScale,
      -- yScale, rotation)` (actionX.lua:213). imageAction.lua applies each one only
      -- `if x then`, and 0 is truthy in Lua, so these are real values, not
      -- "leave it alone": 0 for a size collapses the object, 1 for a scale is the
      -- value that changes nothing.
       x = 0,
       y = 0,
       width = 0,
       height = 0,
       xScale = 1,
       yScale = 1,
       rotation = 0
    }
  },

  language = {
    set = {
      lang = "",
      reload = true
    }
  },

  layer = {
    showHide = {
      _target = "",
      hide = true,
      toggle = true,
      time = 0,
      delay = 0
    },
    frontBack = {
      _target = "",
      front = true
    }
  },

  loop = {
    -- The loop commands insert source text, not arguments: a bare `{{condition}}`
    -- or `{{i_exp}}` is code. The defaults below are the ones that parse and do the
    -- least: the loop bodies never run (`while false`, `for ... in next, {}`) or
    -- never spin (`until( true )`).
    _while = {condition="false"},
    _for_next = {i_exp="k", v_exp="v", t_exp="{}"},
    _for_pairs = {k_exp="k", v_exp="v", t_exp="{}"},
    _repeat = {},
    _until = {condition="true"}
  },

  multiplier = {
    play = {_target = ""},
    stop = {_target = ""},
  },

  page = {
    autoPlay = {
      -- pageX/actionX.lua: AC.Page:autoPlay({{effect}}, {{delay}}, {{duration}})
      -- and pageAction.lua:6 `M:autoPlay(effect, delay, duration)` turns `duration`
      -- into the runtime's own `options.time`. The old `time` here was read by
      -- neither, so it is gone rather than left to look editable.
      --   delay    5    - SECONDS (Application.lua:393 does `delay*1000`)
      --   duration 1000 - MILLISECONDS (the transition's `time`), not 10
      -- `effect` stays "" on purpose: pageAction.lua:7 treats that as "no effect",
      -- and the template quotes it (`"{{effect}}"`) so "" reaches it as a string.
      effect = "",
      delay = 5,
      duration = 1000,
    },
    -- pageAction.lua `M:showHideNavigation(mode)`: "" toggles, "show" and "hide" are
    -- absolute. The template quotes it, so "" reaches the action as a string rather
    -- than as nothing (`showHideNavigation()` used to be rendered with a `target`
    -- placeholder that the catalogue never declared).
    showHideNavigation = {mode = ""},
    reload = {canvas = true},
    gotoPage = {
      pageName = "",
      effect = "",
      -- seconds to wait before the transition, and its time in ms (0 was a
      -- zero-length transition)
      delay = 0,
      duration = 1000,
    }
  },

  particles = {
    play = {_target = ""},
    stop = {_target = ""},
  },

  physics = {
    applyForce = {_target = "", xForce = 0, yForce = 0},
    -- pageX/actionX.lua:324 was `AC.Physics:setBodyType(obj, {{type}})` - unquoted, so
    -- the only value that could work was a number, and physicsAction.lua:8 assigns it
    -- to `obj.bodyType`, which is a string ("static" / "dynamic" / "kinematic").
    -- The template quotes it now, so the default is a plain string.
    setBodyType = {_target = "", type = "dynamic"},
    gravity = {_target = "", xg =0, yg = 0 }
  },

  purchase = {
    buy = {product = ""},
    restore = {_target = ""}
  },

  screenshot = {
    take = {
      title = "",
      message = "",
      shutter = true,
      hideLayers = {}
    }
  },

  sprite = {
    play = {
      _target = "",
      sequence = ""
    },
    pause = {
      _target = ""
    }
  },

  syncAudioText = {
    play = {_target = ""}, --  language = "", type = "", channel = ""
  },

  timer = {
    create = {
      name = "",
      -- timerAction.lua:6 `timer.performWithDelay(delay*1000, fn, loop)`: delay is
      -- SECONDS, and `loop` is the iteration count - 0 or omitted means repeat
      -- forever, so 1 is the one-shot default.
      delay = 1,
      loop = 1,
      autoPlay = true,
      onComplete = "",
    },
    cancel = {
      _target = ""
    },
    pause = {
      _target = ""
    },
    resume = {
      _target = ""
    }
  },

  variable = {
    restartTrackVars = {},
    -- actionX.lua:407-413 picks the branch by valueType: "function" inserts the
    -- value as code, "string" quotes it, anything else runs `tonumber({{value}})`
    -- - which an empty value makes `tonumber()`, a syntax error. A number and the
    -- explicit "number" type keep the third branch valid.
    editVar = {_target="", value=0, valueType="number"}
  },

  video = {
    play = {_target = ""},
    pause = {_target = ""},
    resume = {_target = ""},
    rewind = {_target = ""},
    seek = {_target = "", seconds=0},
    muteUnmute = {}
  },

  web = {
    goto = {url = ""}
  }
}

return M
