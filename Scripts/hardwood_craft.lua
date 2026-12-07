-- Hardwood for wood while crafting: the convert channel (the player's half; hardwood.lua has the building half).
-- The workbench screen (WBP_IngameMenu_WorkSpace) lets the player press Start for a recipe; the game's own C++ check
-- (StartProduction) refuses when the wood is short, whatever the screen shows, and sends nothing. So the mod turns
-- the missing wood into real wood BEFORE the game's check, through the server:
--   1. Start is pressed, the game refuses (the hook runs after the game's own StartProduce, JEU.md "Ordre des crochets").
--   2. The recipe is short of wood only (every other material is there, counted as the screen counts) and the hardwood
--      the player carries, minus what the recipe needs itself, covers the missing wood: the mod sends the game's own
--      RequestDispose_ToServer for exactly that much hardwood from his inventory slots, through his own
--      PalNetworkItemComponent, with the marker request id {A = 0x50414C54, B = 0x48415244, C = 1, D = counter}.
--      Palatable's server part, which knows the marker, answers with the same quantity of wood in his inventory.
--   3. When the game's own check passes (CanStartProduction == 0: the wood has arrived), the mod calls StartProduce again
--      for him, once. If the wood does not come within a few seconds nothing more is sent.
-- Only with the Palatable record (hardwood bit, version 0.3.0 or later): without it nothing is sent, ever.
-- The in-game try reads like this ("Hardwood craft:" lines):
--   "start refused for X, short of N wood ..."   the screen's counts and what the mod found
--   "dispose request sent ..."                    one line per request (slot, count, marker id)
--   "pressing Start again ..." / "gave up ..."    the end of the try
local WORKSPACE = "/Game/Pal/Blueprint/UI/UserInterface/IngameMenu/WBP_IngameMenu_WorkSpace.WBP_IngameMenu_WorkSpace_C"
local START = WORKSPACE .. ":StartProduce"
local UTILITY = "/Script/Pal.Default__PalUtility"
local WOOD, HARDWOOD = "Wood", "Wood_Fine"
local NOT_ENOUGH = 4 -- EPalUIConvertItemRequestStartResponse::FailedNotEnoughItems (the other answers are not ours)
local MARK_A, MARK_B, MARK_C = 0x50414C54, 0x48415244, 1 -- "PALT" "HARD", 1 = convert
local POLL_MS, POLLS = 250, 12 -- the wait for the wood: 12 looks, a quarter second apart

local counter = 0 -- D of the marker id: grows for the whole session, never twice the same

return function(api)
    local valid, plain, log, once = api.valid, api.plain, api.log, api.once
    local M = {classes = {WORKSPACE}, screen = WORKSPACE, hooks = {}}
    local waiting, pressing = false, false -- a conversion is under way / our own second press is running
    local generation = 0 -- grows at every map load: a wait of the old world stops before it touches its screen

    function M.forget() waiting, pressing = false, false; generation = generation + 1 end

    -- Every entry of an out array (a plain table, or the loader's array).
    local function each(list, fn)
        if list == nil then return end
        local n = type(list) == "table" and #list or list:Num()
        for i = 1, n do fn(list[i]) end
    end

    local function activated(screen)
        local ok, yes = pcall(function() return screen:IsActivated() end)
        return ok and yes == true
    end

    -- The hardwood out of the carried slots, one request per slot, through the player's own item component.
    -- Returns the number asked for and a reason when short.
    local function dispose(screen, amount)
        local utility = StaticFindObject(UTILITY)
        local inventory = utility:GetLocalInventoryData(screen)
        local controller = utility:GetLocalPlayerController(screen)
        local transmitter = controller.Transmitter
        local item
        local ok, got = pcall(function() return transmitter:GetItem() end)
        if ok and valid(got) then item = got else
            local okp, prop = pcall(function() return transmitter.Item end)
            if okp and valid(prop) then item = prop end
        end
        if not item then return 0, "the local player has no item component" end
        local out = {}
        local found, err = pcall(function() inventory:TryGetContainerFromStaticItemID(FName(HARDWOOD), out) end)
        local box = out.OutContainer
        if not valid(box) then return 0, "no container holds the hardwood" .. (found and "" or (" (" .. tostring(err) .. ")")) end
        local left = amount
        for i = 0, box:Num() - 1 do
            if left <= 0 then break end
            local slot = box:Get(i)
            if valid(slot) and slot:GetItemId().StaticId:ToString() == HARDWOOD then
                local n = math.min(left, slot:GetStackCount())
                if n > 0 then
                    counter = counter + 1
                    local id, slotId = {A = MARK_A, B = MARK_B, C = MARK_C, D = counter}, slot:GetSlotId()
                    local okd, e = pcall(function() item:RequestDispose_ToServer(id, {SlotId = slotId, Num = n}) end)
                    if not okd then return amount - left, "the dispose request failed: " .. tostring(e) end
                    log(string.format("Hardwood craft: dispose request sent for %d hardwood from slot %s (marker %X-%X-%d-%d)",
                        n, tostring(slotId), MARK_A, MARK_B, MARK_C, counter))
                    left = left - n
                end
            end
        end
        if left > 0 then return amount - left, "the slots hold " .. (amount - left) .. " hardwood, " .. amount .. " were wanted" end
        return amount
    end

    -- The game's own check passes again: Start is pressed once more, for the player.
    local function wait(screen, model, name, tries, born)
        api.later(POLL_MS, function()
            if born ~= generation then return end -- the world changed: screen and model may be reused memory
            api.guarded(function()
                local function done(text) waiting = false; log("Hardwood craft: " .. text) end
                if not (valid(screen) and valid(model) and activated(screen)) then
                    return done("the workbench screen closed before the wood arrived for " .. name .. ", nothing more is sent")
                end
                if model:CanStartProduction() == 0 then
                    log("Hardwood craft: the wood is in the inventory for " .. name .. " (" .. tries .. " look(s)), pressing Start again")
                    pressing = true
                    local ok, e = pcall(function() screen:StartProduce() end)
                    pressing = false
                    return done(ok and ("Start pressed again for " .. name .. ", the game's own check follows") or ("the second Start failed: " .. tostring(e)))
                end
                if tries >= POLLS then
                    return done("gave up for " .. name .. ": the wood did not arrive within " .. POLLS * POLL_MS .. " ms (the server may not have the convert request), nothing more is sent")
                end
                wait(screen, model, name, tries + 1, born)
            end)
        end)
    end

    local function pressed(context)
        if pressing then return end -- our own second press
        local screen = plain(context)
        if not valid(screen) then return end
        if not api.gate(screen, true) then return end
        if not activated(screen) then return end -- the game started the craft and closed the screen
        local model = screen["Convert Item Model"]
        if not valid(model) then return end
        local result = model:CanStartProduction()
        if result == 0 or result ~= NOT_ENOUGH then return end -- the game goes on by itself / refused for another reason
        if waiting then log("Hardwood craft: Start pressed while the hardwood is on its way, ignored"); return end

        -- What the recipe needs, and what the screen counts of each (its own GetStockNum).
        local tech = screen.WBP_InventoryEquipment_ItemInfo_Tecnology
        if not valid(tech) then return end
        local out = {}
        local setting = model.ProductSettingModel
        if not valid(setting) then return end
        setting:GetRequiredMaterialInfos(out, false)
        local list -- the out array: its field name is not known, the first filled one is taken
        for _, v in pairs(out) do list = v; break end
        local count = math.max(1, tonumber(screen.CurrentProductAmount) or 1)
        local needs = {}
        each(list, function(info)
            local id = info.StaticItemId:ToString()
            if id ~= "None" and id ~= "" then needs[id] = (needs[id] or 0) + info.Num * count end
        end)
        local needWood = needs[WOOD]
        if not needWood then return end -- the recipe takes no wood: not ours
        local haveWood = api.stock(tech, WOOD)
        if not haveWood then log("Hardwood craft: the wood count of the screen is not readable, nothing converted"); return end
        local missing = needWood - haveWood
        if missing <= 0 then return end -- wood is not what the game refused for
        local okn, recipe = pcall(function() return screen.LastSelectedSlot.RecipeId:ToString() end)
        local name = "recipe " .. (okn and recipe or "?")
        for id, n in pairs(needs) do
            if id ~= WOOD and id ~= HARDWOOD then
                local have = api.stock(tech, id)
                if not have or have < n then
                    log(string.format("Hardwood craft: start refused for %s, short of %d wood but also of %s (%s/%d): nothing converted",
                        name, missing, id, tostring(have), n))
                    return
                end
            end
        end
        local own = needs[HARDWOOD] or 0
        local mine = api.carried(screen)
        if not mine then log("Hardwood craft: the carried hardwood is not readable, nothing converted"); return end
        if mine - own < missing then
            log(string.format("Hardwood craft: start refused for %s, short of %d wood, but only %d hardwood is spare (carried %d, the recipe needs %d itself): nothing converted",
                name, missing, mine - own, mine, own))
            return
        end
        log(string.format("Hardwood craft: start refused for %s, short of %d wood (%d/%d, product count %d), %d hardwood carried: converting %d",
            name, missing, haveWood, needWood, count, mine, missing))
        waiting = true
        local ok, asked, why = pcall(dispose, screen, missing)
        if not ok then waiting = false; log("Hardwood craft: the dispose request could not be built: " .. tostring(asked)); return end
        if why then
            waiting = false
            log("Hardwood craft: " .. why .. (asked > 0 and (" (" .. asked .. " already asked for)") or ""))
            return
        end
        wait(screen, model, name, 1, generation)
    end

    M.hooks[1] = {path = START, fn = pressed}
    return M
end
