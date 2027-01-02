-- A small fake of the WoW client API, just enough to load Alts Forever outside the game.
-- It checks the addon's logic and wiring, not how anything looks on screen.
local M = {}

-- A secret value. Tests may swap in a plain number; load() puts this back.
local SECRET = setmetatable({}, { __tostring = function() return "<secret>" end })
M.SECRET = SECRET

-- Events this fake client knows; registering anything else throws, like Forever does.
local KNOWN_EVENTS = {
    QUEST_ACCEPTED = true, QUEST_REMOVED = true, QUEST_TURNED_IN = true, QUEST_DATA_LOAD_RESULT = true,
    ADDON_LOADED = true, GLOBAL_MOUSE_DOWN = true, UI_SCALE_CHANGED = true, DISPLAY_SIZE_CHANGED = true, SPELLS_CHANGED = true, PLAYER_LOGIN = true, PLAYER_LOGOUT = true,
    BAG_UPDATE = true, BAG_UPDATE_DELAYED = true, BAG_CONTAINER_UPDATE = true,
    PLAYER_EQUIPMENT_CHANGED = true, INSPECT_READY = true,
    BANKFRAME_OPENED = true, BANKFRAME_CLOSED = true, BAG_UPDATE_COOLDOWN = true, BANK_TABS_CHANGED = true, INPUT_DEVICE_INTERFACE_TRANSITION = true,
    MAIL_SHOW = true, MAIL_CLOSED = true, MAIL_INBOX_UPDATE = true, UI_ERROR_MESSAGE = true,
    MAIL_SEND_SUCCESS = true, MAIL_FAILED = true, MAIL_SEND_INFO_UPDATE = true,
    PLAYER_MONEY = true, CONFIRM_TALENT_WIPE = true,
    PLAYER_XP_UPDATE = true, UPDATE_EXHAUSTION = true, PLAYER_LEVEL_UP = true, PLAYER_UPDATE_RESTING = true,
    ZONE_CHANGED_NEW_AREA = true, HEARTHSTONE_BOUND = true, PLAYER_AVG_ITEM_LEVEL_UPDATE = true,
    PLAYER_ENTERING_WORLD = true, UPDATE_INVENTORY_DURABILITY = true,
    SKILL_LINES_CHANGED = true, TRADE_SKILL_SHOW = true, TRADE_SKILL_LIST_UPDATE = true,
    TRADE_SKILL_DATA_SOURCE_CHANGED = true, TRADE_SKILL_CLOSE = true, NEW_RECIPE_LEARNED = true,
    TIME_PLAYED_MSG = true, UNIT_NAME_UPDATE = true, UPDATE_FACTION = true, CURRENCY_DISPLAY_UPDATE = true,
    ACTIVE_TALENT_GROUP_CHANGED = true, ACTIVE_COMBAT_CONFIG_CHANGED = true, PLAYER_TALENT_UPDATE = true,
    TRAIT_CONFIG_UPDATED = true, TRAIT_TREE_CURRENCY_INFO_UPDATED = true, GET_ITEM_INFO_RECEIVED = true,
    GUILDBANKFRAME_OPENED = true, GUILDBANKFRAME_CLOSED = true, GUILDBANKBAGSLOTS_CHANGED = true,
    GUILDBANK_UPDATE_TABS = true, GUILDBANK_UPDATE_MONEY = true, PLAYER_GUILD_UPDATE = true,
    UPDATE_INSTANCE_INFO = true, ENCOUNTER_END = true, BOSS_KILL = true, CHAT_MSG_ADDON = true, CHAT_MSG_SYSTEM = true,
    PLAYER_REGEN_ENABLED = true, PLAYER_REGEN_DISABLED = true, MODIFIER_STATE_CHANGED = true, UNIT_SPELLCAST_SUCCEEDED = true, UNIT_AURA = true,
}

-- Resets every global and loads the addon files fresh. Returns the addon namespace.
function M.load(files)
    M.bags = {}        -- [bagID] = { size = n, [slot] = { id = itemID, count = n, link = full link|nil } }
    M.linkReads = 0    -- C_Container.GetContainerItemLink calls (only weapons and armour are read)
    M.inventory = {}   -- [invSlot] = itemID
    M.inbox = {}       -- [mailIndex] = { { itemID, count }, ... } (attachments by slot)
    M.outbox = {}      -- [attachSlot] = { itemID, count }
    M.money = 0        -- copper
    M.profs = {}       -- { { name, skill, max? (default 150) }, ... } in GetProfessions() order
    M.itemClass = {}   -- [itemID] = classID (9 = recipe)
    M.itemNames = {}   -- [itemID] = name
    M.itemQuality = {} -- [itemID] = quality (nil: not loaded yet)
    M.itemLevels = {}  -- [itemID] = item level (nil while it isn't loaded, as uncached items)
    M.items = {}       -- [itemID] = { loc = equip location, sub = subclass, level = required level, bind = bind type }
    M.itemStats = {}   -- [itemID or link] = { [ITEM_MOD_..._SHORT] = value }
    M.itemTips = {}    -- [itemID] = its tooltip lines (strings), as C_TooltipInfo.GetHyperlink gives them
    M.tipReads = 0     -- how many tooltips were built for a link (C_TooltipInfo.GetHyperlink)
    M.uncached = {}    -- [itemID] = true: the game hasn't loaded it yet
    M.itemSpell = {}   -- [itemID] = spellID: the item has a Use: effect
    -- Talents (class tree nodes as { posX, rank }) and Legacy ranks by node; nil = none.
    -- legacyPoints = { unspent, spent } as the Legacy trees' shared currency reports them.
    M.talents, M.legacy, M.legacyPoints = nil, nil, nil
    M.talents2, M.specGroup, M.specDisplay = nil, nil, nil
    ITEM_QUALITY_COLORS = { [2] = { r = 0.1, g = 1, b = 0.1 }, [3] = { r = 0, g = 0.44, b = 0.87 } }
    -- The open profession window: which profession, and every recipe in it. A recipe
    -- is { name, learned, prof?, item? (what the schematic says it makes), link?,
    -- grey? (maxTrivialLevel), reagents? { { itemID, qty }, ... } }.
    -- cat?, icon?, diff? (relativeDifficulty), made? (quantityMin) as the game gives them.
    M.tradeskill = { ready = true, linked = false, guild = false, prof = nil, recipes = {} }
    M.categories = {}
    M.frames = {}
    M.printed = {}
    M.postCalls = {}
    M.trainerLinks = {}
    GetTrainerServiceItemLink = function(index) return M.trainerLinks[index] end
    M.player = { name = "Aldric", realm = "Realm", class = "MAGE" }

    wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
    M.SECRET = SECRET
    issecretvalue = function(v) return v == M.SECRET end
    M.now = nil -- set to freeze the clock
    time = function(t) if t then return os.time(t) end return M.now or os.time() end
    -- Blizzard's settings API (Options > AddOns): the page is recorded in M.settings.
    M.settings, M.settingsOpened, M.subSettings = nil, nil, {}
    Settings = {
        VarType = { Boolean = "boolean" },
        RegisterVerticalLayoutCategory = function(name)
            M.settings = { name = name, checkboxes = {}, GetID = function() return 77 end }
            return M.settings
        end,
        RegisterProxySetting = function(category, variable, varType, name, default, get, set)
            return { variable = variable, name = name, get = get, set = set, category = category }
        end,
        CreateCheckbox = function(category, setting, tooltip)
            setting.tooltip = tooltip
            category.checkboxes[#category.checkboxes + 1] = setting
        end,
        RegisterCanvasLayoutCategory = function(frame, name)
            M.settings = { name = name, frame = frame, GetID = function() return 77 end }
            return M.settings
        end,
        -- A sub-page under a category (as other addons' on Forever): ids 78 on, in order;
        -- `added` says whether the category was already added when it came.
        RegisterCanvasLayoutSubcategory = function(parent, frame, name)
            local id = 78 + #M.subSettings
            local cat = { name = name, frame = frame, parent = parent, added = parent.registered,
                GetID = function() return id end }
            M.subSettings[#M.subSettings + 1] = cat
            return cat
        end,
        RegisterAddOnCategory = function(category) category.registered = true end,
        OpenToCategory = function(id) M.settingsOpened = id end,
    }
    M.settingsShown = nil
    SettingsPanel = { IsShown = function() return M.settingsShown end,
        GetLayout = function() return { AddInitializer = function(_, init) M.settings.button = init end } end }
    HideUIPanel = function(panel) if panel == SettingsPanel then M.settingsShown = false end end
    CreateSettingsButtonInitializer = function(name, text, click, tooltip)
        return { name = name, text = text, click = click, tooltip = tooltip }
    end
    -- The client language: English unless a test sets wow.locale before loading.
    GetLocale = function() return M.locale or "enUS" end
    M.inCombat = nil
    -- The game's icon lists (the macro icon chooser's), filled into the table given.
    M.macroIcons, M.macroItemIcons, M.itemIcons = {}, {}, {}
    for i = 1, 30 do M.macroIcons[i] = 136000 + i end
    for i = 1, 200 do M.macroItemIcons[i] = 133000 + i end
    GetMacroIcons = function(t) for i, v in ipairs(M.macroIcons) do t[#t + 1] = v end end
    GetMacroItemIcons = function(t) for i, v in ipairs(M.macroItemIcons) do t[#t + 1] = v end end
    InCombatLockdown = function() return M.inCombat end
    date = os.date
    print = function(msg) M.printed[#M.printed + 1] = msg end
    SlashCmdList = {}
    INVSLOT_FIRST_EQUIPPED, INVSLOT_LAST_EQUIPPED = 1, 19

    Enum = {
        BagIndex = { Keyring = -1, Backpack = 0, Bag_1 = 1, Bag_2 = 2, Bag_3 = 3, Bag_4 = 4, ReagentBag = 5,
            CharacterBankTab_1 = 6, CharacterBankTab_2 = 7, CharacterBankTab_3 = 8, CharacterBankTab_4 = 9,
            CharacterBankTab_5 = 10, Characterbanktab = -2 },
        BankType = { Character = 0, Account = 2 },
        TooltipDataType = { Item = 0, Spell = 1 },
        SendAddonMessageResult = { Success = 0, InvalidPrefix = 1, InvalidMessage = 2, AddonMessageThrottle = 3,
            ChannelThrottle = 8, GeneralError = 9, AddOnMessageLockdown = 11, TargetOffline = 12 },
        ItemClass = { Recipe = 9 },
        TraitConfigType = { Combat = 1, Profession = 2, Generic = 3, CamelotCombat = 4 },
    }
    ITEM_MIN_SKILL = "Requires %s (%d)"
    ITEM_SPELL_TRIGGER_ONUSE = "Use:"
    ITEM_SOULBOUND = "Soulbound"
    ITEM_CLASSES_ALLOWED = "Classes: %s"
    -- An item set in a tooltip: its name with how many pieces the player wears, then a bonus
    -- the player has, or one they haven't with the pieces it takes.
    ITEM_SET_NAME = "%s (%d/%d)"
    ITEM_SET_BONUS = "Set: %s"
    ITEM_SET_BONUS_GRAY = "(%d) Set: %s"
    -- The tooltip the game would build for a link: only its lines, from M.itemTips.
    C_TooltipInfo = {
        GetHyperlink = function(link)
            local id = tonumber(link:match("item:(%d+)"))
            M.tipReads = M.tipReads + 1
            local lines = {}
            for i, text in ipairs(M.itemTips[id] or {}) do lines[i] = { leftText = text } end
            return { lines = lines }
        end,
    }
    LOCALIZED_CLASS_NAMES_MALE = { WARRIOR = "Warrior", PALADIN = "Paladin", HUNTER = "Hunter", ROGUE = "Rogue",
        PRIEST = "Priest", SHAMAN = "Shaman", MAGE = "Mage", WARLOCK = "Warlock", DRUID = "Druid" }
    LOCALIZED_CLASS_NAMES_FEMALE = LOCALIZED_CLASS_NAMES_MALE
    INVTYPE_HEAD, INVTYPE_CHEST, INVTYPE_HAND, INVTYPE_FINGER = "Head", "Chest", "Hands", "Finger"
    INVTYPE_SHOULDER = "Shoulder"
    INVTYPE_CLOAK, INVTYPE_WEAPON, INVTYPE_2HWEAPON, INVTYPE_SHIELD = "Back", "One-Hand", "Two-Hand", "Off Hand"
    INVTYPE_RANGED, INVTYPE_WEAPONOFFHAND = "Ranged", "Off Hand"
    -- Dual spec: spec group 1 uses config 101 (M.talents), group 2 config 102
    -- (M.talents2, same tree); M.specGroup is the group in use (nil = 1).
    -- 2 with dual spec unlocked (talents2 set), else 1.
    GetNumSpecGroups = function() return M.talents2 and 2 or 1 end
    C_SpecializationInfo = {
        GetActiveSpecGroup = function() return M.specGroup or 1 end,
        GetCombatConfigIDForSpecGroup = function(group)
            if group == 1 and M.talents then return 101 end
            if group == 2 and M.talents2 then return 102 end
        end,
    }
    -- The trait system: class talents are config 101 (one tree), Legacy config 201.
    C_Traits = {
        GetConfigsByType = function(kind)
            if kind == 4 and M.talents then return M.talents2 and { 101, 102 } or { 101 } end
            if kind == 3 and M.legacy then return { 201 } end
            return {}
        end,
        GetConfigInfo = function(config)
            -- Legacy has four trees, and the first (1118) reports no points currency; the
            -- other three do (checked in game 2026-10-12).
            return (config == 101 or config == 102) and { ID = config, name = "Class", treeIDs = { 1091 } }
                or { ID = config, treeIDs = { 1118, 1187, 1188, 1189 } }
        end,
        GetTreeNodes = function()
            local ids = {}
            for i in ipairs(M.talents or {}) do ids[i] = i end
            return ids
        end,
        GetNodeInfo = function(config, node)
            if config == 101 or config == 102 then
                local n = (config == 102 and M.talents2 or M.talents)[node]
                -- A third value: the talent's group (its tab's header, M.specDisplay). Named
                -- fields for the Talents page: y (posY), max (maxRanks), spell (its one entry,
                -- entry ID = spell ID), edges (nodes its arrows lead to), hidden.
                local edges = {}
                for i, to in ipairs(n.edges or {}) do edges[i] = { targetNode = to, type = 1, isActive = n[2] > 0 } end
                return { ID = node, posX = n[1], currentRank = n[2], groupIDs = n[3] and { n[3] } or {},
                    posY = n.y, maxRanks = n.max, entryIDs = n.spell and { n.spell } or {},
                    activeEntry = n.spell and n[2] > 0 and { entryID = n.spell, rank = n[2] } or nil,
                    visibleEdges = edges, isVisible = not n.hidden }
            end
            local rank = M.legacy and M.legacy[node]
            if rank then return { ID = node, currentRank = rank } end
            return { ID = 0, currentRank = 0 }
        end,
        GetEntryInfo = function(config, entry) return { definitionID = entry + 10000, maxRanks = 1 } end,
        GetDefinitionInfo = function(def) return { spellID = def - 10000 } end,
        -- Each tab's header: M.specDisplay = { { groupID, orderIndex, displayName, icon } }.
        GetGroupDisplayInfoByTreeID = function()
            local out = {}
            for i, d in ipairs(M.specDisplay or {}) do
                out[i] = { groupID = d[1], treeID = 1091, orderIndex = d[2], displayName = d[3], icon = d[4] }
            end
            return out
        end,
        -- The three Legacy trees share one currency (4225, cap 16), checked in game.
        GetTreeCurrencyInfo = function(config, tree)
            local p = config == 201 and tree ~= 1118 and M.legacyPoints
            if not p then return {} end
            return { { traitCurrencyID = 4225, quantity = p[1], maxQuantity = 16, spent = p[2] } }
        end,
    }

    GetProfessions = function()
        local idx = {}
        for i = 1, #M.profs do idx[i] = i end
        return unpack(idx)
    end
    GetProfessionInfo = function(i)
        local p = M.profs[i]
        return p[1], p.icon or 136243, p[2], p[3] or 150, 0, 0, p.line
    end
    -- The skills list (weapons, armour, Defense): M.skills = { [skillID] = { name, rank, max } }
    -- for what's trained; nil = the list isn't ready (nothing at all comes back).
    M.skills = nil
    C_SkillInfo = {
        GetSkillLineInfoByID = function(id)
            local s = M.skills and M.skills[id]
            return s and { skillID = id, name = s[1], rank = s[2], maxRank = s[3], isHeader = false }
        end,
    }
    local ts = function() return M.tradeskill end
    -- Profession names by skill line, in the client's language (M.skillLineNames).
    M.skillLineNames = { [356] = "Fishing", [182] = "Herbalism", [393] = "Skinning", [186] = "Mining" }
    C_TradeSkillUI = {
        GetTradeSkillDisplayName = function(id) return M.skillLineNames[id] end,
        IsTradeSkillReady = function() return ts().ready end,
        IsTradeSkillLinked = function() return ts().linked end,
        IsTradeSkillGuild = function() return ts().guild end,
        GetBaseProfessionInfo = function() return ts().prof and { professionName = ts().prof, professionID = ts().line } end,
        GetAllRecipeIDs = function()
            local ids = {}
            for id in pairs(ts().recipes) do ids[#ids + 1] = id end
            return ids
        end,
        GetRecipeInfo = function(id)
            local r = ts().recipes[id]
            return r and { recipeID = id, name = r.name, learned = r.learned, maxTrivialLevel = r.grey,
                categoryID = r.cat, icon = r.icon, relativeDifficulty = r.diff }
        end,
        -- Seconds left on a recipe's cooldown (r.cd), nil when none; then whether it's a day
        -- cooldown (r.day).
        GetRecipeCooldown = function(id)
            local r = ts().recipes[id]
            if r then return r.cd, r.day end
        end,
        GetProfessionInfoByRecipeID = function(id)
            local r = ts().recipes[id]
            M.profLookups = (M.profLookups or 0) + 1
            return r and { professionName = r.prof or ts().prof }
        end,
        GetRecipeSchematic = function(id)
            local r = ts().recipes[id]
            M.schematics = (M.schematics or 0) + 1
            if r and r.noSchematic then return nil end
            local slots = {}
            for i, x in ipairs(r and r.reagents or {}) do
                slots[i] = { quantityRequired = x[2], reagents = { { itemID = x[1] } } }
            end
            return { recipeID = id, outputItemID = r and r.item, reagentSlotSchematics = slots, quantityMin = r and r.made or 1 }
        end,
        -- Recipe categories: M.categories[id] = { name, uiOrder }.
        GetCategoryInfo = function(id)
            local c = M.categories[id]
            return c and { categoryID = id, name = c[1], uiOrder = c[2] }
        end,
        GetRecipeItemLink = function(id)
            local r = ts().recipes[id]
            return r and r.link
        end,
    }

    -- /played: requests are counted. Chat windows are made below, once frames exist.
    M.playedRequests, M.playedShown = 0, {}
    RequestTimePlayed = function() M.playedRequests = M.playedRequests + 1 end

    -- Frames: real behaviour for events, scripts, text and visibility; any other
    -- widget method (sizing, anchoring, fonts...) is accepted and ignored.
    local frameMethods = {}
    local function ignored(self) return self end
    -- Child elements a template may or may not provide are nil unless set.
    local CHILDREN = { TitleText = true, CloseButton = true, Inset = true, ExhaustionTick = true }
    -- Widget methods are capitalised (SetText, Show); lower-case names are our own
    -- fields, which are nil unless set, as in the game.
    local frameMeta = { __index = function(_, k)
        if CHILDREN[k] or type(k) ~= "string" or not k:match("^%u") then return nil end
        return frameMethods[k] or ignored
    end }
    local function newObject(kind, name)
        local f = setmetatable({ kind = kind, events = {}, scripts = {}, shown = true }, frameMeta)
        if name then _G[name], f.frameName = f, name end
        return f
    end
    function frameMethods:RegisterEvent(event)
        if not KNOWN_EVENTS[event] then error("Attempt to register unknown event \"" .. event .. "\"") end
        self.events[event] = true
    end
    function frameMethods:UnregisterEvent(event) self.events[event] = nil end
    -- The unit isn't checked: the handler gets it and must look.
    function frameMethods:RegisterUnitEvent(event) self:RegisterEvent(event) end
    function frameMethods:IsEventRegistered(event) return self.events[event] == true end
    function frameMethods:SetScript(script, fn)
        self.scripts[script] = fn
        if script == "OnEvent" then self.onEvent = fn end
    end
    function frameMethods:HookScript(script, fn)
        local prev = self.scripts[script]
        self.scripts[script] = function(...)
            if prev then prev(...) end
            fn(...)
        end
    end
    function frameMethods:GetChildren() return unpack(self.children or {}) end
    function frameMethods:GetParent() return self.parent end
    function frameMethods:SetParent(p) self.parent = p end
    function frameMethods:GetName() return self.frameName end
    function frameMethods:IsForbidden() return false end
    function frameMethods:GetScript(name) return self.scripts[name] end
    function frameMethods:SetEnabled(on) self.enabled = on and true or false end
    function frameMethods:IsEnabled() return self.enabled ~= false end
    -- A DropdownButton's menu: kept so tests can open it as the game would.
    function frameMethods:SetupMenu(generator) self.menuGenerator = generator end
    function frameMethods:GetChildren()
        local list = {}
        for _, f in ipairs(M.frames) do if f.parent == self then list[#list + 1] = f end end
        return unpack(list)
    end
    function frameMethods:GetNumPoints() return self.point and 1 or 0 end
    function frameMethods:SetScale(s) self.scale = s end
    function frameMethods:GetScale() return self.scale or 1 end
    function frameMethods:GetCenter() if self.center then return unpack(self.center) end end
    -- Edges as a test lays them out: self.rect = { left, right, top, bottom }; nil until then.
    function frameMethods:GetLeft() return self.rect and self.rect[1] end
    function frameMethods:GetRight() return self.rect and self.rect[2] end
    function frameMethods:GetTop() return self.rect and self.rect[3] end
    function frameMethods:GetBottom() return self.rect and self.rect[4] end
    function frameMethods:SetMinMaxValues(lo, hi) self.min, self.max = lo, hi end
    function frameMethods:SetStatusBarColor(r, g, b, a) self.barColour = { r, g, b }; self.barAlpha = a end
    function frameMethods:GetFont() if self.font then return unpack(self.font) end end
    function frameMethods:SetFont(path, size, flags) self.font = { path, size, flags } return true end
    function frameMethods:GetValue() return self.value end
    function frameMethods:SetValue(v)
        v = math.max(self.min or v, math.min(self.max or v, v))
        if v == self.value then return end
        self.value = v
        if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, v, true) end
    end
    function frameMethods:SetScrollChild(child) self.scrollChild = child end
    function frameMethods:SetVerticalScroll(v) self.verticalScroll = v end
    function frameMethods:GetVerticalScroll() return self.verticalScroll or 0 end
    function frameMethods:SetHeight(h) self.height = h end
    function frameMethods:SetSize(w, h) self.width, self.height = w, h end
    function frameMethods:SetWidth(w) self.width = w end
    function frameMethods:SetResizeBounds(...) self.resizeBounds = { ... } end
    function frameMethods:SetToplevel(on) self.toplevel = on end
    function frameMethods:Raise() self.raised = (self.raised or 0) + 1 end
    function frameMethods:GetWidth() return self.width or 0 end
    function frameMethods:LockHighlight() self.highlightLocked = true end
    function frameMethods:UnlockHighlight() self.highlightLocked = false end
    function frameMethods:GetHeight() return self.height or 0 end
    function frameMethods:SetChecked(on) self.checked = on end
    function frameMethods:GetChecked() return self.checked end
    function frameMethods:IsTruncated() return self.truncated == true end
    function frameMethods:GetStringHeight() return self.stringHeight end
    function frameMethods:GetPoint() if self.point then return unpack(self.point) end end
    function frameMethods:Show()
        local was = self.shown
        self.shown = true
        if not was and self.scripts.OnShow then self.scripts.OnShow(self) end
    end
    function frameMethods:Hide()
        local was = self.shown
        self.shown = false
        if was and self.scripts.OnHide then self.scripts.OnHide(self) end
    end
    function frameMethods:SetShown(v) if v then self:Show() else self:Hide() end end
    function frameMethods:SetTexture(t) self.texture = t end
    function frameMethods:SetAlpha(a) self.alpha = a end
    function frameMethods:GetAlpha() return self.alpha or 1 end
    function frameMethods:SetVertexColor(r, g, b) self.tint = { r, g, b } end
    function frameMethods:IsShown() return self.shown end
    function frameMethods:IsVisible()
        if not self.shown then return false end
        local p = self.parent
        if p and p.IsVisible and p ~= UIParent then return p:IsVisible() end
        return true
    end
    function frameMethods:GetFrameLevel() return self.level or 1 end
    function frameMethods:SetFrameLevel(level) self.level = level end
    function frameMethods:SetText(text)
        -- The game takes a string, a number or nil; anything else is an error there.
        local t = type(text)
        assert(t == "string" or t == "number" or t == "nil", "SetText given a " .. t)
        self.text = text
    end
    function frameMethods:SetPoint(point, rel, relPoint, x, y) self.point = { point, rel, relPoint, x, y } end
    function frameMethods:GetNormalTexture() return self.normalTexture end
    function frameMethods:SetNormalTexture(t)
        self.normalTexture = newObject("Texture")
        self.normalTexture.texture = t
    end
    function frameMethods:GetText() return self.text end
    -- A font string's font, from its template ("font:GameFontNormal", size 10), so code
    -- that reads and re-sets it can be checked.
    function frameMethods:CreateFontString(_, _, template)
        local fs = newObject("FontString")
        fs.font = { "font:" .. tostring(template), 10, "" }
        self.regions = self.regions or {}
        self.regions[#self.regions + 1] = fs
        return fs
    end
    function frameMethods:GetRegions() return unpack(self.regions or {}) end
    function frameMethods:GetObjectType() return self.kind end
    function frameMethods:CreateTexture() return newObject("Texture") end
    function frameMethods:CreateMaskTexture() return newObject("MaskTexture") end
    function frameMethods:CreateAnimationGroup()
        local group = newObject("AnimationGroup")
        group.plays = 0
        function group:Play() self.plays = self.plays + 1 end
        function group:CreateAnimation(kind)
            local a = newObject(kind)
            function a:SetFlipBookRows(n) self.rows = n end
            function a:SetFlipBookColumns(n) self.columns = n end
            function a:SetFlipBookFrames(n) self.frames = n end
            return a
        end
        return group
    end
    CreateFrame = function(kind, name, parent, template)
        if template and M.missingTemplates[template] then error("Couldn't find inherited node \"" .. template .. "\"") end
        local f = newObject(kind, name)
        f.template = template
        f.parent = f.parent or parent
        M.frames[#M.frames + 1] = f
        -- The game's current window frame: a title in its own container, and the border and
        -- title bar drawn by a child frame at level 500.
        if template == "DefaultPanelTemplate" then
            f.TitleContainer = newObject("Frame")
            f.TitleContainer.TitleText = newObject("FontString")
            f.NineSlice = newObject("Frame")
            f.NineSlice.level = 500
        end
        -- The game's close button: HideUIPanel on its parent, which an addon's window is refused
        -- in combat (Blizzard_UIParentPanelManager CheckProtectedFunctionsAllowed).
        local function BlizzardClose(b)
            b.scripts.OnClick = function(self)
                if M.inCombat then M.blockedActions = (M.blockedActions or 0) + 1 return end
                self:GetParent():Hide()
            end
        end
        -- Forever's coloured bar (Blizzard_SharedXML/Camelot/ProgressBars): a trough, a fill
        -- tinted with SetVertexColor and cut to the share, and its text.
        if template == "ColoredProgressBarTemplate" then
            f.FillArea = newObject("Frame")
            f.FillArea.width = 188
            f.Fill = newObject("Texture")
            f.Text = newObject("FontString")
            f.Text.font = { "Fonts\\FRIZQT__.TTF", 12 } -- GameFontHighlight
            function f:SetFillPercent(p)
                p = math.min(1, math.max(0, p))
                self.fillPercent = p
                self.Fill:SetWidth(p * self.FillArea:GetWidth())
            end
            function f:SetText(text) self.Text:SetText(text) end
        end
        if template == "UIPanelCloseButton" or template == "UIPanelCloseButtonDefaultAnchors" then
            BlizzardClose(f)
        elseif template == "BasicFrameTemplateWithInset" or template == "PortraitFrameTemplate" then
            -- Window templates with the game's close button built in.
            f.CloseButton = newObject("Button")
            f.CloseButton.parent = f
            f.CloseButton.template = "UIPanelCloseButton"
            BlizzardClose(f.CloseButton)
            M.frames[#M.frames + 1] = f.CloseButton
        end
        return f
    end
    M.missingTemplates = {}
    -- Atlases the client has: M.atlases[name] = { width, height, ..., file } (none unless set).
    M.atlases = {}
    C_Texture = { GetAtlasInfo = function(name) return M.atlases[name] end }
    CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
    function frameMethods:SetAtlas(name, _, _, _, wrapH, wrapV)
        self.atlas = name
        self.wrap = wrapH and { wrapH, wrapV }
        self.texCoord = { 0, 1, 0, 1 }
    end
    function frameMethods:SetTexCoord(l, r, t, b) self.texCoord = { l, r, t, b } end
    function frameMethods:SetGradient(orientation, from, to) self.gradient = { orientation, from, to } end
    function frameMethods:SetDesaturated(on) self.desaturated = on end
    function frameMethods:SetColorTexture(r, g, b, a) self.colour = { r, g, b, a } end
    function frameMethods:SetBlendMode(mode) self.blendMode = mode end
    -- The eight corner values, as the game gives them: UL, LL, UR, LR (x, y each).
    function frameMethods:GetTexCoord()
        local c = self.texCoord or { 0, 1, 0, 1 }
        return c[1], c[3], c[1], c[4], c[2], c[3], c[2], c[4]
    end
    -- The ruleset the game reports (as Nova Instance Tracker reads it on Forever): a rule name
    -- from M.player.ruleset is active; a secret answer when M.player.ruleset is M.SECRET.
    Enum.GameRule = { HardcoreRuleset = 101, RPRuleset = 102, PvPRuleset = 103 }
    C_GameRules = { IsGameRuleActive = function(rule)
        local r = M.player.ruleset
        if r == M.SECRET then return M.SECRET end
        if type(r) == "table" then
            for name, v in pairs(r) do
                if type(name) == "string" and Enum.GameRule[name] == rule then
                    if v == "error" then error("rule unavailable") end
                    return v
                end
            end
            for _, name in ipairs(r) do if Enum.GameRule[name] == rule then return true end end
            return false
        end
        return Enum.GameRule[r or ""] == rule
    end }
    ToggleAllBags = function() end
    -- Forever's Gamepad UI (as Blizzard's code behaves, per the WowController guide): the
    -- interface style, the focus manager our windows report to, and the navigator's marks.
    M.gamepadUI, M.focus = false, {}
    Enum.InputDeviceInterfaceType = { Mkb = 0, Gamepad = 1 }
    C_InputInterfaceStyle = { GetCurrentStyle = function() return M.gamepadUI and 1 or 0 end }
    GamepadMode = { FrameControlsManager = {
        FrameShown = function(_, f) M.focus[#M.focus + 1] = { "shown", f } end,
        FrameHidden = function(_, f) M.focus[#M.focus + 1] = { "hidden", f } end,
    } }
    SmartNavigation_MarkFrameFocusable = function(f) f.smartNavigationCanFocus = true end
    SmartNavigation_MarkFrameIgnored = function(f) f.smartNavigationIgnored = true end
    SOUNDKIT = { IG_BACKPACK_OPEN = 862, IG_BACKPACK_CLOSE = 863 }
    M.sounds = {}
    PlaySound = function(id) M.sounds[#M.sounds + 1] = id end
    -- Blizzard's menus that addons may add to, by tag.
    M.menuMods = {}
    Menu = { ModifyMenu = function(tag, fn) M.menuMods[tag] = fn end }

    -- Chat windows: ChatFrame1 prints "Total time played" (recorded in playedShown)
    -- when it gets TIME_PLAYED_MSG; ChatFrame2 doesn't listen for it.
    local chat = CreateFrame("ScrollingMessageFrame", "ChatFrame1")
    chat:RegisterEvent("TIME_PLAYED_MSG")
    chat:SetScript("OnEvent", function(_, _, total) M.playedShown[#M.playedShown + 1] = total end)
    CreateFrame("ScrollingMessageFrame", "ChatFrame2")
    UIParent = newObject("Frame")
    Minimap = newObject("Frame", "Minimap")
    Minimap.GetWidth = function() return 140 end
    Minimap.GetCenter = function() return 1000, 600 end
    Minimap.GetEffectiveScale = function() return 1 end
    M.cursor = { 1000, 600 }
    GetCursorPosition = function() return M.cursor[1], M.cursor[2] end
    UISpecialFrames = {}

    -- The logged-in character's level, XP and whereabouts.
    M.stats = { level = 24, xp = 5700, xpMax = 10000, rested = nil, resting = false,
        zone = "Durotar", hearth = "Razor Hill", ilvl = 21.6 }
    UnitLevel = function() return M.stats.level end
    UnitXP = function() return M.stats.xp end
    UnitXPMax = function() return M.stats.xpMax end
    GetXPExhaustion = function() return M.stats.rested end
    IsResting = function() return M.stats.resting end
    GetZoneText = function() return M.stats.zone end
    GetBindLocation = function() return M.stats.hearth end
    GetAverageItemLevel = function() return M.stats.ilvl + 1, M.stats.ilvl end
    GetMaxPlayerLevel = function() return 60 end

    -- Equipped item links and durability by inventory slot.
    M.gearLinks = {}
    M.durability = {} -- [slot] = { current, max }
    GetInventoryItemLink = function(_, slot) return M.gearLinks[slot] end
    GetInventoryItemDurability = function(slot)
        local d = M.durability[slot]
        if d then return d[1], d[2] end
    end
    GetInventorySlotInfo = function(name) return 0, "empty:" .. name end
    M.modified, M.chatLinks = false, {}
    IsModifiedClick = function() return M.modified end
    HandleModifiedItemClick = function(link) M.chatLinks[#M.chatLinks + 1] = link end
    -- Shift held (M.shift); a link put into the chat box being typed in (M.chatOpen), or a
    -- chat box opened with it.
    M.shift, M.chatOpen, M.openedChat = false, false, {}
    IsShiftKeyDown = function() return M.shift end
    ChatEdit_InsertLink = function(link)
        if not M.chatOpen then return false end
        M.chatLinks[#M.chatLinks + 1] = link
        return true
    end
    ChatFrame_OpenChat = function(text) M.openedChat[#M.openedChat + 1] = text end

    -- Like build 70009: first name and surname as two values. oneValueNames gives the
    -- older behaviour, the full name as one value.
    M.oneValueNames = false
    UnitName = function()
        local first, surname = M.player.name:match("^(%S+) (.+)$")
        if first and not M.oneValueNames then return first, surname end
        return M.player.name
    end
    UnitClass = function() return "Mage", M.player.class end
    UnitRace = function() return "Race", "Race", M.player.race end -- M.player.race: the race's ID
    UnitFactionGroup = function() return M.player.faction or "Alliance" end
    GetNormalizedRealmName = function() return M.player.realm end
    GetRealmName = function() return M.player.realm end
    UpdateAddOnMemoryUsage = function() end
    GetAddOnMemoryUsage = function() return 12.5 end

    local function slotData(bag, slot) return M.bags[bag] and M.bags[bag][slot] end
    -- M.gameTime: GetTime(), the game's own seconds (not the clock); M.cooldowns[itemID] =
    -- { start, duration } in those seconds.
    M.gameTime, M.cooldowns = 1000, {}
    -- The bank: tabs bought (tab 1 included) and the most there can be; nil = not answered.
    M.bankBought, M.bankMax = nil, nil
    C_Bank = {
        FetchNumPurchasedBankTabs = function(kind) return kind == 0 and M.bankBought or 0 end,
        FetchMaxNumBankTabs = function(kind) return kind == 0 and M.bankMax or 0 end,
    }
    GetTime = function() return M.gameTime end
    -- Spells: M.spellCooldowns[id] = { start, duration } in game seconds, M.spellNames[id],
    -- M.playerSpells[id] = true/false (nil: IsPlayerSpell answers false).
    M.spellCooldowns, M.spellNames, M.playerSpells, M.spellIcons = {}, {}, {}, {}
    C_Spell = {
        GetSpellName = function(id) return M.spellNames[id] end,
        GetSpellTexture = function(id) return M.spellIcons[id] end,
        GetSpellLink = function(id) return "|cff71d5ff|Hspell:" .. id .. "|h[" .. (M.spellNames[id] or id) .. "]|h|r" end,
        GetSpellCooldown = function(id)
            local cd = M.spellCooldowns[id]
            return { startTime = cd and cd[1] or 0, duration = cd and cd[2] or 0, isEnabled = true, modRate = 1 }
        end,
    }
    IsPlayerSpell = function(id) return M.playerSpells[id] == true end
    -- A spell's own cooldown in ms (M.baseCooldowns[id]), 0 when it has none or isn't known.
    M.baseCooldowns = {}
    GetSpellBaseCooldown = function(id) return M.baseCooldowns[id] or 0, 0 end
    -- The player's buffs: M.auras = { { spellId, name, expirationTime (game seconds), icon } }
    -- in order; M.aurasFail = true makes the call throw (secret auras).
    M.auras = {}
    C_UnitAuras = {
        GetAuraDataByIndex = function(unit, i, filter)
            if M.aurasFail then error("Auras cannot be accessed when secret") end
            if unit ~= "player" or filter ~= "HELPFUL" then return nil end
            local a = M.auras[i]
            return a and { spellId = a[1], name = a[2], expirationTime = a[3], icon = a[4] }
        end,
    }
    C_Container = {
        GetItemCooldown = function(id)
            local cd = M.cooldowns[id]
            if cd then return cd[1], cd[2], 1 end
            return 0, 0, 1
        end,
        GetContainerNumSlots = function(bag) return M.bags[bag] and M.bags[bag].size or 0 end,
        GetContainerItemID = function(bag, slot) local s = slotData(bag, slot) return s and s.id end,
        GetContainerItemLink = function(bag, slot)
            local s = slotData(bag, slot)
            if s then M.linkReads = M.linkReads + 1 end
            return s and (s.link or ("|cffffffff|Hitem:" .. s.id .. "::::::::36:1486::::::::|h[Item " .. s.id .. "]|h|r"))
        end,
        GetContainerItemInfo = function(bag, slot)
            local s = slotData(bag, slot)
            return s and { itemID = s.id, stackCount = s.count }
        end,
        -- Picking up a slot puts it on the cursor, unless it's locked (attached to a mail).
        PickupContainerItem = function(bag, slot)
            local s = slotData(bag, slot)
            if s and not s.locked then M.cursor = { bag = bag, slot = slot } end
        end,
        ContainerIDToInventoryID = function(bag)
            if bag >= 1 and bag <= 5 then return 30 + bag end
            error("invalid bag")
        end,
    }

    local locMethods = {}
    function locMethods:SetBagAndSlot(bag, slot) self.bag, self.slot = bag, slot end
    ItemLocation = { CreateEmpty = function() return setmetatable({}, { __index = locMethods }) end }

    C_Item = {
        GetStackCount = function(loc) return slotData(loc.bag, loc.slot).count end,
        GetItemCount = function(id)
            local n = M.fromMail and M.fromMail[id] or 0
            for _, bag in pairs(M.bags) do
                for _, s in pairs(bag) do
                    if type(s) == "table" and s.id == id then n = n + (s.count or 1) end
                end
            end
            return n
        end,
        GetItemInfoInstant = function(item)
            local id = type(item) == "number" and item or tonumber(item:match("item:(%d+)"))
            local it = M.items[id] or {}
            return id, nil, it.subName, it.loc, "icon:" .. id, M.itemClass[id], it.sub
        end,
        GetItemStats = function(link)
            local id = tonumber(link:match("item:(%d+)"))
            local stats = M.itemStats[link] or M.itemStats[id]
            if not stats then return {} end
            local copy = {}
            for k, v in pairs(stats) do copy[k] = v end
            return copy
        end,
        IsItemDataCachedByID = function(id) return not M.uncached[id] end,
        GetItemSpell = function(id) if M.itemSpell[id] then return "Use", M.itemSpell[id] end end,
        GetItemNameByID = function(id) return M.itemNames[id] end,
        IsLocked = function(loc) local s = slotData(loc.bag, loc.slot) return s and s.locked or false end,
        IsBound = function(loc) local s = slotData(loc.bag, loc.slot) return s and s.bound or false end,
        GetItemClassInfo = function(class) return ({ [4] = "Armor", [7] = "Trade Goods" })[class] end,
        GetItemSubClassInfo = function(class, sub)
            return ({ ["7:5"] = "Cloth", ["7:7"] = "Metal & Stone", ["7:9"] = "Herb", ["7:11"] = "Other", ["4:1"] = "Cloth",
                ["4:2"] = "Leather", ["4:3"] = "Mail", ["4:4"] = "Plate", ["4:6"] = "Shields", ["2:7"] = "One-Handed Swords",
                ["2:10"] = "Staves", ["2:15"] = "Daggers", ["2:19"] = "Wands",
                ["2:0"] = "One-Handed Axes", ["2:1"] = "Two-Handed Axes", ["2:4"] = "One-Handed Maces", ["2:5"] = "Two-Handed Maces",
                ["2:6"] = "Polearms", ["2:8"] = "Two-Handed Swords" })[class .. ":" .. sub]
        end,
        GetItemQualityByID = function(id) return M.itemQuality[id] end,
        GetDetailedItemLevelInfo = function(item)
            local id = type(item) == "number" and item or tonumber(item:match("item:(%d+)"))
            if M.uncached[id] then return nil end
            return M.itemLevels[id]
        end,
        GetItemMaxStackSizeByID = function(id) return (M.items[id] or {}).stack end,
        -- name, link, ..., required level (5th), ..., equip location (9th), ..., bind type (14th)
        GetItemInfo = function(item)
            local id = type(item) == "number" and item or tonumber(item:match("item:(%d+)"))
            M.itemInfoReads = (M.itemInfoReads or 0) + 1
            if M.uncached[id] then return nil end
            local it = M.items[id] or {}
            local link = M.itemLinks and M.itemLinks[id] or (type(item) == "string" and item or nil)
            if not link and M.items[id] and M.itemNames[id] then -- by ID: the game gives the link too
                link = "|cff1eff00|Hitem:" .. id .. "::::::::|h[" .. M.itemNames[id] .. "]|h|r"
            end
            -- ..., the item set's ID (16th; nil when the item is in no set)
            return M.itemNames[id], link, nil, nil, it.level, nil, nil, nil, it.loc, nil, nil, M.itemClass[id], it.sub, it.bind,
                nil, it.set
        end,
        RequestLoadItemDataByID = function(id)
            M.itemLoads = M.itemLoads or {}
            M.itemLoads[#M.itemLoads + 1] = id
        end,
        GetItemIconByID = function(id) return (M.itemIcons and M.itemIcons[id]) or (id == 5762 and 133652 or nil) end,
    }
    GetInventoryItemID = function(_, slot) return M.inventory[slot] end

    -- The game hands addons up to 100 mails; M.inboxTotal = how many there are in all
    -- (Clarissa's inbox, 2026-12-09: 100 of 161).
    GetInboxNumItems = function() return #M.inbox, math.max(#M.inbox, M.inboxTotal or 0) end
    -- A mail is its attachments by slot, plus optional money, days (left), returned,
    -- canReply (false for auction house / NPC mail), sender and cod (cash on delivery).
    GetInboxHeaderInfo = function(i)
        if M.blankInbox or M.blankMail == i then return end -- the count still there, the mails (or one) gone
        local mail, n = M.inbox[i], 0
        for k in pairs(mail) do if type(k) == "number" then n = n + 1 end end
        return nil, nil, mail.sender or "Sender", "Subject", mail.money or 0, mail.cod or 0, mail.days or 30, n,
            nil, mail.returned, nil, mail.canReply ~= false
    end
    M.inboxReads = 0 -- GetInboxItem calls
    GetInboxItem = function(i, a)
        M.inboxReads = M.inboxReads + 1
        local item = M.inbox[i] and M.inbox[i][a]
        if item then return "Item", item[1], nil, item[2] end
    end
    -- Taking an attachment: the server answers later (M.deliverMail()): the attachment goes,
    -- a mail left with nothing in it is deleted (the rest move up), and MAIL_INBOX_UPDATE
    -- fires; with M.bagsFull the game says so instead (UI_ERROR_MESSAGE).
    ERR_INV_FULL = "Inventory is full."
    -- M.fromMail[itemID] = how many taken attachments added to the bags (C_Item.GetItemCount).
    M.takes, M.pendingTakes, M.inboxTotal, M.bagsFull, M.fromMail = {}, {}, nil, nil, {}
    TakeInboxItem = function(i, a)
        M.takes[#M.takes + 1] = i .. ":" .. a
        M.pendingTakes[#M.pendingTakes + 1] = { i, a }
    end
    function M.deliverMail()
        local list = M.pendingTakes
        M.pendingTakes = {}
        for _, t in ipairs(list) do
            if M.bagsFull then
                M.fire("UI_ERROR_MESSAGE", 3, ERR_INV_FULL)
            else
                local mail = M.inbox[t[1]]
                if mail and mail[t[2]] then
                    local item = mail[t[2]]
                    M.fromMail[item[1]] = (M.fromMail[item[1]] or 0) + item[2]
                    mail[t[2]] = nil
                    local left = (mail.money or 0) > 0
                    for k in pairs(mail) do if type(k) == "number" then left = true end end
                    if not left then table.remove(M.inbox, t[1]) end
                end
                M.fire("MAIL_INBOX_UPDATE")
                InboxFrame:Update(); OpenMailFrame:Update()
            end
        end
    end
    -- The inbox (Blizzard_MailFrame, forever branch): 7 mails a page, MailItem<n>Button, the
    -- open mail's OpenMailAttachmentButton<n>; Update methods the game calls on MAIL_INBOX_UPDATE.
    MailFrame = CreateFrame("Frame", "MailFrame")
    MailFrame:Hide()
    InboxFrame = CreateFrame("Frame", "InboxFrame", MailFrame)
    InboxFrame.pageNum, InboxFrame.openMailID = 1, 0
    function InboxFrame:Update() end
    for i = 1, 7 do
        local b = CreateFrame("Button", "MailItem" .. i .. "Button", InboxFrame)
        b:SetSize(37, 37)
    end
    OpenMailFrame = CreateFrame("Frame", "OpenMailFrame", MailFrame)
    OpenMailFrame:Hide()
    function OpenMailFrame:Update() end
    for i = 1, 16 do
        local b = CreateFrame("Button", "OpenMailAttachmentButton" .. i, OpenMailFrame)
        b:SetSize(37, 37)
    end
    -- What the game's mail window does when the mailbox opens, closes or the inbox changes.
    function M.openMailbox()
        MailFrame:Show(); InboxFrame:Show()
        M.fire("MAIL_SHOW")
        M.fire("MAIL_INBOX_UPDATE")
        InboxFrame:Update()
    end
    function M.closeMailbox()
        OpenMailFrame:Hide(); MailFrame:Hide()
        M.fire("MAIL_CLOSED")
    end
    GetSendMailItem = function(i)
        local item = M.outbox[i]
        -- M.unloaded[id]: the game hasn't loaded it yet, so no name.
        if item then
            if M.unloaded and M.unloaded[item[1]] then return nil, item[1], nil, item[2] end
            return M.itemNames[item[1]] or "Item", item[1], nil, item[2]
        end
    end
    HasSendMailItem = function(i) return M.outbox[i] ~= nil end
    SendMail = function() end
    -- The send-mail screen: the To box keeps its text. Like the game, setting its text
    -- runs OnTextChanged (userInput false); M.type(text) is the player typing.
    SendMailFrame = CreateFrame("Frame", "SendMailFrame")
    SendMailNameEditBox = CreateFrame("EditBox", "SendMailNameEditBox")
    -- The subject box; C.O.D. as on live (C_Mail.IsCODEnabled() false, 2026-11-18): the
    -- game itself then never fills the subject. M.cod = true is a client where it does.
    SendMailSubjectEditBox = CreateFrame("EditBox", "SendMailSubjectEditBox")
    M.cod = false
    C_Mail = C_Mail or {}
    C_Mail.IsCODEnabled = function() return M.cod end
    function SendMailNameEditBox:SetText(text)
        self.text = text
        if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self, false) end
    end
    function M.type(text)
        SendMailNameEditBox.text = text
        if SendMailNameEditBox.scripts.OnTextChanged then SendMailNameEditBox.scripts.OnTextChanged(SendMailNameEditBox, true) end
    end
    -- The cursor (C_Container.PickupContainerItem) and dropping it on an attachment slot:
    -- the item goes in the outbox and its bag slot locks, as the game does.
    M.cursor, M.attachClicks = nil, nil
    CursorHasItem = function() return M.cursor ~= nil end
    ClearCursor = function() M.cursor = nil end
    -- What's on it: an item's kind, ID and link, as the game gives them.
    GetCursorInfo = function()
        local c = M.cursor
        if not c then return nil end
        if c.kind then return c.kind, c.id end
        local id = M.bags[c.bag][c.slot].id
        return "item", id, "|Hitem:" .. id .. "|h[Item " .. id .. "]|h"
    end
    ClickSendMailItemButton = function(i)
        local c = M.cursor
        if not c or M.outbox[i] then return end
        local s = M.bags[c.bag][c.slot]
        M.outbox[i] = { s.id, s.count }
        s.locked = true
        M.cursor = nil
        M.attachClicks = (M.attachClicks or 0) + 1
        M.fire("MAIL_SEND_INFO_UPDATE") -- assumed to come at once, inside the click
    end
    M.outboxMoney = 0
    GetSendMailMoney = function() return M.outboxMoney end
    -- This copy's version (.toc) and addon links in chat (EventRegistry "SetItemRef").
    M.addonVersion = nil -- none: no "what's new" line at login unless a test sets one
    C_AddOns = { GetAddOnMetadata = function(_, field) if field == "Version" then return M.addonVersion end end }
    M.linkCallbacks = {}
    EventRegistry = { RegisterCallback = function(_, event, fn, owner)
        if event == "SetItemRef" then M.linkCallbacks[#M.linkCallbacks + 1] = { fn, owner } end
    end }
    function M.clickLink(link)
        for _, cb in ipairs(M.linkCallbacks) do cb[1](cb[2], link, "", "LeftButton") end
    end
    M.timers = {}
    M.delays = {} -- [timer function] = seconds, for telling long waits from short ones
    C_Timer = { After = function(seconds, fn)
        -- The game's limit: 2^32 ms (a player's error, 2026-11-30).
        if seconds * 1000 >= 4294967296 then error("C_Timer.After duration is too large", 2) end
        M.timers[#M.timers + 1] = fn
        M.delays[fn] = seconds
    end }
    -- Chat message filters: M.chatFilter(event, text) says whether a line would be hidden.
    ERR_CHAT_PLAYER_NOT_FOUND_S = "No player named '%s' is currently playing."
    M.filters = {}
    ChatFrame_AddMessageEventFilter = function(event, fn)
        M.filters[event] = M.filters[event] or {}
        table.insert(M.filters[event], fn)
    end
    ChatFrame_RemoveMessageEventFilter = function(event, fn)
        for i, f in ipairs(M.filters[event] or {}) do
            if f == fn then return table.remove(M.filters[event], i) end
        end
    end
    function M.chatFilter(event, text)
        for _, fn in ipairs(M.filters[event] or {}) do
            if fn(nil, event, text) then return true end
        end
        return false
    end
    GetMoney = function() return M.money end
    -- The player's guild and its bank: M.guild = { name, money, tabs = { { name, viewable,
    -- slots = { [slot] = { itemID, count } } } } } or nil (not in a guild). A tab's slots read
    -- empty until the server has sent it: QueryGuildBankTab only records the question
    -- (M.guildQueries); M.answerGuildTab(t) sends it, as the server would, firing the event.
    M.guild, M.guildQueries, M.guildCurrent = nil, {}, 1
    M.guildSent = {} -- [tab] = true once sent
    GetGuildInfo = function(unit)
        if unit == "player" and M.guild then return M.guild.name, "Member", 3 end
    end
    IsInGuild = function() return M.guild ~= nil end
    GetNumGuildBankTabs = function() return M.guild and #M.guild.tabs or 0 end
    GetCurrentGuildBankTab = function() return M.guildCurrent end
    GetGuildBankTabInfo = function(t)
        local tab = M.guild and M.guild.tabs[t]
        if tab then return tab.name, "icon", tab.viewable ~= false, true, 0, 0 end
    end
    QueryGuildBankTab = function(t) M.guildQueries[#M.guildQueries + 1] = t end
    local function GuildSlot(t, slot)
        local tab = M.guild and M.guildSent[t] and M.guild.tabs[t]
        return tab and tab.slots[slot]
    end
    M.guildReads = 0 -- slots read, for checking nothing is read
    GetGuildBankItemLink = function(t, slot)
        M.guildReads = M.guildReads + 1
        local item = GuildSlot(t, slot)
        if item then return "|cffffffff|Hitem:" .. item[1] .. "::::::::|h[x]|h|r" end
    end
    GetGuildBankItemInfo = function(t, slot)
        local item = GuildSlot(t, slot)
        if item then return "icon:" .. item[1], item[2], false, false, 1 end
    end
    GetGuildBankMoney = function() return M.guild and M.guild.money or 0 end
    function M.answerGuildTab(t)
        M.guildSent[t] = true
        M.fire("GUILDBANKBAGSLOTS_CHANGED")
    end
    -- The trainer's reset box accepted (the gold goes later, by PLAYER_MONEY).
    M.wipes = 0
    ConfirmTalentWipe = function() M.wipes = M.wipes + 1 end
    -- The currency list as the game lists it: { id, name, amount, isHeader, depth, icon, max,
    -- description, isTypeUnused } (headings have no id); hiddenCurrencies are under a heading
    -- folded shut (not listed, but readable by ID).
    M.currencies, M.hiddenCurrencies = {}, {}
    local function currencyData(e)
        if not e then return nil end
        return { currencyID = not e[4] and e[1] or nil, name = e[2], quantity = e[3] or 0, isHeader = e[4] or false,
            currencyListDepth = e[5] or 0, iconFileID = e[6], maxQuantity = e[7] or 0, description = e[8],
            isTypeUnused = e[9] or false }
    end
    C_CurrencyInfo = {
        GetCoinTextureString = function(copper, height)
            M.coinHeight = height
            return copper .. "c"
        end,
        GetCurrencyListSize = function() return #M.currencies end,
        GetCurrencyListInfo = function(i) return currencyData(M.currencies[i]) end,
        GetCurrencyInfo = function(id)
            for _, list in ipairs({ M.currencies, M.hiddenCurrencies }) do
                for _, e in ipairs(list) do if not e[4] and e[1] == id then return currencyData(e) end end
            end
        end,
    }
    GameTooltipText = { GetFont = function() return "font", 13 end }

    -- The money buttons at the bottom of the bags, which can be hovered.
    local buttonMethods = {}
    function buttonMethods:HookScript(script, fn)
        local prev = self.scripts[script]
        self.scripts[script] = function(...)
            if prev then prev(...) end
            fn(...)
        end
    end
    function buttonMethods:GetParent() return self.parent end
    function buttonMethods:Enter() if self.scripts.OnEnter then self.scripts.OnEnter(self) end end
    function buttonMethods:Leave() if self.scripts.OnLeave then self.scripts.OnLeave(self) end end
    function M.button(name)
        _G[name] = setmetatable({ scripts = {}, parent = { name = name .. "Parent" } }, { __index = buttonMethods })
        return _G[name]
    end
    M.button("ContainerFrameCombinedBagsGoldButton")
    M.button("ContainerFrame1MoneyFrameCopperButton")
    BankPanelGoldButton = nil
    -- hooksecurefunc(name, hook) for a global, or (table, name, hook) for a method.
    hooksecurefunc = function(t, name, hook)
        if type(t) ~= "table" then t, name, hook = _G, t, name end
        local orig = t[name]
        t[name] = function(...)
            orig(...)
            hook(...)
        end
    end

    C_ClassColor = {
        GetClassColor = function(class)
            return { WrapTextInColorCode = function(_, s) return "[" .. class .. "]" .. s end }
        end,
    }

    TooltipDataProcessor = {
        AddTooltipPostCall = function(kind, fn) M.postCalls[#M.postCalls + 1] = { kind = kind, fn = fn } end,
    }
    GameTooltip = M.tooltip()
    ItemRefTooltip = M.tooltip()

    -- Blizzard's context menus: the last menu built is kept in M.menu, its items in
    -- order as { kind, text, fn / isSelected, setSelected, enabled }.
    M.menu = nil
    MenuUtil = { CreateContextMenu = function(owner, generator)
        local root = { owner = owner, items = {} }
        local function add(kind, text, a, b, list)
            local item = { kind = kind, text = text, fn = a, isSelected = a, setSelected = b, enabled = true, items = {} }
            function item:SetEnabled(v) self.enabled = v end
            function item:SetScrollMode(height) self.scroll = height end
            -- A submenu: entries added to an item go in its own list.
            function item:CreateRadio(t, sel, set) return add("radio", t, sel, set, self.items) end
            function item:CreateButton(t, fn) return add("button", t, fn, nil, self.items) end
            function item:CreateCheckbox(t, sel, set) return add("checkbox", t, sel, set, self.items) end
            function item:CreateTitle(t) return add("title", t, nil, nil, self.items) end
            list = list or root.items
            list[#list + 1] = item
            return item
        end
        function root:SetScrollMode(height) self.scroll = height end
        function root:CreateTitle(text) return add("title", text) end
        function root:CreateDivider() return add("divider") end
        function root:CreateButton(text, fn) return add("button", text, fn) end
        function root:CreateCheckbox(text, isSelected, setSelected) return add("checkbox", text, isSelected, setSelected) end
        function root:CreateRadio(text, isSelected, setSelected, data)
            local item = add("radio", text, isSelected, setSelected)
            item.data = data
            return item
        end
        generator(owner, root)
        M.menu = root
        return root
    end }

    -- Reputation: the visible list in order, as { id, name, standing, header?, child?, headerWithRep? }, and
    -- factions under collapsed headers (not in the list, but readable by ID).
    M.factions, M.hiddenFactions, M.factionReads, M.watched = {}, {}, 0, nil
    local function factionData(f)
        return f and { factionID = f[1], name = f[2], currentStanding = f[3], isHeader = f[4] or false,
            isChild = f[5] or false, isHeaderWithRep = f[6] or false, reaction = 4 }
    end
    -- The frame under the mouse (M.mouseFocus), as GetMouseFoci's first entry.
    M.mouseFocus = nil
    GetMouseFoci = function() return { M.mouseFocus } end
    -- Quests: M.questsDone / M.questsOn = { [quest ID] = true }; M.questTitles = { [ID] = name }
    -- (an ID without one isn't loaded: M.questAsks lists those asked for). M.noQuests: the
    -- game hasn't got the finished ones yet. Quest 1, no dungeon's, is finished to start with.
    M.questsDone, M.questsOn, M.questTitles, M.questAsks, M.noQuests = { [1] = true }, {}, {}, {}, nil
    C_QuestLog = {
        IsQuestFlaggedCompleted = function(id) return not M.noQuests and M.questsDone[id] or false end,
        IsOnQuest = function(id) return M.questsOn[id] or false end,
        GetAllCompletedQuestIDs = function()
            local out = {}
            if not M.noQuests then for id in pairs(M.questsDone) do out[#out + 1] = id end end
            return out
        end,
        GetTitleForQuestID = function(id) return M.questTitles[id] end,
        RequestLoadQuestByID = function(id) M.questAsks[#M.questAsks + 1] = id end,
    }
    -- The names of areas the game knows (M.areas = { [area ID] = name }).
    M.areas = {}
    C_Map = { GetAreaInfo = function(id) return M.areas[id] end }
    C_Reputation = {
        GetNumFactions = function() return #M.factions end,
        GetFactionDataByIndex = function(i) M.factionReads = M.factionReads + 1 return factionData(M.factions[i]) end,
        GetFactionDataByID = function(id)
            for _, f in ipairs(M.factions) do if f[1] == id then return factionData(f) end end
            for _, f in ipairs(M.hiddenFactions) do if f[1] == id then return factionData(f) end end
        end,
        -- The faction shown on the reputation bar (M.watched = { factionID, name }).
        GetWatchedFactionData = function() return M.watched end,
        ExpandAllFactionHeaders = function() M.expanded = true end,
        ExpandFactionHeader = function() M.expanded = true end,
    }

    -- Saved instances, as GetSavedInstanceInfo returns them: { name, reset (seconds left),
    -- locked, extended, difficultyName, numEncounters, encounterProgress }.
    M.saves, M.raidInfoRequests = {}, 0
    -- The instance you're in: { name, kind ("party", "raid", "pvp"), map = instance ID }, or
    -- nil outside; M.dead = a ghost or corpse.
    M.instance, M.dead = nil, nil
    IsInInstance = function()
        if not M.instance then return false, "none" end
        return true, M.instance.kind
    end
    GetInstanceInfo = function()
        local i = M.instance
        if not i then return "Durotar", "none", 0, "", 0, 0, false, 1 end
        return i.name, i.kind, 1, "Normal", 5, 0, false, i.map, 5
    end
    UnitIsDeadOrGhost = function()
        if M.dead == M.SECRET then return M.SECRET end
        return M.dead == true
    end
    strsplit = function(sep, s)
        local parts = {}
        for part in (s .. sep):gmatch("(.-)" .. sep:gsub("%p", "%%%0")) do parts[#parts + 1] = part end
        return unpack(parts)
    end
    RequestRaidInfo = function() M.raidInfoRequests = M.raidInfoRequests + 1 end
    GetNumSavedInstances = function() return #M.saves end
    GetSavedInstanceInfo = function(i)
        local s = M.saves[i]
        return s[1], 1000 + i, s[2], 9, s[3], s[4], 0, true, 40, s[5], s[6], s[7]
    end
    -- Addon messages: every one sent is recorded in M.sent ({ prefix, text, chatType, target });
    -- the game's answer is the next of M.sendResults, else Success.
    M.sent, M.sendResults, M.prefixes, M.chatLockdown = {}, {}, {}, nil
    C_ChatInfo = {
        RegisterAddonMessagePrefix = function(prefix) M.prefixes[prefix] = true return 0 end,
        SendAddonMessage = function(prefix, text, chatType, target)
            assert(#text <= 255, "addon message over 255 bytes")
            M.sent[#M.sent + 1] = { prefix, text, chatType, target }
            return table.remove(M.sendResults, 1) or 0
        end,
        InChatMessagingLockdown = function() return M.chatLockdown == true end,
        AreOutgoingAddonChatMessagesRestricted = function() return false end,
    }
    ACCEPT, DECLINE = "Accept", "Decline"

    -- Confirmation pop-ups: the last one shown.
    M.popup = nil
    StaticPopupDialogs = {}
    StaticPopup_Show = function(which, text1, text2, data) M.popup = { which = which, text = text1, data = data } end
    YES, NO = "Yes", "No"


    AltsForeverDB = nil
    AltsForeverFrame = nil
    -- EllesmereUI's skinning API, only if a test asked for it (wow.withEllesmere) before
    -- loading. The callback is kept in M.skinCallback; the facade records every call.
    EllesmereUI, M.skinCallback, M.skinned, M.looksChanged = nil, nil, {}, nil
    CUSTOM_CLASS_COLORS = nil
    if M.withEllesmere then
        M.withEllesmere = nil
        EllesmereUI = { RegisterSkin = function(name, fn) M.skinName, M.skinCallback = name, fn end }
        M.skinFacade = {}
        for _, fname in ipairs({ "Shell", "CloseButton", "Inset", "Font", "Button", "Panel", "SquareIcon", "EditBox" }) do
            M.skinFacade[fname] = function(obj, opts)
                M.skinned[#M.skinned + 1] = { fname, obj, opts }
            end
        end
        M.skinFacade.OnLooksChanged = function(fn) M.looksChanged = fn end
        -- Tabs (apiVersion 2): which one shows as picked is kept in M.tabPicked.
        M.tabPicked = {}
        M.skinFacade.Tab = function(tab) M.skinned[#M.skinned + 1] = { "Tab", tab } end
        M.skinFacade.SetTabSelection = function(tab, on) M.tabPicked[tab] = on end
    end
    -- ElvUI, only if a test asked for it (wow.withElvUI): its engine (M.elv, initialised
    -- as at login), its Skins module and the toolkit methods it adds to every widget. Each
    -- call is recorded in M.skinned like EllesmereUI's.
    ElvUI = nil
    if M.withElvUI then
        M.withElvUI = nil
        local S = {}
        for _, fname in ipairs({ "HandleFrame", "HandleNextPrevButton" }) do
            S[fname] = function(_, obj) M.skinned[#M.skinned + 1] = { fname, obj } end
        end
        local E = { Initialized = true }
        function E:GetModule(name) return name == "Skins" and S or nil end
        M.elv, M.elvSkins = E, S
        ElvUI = { E, {}, {}, {}, {} }
        for _, fname in ipairs({ "FontTemplate", "CreateBackdrop", "StyleButton", "SetTexCoords" }) do
            frameMethods[fname] = function(obj) M.skinned[#M.skinned + 1] = { fname, obj } end
        end
    end
    -- Globals the addon defines (named in the .toc); cleared so a previous load is freed.
    AltsForever_OnAddonCompartmentClick, AltsForever_OnAddonCompartmentEnter = nil, nil
    AltsForever_OnAddonCompartmentLeave = nil
    AltsForeverMinimapButton = nil
    AltsForeverRunning = nil
    -- Every other global the addon made (named windows etc.), so a previous load is freed.
    for k in pairs(_G) do
        if type(k) == "string" and k:find("^AltsForever") then _G[k] = nil end
    end
    -- XP bars (Blizzard's, ElvUI's, EllesmereUI's) exist only if a test makes them.
    MainStatusTrackingBarContainer, SecondaryStatusTrackingBarContainer = nil, nil
    ElvUI_ExperienceBarHolder, EllesmereEAB_XPBar = nil, nil
    ElvUI_ReputationBarHolder, EllesmereEAB_RepBar = nil, nil
    EUI_Bags, EUI_BagMoneyFrame, ElvUI_ContainerFrame = nil, nil, nil
    -- The inspect window is made by the game when first opened; tests that need it make it.
    InspectFrame, Constants, UnitGUID = nil, nil, nil
    local betaEnded = M.betaEnded
    M.betaEnded = nil -- for this load only
    -- The game's strings in another client's form, e.g. { ITEM_MIN_SKILL = "Requires %1$s (%2$d)" }:
    -- set before the files load, as they read them once; for this load only.
    for k, v in pairs(M.strings or {}) do _G[k] = v end
    M.strings = nil
    local ns = {}
    for _, file in ipairs(files) do
        assert(loadfile(file))("AltsForever", ns)
    end
    -- The tests' characters carry times from September 2026, before 1.0.0 came out ahead of
    -- the live game, on a live realm: to the addon a realm-less one would be from the beta.
    -- They stand for live characters, so the beta ended at 0 unless a test of the move from
    -- the beta (tests/cases/32_launch.lua) sets M.betaEnded before loading.
    if ns.BETA_ENDED and not betaEnded then ns.BETA_ENDED = 0 end
    return ns
end

function M.tooltip()
    return {
        lines = {},
        link = nil,
        AddDoubleLine = function(self, l, r) self.lines[#self.lines + 1] = { l, r } end,
        AddLine = function(self, text) self.lines[#self.lines + 1] = { text } end,
        IsForbidden = function() return false end,
        SetOwner = function(self, owner) self.owner, self.lines, self.shown = owner, {}, false end,
        GetOwner = function(self) return self.owner end,
        IsOwned = function(self, f) return self.shown and self.owner == f end,
        SetHyperlink = function(self, link) self.hyperlink = link end,
        SetItemByID = function(self, id) self.itemID = id end,
        SetSpellByID = function(self, id) self.spellID = id end,
        IsShown = function(self) return self.shown end,
        Show = function(self) self.shown = true end,
        Hide = function(self) self.shown, self.owner = false, nil end,
        ClearAllPoints = function(self) self.point = nil end,
        SetPoint = function(self, point, rel, relPoint) self.point = { point, rel, relPoint } end,
        AddLine = function(self, text) self.lines[#self.lines + 1] = { text } end,
        GetItem = function(self) return nil, self.link end,
    }
end

function M.fire(event, ...)
    for _, f in ipairs(M.frames) do
        if f.events[event] and f.onEvent then f.onEvent(f, event, ...) end
    end
end

-- Shows an item tooltip the way TooltipDataProcessor would. `text` is the item's
-- own tooltip lines (strings), which recipe parsing reads.
function M.hover(tt, itemID, text, link)
    tt.lines = {}
    local data = { id = itemID, hyperlink = link }
    if text then
        data.lines = {}
        for i, t in ipairs(text) do data.lines[i] = { leftText = t } end
    end
    for _, pc in ipairs(M.postCalls) do
        if pc.kind == Enum.TooltipDataType.Item then pc.fn(tt, data) end
    end
    return tt.lines
end

-- Shows a profession trainer's recipe the way the game does: a spell tooltip built by
-- C_TooltipInfo.GetTrainerService(index), whose crafted item GetTrainerServiceItemLink
-- gives (M.trainerLinks[index]).
function M.hoverTrainer(tt, index, spellID, text)
    tt.lines = {}
    local data = { type = 1, id = spellID, lines = {} }
    for i, t in ipairs(text or {}) do data.lines[i] = { leftText = t } end
    tt.processingInfo = { getterName = "GetTrainerService", getterArgs = { index } }
    for _, pc in ipairs(M.postCalls) do
        if pc.kind == Enum.TooltipDataType.Spell then pc.fn(tt, data) end
    end
    tt.processingInfo = nil
    return tt.lines
end

-- Registers a recipe item and returns its tooltip text. craftedReq adds the
-- crafted item's own "Requires" line, which comes first in real tooltips.
function M.recipeItem(itemID, name, prof, req, craftedReq)
    M.itemClass[itemID] = 9
    M.itemNames[itemID] = name
    local text = { name }
    if craftedReq then text[#text + 1] = "Requires " .. prof .. " (" .. craftedReq .. ")" end
    text[#text + 1] = "Use: Teaches you how to make it."
    text[#text + 1] = "Requires " .. prof .. " (" .. req .. ")"
    return text
end

-- Registers an equippable item and returns its link. opts: class (2 weapon, 4 armour),
-- sub (subclass), loc (equip location), level (required), bind (1 pickup, 2 equip), stats,
-- tip (its tooltip lines, for an item of a set) and set (the set's ID).
function M.item(id, name, opts)
    M.itemNames[id] = name
    M.itemClass[id] = opts.class or 4
    M.items[id] = { loc = opts.loc, sub = opts.sub or 0, level = opts.level or 1, bind = opts.bind or 2, set = opts.set }
    M.itemStats[id] = opts.stats
    M.itemTips[id] = opts.tip
    return "|cff1eff00|Hitem:" .. id .. "::::::::|h[" .. name .. "]|h|r"
end

function M.login(saved)
    AltsForeverDB = saved
    M.fire("ADDON_LOADED", "AltsForever")
    M.fire("PLAYER_LOGIN")
end

function M.setBag(bag, size, contents)
    local b = { size = size }
    for slot, item in pairs(contents or {}) do b[slot] = { id = item[1], count = item[2], link = item[3] } end
    M.bags[bag] = b
end

-- Time played arriving from the server: every frame listening for it gets the event,
-- chat windows first (they exist before any addon).
function M.timePlayed(total, thisLevel)
    M.fire("TIME_PLAYED_MSG", total, thisLevel or 0)
end

-- The item with this text in the last menu built.
-- menuItem("A") finds a top-level entry; menuItem("Sub", "A") one inside the submenu "Sub".
-- A menu entry by its text, and an entry inside it by each further text.
function M.menuItem(...)
    local items, found = M.menu and M.menu.items or {}, nil
    for i = 1, select("#", ...) do
        local text = select(i, ...)
        found = nil
        for _, item in ipairs(items) do
            if item.text == text then found = item break end
        end
        if not found then return nil end
        items = found.items or {}
    end
    return found
end

return M
