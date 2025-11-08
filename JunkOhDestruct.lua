local addonName = ...
local JunkOhDestruct = CreateFrame("Frame")
_G[addonName] = JunkOhDestruct

local QUALITY_ORDER = {
    ITEM_QUALITY_POOR,
    ITEM_QUALITY_COMMON,
    ITEM_QUALITY_UNCOMMON,
    ITEM_QUALITY_RARE,
    ITEM_QUALITY_EPIC,
}

local QUALITY_COLOR_TO_ID = {}
do
    if ITEM_QUALITY_COLORS then
        for quality, colorInfo in pairs(ITEM_QUALITY_COLORS) do
            if colorInfo and colorInfo.hex then
                QUALITY_COLOR_TO_ID[string.upper(colorInfo.hex)] = quality
            end
        end
    end
end

local DEFAULTS = {
    qualityEnabled = {
        [ITEM_QUALITY_POOR] = true,
        [ITEM_QUALITY_COMMON] = false,
        [ITEM_QUALITY_UNCOMMON] = false,
        [ITEM_QUALITY_RARE] = false,
        [ITEM_QUALITY_EPIC] = false,
    },
    thresholds = {
        [ITEM_QUALITY_POOR] = 0,
        [ITEM_QUALITY_COMMON] = 0,
        [ITEM_QUALITY_UNCOMMON] = 0,
        [ITEM_QUALITY_RARE] = 0,
        [ITEM_QUALITY_EPIC] = 0,
    },
    whitelist = {},
}

local function CopyDefaults(src, dest)
    if type(dest) ~= "table" then
        dest = {}
    end

    for key, value in pairs(src) do
        if type(value) == "table" then
            dest[key] = CopyDefaults(value, dest[key])
        elseif dest[key] == nil then
            dest[key] = value
        end
    end

    return dest
end

local function Omagad(action, ...)
    if type(action) == "function" then
        action(...)
    end
end

local function ExtractItemID(itemLink)
    if not itemLink then
        return nil
    end

    local itemID = itemLink:match("item:(%d+)")
    if itemID then
        return tonumber(itemID)
    end

    return nil
end

local function PrintMessage(message)
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99JunkOhDestruct:|r " .. message)
    end
end

local function GetQualityFromItemLink(itemLink)
    if not itemLink then
        return nil
    end

    local hex = itemLink:match("^|c(%x%x%x%x%x%x%x%x)")
    if not hex then
        return nil
    end

    return QUALITY_COLOR_TO_ID[string.upper(hex)]
end

local function GetQualityColorizedText(quality, text)
    local colorInfo = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    if colorInfo and colorInfo.hex then
        return string.format("|c%s%s|r", colorInfo.hex, text)
    end

    return text
end

local function FormatWhitelistEntry(itemID)
    local name, link = GetItemInfo(itemID)
    if link then
        return link
    elseif name then
        return name .. string.format(" (ID: %d)", itemID)
    end

    return string.format("Item ID: %d", itemID)
end

function JunkOhDestruct:EnsureDatabase()
    JunkOhDestructDB = CopyDefaults(DEFAULTS, JunkOhDestructDB)
    self.db = JunkOhDestructDB
end

function JunkOhDestruct:IsWhitelisted(itemID)
    return itemID and self.db.whitelist[itemID]
end

function JunkOhDestruct:ShouldDelete(itemID, itemLink, vendorValue)
    if not itemID or not itemLink or vendorValue == nil then
        return false, "missing"
    end

    local quality = GetQualityFromItemLink(itemLink)
    if not quality then
        return false, "qualityUnknown"
    end

    if self:IsWhitelisted(itemID) then
        return false, "whitelisted"
    end

    if not self.db.qualityEnabled[quality] then
        return false, "qualityDisabled"
    end

    local threshold = self.db.thresholds[quality] or 0
    if vendorValue > threshold then
        return false, "value"
    end

    return true
end

local DELETE_CONFIRM_DIALOGS = {
    DELETE_ITEM = true,
    DELETE_GOOD_ITEM = true,
}

local function GetDeleteConfirmEditBox(dialog)
    if not dialog then
        return nil
    end

    if dialog.editBox then
        return dialog.editBox
    end

    local name = dialog:GetName()
    if name then
        return _G[name .. "EditBox"]
    end

    return nil
end

local function GetDeleteConfirmText()
    return DELETE_ITEM_CONFIRM_STRING or DELETE_ITEM_CONFIRMATION_STRING or "DELETE"
end

function JunkOhDestruct:HandleDeleteConfirmation(which)
    if not self.autoConfirmDeletion or not DELETE_CONFIRM_DIALOGS[which] then
        return
    end

    local dialog = StaticPopup_FindVisible(which)
    if not dialog then
        return
    end

    local editBox = GetDeleteConfirmEditBox(dialog)
    local confirmText = GetDeleteConfirmText()
    if editBox and confirmText then
        editBox:SetText(confirmText)
        editBox:ClearFocus()
    end

    StaticPopup_OnClick(dialog, 1)
    self.autoConfirmDeletion = nil
end

function JunkOhDestruct:DeleteBagItem(bag, slot)
    local texture, itemCount, locked = GetContainerItemInfo(bag, slot)
    if locked then
        return false
    end

    if CursorHasItem() then
        ClearCursor()
    end

    PickupContainerItem(bag, slot)

    if CursorHasItem() then
        self.autoConfirmDeletion = true
        Omagad(DeleteCursorItem)

        if self.autoConfirmDeletion then
            self.autoConfirmDeletion = nil
        end

        local deleted = not CursorHasItem()
        if CursorHasItem() then
            ClearCursor()
        end

        return deleted
    end

    return false
end

if hooksecurefunc then
    hooksecurefunc("StaticPopup_Show", function(which)
        JunkOhDestruct:HandleDeleteConfirmation(which)
    end)
end

function JunkOhDestruct:ProcessBag(bag)
    local numSlots = GetContainerNumSlots(bag)
    if not numSlots or numSlots == 0 then
        return
    end

    self.itemsNeedingInfo = self.itemsNeedingInfo or {}
    for slot = 1, numSlots do
        local _, _, locked, _, _, _, itemLink = GetContainerItemInfo(bag, slot)
        if itemLink and not locked then
            local itemID = ExtractItemID(itemLink)
            if itemID then
                local _, _, _, _, _, _, _, _, _, _, vendorValue = GetItemInfo(itemLink)
                if vendorValue == nil then
                    self.itemsNeedingInfo[itemID] = true
                    self:RegisterEvent("GET_ITEM_INFO_RECEIVED")
                else
                    local shouldDelete = self:ShouldDelete(itemID, itemLink, vendorValue)
                    if shouldDelete then
                        if self:DeleteBagItem(bag, slot) then
                            PrintMessage(string.format("Destroyed %s (value %d)", itemLink, vendorValue))
                        end
                    end
                end
            end
        end
    end
end

function JunkOhDestruct:ProcessBags()
    self.itemsNeedingInfo = self.itemsNeedingInfo or {}
    wipe(self.itemsNeedingInfo)
    for bag = BACKPACK_CONTAINER, NUM_BAG_SLOTS do
        self:ProcessBag(bag)
    end

    if next(self.itemsNeedingInfo) then
        self:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    else
        self:UnregisterEvent("GET_ITEM_INFO_RECEIVED")
    end
end

function JunkOhDestruct:OnBagUpdate(bagID)
    self:ProcessBag(bagID)
end

function JunkOhDestruct:CreateQualityRows(parent)
    local lastAnchor = parent.description
    parent.qualityRows = parent.qualityRows or {}

    for index, quality in ipairs(QUALITY_ORDER) do
        local row = parent.qualityRows[index]
        if not row then
            row = CreateFrame("Frame", nil, parent)
            row:SetHeight(26)

            local check = CreateFrame("CheckButton", nil, row, "InterfaceOptionsCheckButtonTemplate")
            check:SetPoint("LEFT", row, "LEFT", 0, 0)
            row.check = check

            local label = check.Text or _G[check:GetName() .. "Text"]
            row.label = label or check:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
            row.label:SetPoint("LEFT", check, "RIGHT", 2, 0)

            local box = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
            box:SetAutoFocus(false)
            box:SetNumeric(true)
            box:SetSize(80, 24)
            box:SetPoint("LEFT", row.label, "RIGHT", 12, 0)
            box:SetMaxLetters(8)
            row.box = box

            local suffix = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
            suffix:SetPoint("LEFT", box, "RIGHT", 6, 0)
            suffix:SetText("max copper value")
            row.suffix = suffix

            check:SetScript("OnClick", function(btn)
                self.db.qualityEnabled[quality] = btn:GetChecked() and true or false
            end)

            box:SetScript("OnEnterPressed", function(edit)
                edit:ClearFocus()
            end)

            box:SetScript("OnEditFocusLost", function(edit)
                local value = tonumber(edit:GetText()) or 0
                value = math.max(0, math.floor(value))
                self.db.thresholds[quality] = value
                edit:SetText(tostring(value))
            end)

            parent.qualityRows[index] = row
        end

        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", lastAnchor, "BOTTOMLEFT", 0, index == 1 and -18 or -10)
        row:SetPoint("RIGHT", parent, "RIGHT", -32, 0)

        local labelText = GetQualityColorizedText(quality, _G["ITEM_QUALITY" .. quality .. "_DESC"] or ("Quality " .. quality))
        row.label:SetText(labelText)

        row.check:SetChecked(self.db.qualityEnabled[quality])
        row.box:SetText(tostring(self.db.thresholds[quality] or 0))

        lastAnchor = row
    end

    parent.lastQualityRow = lastAnchor
end

function JunkOhDestruct:UpdateWhitelistDisplay()
    local display = self.optionsFrame and self.optionsFrame.whitelistDisplay
    if not display then
        return
    end

    local entries = {}
    for itemID in pairs(self.db.whitelist) do
        table.insert(entries, FormatWhitelistEntry(itemID))
    end
    table.sort(entries, function(a, b)
        return tostring(a) < tostring(b)
    end)

    if #entries == 0 then
        display:SetText("Whitelist is empty.")
    else
        display:SetText(table.concat(entries, "\n"))
    end
end

function JunkOhDestruct:ParseItemIdentifier(text)
    if not text then
        return nil
    end

    text = strtrim(text)
    if text == "" then
        return nil
    end

    local fromLink = text:match("item:(%d+)")
    if fromLink then
        return tonumber(fromLink)
    end

    local idNumber = text:match("^(%d+)$")
    if idNumber then
        return tonumber(idNumber)
    end

    local bracketLink = text:match("|Hitem:(%d+)")
    if bracketLink then
        return tonumber(bracketLink)
    end

    return nil
end

function JunkOhDestruct:AddWhitelistEntry(input)
    local itemID = self:ParseItemIdentifier(input)
    if not itemID then
        PrintMessage("Unable to determine item ID from input.")
        return
    end

    self.db.whitelist[itemID] = true
    self:UpdateWhitelistDisplay()
    PrintMessage(string.format("Added %s to whitelist.", FormatWhitelistEntry(itemID)))
end

function JunkOhDestruct:RemoveWhitelistEntry(input)
    local itemID = self:ParseItemIdentifier(input)
    if not itemID then
        PrintMessage("Unable to determine item ID from input.")
        return
    end

    if self.db.whitelist[itemID] then
        self.db.whitelist[itemID] = nil
        self:UpdateWhitelistDisplay()
        PrintMessage(string.format("Removed item ID %d from whitelist.", itemID))
    else
        PrintMessage(string.format("Item ID %d was not in the whitelist.", itemID))
    end
end

function JunkOhDestruct:CreateOptionsFrame()
    if self.optionsFrame then
        return
    end

    local panel = CreateFrame("Frame", addonName .. "Options", InterfaceOptionsFramePanelContainer)
    panel.name = "JunkOhDestruct"
    panel:Hide()

    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("JunkOhDestruct")

    local description = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    description:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    description:SetPoint("RIGHT", panel, "RIGHT", -32, 0)
    description:SetJustifyH("LEFT")
    description:SetText("Automatically destroys loot under a configured vendor value threshold per quality. Configure which qualities are affected and manage the whitelist below.")
    panel.description = description

    self:CreateQualityRows(panel)

    local whitelistHeader = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    whitelistHeader:SetPoint("TOPLEFT", panel.lastQualityRow, "BOTTOMLEFT", 0, -20)
    whitelistHeader:SetText("Whitelist")

    local input = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
    input:SetAutoFocus(false)
    input:SetSize(200, 24)
    input:SetPoint("TOPLEFT", whitelistHeader, "BOTTOMLEFT", 0, -8)
    input:SetMaxLetters(200)
    input:SetScript("OnEnterPressed", function(edit)
        self:AddWhitelistEntry(edit:GetText())
        edit:SetText("")
        edit:ClearFocus()
    end)
    panel.whitelistInput = input

    local addButton = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    addButton:SetSize(80, 22)
    addButton:SetPoint("LEFT", input, "RIGHT", 8, 0)
    addButton:SetText("Add")
    addButton:SetScript("OnClick", function()
        self:AddWhitelistEntry(input:GetText())
        input:SetText("")
    end)

    local removeButton = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    removeButton:SetSize(80, 22)
    removeButton:SetPoint("LEFT", addButton, "RIGHT", 8, 0)
    removeButton:SetText("Remove")
    removeButton:SetScript("OnClick", function()
        self:RemoveWhitelistEntry(input:GetText())
        input:SetText("")
    end)

    local scrollFrame = CreateFrame("ScrollFrame", addonName .. "WhitelistScroll", panel, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", input, "BOTTOMLEFT", 0, -10)
    scrollFrame:SetSize(360, 160)

    local scrollChild = CreateFrame("EditBox", nil, scrollFrame)
    scrollChild:SetMultiLine(true)
    scrollChild:SetFontObject("GameFontHighlight")
    scrollChild:SetAutoFocus(false)
    scrollChild:SetWidth(340)
    scrollChild:EnableMouse(true)
    scrollChild:SetScript("OnEscapePressed", function(edit)
        edit:ClearFocus()
    end)
    scrollChild:SetScript("OnEditFocusGained", function(edit)
        edit:ClearFocus()
    end)
    scrollChild:SetScript("OnMouseDown", function(edit)
        edit:ClearFocus()
    end)

    scrollFrame:SetScrollChild(scrollChild)
    panel.whitelistDisplay = scrollChild

    panel:SetScript("OnShow", function()
        self:CreateQualityRows(panel)
        self:UpdateWhitelistDisplay()
    end)

    InterfaceOptions_AddCategory(panel)
    self.optionsFrame = panel
end

function JunkOhDestruct:ToggleOptions()
    if not self.optionsFrame then
        self:CreateOptionsFrame()
    end

    InterfaceOptionsFrame_OpenToCategory(self.optionsFrame)
    InterfaceOptionsFrame_OpenToCategory(self.optionsFrame)
end

function JunkOhDestruct:OnEvent(event, ...)
    if event == "ADDON_LOADED" then
        local name = ...
        if name == addonName then
            self:EnsureDatabase()
            self.itemsNeedingInfo = {}
            self:RegisterEvent("PLAYER_LOGIN")
            self:RegisterEvent("PLAYER_ENTERING_WORLD")
            self:CreateOptionsFrame()

            SLASH_JUNKOHDESTRUCT1 = "/jod"
            SLASH_JUNKOHDESTRUCT2 = "/junkohdestruct"
            SlashCmdList["JUNKOHDESTRUCT"] = function(msg)
                self:ToggleOptions()
            end
        end
    elseif event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
        self:RegisterEvent("BAG_UPDATE")
        self:RegisterEvent("LOOT_OPENED")
        self:RegisterEvent("LOOT_CLOSED")
        self:ProcessBags()
    elseif event == "BAG_UPDATE" then
        local bagID = ...
        if bagID then
            self:ProcessBag(bagID)
        else
            self:ProcessBags()
        end
    elseif event == "LOOT_OPENED" then
        self.lootOpen = true
        self:ProcessBags()
    elseif event == "LOOT_CLOSED" then
        self.lootOpen = false
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        local itemID, success = ...
        if success and self.itemsNeedingInfo[itemID] then
            self.itemsNeedingInfo[itemID] = nil
            self:ProcessBags()
        end

        if not next(self.itemsNeedingInfo) then
            self:UnregisterEvent("GET_ITEM_INFO_RECEIVED")
        end
    end
end

JunkOhDestruct:SetScript("OnEvent", function(self, event, ...)
    self:OnEvent(event, ...)
end)

JunkOhDestruct:RegisterEvent("ADDON_LOADED")
