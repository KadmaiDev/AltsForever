-- Alts Forever skin: our windows take the look of the player's UI addon, if they run one.
--  * EllesmereUI (and its third-party skinning on for us): through its public skinning API
--    (EllesmereUI/SKINNING_API.md): backdrop, border, close button and the player's font,
--    kept in sync by EllesmereUI if they change their theme.
--  * ElvUI: through its Skins module, the same helpers ElvUI uses on Blizzard's windows
--    (HandleFrame, HandleNextPrevButton...) and its font. Fonts registered with it follow
--    the player's font changes.
-- If both are installed, EllesmereUI's look wins. Without either nothing here runs and the
-- classic look stays. Each window is skinned once, when it's first created.
local ADDON, ns = ...
if ns.disabled then return end -- another copy of Alts Forever is running (Core.lua)

local ipairs, select, pcall, type = ipairs, select, pcall, type

local skin -- EllesmereUI's skinning facade, once it hands it to us

-- ElvUI's engine and Skins module, once ElvUI has initialised (it does at login, before
-- any of our windows can be opened).
local elvE, elvS
local function Elv()
    if skin then return nil end
    if elvS then return elvE, elvS end
    local engine = _G.ElvUI
    local E = type(engine) == "table" and engine[1]
    if type(E) ~= "table" or not E.Initialized or type(E.GetModule) ~= "function" then return nil end
    local ok, S = pcall(E.GetModule, E, "Skins", true)
    if not (ok and type(S) == "table" and S.HandleFrame) then return nil end
    elvE, elvS = E, S
    return E, S
end

-- ElvUI's font and outline at the text's own size (our layout is sized for it).
local function ElvFont(fs)
    if not fs.FontTemplate then return end
    local size = fs.GetFont and select(2, fs:GetFont())
    fs:FontTemplate(nil, type(size) == "number" and size or nil)
end

-- Text in the player's chosen font. Every call is a no-op without a UI addon.
function ns.SkinText(fs)
    if not fs then return end
    if skin then
        skin.Font(fs)
    elseif Elv() then
        pcall(ElvFont, fs)
    end
end

local function SkinRegions(frame, font)
    for i = 1, select("#", frame:GetRegions()) do
        local region = select(i, frame:GetRegions())
        if region and region.GetObjectType and region:GetObjectType() == "FontString" then font(region) end
    end
end

-- ElvUI's look for an icon button: the icon's edge cropped, a thin bordered backdrop and
-- its flat hover.
local function ElvIconButton(b, icon)
    if icon and icon.SetTexCoords then icon:SetTexCoords() end
    if b.CreateBackdrop then b:CreateBackdrop() end
    if b.StyleButton then b:StyleButton(nil, true, true) end
end

-- The overview's title-bar icon buttons (Overview.lua), by field name: ipairs over a table
-- of the buttons themselves would stop at the first one missing. Only the overview's: the
-- bags window has a searchButton of its own, left as it was.
local ICON_BUTTONS = { "cog", "repButton", "lockoutsButton", "dungeonsButton", "profsButton", "bagsButton",
    "searchButton", "exportButton", "syncButton" }

local function ElvWindow(f)
    local _, S = Elv()
    -- Strips the template's art, hides the inset's border, skins the close button and
    -- gives the window ElvUI's transparent backdrop.
    S:HandleFrame(f)
    if f == AltsForeverFrame then
        for _, name in ipairs(ICON_BUTTONS) do
            local b = f[name]
            if b and b.GetNormalTexture then ElvIconButton(b, b:GetNormalTexture()) end
        end
    end
    SkinRegions(f, ElvFont)
end

local TITLE_Y = -14

-- A whole window: themed backdrop and border, its close button and inset, and the text
-- it already has. Rows and cells made later call ns.SkinText themselves. `opts` goes to
-- EllesmereUI's Shell (e.g. noBorder).
function ns.SkinWindow(f, opts)
    if not f then return end
    if skin then
        skin.Shell(f, opts)
        if f.CloseButton then skin.CloseButton(f.CloseButton) end
        if f.Inset then skin.Inset(f.Inset) end
        -- The title's letters in the middle of the shell's 25-unit title strip: the font
        -- string's box allows for descenders, so centring the box left them ~3 px high
        -- (measured on the owner's screenshot, 2026-10-16).
        if f.TitleText then
            f.TitleText:ClearAllPoints()
            f.TitleText:SetPoint("CENTER", f, "TOP", 0, TITLE_Y)
        end
        -- Icon buttons (the overview's title bar): EllesmereUI's flat square icons with its
        -- thin border.
        if f == AltsForeverFrame then
            for _, name in ipairs(ICON_BUTTONS) do
                local b = f[name]
                if b and b.GetNormalTexture then skin.SquareIcon(b:GetNormalTexture(), b) end
            end
        end
        SkinRegions(f, skin.Font)
    elseif Elv() then
        -- Guarded: a change in ElvUI must never stop our window from opening.
        pcall(ElvWindow, f)
    end
end

-- A button (e.g. on the Options page): EllesmereUI's flat button, or ElvUI's.
function ns.SkinButton(b)
    if not b then return end
    if skin then
        if skin.Button then pcall(skin.Button, b) end
    elseif Elv() then
        pcall(elvS.HandleButton, elvS, b)
    end
end

-- A text box: EllesmereUI's, or ElvUI's. With EllesmereUI the text gets room before the
-- border (`padInput`, its API's own option: the owner found "linen" pressed against the
-- edge, 2026-10-16); it needs the box anchored first.
function ns.SkinEditBox(e)
    if not e then return end
    if skin then
        if skin.EditBox then pcall(skin.EditBox, e, { padInput = true }) end
    elseif Elv() then
        pcall(elvS.HandleEditBox, elvS, e)
    end
end

-- A tick box: EllesmereUI's, or ElvUI's.
function ns.SkinCheck(c)
    if not c then return end
    if skin then
        if skin.Checkbox then pcall(skin.Checkbox, c) end
    elseif Elv() then
        pcall(elvS.HandleCheckBox, elvS, c)
    end
end

-- A radio button (the Options page's tooltip grid). ElvUI has its own look for them;
-- EllesmereUI's API has none, so they keep the game's.
function ns.SkinRadio(b)
    if b and not skin and Elv() and elvS.HandleRadioButton then pcall(elvS.HandleRadioButton, elvS, b) end
end

-- An item slot (the gear panel's, the craft panel's, the bags window's). With EllesmereUI,
-- the look of its bags and character sheet (owner, 2026-10-16: our windows looked different
-- beside them): the icon squared by its API, a 1 px edge we colour by quality, an outlined
-- count, and an empty slot as theirs: its art squared and faded. The bags' empty art is
-- Blizzard's empty bag slot tinted to their darker copy (that file isn't part of the API;
-- a flat square looked worse); a gear slot's own art shows as their character sheet's does.
-- Fill them with ns.SlotQuality / ns.SlotEmpty. ElvUI: its icon button, as elsewhere.
local WHITE = "Interface\\Buttons\\WHITE8X8"
local EMPTY_ART = "Interface\\PaperDoll\\UI-Backpack-EmptySlot"
local COUNT_SIZE = 11 -- EllesmereUI's bags' default count size
local GREY_EDGE = 0.25 -- an item whose quality isn't known yet

local function EuiSlot(b)
    if skin.SquareIcon then skin.SquareIcon(b.icon) end
    if b.border then
        b.border:SetTexture(nil)
        b.border:Hide()
    end
    b.emptyTex = b:CreateTexture(nil, "BACKGROUND", nil, 1)
    b.emptyTex:SetAllPoints()
    b.emptyTex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.emptyTex:Hide()
    -- Its edges are one screen pixel; it takes that from its pixel helper (not part of the
    -- API: read only, else 1).
    local pp = EllesmereUI and EllesmereUI.PP
    local px = type(pp) == "table" and type(pp.mult) == "number" and pp.mult > 0 and pp.mult or 1
    local edges = {}
    for i = 1, 4 do
        local t = b:CreateTexture(nil, "OVERLAY", nil, 2)
        t:SetTexture(WHITE)
        edges[i] = t
    end
    edges[1]:SetPoint("TOPLEFT"); edges[1]:SetPoint("TOPRIGHT"); edges[1]:SetHeight(px)
    edges[2]:SetPoint("BOTTOMLEFT"); edges[2]:SetPoint("BOTTOMRIGHT"); edges[2]:SetHeight(px)
    edges[3]:SetPoint("TOPLEFT"); edges[3]:SetPoint("BOTTOMLEFT"); edges[3]:SetWidth(px)
    edges[4]:SetPoint("TOPRIGHT"); edges[4]:SetPoint("BOTTOMRIGHT"); edges[4]:SetWidth(px)
    b.edges = edges
    if b.count then
        skin.Font(b.count)
        local path = b.count:GetFont()
        if type(path) == "string" then b.count:SetFont(path, COUNT_SIZE, "OUTLINE") end
    end
end

-- An icon button that isn't an item slot (the shortcut on ElvUI's bags): ElvUI's look only.
function ns.SkinSlot(b)
    if not skin and Elv() then pcall(ElvIconButton, b, b.icon) end
end

function ns.SkinItemSlot(b)
    if skin then
        pcall(EuiSlot, b)
    elseif Elv() then
        pcall(ElvIconButton, b, b.icon)
    end
end

local function Edge(b, r, g, bl, a)
    local edges = b.edges
    for i = 1, 4 do edges[i]:SetVertexColor(r, g, bl, a) end
end

-- An item in a slot with EllesmereUI's look: the edge in its quality colour (every quality,
-- as its bags; grey until known). The caller sets the icon. False without that look.
function ns.SlotQuality(b, quality, dim)
    if not b.edges then return false end
    b.emptyTex:Hide()
    local qc = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    Edge(b, qc and qc.r or GREY_EDGE, qc and qc.g or GREY_EDGE, qc and qc.b or GREY_EDGE, dim or 1)
    return true
end

-- An empty slot with EllesmereUI's look: `art` (a gear slot's) faded as on its character
-- sheet, or the bag slot's darkened as in its bags (its copy is brightness 12 of 255 on
-- average, 48 at most, at 35%; Blizzard's is several times brighter, so tinted 0.27), with a
-- dark edge. False without that look.
function ns.SlotEmpty(b, art, dim)
    if not b.edges then return false end
    dim = dim or 1
    local t = b.emptyTex
    b.icon:SetTexture(nil)
    t:SetTexture(art or EMPTY_ART)
    if art then
        t:SetVertexColor(1, 1, 1)
        t:SetAlpha(0.6 * dim)
    else
        t:SetVertexColor(0.27, 0.27, 0.27)
        t:SetAlpha(0.35 * dim)
    end
    t:Show()
    Edge(b, 0, 0, 0, 0.3 * dim)
    return true
end

-- The bags window, with EllesmereUI's bags in use, framed as theirs (owner, 2026-10-16: the
-- two windows looked different side by side). EllesmereUI's window shell draws its panel
-- texture with 62% black over it (sublevels -8, -7), a half-black title strip (-5) and a
-- shadowed frame (a stretched map-border atlas); their bags draw the same texture with only
-- 25% black and a 1 px dark grey line. So: the shell without its frame (noBorder, part of
-- the API), the texture at their brightness between the shell's backdrop and its title strip
-- (one texture, tinted 0.65, 35% black: the owner's pick after trying 0.75, 0.65 and 0.7,
-- 2026-10-16), and the line. The file isn't part of the API: if
-- it ever goes, the texture draws nothing and the shell's own backdrop shows through.
local BAGS_BG = "Interface\\AddOns\\EllesmereUI\\media\\modern_blizz.png"
local LINE = 0.1 -- their bags' border colour
local BAGS_TINT = 0.65

local function EuiBags() return skin and _G.EUI_MainBagFrame and true or false end

function ns.BagsShellOpts()
    return EuiBags() and { noBorder = true } or nil
end

function ns.SkinBagsWindow(f)
    if not EuiBags() or f.euiBg then return end
    local bg = f:CreateTexture(nil, "BACKGROUND", nil, -6)
    bg:SetAllPoints()
    bg:SetTexture(BAGS_BG)
    bg:SetVertexColor(BAGS_TINT, BAGS_TINT, BAGS_TINT)
    local pp = EllesmereUI and EllesmereUI.PP
    local px = type(pp) == "table" and type(pp.mult) == "number" and pp.mult > 0 and pp.mult or 1
    local edges = {}
    for i = 1, 4 do
        local t = f:CreateTexture(nil, "OVERLAY", nil, 7)
        t:SetColorTexture(LINE, LINE, LINE, 1)
        edges[i] = t
    end
    edges[1]:SetPoint("TOPLEFT"); edges[1]:SetPoint("TOPRIGHT"); edges[1]:SetHeight(px)
    edges[2]:SetPoint("BOTTOMLEFT"); edges[2]:SetPoint("BOTTOMRIGHT"); edges[2]:SetHeight(px)
    edges[3]:SetPoint("TOPLEFT"); edges[3]:SetPoint("BOTTOMLEFT"); edges[3]:SetWidth(px)
    edges[4]:SetPoint("TOPRIGHT"); edges[4]:SetPoint("BOTTOMRIGHT"); edges[4]:SetWidth(px)
    f.euiBg, f.euiLine = bg, edges
end

-- True with EllesmereUI's look on. Windows drawn with the game's own art (the profession
-- window) fade it then for flat panels, as EllesmereUI does to the game's windows.
function ns.SkinFlat() return skin ~= nil end

-- EllesmereUI's window background when its Background Style is Custom Color (third-party
-- windows follow it: its skinning API's GetStyle says "modern"): that colour's r, g, b, a
-- (EllesmereUIDB.blizzWindowModernDefault, unofficial, read only; its own fallback when
-- unset). Nil on its own background, or without EllesmereUI's look.
function ns.SkinCustomBackground()
    if not (skin and skin.GetStyle) then return nil end
    local ok, style = pcall(skin.GetStyle)
    if not ok or style ~= "modern" then return nil end
    local c = type(EllesmereUIDB) == "table" and EllesmereUIDB.blizzWindowModernDefault
    if type(c) ~= "table" or type(c.r) ~= "number" then return 0.067, 0.067, 0.067, 0.97 end
    local function Part(v) return type(v) == "number" and v or c.r end
    return c.r, Part(c.g), Part(c.b), type(c.a) == "number" and c.a or 1
end

-- True when neither EllesmereUI nor ElvUI draws our windows: the game's own look, where
-- windows take the game's art (the copper backgrounds, owner 2026-12-02).
function ns.SkinGameLook() return skin == nil and Elv() == nil end

-- A side tab of the character window in EllesmereUI's look: its house tab through its API
-- (a flat plate, the accent underline on the tab picked; the icon kept). Our tabs aren't
-- the game's tab system, so which one is picked is told to it as SetChecked changes.
-- False if this EllesmereUI hasn't got tabs in its API (apiVersion 2).
function ns.SkinTab(tab)
    if not (skin and skin.Tab and skin.SetTabSelection) then return false end
    if not pcall(skin.Tab, tab) then return false end
    local checked = tab.SetChecked
    tab.SetChecked = function(self, on)
        if checked then checked(self, on) end
        pcall(skin.SetTabSelection, self, on and true or false)
    end
    return true
end

-- The colour EllesmereUI draws its tabs' accent line in: the player's own colour when they
-- picked one for the game's windows (EllesmereUIDB.blizzWinAccentBar, not part of its API:
-- read only), else its accent colour (its API). Nil when they turned the line off.
local function AccentBar0()
    if skin and skin.GetAccentColor then
        local ok, r, g, b = pcall(skin.GetAccentColor)
        if ok and type(r) == "number" then return r, g, b end
    end
    return 0.047, 0.824, 0.616
end

local function AccentBar()
    local db = EllesmereUIDB
    local c = type(db) == "table" and db.blizzWinAccentBar
    if type(c) == "table" then
        if c.enabled == false then return nil end
        if c.useCustom then
            local col = type(c.color) == "table" and c.color
            if col then return col.r or 1, col.g or 1, col.b or 1 end
            return 1, 1, 1
        end
    end
    return AccentBar0()
end

-- The colour EllesmereUI fills the game's skill bars with (its WSkin.BarFillColor, read
-- 2026-12-02): the player's bar fill colour for the game's windows when they picked one
-- (EllesmereUIDB.blizzWinBarFill, not part of its API: read only), else its accent (its
-- API; the theme's, a soft bronze on Forever by default) at 80%; at 95% opacity unless
-- they set another. Reputation bars keep their standing's colour there, as ours do.
function ns.SkinBarFill()
    if not skin then return nil end
    local db = EllesmereUIDB
    local c = type(db) == "table" and type(db.blizzWinBarFill) == "table" and db.blizzWinBarFill or nil
    local a = c and type(c.alpha) == "number" and c.alpha or 0.95
    if c and c.useCustom then
        local col = type(c.color) == "table" and c.color
        if col then return col.r or 1, col.g or 1, col.b or 1, a end
        return 1, 1, 1, a
    end
    local r, g, b = AccentBar0()
    return r * 0.8, g * 0.8, b * 0.8, a
end

local function Pixel()
    local pp = EllesmereUI and EllesmereUI.PP
    return type(pp) == "table" and type(pp.mult) == "number" and pp.mult > 0 and pp.mult or 1
end
ns.SkinPixel = Pixel

-- The player's choice of tabs for EllesmereUI's character sheet: its "Use Side Tabs"
-- (Character Sheet Layout; EllesmereUIDB.charSheetForeverTabs, not part of its API: read
-- only; off by default = tabs along the bottom). It takes a reload there, as here.
function ns.SkinSideTabsChosen()
    local db = EllesmereUIDB
    return type(db) == "table" and db.charSheetForeverTabs == true
end

-- EllesmereUI's eye icons (shown, hidden) for its sheet's Show/Hide Item Text button; nil
-- without them.
function ns.SkinEyeIcons()
    local e = EllesmereUI
    if type(e) ~= "table" then return nil end
    local on, off = e.EYE_VISIBLE_ICON, e.EYE_INVISIBLE_ICON
    if type(on) == "string" and type(off) == "string" then return on, off end
end

-- A side tab (the character window's professions) in EllesmereUI's look: the game's tab art
-- out, a flat plate as its tabs', a faint wash on hover, and the tab picked marked by its
-- accent line down the outer edge, as its bottom tabs have it on theirs (owner, 2026-12-02:
-- a line under a side tab read wrongly, then on the inner edge). Ours, as its API's tab
-- look only underlines.
local sideBars = {}
local function PaintSideBar(bar)
    local r, g, b = AccentBar()
    if r then bar:SetColorTexture(r, g, b, 1) end
    bar.off = r == nil
end

function ns.SkinSideTab(tab)
    if not skin then return false end
    local keep = { [tab.icon or false] = true, [tab.Icon or false] = true, [tab.IconMask or false] = true }
    for i = 1, select("#", tab:GetRegions()) do
        local r = select(i, tab:GetRegions())
        if r and not keep[r] and r.GetObjectType and r:GetObjectType() == "Texture" then
            r:SetTexture(nil)
            r:SetAlpha(0)
        end
    end
    local plate = tab:CreateTexture(nil, "BACKGROUND", nil, -7)
    plate:SetAllPoints()
    plate:SetColorTexture(0.068, 0.056, 0.052, 1)
    local hover = tab:CreateTexture(nil, "ARTWORK", nil, 7)
    hover:SetAllPoints()
    hover:SetColorTexture(1, 1, 1, 0.06)
    hover:Hide()
    tab:HookScript("OnEnter", function() hover:Show() end)
    tab:HookScript("OnLeave", function() hover:Hide() end)
    local bar = tab:CreateTexture(nil, "OVERLAY", nil, 6)
    bar:SetPoint("TOPRIGHT")
    bar:SetPoint("BOTTOMRIGHT")
    bar:SetWidth(Pixel())
    bar:Hide()
    PaintSideBar(bar)
    sideBars[#sideBars + 1] = bar
    tab.accentBar = bar
    local checked = tab.SetChecked
    tab.SetChecked = function(self, on)
        if checked then checked(self, on) end
        bar.on = on and true or false
        bar:SetShown(bar.on and not bar.off)
    end
    return true
end

-- A dropdown button (the game's filter button): EllesmereUI's flat one with its arrow.
function ns.SkinDropdown(dd)
    if skin and skin.Dropdown then pcall(skin.Dropdown, dd) end
end

-- EllesmereUI's flat panel with its thin border, on a part of a window (`opts` as its API's).
function ns.SkinPanel(f, opts)
    if skin and skin.Panel then pcall(skin.Panel, f, opts) end
end

-- A section heading in the bags window: EllesmereUI's are light grey, not gold.
function ns.SkinHeading(fs)
    if skin then skin.Font(fs, 0.9, 0.9, 0.9) else ns.SkinText(fs) end
end

-- The mail window's "send to alt" arrow (ElvUI only: it restyles the mail window itself).
-- ElvUI gives the To box a bordered backdrop, so the arrow gets a small gap from it.
function ns.SkinArrow(b, anchor)
    if skin or not Elv() then return end
    pcall(function()
        elvS:HandleNextPrevButton(b, "down")
        b.elvArrow = true -- placed 3 px clear of the To box's border (Mail.lua)
    end)
end

-- Names are coloured once and cached; when the player's class colours change live, drop
-- the cache so names pick up the new colours.
local function Recolour()
    for _, bar in ipairs(sideBars) do
        PaintSideBar(bar)
        bar:SetShown(bar.on == true and not bar.off)
    end
    ns.InvalidateCache()
    if ns.RefreshOverview then ns.RefreshOverview() end
    if ns.CharacterWindowChanged then ns.CharacterWindowChanged() end -- skill bars
end

-- CUSTOM_CLASS_COLORS (ElvUI's custom class colours, !ClassColors) tells listeners when
-- its colours change. ElvUI creates the table during its own login setup, before ours.
ns.On("PLAYER_LOGIN", function()
    local colors = CUSTOM_CLASS_COLORS
    if type(colors) == "table" and type(colors.RegisterCallback) == "function" then
        pcall(colors.RegisterCallback, colors, Recolour)
    end
end)

if EllesmereUI and EllesmereUI.RegisterSkin then
    EllesmereUI.RegisterSkin(ADDON, function(S)
        skin = S
        if S.OnLooksChanged then S.OnLooksChanged(Recolour) end
        -- Runs at login, before our windows exist; skin any that are already open.
        for _, name in ipairs({ "AltsForeverFrame", "AltsForeverRepFrame" }) do
            if _G[name] then ns.SkinWindow(_G[name]) end
        end
    end)
end
