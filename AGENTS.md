# AGENTS.md - Kwik5 Plugin for Solar2D

This file documents the essential information for AI agents working on the Kwik5 codebase.

## Project Overview

**Kwik5** is a visual authoring plugin for Solar2D (formerly Corona SDK) that enables creating interactive books, apps, and games through a visual editor. It provides:

- A visual editor interface for managing scenes/pages
- Component-based architecture for layers, animations, audio, physics, etc.
- Template-based code generation using Mustache (lustache)
- Bookstore navigation system for multi-book apps
- HTTP server mode for external tool integration

## Project Type & Technology Stack

- **Platform**: Solar2D (Lua-based game/app framework)
- **Language**: Lua 5.1
- **Architecture**: Component-based with Robotlegs-inspired DI/MVC
- **UI Framework**: MaterialUI (MUI) for editor interface
- **State Management**: Nanostores (ported to Lua)
- **Template Engine**: Lustache (Mustache for Lua)

## Directory Structure

```
/
├── kwik.lua                    # Main plugin entry point
├── metadata.lua                # Plugin metadata for Solar2D
├── kwik/                       # Core plugin source
│   ├── components/             # Component implementations
│   │   ├── common/             # Shared components (myComponent, screen, etc.)
│   │   ├── kwik/               # Layer types (layer_image, layer_button, etc.)
│   │   ├── mui/                # MaterialUI wrapper components
│   │   ├── bookstore/          # Bookstore navigation system
│   │   └── custom/             # Custom user components
│   ├── controller/             # MVC controllers
│   │   ├── scene.lua           # Scene lifecycle management
│   │   ├── Application.lua     # App singleton
│   │   └── ApplicationUI.lua   # UI controller
│   ├── editor/                 # Visual editor implementation
│   │   ├── parts/              # Editor UI parts (tables, selectors)
│   │   ├── [feature]/          # Feature editors (layer, page, audio, etc.)
│   │   └── scripts/            # Shell script templates
│   ├── commands/               # Action commands
│   │   ├── kwik/               # Built-in commands
│   │   ├── common/             # Shared commands
│   │   └── app/                # App-specific commands
│   ├── lib/                    # Utility libraries
│   ├── server/                 # HTTP server for external integration
│   ├── test/                   # Testing utilities
│   └── template/               # Code generation templates
├── resources/                  # Static resources
│   ├── template/               # Project templates for code generation
│   └── images/                 # Icons, filters, particles
└── .github/workflows/          # CI/CD (template deployment)
```

## Essential Commands

### No Build System
This is a Lua plugin for Solar2D - there is no traditional build system. Changes are effective immediately when the Solar2D Simulator restarts.

### Testing
- Tests are located in `kwik/test/`
- Run tests via the editor with `kwikGlobal.unitTest = true` in bootstrap props
- Test helper functions in `kwik/test/helper.lua`

### CI/CD
- **GitHub Actions**: `.github/workflows/kwik-base-proj.yaml`
- Deploys template updates to `kwik5-project-template` repo on push to `main`
- Only deploys `resources/template/` directory

## Code Patterns & Conventions

### Module Pattern
Every module follows this pattern:

```lua
local M = {}

-- Dependencies using kwikGlobal.ROOT for path resolution
local util = require(kwikGlobal.ROOT.."lib.util")

-- Module functions
function M:init(UI)
  -- Initialization
end

function M:create(UI)
  -- Create UI elements
end

function M:didShow(UI)
  -- Show/enable handlers
end

function M:didHide(UI)
  -- Hide/disable handlers
end

function M:destroy(UI)
  -- Cleanup
end

return M
```

### Global Path Resolution
Always use `kwikGlobal.ROOT` for requiring modules:

```lua
local module = require(kwikGlobal.ROOT.."path.to.module")
```

Available globals:
- `kwikGlobal.PATH` - Base path string
- `kwikGlobal.ROOT` - Root module prefix (e.g., "kwiksher.kwik.")
- `kwikGlobal.RESOUCES` - Resources module prefix
- `kwikGlobal.RESOUECES_PATH` - Resources path string
- `kwikGlobal.scale` - Editor scaling factor (0.25 default)
- `kwikGlobal.gotoLastBook` - Restore last selection
- `kwikGlobal.unitTest` - Enable test mode
- `kwikGlobal.httpServer` - Enable HTTP server
- `kwikGlobal.showPageName` - Show page name overlay

### Scene/Component Lifecycle
Components follow a strict lifecycle:

1. **init** - Set up state, no display objects
2. **create** - Create display objects, insert into UI.sceneGroup
3. **didShow** - Start animations, enable listeners
4. **didHide** - Pause animations, disable listeners
5. **destroy** - Remove display objects, cleanup

### Custom print() Function
The codebase overrides `print()` to add file/line context:

```lua
-- Output format: "filename:line args..."
print("debug message") -- -> "myfile.lua:42 debug message"
```

Use `printTable(tbl)` to print table contents sorted by key.
Use `printKeys(tbl)` to print just table keys.

### Event Handling
Uses Solar2D's event model with MUI integration:

```lua
-- MUI callback pattern
obj.callBack = function(event)
  local name = event.target.muiOptions.name
  -- handle event
end

-- Touch events
obj:touch({phase="ended"})

-- Mouse events (right-click)
obj:dispatchEvent{name="mouse", target=obj, isSecondaryButtonDown=true}
```

## Naming Conventions

### Files
- Lowercase with underscores: `layer_image.lua`, `my_component.lua`
- Editor files in `editor/[feature]/index.lua`
- Controllers in `controller/*.lua`

### Variables
- `UI` - The ApplicationUI instance (passed to most functions)
- `M` - Module table (standard Lua pattern)
- `obj` - Display object reference
- Props/Properties tables use PascalCase keys

### Module Loading
Modules are auto-loaded via the custom `require()` in `kwik.lua`:
- Tries `kwikGlobal.ROOT .. modName` first
- Falls back to searching through folder list
- Handles folder-to-module path conversion

## Key Architectural Concepts

### Application Context
- `Application.lua` - Singleton app instance
- `ApplicationUI.lua` - UI controller per scene
- `scene.lua` - Composer scene wrapper
- Robotlegs-style event dispatching via `app:dispatchEvent()`

### Editor Architecture
- Editor is a singleton that manages visual editing
- Uses nanostores for state management (bookStore, pageStore, layerStore, etc.)
- Tools are dynamically loaded based on `layerTools` and `pageTools`
- Clipboard system for copy/paste

### Template System
- Templates use Mustache syntax with lustache
- Located in `resources/template/`
- Generated files go to `App/[book]/components/[page]/`
- Shell scripts (.command for Mac, .bat for Windows) handle file operations

### Bookstore System
- Multi-book app navigation
- State machine controller (SMC) for page transitions
- Download manager for IAP content

## Important Gotchas

1. **Module Caching**: Solar2D caches modules aggressively. Use `package.loaded["module"] = nil` to force reload during development.

2. **Scene Group Insertion**: Always insert display objects into `UI.sceneGroup`, not `self.view` directly.

3. **Path Resolution**: Never use hardcoded paths. Always use `system.pathForFile()` with `system.ResourceDirectory` or `system.DocumentsDirectory`.

4. **Editor Scaling**: The editor runs at 0.25 scale (`kwikGlobal.scale`). UI coordinates must account for this.

5. **Git Workflow**:
   - `main` branch triggers template deployment
   - `develop` branch for active development
   - Template changes auto-push to `kwik5-project-template`

6. **HTTP Server**: The editor can run an HTTP server (`kwikGlobal.httpServer = true`) for external tool integration (e.g., Photoshop exporter).

7. **Clipboard**: Editor has a clipboard system at `editor.clipboard` for copy/paste operations.

8. **Layer Classes**: Layer types are mapped in `layerTools` table. New layer types must be registered there.

9. **Nil Handling**: Code uses a custom `NIL` sentinel value:
   ```lua
   NIL = setmetatable({},{__tostring=function() return "nil" end})
   ```

10. **Windows vs Mac**: Shell scripts have `.command` (Mac) and `.bat` (Windows) versions generated from `.tmplt` templates.

## Testing

### Test Structure
- `kwik/test/helper.lua` - Test utilities for UI automation
- `kwik/test/index.lua` - Test runner
- Test suites in `kwik/test/[feature]/`

### Test Helper Functions
```lua
helper.selectBook(name)
helper.selectPage(name)
helper.selectLayer(name, class)
helper.clickButton(name)
helper.clickProp(objs, name)
```

### Running Tests
Enable in bootstrap:
```lua
kwikGlobal.unitTest = true
```

## External Dependencies

The plugin expects these Solar2D libraries:
- `composer` - Scene management
- `display` - Graphics/display
- `timer` - Timer functionality
- `transition` - Animations
- `json` - JSON parsing
- `syncSound` - Audio synchronization (external)
- `gtween`/`btween` - Tweening libraries (external)
- `dmc_gesture` - Gesture recognition (external)
- `dmc_multitouch` - Multi-touch (external)

## File Generation

The editor generates files from templates:

1. **Templates** in `resources/template/` use Mustache syntax
2. **Shell scripts** in `editor/scripts/` handle file operations
3. **Generated code** goes to `App/[book]/components/[page]/`

Example template syntax:
```mustache
{{#layers}}
  {{name}} = {{value}}
{{/layers}}
```

## Version Control

- `.gitignore` excludes: server tests, `.env`, build artifacts
- Never commit `.env` files (contain environment-specific config)
- Template files (`.tmplt`) are source; generated scripts are runtime


## GitButler MCP

- **Instruction**: "Whenever you modify files or create new code, you MUST immediately call the GitButler MCP 'update-virtual-branches' tool. Do not wait for me to ask. Ensure all changes are correctly categorized into their respective virtual lanes. Report what files are notified to GitButtler"
