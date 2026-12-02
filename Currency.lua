-- Alts Forever currencies: records each character's currencies for the character window.
local _, ns = ...
if ns.disabled then return end -- another copy of Alts Forever is running (Core.lua)

local issecretvalue = issecretvalue or function() return false end
local wipe = wipe

-- Each character's currencies, for the character window's Currency page (the game's own
-- Currency tab, Blizzard_TokenUI Camelot; owner 2026-12-02, who approved the new stored
-- data): c.currencies = { [currencyID] = amount }. Names, icons and caps come from the game
-- when shown (C_CurrencyInfo.GetCurrencyInfo), so nothing else is kept per character.
--
-- The list is read as the game lists it (GetCurrencyListInfo, as its own tab does), never
-- expanding the player's headings: currencies already known are read again by ID, so one
-- under a heading folded shut stays current. Headings, as Reputation.lua's: the game says
-- which heading a currency is under only by the list's order, so each is filed under the
-- nearest top heading above it: db.currencyGroups = { [currencyID] = heading name },
-- db.currencyHeadings = { [heading name] = its place this scan }; account-wide. The Unused
-- heading files nothing (they keep their real heading).

local C = C_CurrencyInfo
local SCAN_DELAY = 1
local seen = {}

local function Number(v)
    return not issecretvalue(v) and type(v) == "number"
end

local function Record(c, id, amount)
    if not (Number(id) and Number(amount)) then return end
    c.currencies[id] = amount
    seen[id] = true
end

function ns.ScanCurrencies(c)
    if not (C and C.GetCurrencyListSize and C.GetCurrencyListInfo) then return end
    local n = C.GetCurrencyListSize()
    if not Number(n) then return end
    c.currencies = c.currencies or {}
    wipe(seen)
    local db = ns.db
    local groups, headings = db.currencyGroups or {}, db.currencyHeadings or {}
    db.currencyGroups, db.currencyHeadings = groups, headings
    local unused = type(_G.UNUSED) == "string" and _G.UNUSED or nil
    local top, place = nil, 0 -- the top heading being read; false = file nothing until the next
    for i = 1, n do
        local d = C.GetCurrencyListInfo(i)
        if d then
            local name, depth, moved = d.name, d.currencyListDepth, d.isTypeUnused
            if issecretvalue(name) or issecretvalue(depth) or issecretvalue(d.isHeader) or issecretvalue(moved) then
                -- nothing we can read
            elseif d.isHeader then
                -- A sub-heading's currencies go under its top heading, as the game lists them.
                if not Number(depth) or depth == 0 then
                    if type(name) ~= "string" or name == "" or name == unused or moved == true then
                        top = false
                    else
                        place = place + 1
                        headings[name] = place
                        top = name
                    end
                end
            else
                Record(c, d.currencyID, d.quantity)
                -- One the player moved to Unused: the game flags it in every language, where
                -- the heading's name may not be the UNUSED word.
                if top and moved ~= true and seen[d.currencyID] then groups[d.currencyID] = top end
            end
        end
    end
    if C.GetCurrencyInfo then
        for id in pairs(c.currencies) do
            if not seen[id] then
                local d = C.GetCurrencyInfo(id)
                if d then Record(c, id, d.quantity) end
            end
        end
    end
    if next(groups) == nil then db.currencyGroups = nil end
    if next(headings) == nil then db.currencyHeadings = nil end
end

function ns.StartCurrency()
    local char = ns.char
    local pending = false
    local function Scan()
        pending = false
        ns.ScanCurrencies(char)
        -- Only this character's Currency page shows what changed: any other page stays as it is.
        if not ns.CharacterWindowShown then return end
        local sheet, key = ns.CharacterWindowShown()
        if sheet == "currency" and key == ns.charKey and ns.CharacterWindowChanged then ns.CharacterWindowChanged() end
    end
    ns.On("CURRENCY_DISPLAY_UPDATE", function()
        if pending or not C_Timer then return end
        pending = true
        C_Timer.After(SCAN_DELAY, Scan)
    end)
    -- The list may not be ready the moment you log in.
    if C_Timer then C_Timer.After(3, Scan) else Scan() end
end
