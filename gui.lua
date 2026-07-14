-- ╔══════════════════════════════════════════════════════════════════════════╗
-- ║        W O L Y W A R E   S T E A L T H  ·  L O C A L   G U I   M O D U L E ║
-- ╠══════════════════════════════════════════════════════════════════════════╣
-- ║  Fetched on demand via loadstring(game:HttpGet(...)) by the main stealth  ║
-- ║  script's config_loader.lua, ONLY when getgenv().WolyLocalGUI is set —   ║
-- ║  kept out of the main script entirely so anyone who never uses the       ║
-- ║  local-GUI mode never has this code injected into their game at all.     ║
-- ║                                                                          ║
-- ║  Returns a single function: buildMileniumGUI(Settings, wolyMemAdd, wolyTimeIt) ║
-- ║    Settings   — the live Settings table to read/write (mutated in place) ║
-- ║    wolyMemAdd — from the main script's core/overhead.lua; not a global,  ║
-- ║                 so it has to cross this loadstring boundary as an        ║
-- ║                 explicit argument. Accounts for the GUI's own native     ║
-- ║                 Instance memory footprint in Stats Spoof.                ║
-- ║    wolyTimeIt — same deal; times the GUI's own recurring poll loop so    ║
-- ║                 Stats Spoof's CPU figure accounts for it too.            ║
-- ║                                                                          ║
-- ║  Builds an in-game settings menu using the third-party "Milenium" UI     ║
-- ║  library (fetched fresh, cached after first use). Covers every stealth-  ║
-- ║  build feature, grouped into Aim/Visual/Misc categories, with click-to-  ║
-- ║  capture keybinds, live keybind<->GUI sync, named config save/load/      ║
-- ║  autoload (a layout-independent Lua-table format, not the Milenium       ║
-- ║  library's own position-based one), and a text config import/export     ║
-- ║  tab. Delete toggles the menu.                                          ║
-- ╚══════════════════════════════════════════════════════════════════════════╝

local MILENIUM_URL = "https://raw.githubusercontent.com/i77lhm/Libraries/refs/heads/main/Millenium/Library.lua"

-- Rough hand-estimated figure (same idea as SkinChanger's wolyMemAdd calls)
-- for the native Instance memory ~20 tabs' worth of Frames/TextLabels/
-- TextButtons costs — collectgarbage("count") only sees the Lua GC heap,
-- not these, so without this Stats Spoof's Mem figure would quietly read
-- low by however much the menu itself actually costs.
local MILENIUM_GUI_MEM_ESTIMATE_MB = 1.5

-- Cached after the first successful fetch so Load/Import (which destroy and
-- rebuild the whole GUI to refresh every widget's displayed value) don't
-- need a fresh ~200KB network round-trip through game:HttpGet every single
-- time — each rebuild only needs a fresh EXECUTION of the compiled chunk
-- (loadstring's return value is callable repeatedly; running it again is
-- what actually produces a brand-new getgenv().library table/window), not a
-- fresh download+compile. Fewer network calls = fewer places for a rebuild
-- to silently fail from a slow/dropped request.
local cachedMileniumChunk = nil

local function buildMileniumGUI(Settings, wolyMemAdd, wolyTimeIt)
    if not cachedMileniumChunk then
        local ok, fetchErr = pcall(function() return game:HttpGet(MILENIUM_URL) end)
        if not ok then
            warn("Wolyware Stealth: failed to fetch Milenium library — " .. tostring(fetchErr) .. " — menu unavailable, settings stay at defaults.")
            return
        end
        local body = fetchErr -- pcall's second return above IS the HttpGet result when ok

        local loadOk, chunkOrErr = pcall(loadstring, body)
        if not loadOk or not chunkOrErr then
            warn("Wolyware Stealth: Milenium library failed to compile — " .. tostring(chunkOrErr))
            return
        end
        cachedMileniumChunk = chunkOrErr
    end

    local runOk, library = pcall(cachedMileniumChunk)
    if not runOk or type(library) ~= "table" then
        warn("Wolyware Stealth: Milenium library errored on load — " .. tostring(library))
        return
    end

    -- Save configs under Wolyware/ instead of the library's own default
    -- "milenium" folder — every path we build ourselves goes through
    -- library.directory, so reassigning it here is enough (the library's
    -- own "milenium/fonts"+"milenium/configs" folders it made on load are
    -- just harmless leftover empties at that point, since Save/Load below
    -- are our own name-based implementation, not the library's).
    library.directory = "Wolyware"
    pcall(function()
        if makefolder and isfolder then
            if not isfolder(library.directory) then makefolder(library.directory) end
            if not isfolder(library.directory .. "/configs") then makefolder(library.directory .. "/configs") end
        end
    end)

    local UserInputService = game:GetService("UserInputService")

    local window = library:window({ name = "wolyware", suffix = "lite", gameInfo = "wolyware lite — local GUI config", size = UDim2.new(0, 700, 0, 640) })

    -- Drop the library's built-in "32 days left, <name><suffix>" footer text —
    -- it's a licensing/trial nag baked into library:window that doesn't apply
    -- to us. Wrapped in pcall in case the library ever renames this item.
    pcall(function() window.items["other_info"].Text = "" end)

    -- The library's left-hand tab list (window.button_holder) is a plain
    -- fixed-height Frame with no scrolling of its own — fine for the 3-5
    -- tabs it was designed around, but with 13+ feature tabs plus its own
    -- Configs tab, entries past the bottom just spill out past the window
    -- edge with nothing to scroll them into view. Wrap it in a real
    -- ScrollingFrame so the whole sidebar list scrolls instead.
    pcall(function()
        local buttonHolder = window.button_holder
        local sideFrame = buttonHolder.Parent

        local scrollFrame = Instance.new("ScrollingFrame")
        scrollFrame.Name = "\0"
        scrollFrame.BackgroundTransparency = 1
        scrollFrame.BorderSizePixel = 0
        scrollFrame.Position = buttonHolder.Position
        scrollFrame.Size = buttonHolder.Size
        scrollFrame.ScrollBarThickness = 3
        scrollFrame.ScrollBarImageColor3 = Color3.fromRGB(70, 70, 76)
        scrollFrame.CanvasSize = UDim2.new(0, 0, 0, 0)
        scrollFrame.ZIndex = buttonHolder.ZIndex
        scrollFrame.Parent = sideFrame

        buttonHolder.Position = UDim2.new(0, 0, 0, 0)
        buttonHolder.Size = UDim2.new(1, -6, 0, 0)
        buttonHolder.AutomaticSize = Enum.AutomaticSize.Y
        buttonHolder.Parent = scrollFrame

        local function refreshCanvas()
            scrollFrame.CanvasSize = UDim2.new(0, 0, 0, buttonHolder.AbsoluteSize.Y + 20)
        end
        buttonHolder:GetPropertyChangedSignal("AbsoluteSize"):Connect(refreshCanvas)
        refreshCanvas()
    end)

    -- ── small helpers for the array/dict-shaped Settings fields ────────
    local function splitList(str)
        local out = {}
        for piece in tostring(str or ""):gmatch("[^,]+") do
            local trimmed = piece:match("^%s*(.-)%s*$")
            if trimmed ~= "" then out[#out + 1] = trimmed end
        end
        return out
    end
    local function joinList(list)
        return table.concat(list, ", ")
    end
    local function dictKeys(dict)
        local out = {}
        for k, v in pairs(dict) do if v then out[#out + 1] = k end end
        table.sort(out)
        return out
    end
    local function applyDictSelection(dict, allKeys, selected)
        local selectedSet = {}
        for _, k in ipairs(selected) do selectedSet[k] = true end
        for _, k in ipairs(allKeys) do dict[k] = selectedSet[k] or nil end
    end

    -- Milenium's own :dropdown() widget has a real bug — its row-label
    -- TextLabel's Text is hardcoded to the literal string "Dropdown" in the
    -- library source, completely ignoring options.name (every other widget
    -- type — toggle/slider/textbox/button — DOES use cfg.name correctly;
    -- dropdown is the one exception). dropdown() returns its internal cfg
    -- table with a metatable, and cfg.items is the exact same table the
    -- label instance lives in (`local items = cfg.items` inside the
    -- library), so the safe workaround is just overwriting that instance's
    -- Text ourselves right after creation instead of patching the library.
    local function dropdownFixed(container, options)
        local dd = container:dropdown(options)
        if dd and dd.items and dd.items.name then
            dd.items.name.Text = options.name
        end
        return dd
    end

    -- Renders a live Settings snapshot back into the same hand-editable Lua
    -- table literal shape as wolyware_stealth_config.lua, so whatever's been
    -- tweaked in the GUI can be copy-pasted out as a static text config too.
    local function luaSerialize(value, indent)
        indent = indent or ""
        local t = typeof(value)
        if t == "string" then
            return string.format("%q", value)
        elseif t == "number" or t == "boolean" then
            return tostring(value)
        elseif t == "Color3" then
            return string.format("Color3.fromRGB(%d, %d, %d)", math.floor(value.R * 255 + 0.5), math.floor(value.G * 255 + 0.5), math.floor(value.B * 255 + 0.5))
        elseif t == "table" then
            local isArray, n = true, 0
            for k in pairs(value) do
                n = n + 1
                if type(k) ~= "number" then isArray = false end
            end
            if n == 0 then return "{}" end
            local childIndent = indent .. "    "
            local lines = {}
            if isArray then
                for _, v in ipairs(value) do
                    lines[#lines + 1] = childIndent .. luaSerialize(v, childIndent) .. ","
                end
            else
                local keys = {}
                for k in pairs(value) do keys[#keys + 1] = k end
                table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
                for _, k in ipairs(keys) do
                    lines[#lines + 1] = childIndent .. "[" .. string.format("%q", tostring(k)) .. "] = " .. luaSerialize(value[k], childIndent) .. ","
                end
            end
            return "{\n" .. table.concat(lines, "\n") .. "\n" .. indent .. "}"
        else
            return "nil"
        end
    end

    -- Deep-merges src into dst in place — only keys present in src change;
    -- everything else in dst stays as-is. Shared by both the Configs tab's
    -- Save/Load (which store Settings as a plain Lua table literal, keyed
    -- by field NAME — immune to GUI layout changes, unlike the library's
    -- own position-based get_config()/load_config()) and Config Output's
    -- Import.
    local function mergeInto(dst, src)
        for k, v in pairs(src) do
            if type(v) == "table" and type(dst[k]) == "table" then
                mergeInto(dst[k], v)
            else
                dst[k] = v
            end
        end
    end

    -- ── autoload the last-used config, BEFORE any widget below reads
    -- Settings as its "default" ─────────────────────────────────────────
    -- Every toggle/slider built further down captures `default =
    -- Settings.X.Y` ONCE, at construction time — it has no way to notice a
    -- later change to Settings.X.Y and repaint itself. Running the merge
    -- here, before window:seperator/tab/section calls start, means every
    -- widget gets built with the ALREADY-CORRECT autoloaded values instead
    -- of whatever localDefaults() shipped with. Doing this merge AFTER
    -- widget construction (like Save/Load do, where a full destroy+rebuild
    -- of the whole GUI is expected and cheap) still updated Settings
    -- correctly — gameplay behavior was right — but the GUI itself kept
    -- showing the pre-merge defaults (usually all-off) until you manually
    -- touched something, which read as "load did nothing."
    local LAST_CONFIG_MARKER = library.directory .. "/last_stealth_config.txt"
    pcall(function()
        if isfile and isfile(LAST_CONFIG_MARKER) then
            local lastName = readfile(LAST_CONFIG_MARKER)
            if lastName and lastName ~= "" then
                local cfgPath = library.directory .. "/configs/" .. lastName .. ".cfg"
                if isfile(cfgPath) then
                    local chunk = loadstring(readfile(cfgPath))
                    if chunk then
                        local ok, result = pcall(chunk)
                        if ok and type(result) == "table" then
                            mergeInto(Settings, result)
                        end
                    end
                end
            end
        end
    end)

    -- ── keep GUI toggles synced with keybind-driven changes ─────────────
    -- stealth/keybinds_stealth.lua flips several Settings.X.Enabled fields
    -- directly in response to in-game key presses (Panic Key, Toggle ESP,
    -- Toggle Silent Aim, etc.) — completely bypassing the GUI. The toggle
    -- widgets above only ever push GUI -> Settings (via their own
    -- MouseButton1Click), so a keybind flip left the switch showing stale
    -- state until the user happened to click it. This polls each registered
    -- Settings getter a few times a second and pushes Settings -> GUI
    -- through the same cfg.set(bool) the widget's own click handler uses,
    -- whenever it's drifted from what the GUI last showed.
    local guiSyncEntries = {}
    local function syncToggleWithSetting(widget, getter)
        guiSyncEntries[#guiSyncEntries + 1] = { get = getter, widget = widget, last = getter() }
    end
    -- Runs its own polling loop rather than a RunService connection, so like
    -- AutoClicker's own poll loop, its cost wouldn't be seen by
    -- wolyCpuMsPerFrame at all unless explicitly timed — wrapped in
    -- wolyTimeIt (from core/overhead.lua, loaded BEFORE this file
    -- specifically so it's available here as a real upvalue, not a global
    -- lookup) so Stats Spoof's "Hide Wolyware Usage" actually accounts for
    -- the GUI's own overhead instead of it leaking into the real CPU stat
    -- unexplained.
    task.spawn(function()
        while true do
            task.wait(0.15)
            wolyTimeIt(function()
                for _, entry in ipairs(guiSyncEntries) do
                    local ok, current = pcall(entry.get)
                    if ok and current ~= entry.last then
                        entry.last = current
                        pcall(function()
                            entry.widget.set(current)
                            -- The click handlers flip widget.enabled
                            -- themselves before calling set() — updating it
                            -- here too so a manual click right after an
                            -- external sync reads the CURRENT state instead
                            -- of a stale pre-sync one (which would otherwise
                            -- silently no-op the first click after every
                            -- keybind-driven change).
                            entry.widget.enabled = current
                        end)
                    end
                end
            end)
        end
    end)

    -- ── click-to-capture keybind fields ─────────────────────────────────
    -- The library's own `keybind` widget only ever reports a bool back to
    -- its callback (see cfg.set in the library source) — it never exposes
    -- which physical key got bound, so it can't populate a Settings.X.Key
    -- STRING field. Built on top of `textbox` instead: clicking it releases
    -- keyboard focus immediately (no typing) and arms capture; the next key
    -- press becomes the bound key, same "click, then press" UX as the
    -- library's own widget, just wired to write a KeyCode name string.
    local capturingKeybind = nil
    local function addKeybindCapture(section, label, defaultVal, setter)
        local box = section:textbox({ name = label, default = defaultVal, callback = setter })
        local input = box.items.input
        input.Focused:Connect(function()
            -- Deferred rather than called synchronously here — Roblox's
            -- TextBox:ReleaseFocus() is unreliable when called from inside
            -- its own Focused handler (the focus transition isn't finished
            -- yet), and if it silently fails to release, the game's own
            -- controls (movement, inventory hotkeys, etc.) stay disabled
            -- the way they always do while a real TextBox has focus.
            task.defer(function() input:ReleaseFocus() end)
            capturingKeybind = box
            input.TextColor3 = Color3.fromRGB(0, 160, 240)

            -- Auto-cancel if no key follows within a few seconds. Without
            -- this, clicking a field and then clicking away (instead of
            -- pressing a key) left capture silently armed FOREVER — the
            -- very next key pressed ANYWHERE, even much later during normal
            -- gameplay (e.g. an inventory hotkey), would get silently
            -- swallowed and rebound to whatever field was last clicked,
            -- instead of reaching the game.
            local thisCapture = box
            task.delay(5, function()
                if capturingKeybind == thisCapture then
                    capturingKeybind = nil
                    input.TextColor3 = Color3.fromRGB(72, 72, 72)
                end
            end)
        end)
        return box
    end
    UserInputService.InputBegan:Connect(function(input, gameProcessed)
        if not capturingKeybind then return end
        if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
        -- Backspace unbinds instead of Escape — Escape is also Roblox's own
        -- native pause/settings-menu key, and pressing it while capturing
        -- was ALSO popping that menu open on top of everything (mouse
        -- unlocks, camera freezes). Backspace has no such conflict.
        local keyName = (input.KeyCode == Enum.KeyCode.Backspace) and "" or input.KeyCode.Name
        capturingKeybind.set(keyName)
        capturingKeybind.items.input.TextColor3 = Color3.fromRGB(72, 72, 72)
        capturingKeybind = nil
    end)

    -- ── One left-sidebar tab per feature, each its own single section —
    -- every field in localDefaults() above gets a control here, grouped
    -- under category separators (Aim / Visual / Misc). ─────────────────
    window:seperator({ name = "Aim" })

    do
        local tMain, tLock = window:tab({ name = "Targeting", tabs = { "Main", "Target Lock" } })

        local section = tMain:column({}):section({ name = "Targeting", default = true, size = 1 })
        section:toggle({ name = "Ignore Knocked", default = Settings.Targeting.IgnoreKnocked, callback = function(v) Settings.Targeting.IgnoreKnocked = v end })
        section:toggle({ name = "Ignore Invisible", default = Settings.Targeting.IgnoreInvisible, callback = function(v) Settings.Targeting.IgnoreInvisible = v end })
        section:slider({ name = "Low Health Cutoff", min = 0, max = 100, interval = 1, default = Settings.Targeting.LowHealthCutoff, callback = function(n) Settings.Targeting.LowHealthCutoff = n end })
        section:toggle({ name = "Team Check", default = Settings.Targeting.TeamCheck, callback = function(v) Settings.Targeting.TeamCheck = v end })

        -- Global-ish binds that don't belong to any one feature tab —
        -- kept here since Targeting is the first tab in the menu.
        local global = tMain:column({}):section({ name = "Global", default = true, size = 1 })
        -- No "Master Enabled" toggle here on purpose — Settings.Global.Enabled
        -- is forced true unconditionally right below where Settings gets
        -- built (see "always-on master switch"), so there's nothing for a
        -- toggle to control. The Panic Key below still works as a real kill
        -- switch (it flips Settings.Global.Enabled directly at runtime,
        -- same as always). Notifications lives in the Configs tab's
        -- Settings panel, not here — was briefly duplicated in both places.
        addKeybindCapture(global, "Panic Key (disable everything)", Settings.Global.Keybinds.PanicKey, function(v) Settings.Global.Keybinds.PanicKey = v end)
        addKeybindCapture(global, "Focus Target (rage bind)", Settings.Global.Keybinds.FocusTarget, function(v) Settings.Global.Keybinds.FocusTarget = v end)

        local tl = tLock:column({}):section({ name = "Target Lock", default = true, size = 1 })
        tl:toggle({ name = "Enabled", default = Settings.TargetLock.Enabled, callback = function(v) Settings.TargetLock.Enabled = v end })
        -- Settings.TargetLock.Keybind is a dead field — the actual live key
        -- stealth/keybinds_stealth.lua checks is Global.Keybinds.TargetLock
        -- (same discrepancy noted in main/gui.lua for the full build).
        addKeybindCapture(tl, "Keybind", Settings.Global.Keybinds.TargetLock, function(v) Settings.Global.Keybinds.TargetLock = v end)
        dropdownFixed(tl, { name = "Selection Mode", items = { "Auto", "Manual" }, default = Settings.TargetLock.SelectionMode, callback = function(v) Settings.TargetLock.SelectionMode = v end })
    end

    -- One sidebar entry ("Silent Aim") with FIVE sub-tabs, using the
    -- library's own multi-page tab feature (the `tabs = {...}` list) — click
    -- the sidebar entry once and an in-page tab strip appears to switch
    -- between Main/Prediction/FOV/Weapon Lists/Anti-Curve, instead of either
    -- cramming everything into fractional-height columns (illegibly small,
    -- painful to scroll) or bloating the sidebar with 5 separate top-level
    -- entries. Every sub-page still gets its own full-height column+section
    -- (size = 1), so each section's internal scroll area is roomy.
    do
        local saMain, saPred, saFov, saWeapons, saAntiCurve = window:tab({
            name = "Silent Aim",
            tabs = { "Main", "Prediction", "FOV", "Weapon Lists", "Anti-Curve" },
        })

        local sa = saMain:column({}):section({ name = "Silent Aim", default = true, size = 1 })
        -- Restored — with no toggle AND no keybind, this had no way to ever
        -- be turned on at all.
        sa:toggle({ name = "Enabled", default = Settings.SilentAim.Enabled, callback = function(v) Settings.SilentAim.Enabled = v end })
        sa:slider({ name = "Hit Chance", min = 0, max = 100, interval = 1, default = Settings.SilentAim.HitChance, callback = function(n) Settings.SilentAim.HitChance = n end })
        sa:toggle({ name = "Closest Part", default = Settings.SilentAim.Closest, callback = function(v) Settings.SilentAim.Closest = v end })
        dropdownFixed(sa, { name = "Hit Part (if not Closest)", items = { "Head", "HumanoidRootPart", "Torso", "UpperTorso" }, default = Settings.SilentAim.HitPart, callback = function(v) Settings.SilentAim.HitPart = v end })
        sa:slider({ name = "Hitbox Scale", min = 0.1, max = 2, interval = 0.05, default = Settings.SilentAim.HitboxScale, callback = function(n) Settings.SilentAim.HitboxScale = n end })
        do
            local partNames = dictKeys(Settings.SilentAim.HitboxParts)
            dropdownFixed(sa, { name = "Hitbox Parts", items = partNames, multi = true, default = partNames, callback = function(sel) applyDictSelection(Settings.SilentAim.HitboxParts, partNames, sel) end })
        end
        sa:slider({ name = "Point Scale", min = 0.05, max = 1, interval = 0.05, default = Settings.SilentAim.PointScale, callback = function(n) Settings.SilentAim.PointScale = n end })

        local pred = saPred:column({}):section({ name = "Prediction", default = true, size = 1 })
        pred:toggle({ name = "Enabled", default = Settings.SilentAim.Prediction.Enabled, callback = function(v) Settings.SilentAim.Prediction.Enabled = v end })
        pred:slider({ name = "Multiplier", min = 0, max = 1, interval = 0.01, default = Settings.SilentAim.Prediction.Multiplier, callback = function(n) Settings.SilentAim.Prediction.Multiplier = n end })

        local fov = saFov:column({}):section({ name = "FOV", default = true, size = 1 })
        fov:toggle({ name = "Visualize", default = Settings.SilentAim.FOV.Visualize, callback = function(v) Settings.SilentAim.FOV.Visualize = v end })
        fov:slider({ name = "Outline Thickness", min = 1, max = 5, interval = 1, default = Settings.SilentAim.FOV.Thickness, callback = function(n) Settings.SilentAim.FOV.Thickness = n end })
        for _, cat in ipairs({ "Shotguns", "Pistols", "Others" }) do
            local box = Settings.SilentAim.FOV[cat]
            fov:slider({ name = cat .. " Width", min = 0, max = 30, interval = 0.25, default = box.LeftWidth, callback = function(n) box.LeftWidth = n; box.RightWidth = n end })
            fov:slider({ name = cat .. " Height", min = 0, max = 30, interval = 0.25, default = box.TopHeight, callback = function(n) box.TopHeight = n; box.BottomHeight = n end })
        end

        local weaponLists = saWeapons:column({}):section({ name = "Weapon Lists", default = true, size = 1 })
        do
            local names = dictKeys(Settings.SilentAim.Shotguns)
            weaponLists:textbox({ name = "Shotgun Tool Names (comma sep.)", default = joinList(names), callback = function(text)
                local set = {}
                for _, n in ipairs(splitList(text)) do set[n] = true end
                Settings.SilentAim.Shotguns = set
            end })
        end
        do
            local names = dictKeys(Settings.SilentAim.Pistols)
            weaponLists:textbox({ name = "Pistol Tool Names (comma sep.)", default = joinList(names), callback = function(text)
                local set = {}
                for _, n in ipairs(splitList(text)) do set[n] = true end
                Settings.SilentAim.Pistols = set
            end })
        end

        local ac = saAntiCurve:column({}):section({ name = "Anti-Curve / Legit", default = true, size = 1 })
        ac:toggle({ name = "Anti-Curve Enabled", default = Settings.SilentAim.AntiCurve.Enabled, callback = function(v) Settings.SilentAim.AntiCurve.Enabled = v end })
        ac:slider({ name = "Anti-Curve Angle Limit", min = 0, max = 45, interval = 1, default = Settings.SilentAim.AntiCurve.AngleLimit, callback = function(n) Settings.SilentAim.AntiCurve.AngleLimit = n end })
        ac:toggle({ name = "Anti-Curve Visualize", default = Settings.SilentAim.AntiCurve.Visualize.Enabled, callback = function(v) Settings.SilentAim.AntiCurve.Visualize.Enabled = v end })
        ac:colorpicker({ name = "Anti-Curve Current-Aim Color", color = Settings.SilentAim.AntiCurve.Visualize.CurrentColor, callback = function(c) Settings.SilentAim.AntiCurve.Visualize.CurrentColor = c end })
        ac:colorpicker({ name = "Anti-Curve Hit Color", color = Settings.SilentAim.AntiCurve.Visualize.HitColor, callback = function(c) Settings.SilentAim.AntiCurve.Visualize.HitColor = c end })
        ac:toggle({ name = "Legit Enabled", default = Settings.SilentAim.Legit.Enabled, callback = function(v) Settings.SilentAim.Legit.Enabled = v end })
        ac:slider({ name = "Legit Close Range Distance", min = 0, max = 30, interval = 1, default = Settings.SilentAim.Legit.CloseRangeDistance, callback = function(n) Settings.SilentAim.Legit.CloseRangeDistance = n end })
        ac:slider({ name = "Legit Blatant Miss Angle", min = 0, max = 45, interval = 1, default = Settings.SilentAim.Legit.BlatantMissAngle, callback = function(n) Settings.SilentAim.Legit.BlatantMissAngle = n end })
        ac:slider({ name = "Legit Min Mouse Speed", min = 0, max = 500, interval = 5, default = Settings.SilentAim.Legit.MinMouseSpeed, callback = function(n) Settings.SilentAim.Legit.MinMouseSpeed = n end })
        ac:slider({ name = "Legit Min Target Speed", min = 0, max = 20, interval = 0.5, default = Settings.SilentAim.Legit.MinTargetSpeed, callback = function(n) Settings.SilentAim.Legit.MinTargetSpeed = n end })
    end

    do
        local hhMain, hhFov = window:tab({ name = "Aim Assist", tabs = { "Main", "FOV Box" } })

        local section = hhMain:column({}):section({ name = "Aim Assist", default = true, size = 1 })
        section:toggle({ name = "Enabled", default = Settings.HoverHelper.Enabled, callback = function(v) Settings.HoverHelper.Enabled = v end })
        dropdownFixed(section, { name = "Activation Mode", items = { "MouseHold", "KeyHold", "Toggle", "Always", "ShootLock" }, default = Settings.HoverHelper.Activation.Mode, callback = function(v) Settings.HoverHelper.Activation.Mode = v end })
        addKeybindCapture(section, "Activation Key", Settings.HoverHelper.Activation.Key, function(v) Settings.HoverHelper.Activation.Key = v end)
        section:toggle({ name = "Lock On Click", default = Settings.HoverHelper.LockOnClick, callback = function(v) Settings.HoverHelper.LockOnClick = v end })
        section:toggle({ name = "Weapon Only", default = Settings.HoverHelper.WeaponOnly, callback = function(v) Settings.HoverHelper.WeaponOnly = v end })
        section:textbox({ name = "Ignored Tools (comma sep.)", default = joinList(Settings.HoverHelper.IgnoredTools), callback = function(text) Settings.HoverHelper.IgnoredTools = splitList(text) end })
        section:slider({ name = "Strength", min = 0, max = 1, interval = 0.005, default = Settings.HoverHelper.Strength, callback = function(n) Settings.HoverHelper.Strength = n end })
        section:slider({ name = "Deadzone", min = 0, max = 0.1, interval = 0.001, default = Settings.HoverHelper.Deadzone, callback = function(n) Settings.HoverHelper.Deadzone = n end })
        section:slider({ name = "Aim Smooth", min = 0, max = 1, interval = 0.01, default = Settings.HoverHelper.AimSmooth, callback = function(n) Settings.HoverHelper.AimSmooth = n end })
        section:slider({ name = "Y Reaction (ms)", min = 0, max = 300, interval = 5, default = Settings.HoverHelper.YReactionMs, callback = function(n) Settings.HoverHelper.YReactionMs = n end })
        section:slider({ name = "Y Flick Threshold", min = 0, max = 2, interval = 0.05, default = Settings.HoverHelper.YFlickThresh, callback = function(n) Settings.HoverHelper.YFlickThresh = n end })
        section:slider({ name = "Y Flick (ms)", min = 0, max = 400, interval = 5, default = Settings.HoverHelper.YFlickMs, callback = function(n) Settings.HoverHelper.YFlickMs = n end })
        section:slider({ name = "Y Fire Threshold", min = 0, max = 5, interval = 0.1, default = Settings.HoverHelper.YFireThreshold, callback = function(n) Settings.HoverHelper.YFireThreshold = n end })
        section:toggle({ name = "Closest Part", default = Settings.HoverHelper.Closest, callback = function(v) Settings.HoverHelper.Closest = v end })
        section:toggle({ name = "Use Screen Center", default = Settings.HoverHelper.UseScreenCenter, callback = function(v) Settings.HoverHelper.UseScreenCenter = v end })
        section:toggle({ name = "Visibility Check", default = Settings.HoverHelper.VisibilityCheck, callback = function(v) Settings.HoverHelper.VisibilityCheck = v end })
        section:slider({ name = "Lock Switch Cooldown (s)", min = 0, max = 5, interval = 0.1, default = Settings.HoverHelper.LockSwitchCd, callback = function(n) Settings.HoverHelper.LockSwitchCd = n end })
        section:slider({ name = "Retention Time (s)", min = 0, max = 5, interval = 0.1, default = Settings.HoverHelper.RetentionTime, callback = function(n) Settings.HoverHelper.RetentionTime = n end })

        local fov = hhFov:column({}):section({ name = "FOV Box", default = true, size = 1 })
        fov:toggle({ name = "Visualize", default = Settings.HoverHelper.FOV.Visualize, callback = function(v) Settings.HoverHelper.FOV.Visualize = v end })
        fov:slider({ name = "Outline Thickness", min = 1, max = 5, interval = 1, default = Settings.HoverHelper.FOV.Thickness, callback = function(n) Settings.HoverHelper.FOV.Thickness = n end })
        fov:slider({ name = "CamLock Width", min = 0, max = 20, interval = 0.1, default = Settings.HoverHelper.FOV.CamLock.LeftWidth, callback = function(n) Settings.HoverHelper.FOV.CamLock.LeftWidth = n; Settings.HoverHelper.FOV.CamLock.RightWidth = n end })
        fov:slider({ name = "CamLock Height", min = 0, max = 20, interval = 0.1, default = Settings.HoverHelper.FOV.CamLock.TopHeight, callback = function(n) Settings.HoverHelper.FOV.CamLock.TopHeight = n; Settings.HoverHelper.FOV.CamLock.BottomHeight = n end })
        fov:slider({ name = "Deadzone Box Width", min = 0, max = 20, interval = 0.1, default = Settings.HoverHelper.FOV.Deadzone.LeftWidth, callback = function(n) Settings.HoverHelper.FOV.Deadzone.LeftWidth = n; Settings.HoverHelper.FOV.Deadzone.RightWidth = n end })
        fov:slider({ name = "Deadzone Box Height", min = 0, max = 20, interval = 0.1, default = Settings.HoverHelper.FOV.Deadzone.TopHeight, callback = function(n) Settings.HoverHelper.FOV.Deadzone.TopHeight = n; Settings.HoverHelper.FOV.Deadzone.BottomHeight = n end })
    end

    -- Trigger Bot, Auto Clicker, and Shotgun Spread all modify weapon fire
    -- behavior — grouped under their own sub-header (like "Aim"/"Visual"/
    -- "Misc" above) as three separate tabs, not merged into one multi-page
    -- tab.
    window:seperator({ name = "Weapon Modifications" })

    do
        local triggerBot = window:tab({ name = "Trigger Bot", tabs = { "Trigger Bot" } })
        local section = triggerBot:column({}):section({ name = "Trigger Bot", default = true, size = 1 })
        section:toggle({ name = "Enabled", default = Settings.TriggerBot.Enabled, callback = function(v) Settings.TriggerBot.Enabled = v end })
        dropdownFixed(section, { name = "Mode", items = { "Hold", "Toggle", "Always" }, default = Settings.TriggerBot.Mode, callback = function(v) Settings.TriggerBot.Mode = v end })
        addKeybindCapture(section, "Fire Key", Settings.TriggerBot.Key, function(v) Settings.TriggerBot.Key = v end)
        section:toggle({ name = "Require FOV Target", default = Settings.TriggerBot.RequireFovTarget, callback = function(v) Settings.TriggerBot.RequireFovTarget = v end })
        section:toggle({ name = "Visibility Check", default = Settings.TriggerBot.VisibilityCheck, callback = function(v) Settings.TriggerBot.VisibilityCheck = v end })
        section:toggle({ name = "Require Anti-Curve", default = Settings.TriggerBot.RequireAntiCurve, callback = function(v) Settings.TriggerBot.RequireAntiCurve = v end })
        section:slider({ name = "CPS Min", min = 1, max = 20, interval = 1, default = Settings.TriggerBot.CPS.Min, callback = function(n) Settings.TriggerBot.CPS.Min = n end })
        section:slider({ name = "CPS Max", min = 1, max = 20, interval = 1, default = Settings.TriggerBot.CPS.Max, callback = function(n) Settings.TriggerBot.CPS.Max = n end })
        section:toggle({ name = "Require In Range", default = Settings.TriggerBot.RequireInRange, callback = function(v) Settings.TriggerBot.RequireInRange = v end })
        section:slider({ name = "Max Distance (0 = wpn range)", min = 0, max = 500, interval = 5, default = Settings.TriggerBot.MaxDistance, callback = function(n) Settings.TriggerBot.MaxDistance = n end })
        section:slider({ name = "Fallback Range", min = 0, max = 500, interval = 5, default = Settings.TriggerBot.FallbackRange, callback = function(n) Settings.TriggerBot.FallbackRange = n end })
    end

    do
        local autoClicker = window:tab({ name = "Auto Clicker", tabs = { "Auto Clicker" } })
        local section = autoClicker:column({}):section({ name = "Auto Clicker", default = true, size = 1 })
        section:toggle({ name = "Enabled", default = Settings.AutoClicker.Enabled, callback = function(v) Settings.AutoClicker.Enabled = v end })
        section:slider({ name = "Start Delay (s)", min = 0, max = 1, interval = 0.01, default = Settings.AutoClicker.StartDelay, callback = function(n) Settings.AutoClicker.StartDelay = n end })
        section:slider({ name = "Missed Shot Delay (s)", min = 0, max = 1, interval = 0.01, default = Settings.AutoClicker.MissedShotDelay, callback = function(n) Settings.AutoClicker.MissedShotDelay = n end })
        section:slider({ name = "Find Delay Min (ms)", min = 0, max = 300, interval = 5, default = Settings.AutoClicker.FindDelay.Min, callback = function(n) Settings.AutoClicker.FindDelay.Min = n end })
        section:slider({ name = "Find Delay Max (ms)", min = 0, max = 300, interval = 5, default = Settings.AutoClicker.FindDelay.Max, callback = function(n) Settings.AutoClicker.FindDelay.Max = n end })
        section:slider({ name = "CPS Min", min = 1, max = 20, interval = 1, default = Settings.AutoClicker.CPS.Min, callback = function(n) Settings.AutoClicker.CPS.Min = n end })
        section:slider({ name = "CPS Max", min = 1, max = 20, interval = 1, default = Settings.AutoClicker.CPS.Max, callback = function(n) Settings.AutoClicker.CPS.Max = n end })
        do
            local names = dictKeys(Settings.AutoClicker.NoMissedDelayTools)
            section:textbox({ name = "No-Missed-Delay Tools (comma sep.)", default = joinList(names), callback = function(text)
                local set = {}
                for _, n in ipairs(splitList(text)) do set[n] = true end
                Settings.AutoClicker.NoMissedDelayTools = set
            end })
        end
    end

    do
        -- Dynamic Spread gets its own 3 sub-tabs (same multi-page pattern
        -- used above for Silent Aim's Main/Prediction/FOV/...) instead of a
        -- dropdown trying to show/hide sliders at runtime — Milenium gives
        -- no clean way to toggle a widget's visibility after creation, so a
        -- real page switch is the reliable option.
        local shotgunSpread, dsClose, dsMid, dsFar = window:tab({
            name = "Shotgun Spread",
            tabs = { "Shotgun Spread", "Close Range", "Mid Range", "Far Range" },
        })
        local section = shotgunSpread:column({}):section({ name = "Shotgun Spread", default = true, size = 1 })
        section:toggle({ name = "Enabled (reduce spread)", default = Settings.ShotgunSpread.Enabled, callback = function(v) Settings.ShotgunSpread.Enabled = v end })
        -- Fixed, known weapon list (same names wolyware_stealth_config.lua
        -- ships) instead of looping over Settings.ShotgunSpread.Weapons
        -- directly — that dict is empty by default and only gets entries
        -- from a loaded/imported config, so its size varies build to build.
        -- The Milenium library derives each widget's auto save-flag from
        -- HOW MANY flags already exist at creation time ("flagnumberN"), so
        -- a variable number of sliders here shifts every OTHER widget's
        -- flag between builds — Load would then feed a saved boolean into
        -- what's now a slider (or vice versa), which is exactly the
        -- "arithmetic on boolean and number" crash inside the library's
        -- own round() this caused. A fixed, always-the-same-4 loop (with
        -- explicit flags, for extra safety) keeps the widget count and
        -- flag numbering identical on every build regardless of what's
        -- actually configured.
        for _, weapon in ipairs({ "[Double-Barrel SG]", "[TacticalShotgun]", "[Shotgun]", "[DrumShotgun]" }) do
            local data = Settings.ShotgunSpread.Weapons[weapon]
            if not data then
                data = { Multiplier = 1 }
                Settings.ShotgunSpread.Weapons[weapon] = data
            end
            section:slider({ name = weapon .. " Multiplier", min = 0, max = 1, interval = 0.05, default = data.Multiplier, flag = "shotgunspread_" .. weapon, callback = function(n) data.Multiplier = n end })
        end

        -- Every widget below gets an explicit flag (same reasoning as the
        -- fixed weapon loop above) — this is a brand-new section being
        -- inserted into an existing, already-shipped flag sequence, so
        -- leaving any of these on Milenium's auto-numbered "flagnumberN"
        -- fallback would shift every widget declared AFTER this section on
        -- every build from here on, corrupting already-saved configs.
        local ds = Settings.DynamicSpread
        local dsMain = shotgunSpread:column({}):section({ name = "Dynamic Spread (range-based)", default = false, size = 1 })
        dsMain:toggle({ name = "Enabled", default = ds.Enabled, flag = "dynamicspread_enabled", callback = function(v) ds.Enabled = v end })
        dsMain:label({ name = "Requires \"Enabled (reduce spread)\" above ON — the Spread side of each zone does nothing unless Shotgun Spread itself is enabled for that weapon. Anti-Curve Angle works independently of that toggle." })
        dsMain:slider({ name = "Fallback Weapon Range", min = 10, max = 1000, interval = 10, default = ds.FallbackRange, flag = "dynamicspread_fallbackrange", callback = function(n) ds.FallbackRange = n end })

        local function zoneSection(page, label, zone, flagPrefix)
            local section2 = page:column({}):section({ name = label, default = true, size = 1 })
            section2:slider({ name = "Spread", min = 0, max = 1, interval = 0.05, default = zone.Spread, flag = flagPrefix .. "_spread", callback = function(n) zone.Spread = n end })
            section2:slider({ name = "Anti-Curve Angle", min = 0, max = 90, interval = 1, default = zone.AngleLimit, flag = flagPrefix .. "_angle", callback = function(n) zone.AngleLimit = n end })
        end
        zoneSection(dsClose, "Close Range (0%-25% of gun's max range)", ds.Close, "dynamicspread_close")
        zoneSection(dsMid,   "Mid Range (25%-50% of gun's max range)", ds.Mid,   "dynamicspread_mid")
        zoneSection(dsFar,   "Far Range (50%-100%+ of gun's max range)", ds.Far, "dynamicspread_far")
    end

    window:seperator({ name = "Visual" })

    do
        local esp = window:tab({ name = "ESP", tabs = { "ESP" } })
        local section = esp:column({}):section({ name = "ESP", default = true, size = 1 })
        syncToggleWithSetting(section:toggle({ name = "Enabled", default = Settings.ESP.Enabled, callback = function(v) Settings.ESP.Enabled = v end }), function() return Settings.ESP.Enabled end)
        addKeybindCapture(section, "Toggle Key", Settings.Global.Keybinds.ToggleESP, function(v) Settings.Global.Keybinds.ToggleESP = v end)
        section:toggle({ name = "Box (chams)", default = Settings.ESP.Box, callback = function(v) Settings.ESP.Box = v end })
        section:colorpicker({ name = "Fill Color", color = Settings.ESP.FillColor, callback = function(c) Settings.ESP.FillColor = c end })
        section:slider({ name = "Fill Transparency", min = 0, max = 1, interval = 0.05, default = Settings.ESP.FillTransparency, callback = function(n) Settings.ESP.FillTransparency = n end })
        section:colorpicker({ name = "Outline Color", color = Settings.ESP.OutlineColor, callback = function(c) Settings.ESP.OutlineColor = c end })
        section:colorpicker({ name = "Target Color", color = Settings.ESP.TargetColor, callback = function(c) Settings.ESP.TargetColor = c end })
        section:toggle({ name = "Names", default = Settings.ESP.Names, callback = function(v) Settings.ESP.Names = v end })
        section:toggle({ name = "Show Health", default = Settings.ESP.ShowHealth, callback = function(v) Settings.ESP.ShowHealth = v end })
        section:toggle({ name = "Show Distance", default = Settings.ESP.ShowDistance, callback = function(v) Settings.ESP.ShowDistance = v end })
        section:slider({ name = "Max Distance (0 = unlimited)", min = 0, max = 3000, interval = 50, default = Settings.ESP.MaxDistance, callback = function(n) Settings.ESP.MaxDistance = n end })
        section:toggle({ name = "Team Check", default = Settings.ESP.TeamCheck, callback = function(v) Settings.ESP.TeamCheck = v end })
    end

    do
        local skin = window:tab({ name = "Skin Changer", tabs = { "Skin Changer" } })
        local section = skin:column({}):section({ name = "Skin Changer", default = true, size = 1 })
        section:toggle({ name = "Enabled", default = Settings.SkinChanger.Enabled, callback = function(v) Settings.SkinChanger.Enabled = v end })

        local NONE = "None"

        -- Flags are derived from the tool/skin NAME itself, not widget
        -- position — the number of dropdowns here varies with how many
        -- skinned weapons the game currently has, so a position-based
        -- auto-flag would shift every other widget's saved value whenever
        -- that count changes between sessions.
        local function skinDropdown(toolName, skinNames)
            table.insert(skinNames, 1, NONE)
            local current = Settings.SkinChanger.Weapons[toolName] or NONE
            dropdownFixed(section, { name = toolName .. " Skin", items = skinNames, default = current, flag = "skinchanger_" .. toolName, callback = function(v)
                if v == NONE then
                    Settings.SkinChanger.Weapons[toolName] = nil
                else
                    Settings.SkinChanger.Weapons[toolName] = v
                end
            end })
        end

        -- Guns — read live from the game's own skin-shop data
        -- (ReplicatedStorage.SkinModules, same source core/skin_changer.lua
        -- itself reads from) so this list can't go stale even if the game
        -- adds new weapons/skins later.
        local skinModules = game:GetService("ReplicatedStorage"):FindFirstChild("SkinModules")
        if skinModules then
            local ok, skinModulesReq = pcall(require, skinModules)
            if ok and type(skinModulesReq) == "table" then
                local toolNames = {}
                for toolName in pairs(skinModulesReq) do
                    if toolName ~= "Bats" then table.insert(toolNames, toolName) end
                end
                table.sort(toolNames)
                for _, toolName in ipairs(toolNames) do
                    local names = {}
                    for skinName in pairs(skinModulesReq[toolName]) do table.insert(names, skinName) end
                    table.sort(names)
                    if #names > 0 then skinDropdown(toolName, names) end
                end
            end

            -- Bats — one flat folder of skin models shared by the single
            -- "[Bat]" tool, not one sub-table per tool like guns.
            local batsFolder = skinModules:FindFirstChild("Bats")
            if batsFolder then
                local names = {}
                for _, child in ipairs(batsFolder:GetChildren()) do table.insert(names, child.Name) end
                table.sort(names)
                if #names > 0 then skinDropdown("[Bat]", names) end
            end
        end

        -- Knife — no live game lookup exists for these, so
        -- core/skin_changer.lua's own hardcoded KnifeSkins table (the
        -- actual source of truth applyKnife reads from) is exposed via
        -- _G.WolyKnifeSkinNames instead. Keyed to whatever tool name
        -- InventorySorter.KnifeName is currently set to.
        if _G.WolyKnifeSkinNames and #_G.WolyKnifeSkinNames > 0 and Settings.InventorySorter.KnifeName ~= "" then
            skinDropdown(Settings.InventorySorter.KnifeName, table.clone(_G.WolyKnifeSkinNames))
        end
    end

    do
        local stats = window:tab({ name = "Memory / CPU Spoofer", tabs = { "Memory / CPU Spoofer" } })
        local section = stats:column({}):section({ name = "Memory / CPU Spoofer", default = true, size = 1 })
        section:toggle({ name = "Enabled", default = Settings.StatsSpoof.Enabled, callback = function(v) Settings.StatsSpoof.Enabled = v end })
        section:toggle({ name = "Hide Wolyware Usage", default = Settings.StatsSpoof.HideWolywareOverhead, callback = function(v) Settings.StatsSpoof.HideWolywareOverhead = v end })
    end

    window:seperator({ name = "Misc" })

    -- No standalone "Global" or "Keybinds" tab — Master Enabled and
    -- Notifications live in the Targeting tab's "Global" section (see
    -- above), alongside Panic Key/Focus Target, since none of those are
    -- tied to one specific feature; Target Lock's keybind is in
    -- Targeting > Target Lock.

    do
        local movement = window:tab({ name = "Movement", tabs = { "Movement" } })
        local section = movement:column({}):section({ name = "Movement", default = true, size = 1 })
        syncToggleWithSetting(section:toggle({ name = "Speed", default = Settings.Movement.Speed.Enabled, callback = function(v) Settings.Movement.Speed.Enabled = v end }), function() return Settings.Movement.Speed.Enabled end)
        addKeybindCapture(section, "Speed Toggle Key", Settings.Global.Keybinds.ToggleSpeed, function(v) Settings.Global.Keybinds.ToggleSpeed = v end)
        -- Studs/sec — the same unit Humanoid.WalkSpeed uses, so this reads
        -- as a literal target walking speed rather than an abstract
        -- multiplier. Roblox's own default WalkSpeed is 16. Anti-trip wall
        -- check is fixed (18 studs, always on) in core/movement.lua, not
        -- exposed here.
        section:slider({ name = "Speed (studs/sec)", min = 0, max = 300, interval = 1, default = Settings.Movement.Speed.StudsPerSecond, callback = function(n) Settings.Movement.Speed.StudsPerSecond = n end })
        syncToggleWithSetting(section:toggle({ name = "No Jump Cooldown", default = Settings.Movement.NoJumpCooldown.Enabled, callback = function(v) Settings.Movement.NoJumpCooldown.Enabled = v end }), function() return Settings.Movement.NoJumpCooldown.Enabled end)
        addKeybindCapture(section, "No Jump Cooldown Toggle Key", Settings.Global.Keybinds.ToggleNoJumpCooldown, function(v) Settings.Global.Keybinds.ToggleNoJumpCooldown = v end)
    end

    do
        local shop = window:tab({ name = "Shop Clicker", tabs = { "Shop Clicker" } })
        local section = shop:column({}):section({ name = "Shop Clicker", default = true, size = 1 })
        section:toggle({ name = "Enabled", default = Settings.ShopClicker.Enabled, callback = function(v) Settings.ShopClicker.Enabled = v end })
        section:slider({ name = "Cooldown (s)", min = 0, max = 1, interval = 0.01, default = Settings.ShopClicker.Cooldown, callback = function(n) Settings.ShopClicker.Cooldown = n end })
        section:textbox({ name = "Match Pattern (Lua pattern)", default = Settings.ShopClicker.Pattern, callback = function(v) Settings.ShopClicker.Pattern = v end })
    end

    do
        local inv = window:tab({ name = "Inventory Sorter", tabs = { "Inventory Sorter" } })
        local section = inv:column({}):section({ name = "Inventory Sorter", default = true, size = 1 })
        section:toggle({ name = "Enabled", default = Settings.InventorySorter.Enabled, callback = function(v) Settings.InventorySorter.Enabled = v end })
        addKeybindCapture(section, "Keybind", Settings.InventorySorter.Keybind, function(v) Settings.InventorySorter.Keybind = v end)
        section:textbox({ name = "Knife Tool Name", default = Settings.InventorySorter.KnifeName, callback = function(v) Settings.InventorySorter.KnifeName = v end })
        section:textbox({ name = "Slot Order (comma sep.)", default = joinList(Settings.InventorySorter.Order), callback = function(text) Settings.InventorySorter.Order = splitList(text) end })
        section:textbox({ name = "Overflow Names (comma sep.)", default = joinList(Settings.InventorySorter.OverflowNames), callback = function(text) Settings.InventorySorter.OverflowNames = splitList(text) end })
        section:toggle({ name = "Keep Food/Drink on Hotbar", default = Settings.InventorySorter.UseFood, callback = function(v) Settings.InventorySorter.UseFood = v end })
        section:slider({ name = "Cooldown (s)", min = 0, max = 20, interval = 1, default = Settings.InventorySorter.Cooldown, callback = function(n) Settings.InventorySorter.Cooldown = n end })
    end

    -- Configs tab (Save/Load/Delete named configs + Menu Accent/Menu Bind +
    -- Notifications + Autoload — all in the ONE tab, same layout the
    -- library's own library:init_config uses). Built by hand instead of
    -- calling library:init_config directly, for a real reason found the
    -- hard way: the visible list on the left is driven by a variable
    -- called `config_holder`, which is a PRIVATE local upvalue declared
    -- inside the library's own closure — NOT a field on `library`, and not
    -- reachable from outside it. library:update_config_list()'s very first
    -- line is `if not config_holder then return end`, so calling THAT
    -- specific helper from our own code is a permanent no-op no matter
    -- what. The fix isn't to avoid building our own list — it's to just
    -- hang onto the list WIDGET's own return value ourselves and call its
    -- own `.refresh_options(names)` directly, which needs no access to
    -- config_holder at all. That's what listWidget below is for.

    local initOk, initErr = pcall(function()
        window:seperator({ name = "Settings" })
        local configsPage = window:tab({ name = "Configs", tabs = { "Main" } })

        local function listConfigNames()
            local names = {}
            if listfiles and isfolder and isfolder(library.directory .. "/configs") then
                local ok, files = pcall(listfiles, library.directory .. "/configs")
                if ok then
                    for _, path in ipairs(files) do
                        local name = path:match("([^/\\]+)%.cfg$")
                        if name then names[#names + 1] = name end
                    end
                    table.sort(names)
                end
            end
            return names
        end

        local listColumn = configsPage:column({})
        local listSection = listColumn:section({ name = "Configs", size = 1, default = true, icon = "rbxassetid://139628202576511" })
        local listWidget = listSection:list({ options = listConfigNames(), callback = function() end })

        local settingsColumn = configsPage:column({})
        local settingsSection = settingsColumn:section({ name = "Settings", side = "right", size = 1, default = true, icon = "rbxassetid://129380150574313" })

        local nameBox = settingsSection:textbox({ name = "Config name:" })
        local selectedName = nil -- set when a list entry is clicked

        listWidget.callback = function(name) selectedName = name end

        local function currentConfigName()
            local typed = nameBox.items.input.Text
            if typed and typed ~= "" then return typed end
            if selectedName and selectedName ~= "" then return selectedName end
            return nil
        end

        -- Save/Load write a plain Lua table literal (same format as Config
        -- Output's Export/Import, and as wolyware_stealth_config.lua
        -- itself) keyed by Settings field NAME — not the library's own
        -- get_config()/load_config(), which key by WIDGET POSITION
        -- ("flagnumber37") and silently break every time a toggle gets
        -- added, removed, or reordered anywhere in the menu (which has
        -- happened a lot). Name-based means a config saved today still
        -- loads correctly no matter how the GUI layout changes later.
        settingsSection:button({ name = "Save", callback = function()
            local name = currentConfigName()
            if not name then
                library.notifications:create_notification({ name = "Configs", info = "Type a config name first." })
                return
            end
            writefile(library.directory .. "/configs/" .. name .. ".cfg", "return " .. luaSerialize(Settings, ""))
            listWidget.refresh_options(listConfigNames())
            selectedName = name
            library.notifications:create_notification({ name = "Configs", info = "Saved config to:\n" .. name })
        end })

        settingsSection:button({ name = "Load (rebuilds menu)", callback = function()
            local name = currentConfigName()
            if not name then
                library.notifications:create_notification({ name = "Configs", info = "Pick or type a config name first." })
                return
            end
            local path = library.directory .. "/configs/" .. name .. ".cfg"
            if not (isfile and isfile(path)) then
                library.notifications:create_notification({ name = "Configs", info = "No saved config named:\n" .. name })
                return
            end

            local chunk, compileErr = loadstring(readfile(path))
            local loadOk, result = false, nil
            if chunk then
                loadOk, result = pcall(chunk)
            end

            if not chunk then
                library.notifications:create_notification({ name = "Configs", info = "This config is in the OLD position-based format (saved before this fix) and can't be read anymore — save a fresh one under this name.\n" .. tostring(compileErr) })
                return
            elseif not loadOk then
                library.notifications:create_notification({ name = "Configs", info = "Errored while running:\n" .. tostring(result) })
                return
            elseif type(result) ~= "table" then
                library.notifications:create_notification({ name = "Configs", info = "Config didn't return a table." })
                return
            end

            mergeInto(Settings, result)
            library.notifications:create_notification({ name = "Configs", info = "Loaded config:\n" .. name .. "\nReopening menu to refresh." })

            -- Brief pause so the notification above actually has time to
            -- render before its own parent ScreenGui gets destroyed —
            -- without this the toast never visibly appears at all, which
            -- reads as "nothing happened" even when the load itself worked.
            task.spawn(function()
                task.wait(1)
                wolyMemAdd(-MILENIUM_GUI_MEM_ESTIMATE_MB)
                pcall(function() library.items:Destroy() end)
                pcall(function() library.other:Destroy() end)
                buildMileniumGUI(Settings, wolyMemAdd, wolyTimeIt)
            end)
        end })

        settingsSection:button({ name = "Delete", callback = function()
            local name = currentConfigName()
            if not name then
                library.notifications:create_notification({ name = "Configs", info = "Pick or type a config name first." })
                return
            end
            if not delfile then
                library.notifications:create_notification({ name = "Configs", info = "This executor doesn't support deleting files." })
                return
            end
            delfile(library.directory .. "/configs/" .. name .. ".cfg")
            listWidget.refresh_options(listConfigNames())
            library.notifications:create_notification({ name = "Configs", info = "Deleted config:\n" .. name })
        end })

        settingsSection:colorpicker({ name = "Menu Accent", callback = function(color) library:update_theme("accent", color) end, color = Color3.fromRGB(155, 150, 219) })
        settingsSection:keybind({ name = "Menu Bind", callback = function(bool) window.toggle_menu(bool) end, default = true })
        settingsSection:toggle({ name = "Notifications", default = Settings.Global.Notifications, callback = function(v) Settings.Global.Notifications = v end })

        local autoloadLabel = Instance.new("TextLabel")
        autoloadLabel.Name = "\0"
        autoloadLabel.BackgroundTransparency = 1
        autoloadLabel.Size = UDim2.new(1, 0, 0, 20)
        autoloadLabel.Font = Enum.Font.Gotham
        autoloadLabel.TextSize = 12
        autoloadLabel.TextColor3 = Color3.fromRGB(150, 150, 155)
        autoloadLabel.TextXAlignment = Enum.TextXAlignment.Left
        autoloadLabel.Text = "Autoload: (none)"
        autoloadLabel.Parent = settingsSection.items.elements

        local function refreshAutoloadLabel()
            local ok, current = pcall(function()
                if isfile and isfile(LAST_CONFIG_MARKER) then return readfile(LAST_CONFIG_MARKER) end
                return nil
            end)
            autoloadLabel.Text = "Autoload: " .. ((ok and current and current ~= "") and current or "(none)")
        end
        refreshAutoloadLabel()

        settingsSection:button({ name = "Set as Autoload", callback = function()
            local name = currentConfigName()
            if not name then
                library.notifications:create_notification({ name = "Configs", info = "Pick or type a config name first." })
                return
            end
            local path = library.directory .. "/configs/" .. name .. ".cfg"
            if not (isfile and isfile(path)) then
                library.notifications:create_notification({ name = "Configs", info = "Save it first — no config named:\n" .. name })
                return
            end
            if writefile then writefile(LAST_CONFIG_MARKER, name) end
            refreshAutoloadLabel()
            library.notifications:create_notification({ name = "Configs", info = "Will autoload on next run:\n" .. name })
        end })

        settingsSection:button({ name = "Clear Autoload", callback = function()
            if delfile and isfile and isfile(LAST_CONFIG_MARKER) then delfile(LAST_CONFIG_MARKER) end
            refreshAutoloadLabel()
            library.notifications:create_notification({ name = "Configs", info = "Autoload cleared — will start at blank defaults next run." })
        end })
    end)
    if not initOk then
        warn("Wolyware Stealth: building the Configs tab failed — " .. tostring(initErr) .. " — Save/Load tab unavailable.")
    end

    -- Config Output: Export (read-only dump of the CURRENT Settings table,
    -- same Lua table literal shape as wolyware_stealth_config.lua, so it
    -- can be copied out and hosted as a normal static config) + Import
    -- (paste a text config back in and apply it). Its own tab since the
    -- Configs tab above is a different, name-based flow.
    pcall(function()
        local exportPage, importPage = window:tab({ name = "Config Output", tabs = { "Export", "Import" } })

        local outputSection = exportPage:column({}):section({ name = "Config Output (config output for no gui mode)", default = true, size = 1 })

        local outputBox = Instance.new("TextBox")
        outputBox.Name = "\0"
        outputBox.BackgroundTransparency = 1
        outputBox.Size = UDim2.new(1, 0, 0, 0)
        outputBox.AutomaticSize = Enum.AutomaticSize.Y
        outputBox.Font = Enum.Font.Code
        outputBox.TextSize = 12
        outputBox.TextColor3 = Color3.fromRGB(200, 200, 205)
        outputBox.TextXAlignment = Enum.TextXAlignment.Left
        outputBox.TextYAlignment = Enum.TextYAlignment.Top
        outputBox.TextWrapped = true
        outputBox.MultiLine = true
        outputBox.ClearTextOnFocus = false
        outputBox.TextEditable = false -- read-only, but still selectable/copyable
        outputBox.Text = ""
        outputBox.Parent = outputSection.items.elements

        local function refreshOutput()
            outputBox.Text = "return " .. luaSerialize(Settings, "")
        end

        outputSection:button({ name = "Refresh (regenerate from current Settings)", callback = refreshOutput })
        refreshOutput()

        -- Import: paste a "return { ... }" text config (either this
        -- script's own Export output, or a hand-written wolyware_
        -- stealth_config.lua-style table) and apply it on top of the
        -- CURRENT Settings — only keys present in the pasted text change;
        -- everything else stays as-is (a deep merge, not a wholesale
        -- replace). Since Settings is read live by every core/*.lua module,
        -- the actual script behavior updates immediately either way; the
        -- GUI is rebuilt from scratch afterward purely so every widget's
        -- displayed value catches up to match (there's no cheap way to
        -- push an update to every already-built widget individually).
        local importSection = importPage:column({}):section({ name = "Import Config (paste text config below)", default = true, size = 1 })

        local importBox = Instance.new("TextBox")
        importBox.Name = "\0"
        importBox.BackgroundTransparency = 1
        importBox.BackgroundColor3 = Color3.fromRGB(22, 22, 24)
        importBox.BackgroundTransparency = 0
        importBox.Size = UDim2.new(1, 0, 0, 220)
        importBox.Font = Enum.Font.Code
        importBox.TextSize = 12
        importBox.TextColor3 = Color3.fromRGB(200, 200, 205)
        importBox.TextXAlignment = Enum.TextXAlignment.Left
        importBox.TextYAlignment = Enum.TextYAlignment.Top
        importBox.TextWrapped = true
        importBox.MultiLine = true
        importBox.ClearTextOnFocus = false
        importBox.PlaceholderText = "return {\n    [\"Global\"] = { ... },\n    ...\n}"
        importBox.Text = ""
        importBox.Parent = importSection.items.elements
        Instance.new("UICorner", importBox).CornerRadius = UDim.new(0, 6)

        importSection:button({ name = "Import (parse the text above and apply it)", callback = function()
            local text = importBox.Text
            if not text or text:match("^%s*$") then
                library.notifications:create_notification({ name = "Config Import", info = "Paste a config first." })
                return
            end

            local chunk, compileErr = loadstring(text)
            if not chunk then
                library.notifications:create_notification({ name = "Config Import", info = "Parse error:\n" .. tostring(compileErr) })
                return
            end

            local ok, result = pcall(chunk)
            if not ok then
                library.notifications:create_notification({ name = "Config Import", info = "Errored while running:\n" .. tostring(result) })
                return
            end
            if type(result) ~= "table" then
                library.notifications:create_notification({ name = "Config Import", info = "Config didn't return a table." })
                return
            end

            mergeInto(Settings, result)
            library.notifications:create_notification({ name = "Config Import", info = "Imported — reopening menu to refresh." })

            -- Brief pause so the notification above actually has time to
            -- render before its own parent ScreenGui gets destroyed —
            -- without this the toast never visibly appears at all, which
            -- reads as "nothing happened" even when the load/import itself
            -- worked fine.
            task.spawn(function()
                task.wait(1)
                wolyMemAdd(-MILENIUM_GUI_MEM_ESTIMATE_MB)
                pcall(function() library.items:Destroy() end)
                pcall(function() library.other:Destroy() end)
                buildMileniumGUI(Settings, wolyMemAdd, wolyTimeIt)
            end)
        end })
    end)

    -- Every sidebar tab looking identical isn't a config mistake on our
    -- end — library:tab hardcodes the SAME literal image string onto every
    -- tab button's icon (see the ImageLabel built inside library:tab; it
    -- never reads the `icon` property callers can pass in, unlike
    -- library:section, which DOES wire icon -> Image correctly). Roblox
    -- ImageLabels only render real rbxassetid:// uploads — there's no way
    -- to hand them raw SVG, and this environment has no way to upload new
    -- assets to Roblox's CDN. So instead of guessing at asset IDs (or a
    -- plain "-"), these are hand-drawn as plain Frame/UICorner/UIStroke
    -- primitives — a crosshair-in-a-circle for Aim, an eye for Visual, a
    -- gear for Misc, a folder-plus for Configs. No asset lookup needed,
    -- guaranteed to render everywhere.
    pcall(function()
        -- Accent purple (matches the "wolyware" title underline / Menu
        -- Accent default) instead of flat grey — a wall of identical grey
        -- glyphs down the sidebar (6x the same crosshair, 5x the same gear)
        -- read as monotonous; tinting them with the theme accent ties them
        -- into the rest of the UI's color instead of sitting there as dead
        -- grey icon soup, and library:apply_theme means they retint live if
        -- Menu Accent gets changed too, same as everything else in the menu.
        local ICON_COLOR = Color3.fromRGB(155, 150, 219)

        local function iconFrame(size)
            local root = Instance.new("Frame")
            root.Name = "\0"
            root.BackgroundTransparency = 1
            root.Size = size
            return root
        end

        local function ring(parent, diameter)
            local o = Instance.new("Frame")
            o.Name = "\0"
            o.AnchorPoint = Vector2.new(0.5, 0.5)
            o.Position = UDim2.new(0.5, 0, 0.5, 0)
            o.Size = UDim2.new(0, diameter, 0, diameter)
            o.BackgroundTransparency = 1
            o.Parent = parent
            Instance.new("UICorner", o).CornerRadius = UDim.new(1, 0)
            local stroke = Instance.new("UIStroke")
            stroke.Thickness = 2
            stroke.Color = ICON_COLOR
            stroke.Parent = o
            pcall(function() library:apply_theme(stroke, "accent", "Color") end)
            return o
        end

        local function dot(parent, pos, diameter)
            local d = Instance.new("Frame")
            d.Name = "\0"
            d.AnchorPoint = Vector2.new(0.5, 0.5)
            d.Position = pos
            d.Size = UDim2.new(0, diameter, 0, diameter)
            d.BackgroundColor3 = ICON_COLOR
            d.BorderSizePixel = 0
            d.Parent = parent
            Instance.new("UICorner", d).CornerRadius = UDim.new(1, 0)
            pcall(function() library:apply_theme(d, "accent", "BackgroundColor3") end)
            return d
        end

        local function bar(parent, pos, size, rotation)
            local b = Instance.new("Frame")
            b.Name = "\0"
            b.AnchorPoint = Vector2.new(0.5, 0.5)
            b.Position = pos
            b.Size = size
            b.Rotation = rotation or 0
            b.BackgroundColor3 = ICON_COLOR
            b.BorderSizePixel = 0
            b.Parent = parent
            pcall(function() library:apply_theme(b, "accent", "BackgroundColor3") end)
            return b
        end

        -- Aim: crosshair-in-a-circle (icon-tabler "focus-2")
        local function drawAimIcon(size)
            local root = iconFrame(size)
            ring(root, 15)
            dot(root, UDim2.new(0.5, 0, 0.5, 0), 3)
            bar(root, UDim2.new(0.5, 0, 0, 1), UDim2.new(0, 2, 0, 4))   -- top tick
            bar(root, UDim2.new(0.5, 0, 1, -1), UDim2.new(0, 2, 0, 4))  -- bottom tick
            bar(root, UDim2.new(0, 1, 0.5, 0), UDim2.new(0, 4, 0, 2))   -- left tick
            bar(root, UDim2.new(1, -1, 0.5, 0), UDim2.new(0, 4, 0, 2))  -- right tick
            return root
        end

        -- Visual: eye (icon-tabler "eye")
        local function drawVisualIcon(size)
            local root = iconFrame(size)
            local lens = Instance.new("Frame")
            lens.Name = "\0"
            lens.AnchorPoint = Vector2.new(0.5, 0.5)
            lens.Position = UDim2.new(0.5, 0, 0.5, 0)
            lens.Size = UDim2.new(0, 20, 0, 12)
            lens.BackgroundTransparency = 1
            lens.Parent = root
            Instance.new("UICorner", lens).CornerRadius = UDim.new(1, 0)
            local stroke = Instance.new("UIStroke")
            stroke.Thickness = 2
            stroke.Color = ICON_COLOR
            stroke.Parent = lens
            dot(root, UDim2.new(0.5, 0, 0.5, 0), 6)
            return root
        end

        -- Misc: gear (icon-tabler "settings")
        local function drawMiscIcon(size)
            local root = iconFrame(size)
            ring(root, 12)
            for i = 0, 7 do
                local angle = i * (360 / 8)
                local rad = math.rad(angle)
                local radius = 9
                bar(root, UDim2.new(0.5, math.cos(rad) * radius, 0.5, math.sin(rad) * radius), UDim2.new(0, 3, 0, 4), angle)
            end
            return root
        end

        -- Configs: folder-plus (icon-tabler "folder-plus")
        local function drawConfigIcon(size)
            local root = iconFrame(size)
            local tab_ = Instance.new("Frame")
            tab_.Name = "\0"
            tab_.Position = UDim2.new(0, 2, 0, 3)
            tab_.Size = UDim2.new(0, 8, 0, 3)
            tab_.BackgroundColor3 = ICON_COLOR
            tab_.BorderSizePixel = 0
            tab_.Parent = root
            Instance.new("UICorner", tab_).CornerRadius = UDim.new(0, 1)
            pcall(function() library:apply_theme(tab_, "accent", "BackgroundColor3") end)

            local body = Instance.new("Frame")
            body.Name = "\0"
            body.Position = UDim2.new(0, 2, 0, 6)
            body.Size = UDim2.new(0, 18, 0, 12)
            body.BackgroundTransparency = 1
            body.Parent = root
            Instance.new("UICorner", body).CornerRadius = UDim.new(0, 2)
            local bstroke = Instance.new("UIStroke")
            bstroke.Thickness = 2
            bstroke.Color = ICON_COLOR
            bstroke.Parent = body
            pcall(function() library:apply_theme(bstroke, "accent", "Color") end)

            bar(root, UDim2.new(1, -4, 1, -3), UDim2.new(0, 7, 0, 2))
            bar(root, UDim2.new(1, -4, 1, -3), UDim2.new(0, 2, 0, 7))
            return root
        end

        -- Weapon Modifications: wrench (diagonal handle + open-end ring)
        local function drawWrenchIcon(size)
            local root = iconFrame(size)
            bar(root, UDim2.new(0.5, 0, 0.5, 0), UDim2.new(0, 3, 0, 16), 45)
            local head = ring(root, 8)
            head.Position = UDim2.new(0.5, -7, 0.5, -7)
            dot(root, UDim2.new(0.5, 7, 0.5, 7), 4)
            return root
        end

        local categoryIconByTabName = {
            ["Targeting"] = drawAimIcon, ["Silent Aim"] = drawAimIcon, ["Aim Assist"] = drawAimIcon,
            ["Trigger Bot"] = drawWrenchIcon, ["Auto Clicker"] = drawWrenchIcon, ["Shotgun Spread"] = drawWrenchIcon,
            ["ESP"] = drawVisualIcon, ["Skin Changer"] = drawVisualIcon, ["Memory / CPU Spoofer"] = drawVisualIcon,
            ["Movement"] = drawMiscIcon, ["Shop Clicker"] = drawMiscIcon, ["Inventory Sorter"] = drawMiscIcon,
            ["Configs"] = drawConfigIcon, ["Config Output"] = drawConfigIcon,
        }

        for _, child in ipairs(window.button_holder:GetChildren()) do
            if child:IsA("TextButton") then
                local nameLabel = child:FindFirstChildWhichIsA("TextLabel")
                local icon = child:FindFirstChildWhichIsA("ImageLabel")
                local drawFn = nameLabel and categoryIconByTabName[nameLabel.Text]
                if icon and drawFn then
                    icon.Visible = false
                    local glyph = drawFn(icon.Size)
                    glyph.AnchorPoint = icon.AnchorPoint
                    glyph.Position = icon.Position
                    glyph.Parent = child
                end
            end
        end

        -- Same treatment for every SECTION header's little icon (the
        -- generic person silhouette next to "Targeting", "Global", etc. —
        -- library:section actually DOES wire its `icon` property through
        -- correctly, unlike library:tab, but we never passed one in, so it
        -- fell back to the library's own default person icon everywhere).
        -- Section icons are a fixed 22x22 ImageLabel; scanning the whole
        -- window for ones still Visible (the tab-button pass above already
        -- hid those) avoids needing a handle to every section object
        -- individually.
        local categoryIconBySectionName = {
            ["Targeting"] = drawAimIcon, ["Target Lock"] = drawAimIcon, ["Global"] = drawMiscIcon,
            ["Silent Aim"] = drawAimIcon, ["Prediction"] = drawAimIcon, ["FOV"] = drawAimIcon,
            ["Weapon Lists"] = drawAimIcon, ["Anti-Curve / Legit"] = drawAimIcon,
            ["Trigger Bot"] = drawWrenchIcon, ["Auto Clicker"] = drawWrenchIcon, ["Shotgun Spread"] = drawWrenchIcon,
            ["Aim Assist"] = drawAimIcon, ["FOV Box"] = drawAimIcon,
            ["ESP"] = drawVisualIcon, ["Skin Changer"] = drawVisualIcon, ["Memory / CPU Spoofer"] = drawVisualIcon,
            ["Movement"] = drawMiscIcon, ["Shop Clicker"] = drawMiscIcon, ["Inventory Sorter"] = drawMiscIcon,
            ["Configs"] = drawConfigIcon, ["Settings"] = drawConfigIcon, ["Config Output"] = drawConfigIcon,
        }

        for _, icon in ipairs(window.items.main:GetDescendants()) do
            if icon:IsA("ImageLabel") and icon.Visible and icon.Size == UDim2.new(0, 22, 0, 22) then
                local header = icon.Parent
                local titleLabel = header and header:FindFirstChildWhichIsA("TextLabel")
                local drawFn = titleLabel and categoryIconBySectionName[titleLabel.Text]
                if drawFn then
                    icon.Visible = false
                    local glyph = drawFn(icon.Size)
                    glyph.AnchorPoint = icon.AnchorPoint
                    glyph.Position = icon.Position
                    glyph.Parent = header
                end
            end
        end
    end)

    -- Guaranteed default menu toggle, independent of the library's own
    -- (unbound-by-default) Menu Bind — always Delete, no setup required.
    local visible = true
    UserInputService.InputBegan:Connect(function(input, gameProcessed)
        if gameProcessed then return end
        if input.KeyCode == Enum.KeyCode.Delete then
            visible = not visible
            pcall(function() window.toggle_menu(visible) end)
        end
    end)

    wolyMemAdd(MILENIUM_GUI_MEM_ESTIMATE_MB)
end

return buildMileniumGUI
