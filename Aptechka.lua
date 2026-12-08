local _, helpers = ...

local Aptechka = helpers.frame

Aptechka:SetScript("OnEvent", function(self, event, ...)
    self[event](self, event, ...)
end)

--- Compatibility with Classic
local apiLevel = math.floor(select(4,GetBuildInfo())/10000)
local isClassic = WOW_PROJECT_ID == WOW_PROJECT_CLASSIC
-- local isClassic = WOW_PROJECT_ID == WOW_PROJECT_CLASSIC
local isMainline = WOW_PROJECT_ID == WOW_PROJECT_MAINLINE
local isForever = WOW_PROJECT_ID == WOW_PROJECT_CAMELOT

local UnitHasVehicleUI = UnitHasVehicleUI
local UnitInVehicle = UnitInVehicle
local UnitUsingVehicle = UnitUsingVehicle
local UnitGetIncomingHeals = UnitGetIncomingHeals
local UnitHealthPercent = UnitHealthPercent
local UnitGetTotalHealAbsorbs = UnitGetTotalHealAbsorbs
local UnitThreatSituation = UnitThreatSituation
local UnitGroupRolesAssigned = UnitGroupRolesAssigned
local UnitPhaseReason = UnitPhaseReason
local GetSpellName = helpers.GetSpellName
local GetSpellTexture = helpers.GetSpellTexture
local GetSpecialization = C_SpecializationInfo and C_SpecializationInfo.GetSpecialization or _G.GetSpecialization
local GetSpecializationRole = GetSpecializationRole
local GetActiveSpecGroup = C_SpecializationInfo.GetActiveSpecGroup
local HasIncomingSummon = C_IncomingSummon and C_IncomingSummon.HasIncomingSummon
local UnitGetDetailedHealPrediction = UnitGetDetailedHealPrediction
local COMBATLOG_OBJECT_AFFILIATION_UPTORAID = COMBATLOG_OBJECT_AFFILIATION_RAID + COMBATLOG_OBJECT_AFFILIATION_PARTY + COMBATLOG_OBJECT_AFFILIATION_MINE
local isAurasSecret = false
local ShouldAurasBeSecret = C_Secrets.ShouldAurasBeSecret
local canaccessvalue = canaccessvalue

local dummyNil = function() return nil end
local dummyFalse = function() return false end
local dummy0 = function() return 0 end

if apiLevel <= 4 then
    GetSpecialization = function() return 1 end
    -- GetSpecializationRole = function(spec)
    --     local tg = GetActiveSpecGroup()
    --     return GetTalentGroupRole(tg)
    -- end
    GetSpecializationRole = function(spec)
        local tg = GetActiveSpecGroup()
        if not AptechkaDB_Char.forcedClassicRole then return "DAMAGER" end
        return AptechkaDB_Char.forcedClassicRole[tg]
    end
end
--[[
if apiLevel <= 2 then
    UnitGroupRolesAssigned = function(unit)
        if GetPartyAssignment("MAINTANK", unit) then return "TANK" end
        return _G.UnitGroupRolesAssigned(unit)
    end
    UnitHasVehicleUI = dummyFalse
    UnitInVehicle = dummyFalse
    UnitUsingVehicle = dummyFalse
end
]]

-- AptechkaUserConfig = setmetatable({},{ __index = function(t,k) return AptechkaDefaultConfig[k] end })
-- When AptechkaUserConfig __empty__ field is accessed, it will return AptechkaDefaultConfig field

local AptechkaUnitInRange
local uir -- current range check function
local auras
local traceheals
local colors
local threshold = 0 --incoming heals
local ignoreplayer
local fgShowMissing
local gradientHealthColor
local damageEffect

local config = AptechkaDefaultConfig
Aptechka.loadedAuras = {}
local loadedAuras = Aptechka.loadedAuras
local customBossAuras = helpers.customBossAuras
local defaultBlacklist = helpers.auraBlacklist
local buffGainWhitelist = helpers.buffGainWhitelist or {}
local blacklist
local importantTargetedCasts = helpers.importantTargetedCasts
local loaded = {}
local Roster = {}
local guidMap = {}
local group_headers = {}
local missingFlagSpells = {}
local anchors = {}
local skinAnchorsName
local BITMASK_DISPELLABLE = 0
local RosterUpdateOccured
local LastCastSentTime = 0
local LastCastTargetName
local highlightedDebuffs = {}
local GetNumGroupMembers = GetNumGroupMembers

local AptechkaString = "|cffff7777Aptechka: |r"
local GetTime = GetTime
local UnitHealth = UnitHealth
local UnitHealthMax = UnitHealthMax
local UnitIsDeadOrGhost = UnitIsDeadOrGhost
local UnitPower = UnitPower
local UnitPowerMissing = UnitPowerMissing
local UnitPowerMax = UnitPowerMax
local CombatLogGetCurrentEventInfo = CombatLogGetCurrentEventInfo
local UnitAura = UnitAura
local ForEachAura = AuraUtil.ForEachAura
local UnitAffectingCombat = UnitAffectingCombat
local CUSTOM_CLASS_COLORS = CUSTOM_CLASS_COLORS
local RAID_CLASS_COLORS = RAID_CLASS_COLORS
local customColors
local table_wipe = table.wipe
local SetJob
local FrameSetJob
local showRaidBuffs

local pixelperfect = helpers.pixelperfect
Aptechka.util = helpers
Aptechka.helpers = helpers -- Used by old userconfigs
local bit_band = bit.band
local bit_bor = bit.bor
local IsInGroup = IsInGroup
local IsInRaid = IsInRaid
local pairs = pairs
local next = next
local utf8sub = helpers.utf8sub
local reverse = helpers.Reverse
local AptechkaDB
local LibTargetedCasts
local tinsert = table.insert
local tremove = table.remove
local tsort = table.sort
local enableStagger
local alphaOutOfRange = 0.45
-- local enableLowHealthStatus
local staggerUnits = {}

local L = setmetatable({}, {
    __index = function(t, k)
        -- print(string.format('L["%s"] = ""',k:gsub("\n","\\n")));
        return k
    end,
    __call = function(t,k) return t[k] end,
})
Aptechka.L = L

_G.BINDING_HEADER_APTECHKA = "Aptechka"
_G.BINDING_NAME_APTECHKA_DEBUFF_TOOLTIP_HOLD = L"Debuff Tooltip Toggle(Hold)"

local defaults = {
    global = {
        disableBlizzardPlayer = false,
        disableBlizzardParty = true,
        hideBlizzardRaid = true,
        RMBClickthrough = false,
        stayUnlocked = false,
        singleHeaderMode = false,
        showAFK = false,
        enableRoles = true,
        translitCyrillic = false,
        showRaidBuffs = true,
        enableMouseoverStatus = true,
        customBlacklist = {},
        LDBData = {}, -- minimap icon settings
        disableTooltip = false,
        disableAbsorbBar = false,
        borderWidth = 1,
        enableProfileSwitching = true,
        profileSelection = {
            HEALER = {
                solo = "Default",
                party = "Default",
                arena = "Default",
                smallRaid = "Default",
                mediumRaid = "Default",
                bigRaid = "Default",
                fullRaid = "Default",
            },
            DAMAGER = {
                solo = "Default",
                party = "Default",
                arena = "Default",
                smallRaid = "Default",
                mediumRaid = "Default",
                bigRaid = "Default",
                fullRaid = "Default",
            },
        },
        widgetConfig = config.DefaultWidgets,
        auraSlots = CopyTable(config.auraSlots),
    },
    profile = {
        point = "CENTER",
        x = 0,
        y = 0,
        width = 62,
        height = 62,

        petGroup = false,
        petGroupAnchorEnabled = false,
        petGroupAnchor = {
            point = "CENTER",
            x = 0,
            y = 0,
        },
        -- petwidth = 55,
        -- petheight = 55,
        petScale = 0.8,
        petUnitGrowth = "RIGHT",
        petGroupGrowth = "TOP",

        powerSize = 4,
        healthOrientation = "VERTICAL",
        unitGrowth = "RIGHT",
        groupGrowth = "TOP",
        groupsInRow = 1,
        unitGap = 7,
        groupGap = 7,
        showSolo = true,
        showParty = true,
        showRaid = true,
        cropNamesLen = 7,
        sortMethod = "ROLE", -- "INDEX" or "NONE" | "ROLE" | "NAME"
        showTargetedCount = false,
        showCasts = true,
        showGroupCasts = false,
        showAggro = true,
        showCCList = false,
        showRaidIcons = true,
        showDispels = true,
        showSeparator = false,
        showIconCooldownCount = false,
        showFloatingIcons = true,
        showPowerTypesTank = true,
        showPowerTypesDamage = false,
        clampIncomingHeal = true,
        healthTexture = "Gradient",
        powerTexture = "Gradient",
        damageEffect = true,
        auraUpdateEffect = true,
        gradientHealthColor = false,
        healthColorByClass = true,
        healthColor1 = {0,1,0},
        healthColor2 = {1,1,0},
        healthColor3 = {1,0,0},
        incHealColor = {0.3, 1, 0.4, 0.4},
        incHealColorAuto = true,
        absorbColor = {0.7, 0.7, 1, 0.65},
        absorbColorAuto = true,
        nameColor = {1,1,1},
        nameColorByClass = true,
        useCustomBackgroundColor = false,
        customBackgroundColor = {1,0,0},
        powerColor = {0.5, 0.5, 1},
        useCustomBackgroundColorPower = false,
        customBackgroundColorPower = {0.5, 0.5, 1},
        petColor = {1, 0.5, 0.5},
        alphaOutOfRange = 0.45,
        selBorderWidth = 2,

        scale = 1, --> into
        debuffBossScale = 1.3,
        nameColorMultiplier = 1,
        fgShowMissing = true,
        fgColorMultiplier = 1,
        bgColorMultiplier = 0.2,
        groupFilter = 255,
        bgAlpha = 1,
        widgetConfig = {},
    },
}

Aptechka:RegisterEvent("PLAYER_LOGIN")
function Aptechka.PLAYER_LOGIN(self,event,arg1)
    local uir2 = function(unit)
        if UnitIsDeadOrGhost(unit) or UnitIsEnemy(unit, "player") then --IsSpellInRange doesn't work with dead people
            return UnitInRange(unit)
        else
            return uir(unit)
        end
    end

    AptechkaUnitInRange = uir2

    local firstTimeUse = AptechkaDB_Global == nil
    AptechkaDB_Global = AptechkaDB_Global or {}
    AptechkaDB_Char = AptechkaDB_Char or {}
    if isForever then
        if type(AptechkaDB_Char.forcedClassicRole) == "string" then
            local oldRole = AptechkaDB_Char.forcedClassicRole
            AptechkaDB_Char.forcedClassicRole = { [1] = oldRole }
        end
    end
    self:DoMigrations(AptechkaDB_Global)
    self.db = LibStub("AceDB-3.0"):New("AptechkaDB_Global", defaults, "Default") -- Create a DB using defaults and using a shared default profile
    AptechkaDB = self.db

    --[[
    if apiLevel == 1 and self.db.global.forceShamanColor and not CUSTOM_CLASS_COLORS then
        customColors = {
            SHAMAN = {
                b=0.86666476726532,
                g=0.4392147064209,
                r=0,
            }
        }
    end


    -- CUSTOM_CLASS_COLORS is from phanx's ClassColors addons
    colors = setmetatable(customColors or {},{ __index = function(t,k) return (CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS)[k] end })
    ]]

    AptechkaConfigCustom = AptechkaConfigCustom or {}

    local _, class = UnitClass("player")
    local categories = {"auras", "traces"}
    if not AptechkaConfigCustom[class] then AptechkaConfigCustom[class] = {} end

    Aptechka.auraWhitelists = {}
    -- Creates AptechkaConfigMerged, and updates 'config' upvalue
    Aptechka:GenerateMergedConfig()

    Aptechka:FixWidgetsAfterUpgrade()

    -- compiling a list of spells that should activate indicator when missing
    self:UpdateMissingAuraList()

    Aptechka:UpdateUnprotectedUpvalues()

    self.db.RegisterCallback(self, "OnProfileChanged", "Reconfigure")
    self.db.RegisterCallback(self, "OnProfileCopied", "Reconfigure")
    self.db.RegisterCallback(self, "OnProfileReset", "Reconfigure")

    local customBlacklist = AptechkaDB.global.customBlacklist
    blacklist = setmetatable({}, {
        __index = function(t,k)
            local custom = customBlacklist[k]
            if custom ~= nil then
                return custom
            end
            return defaultBlacklist[k]
        end,
    })

    Aptechka.Roster = Roster

    if AptechkaDB.global.disableBlizzardPlayer then
        Aptechka:SafeCallDirect(helpers.DisableBlizzPlayerFrame)
    end
    if AptechkaDB.global.disableBlizzardParty then
        helpers.DisableBlizzParty()
    end
    if AptechkaDB.global.hideBlizzardRaid then
        helpers.DisableBlizzRaid()
    end

    --[=[
    if apiLevel <= 3 then
        function Aptechka:SetClassicClickcastAttributes(f)
            if f:CanChangeAttribute() then
                -- this is only for classic, because its SGH doesn't have _initialAttributeNames
                -- Update: I think they fixed that across all classic versions
                f:SetAttribute("_onenter",[[
                    local snippet = self:GetAttribute('clickcast_onenter'); if snippet then self:Run(snippet) end
                    self:CallMethod("onenter")
                ]])

                f:SetAttribute("_onleave",[[
                    local snippet = self:GetAttribute('clickcast_onleave'); if snippet then self:Run(snippet) end
                    self:CallMethod("onleave")
                ]])
            end
        end
    end
    ]=]

    -- local tbind
    -- if config.TargetBinding == nil then tbind = "*type1"
    -- elseif config.TargetBinding == false then tbind = "__none__"
    -- else tbind = config.TargetBinding end

    -- local ccmacro = config.ClickCastingMacro or "__none__"

    -- local width = pixelperfect(AptechkaDB.profile.width or config.width)
    -- local height = pixelperfect(AptechkaDB.profile.height or config.height)
    -- local scale = AptechkaDB.profile.scale or config.scale
    -- local strata = config.frameStrata or "LOW"
    self.initConfSnippet = [=[
            RegisterUnitWatch(self)

            local header = self:GetParent()
            local width = header:GetAttribute("frameWidth")
            local height = header:GetAttribute("frameHeight")
            self:SetWidth(width)
            self:SetHeight(height)
            self:SetFrameStrata("LOW")
            self:SetFrameLevel(3)

            local isPetFrame = header:GetAttribute("isPetHeader")
            self:SetAttribute("toggleForVehicle", not isPetFrame)
            self:SetAttribute("allowVehicleTarget", false)

            self:SetAttribute("*type1","target")
            self:SetAttribute("shift-type2","togglemenu")

            local ccheader = header:GetFrameRef("clickcast_header")
            if ccheader then
                ccheader:SetAttribute("clickcast_button", self)
                ccheader:RunAttribute("clickcast_register")
            end
            header:CallMethod("SetupFrame", self:GetName())
    ]=]

    if config.initialConfigPostHookSnippet then
        self.initConfSnippet = self.initConfSnippet..config.initialConfigPostHookSnippet
    end


    Aptechka:SPELLS_CHANGED() -- Does the following:
    -- Aptechka:UpdateRangeChecker()
    -- self:LayoutUpdate()
    -- Switches to proper profile for the role
    -- Reconf from it won't run until initialization is finished
    self:RegisterEvent("UNIT_HEALTH")
    self:RegisterEvent("UNIT_MAXHEALTH")
    self:RegisterEvent("UNIT_CONNECTION")
    self:RegisterEvent("UNIT_MAX_HEALTH_MODIFIERS_CHANGED")
    self:RegisterEvent("UNIT_HEAL_PREDICTION")
    if AptechkaDB.global.showAFK then
        self:RegisterEvent("PLAYER_FLAGS_CHANGED") -- UNIT_AFK_CHANGED
    end

    showRaidBuffs = AptechkaDB.global.showRaidBuffs
    self:RegisterEvent("PLAYER_REGEN_ENABLED")
    self:RegisterEvent("PLAYER_REGEN_DISABLED")

    self:RegisterEvent("UNIT_FACTION")
    self:RegisterEvent("UNIT_FLAGS")

    self:RegisterEvent("UNIT_PHASE")
    --[[
    -- default ui only checks updates alt power on these events
    self:RegisterEvent("PARTY_MEMBER_ENABLE")
    self:RegisterEvent("PARTY_MEMBER_DISABLE")
    self.PARTY_MEMBER_ENABLE = self.UNIT_PHASE
    self.PARTY_MEMBER_DISABLE = self.UNIT_PHASE
    ]]

    self:RegisterEvent("INCOMING_SUMMON_CHANGED")
    self:RegisterEvent("PLAYER_ENTERING_WORLD")
    self:RegisterEvent("CINEMATIC_STOP")

    if isMainline then
        self:RegisterEvent("UNIT_TARGETABLE_CHANGED")
    end

    if not config.disableManaBar then
        self:RegisterEvent("UNIT_POWER_UPDATE")
        self:RegisterEvent("UNIT_MAXPOWER")
        self:RegisterEvent("UNIT_DISPLAYPOWER")
    end

    Aptechka:UpdateAggroConfig()

    self:RegisterEvent("READY_CHECK")
    self:RegisterEvent("READY_CHECK_CONFIRM")
    self:RegisterEvent("READY_CHECK_FINISHED")

    if config.TargetStatus then
        self.previousTarget = "player"
        self:RegisterEvent("PLAYER_TARGET_CHANGED")
    end
    --[[
    if config.FocusStatus then
        self.previousFocus = "player"
        self:RegisterEvent("PLAYER_FOCUS_CHANGED")
    end
    ]]

    --[[
    if config.VoiceChatStatus then
        self:RegisterEvent("VOICE_CHAT_CHANNEL_ACTIVATED")
        self:RegisterEvent("VOICE_CHAT_CHANNEL_DEACTIVATED")
        if (C_VoiceChat.GetActiveChannelType()) then
            self:VOICE_CHAT_CHANNEL_ACTIVATED()
        end
    end
    ]]

    self:RegisterEvent("INCOMING_RESURRECT_CHANGED")

    -- if AptechkaDB.global.useDebuffOrdering then
        -- LibSpellLocks = LibStub("LibSpellLocks")

        -- LibSpellLocks.RegisterCallback("Aptechka", "UPDATE_INTERRUPT", function(event, guid)
        --     local unit = guidMap[guid]
        --     if unit then
        --         Aptechka.ScanAuras(unit)
        --     end
        -- end)
    -- end

    self:RegisterEvent("UNIT_ABSORB_AMOUNT_CHANGED")
    self:RegisterEvent("UNIT_HEAL_ABSORB_AMOUNT_CHANGED")

    -- self:UpdateTargetedCountConfig()
    self:UpdateIncomingCastsConfig()
    -- self:UpdateOutgoingCastsConfig()


    self:RegisterEvent("UNIT_AURA")
    self:RegisterEvent("SPELLS_CHANGED")
    self:RegisterEvent("GROUP_ROSTER_UPDATE")
    self:RegisterEvent("PLAYER_ROLES_ASSIGNED")

    if AptechkaDB.profile.showRaidIcons then
        self:RegisterEvent("RAID_TARGET_UPDATE")
    end
    if config.enableVehicleSwap then
        self:RegisterEvent("UNIT_ENTERED_VEHICLE")
    end

    skinAnchorsName = "GridSkin"
    local i = 1
    local maxGroups = 8
    if Aptechka.db.global.singleHeaderMode then
        maxGroups = 1
    end
    while (i <= maxGroups) do
        local f  = Aptechka:CreateHeader(i) -- if second arg is true then it's petgroup
        group_headers[i] = f
        i = i + 1
    end
    self:CreateAnchor(1)
    self:CreateAnchor(2)
    self:RepositionAnchors()
    -- self.border = self:CreateBorder("AptechkaBorder")
    self:UpdatePetGroupConfig()

    if config.unlocked then anchors[1]:Show() end
    local unitGrowth = AptechkaDB.profile.unitGrowth or config.unitGrowth
    local groupGrowth = AptechkaDB.profile.groupGrowth or config.groupGrowth
    Aptechka:SetGrowth(group_headers, unitGrowth, groupGrowth)

    C_Timer.NewTicker(0.3, Aptechka.OnRangeUpdate)
    Aptechka:Show()

    if firstTimeUse or Aptechka.db.global.stayUnlocked then
        Aptechka.Commands.unlock()
    end

    SLASH_APTECHKA1= "/aptechka"
    SLASH_APTECHKA2= "/apt"
    SLASH_APTECHKA3= "/inj"
    SLASH_APTECHKA4= "/injector"
    SlashCmdList["APTECHKA"] = Aptechka.SlashCmd

    SLASH_APTROLEPOLL1= "/rolepoll"
    SLASH_APTROLEPOLL2= "/rolecheck"
    SlashCmdList["APTROLEPOLL"] = InitiateRolePoll

    if config.LOSStatus then
        -- self:RegisterEvent("UNIT_SPELLCAST_SENT")
        self:RegisterEvent("UI_ERROR_MESSAGE")
    end

    -- self:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")

    if not self.db.global.LDBData.hide then
        Aptechka:CreteMinimapIcon()
    end

    hooksecurefunc(EditModeManagerFrame, "EnterEditMode", function(self)
        Aptechka:EDIT_MODE_ENTER()
    end)
    hooksecurefunc(EditModeManagerFrame, "ExitEditMode", function(self)
        Aptechka:EDIT_MODE_EXIT()
        Aptechka:PLAYER_ROLES_ASSIGNED() -- Edit Mode Applies Role icon but doesn't clear it otherwise
    end)

    Aptechka:CreateBlizzOptionsPanel()
    --[[
    local f = CreateFrame('Frame', nil, InterfaceOptionsFrame)
    f:SetScript('OnShow', function(self)
        self:SetScript('OnShow', nil)
        LoadAddOn('AptechkaOptions')
        Aptechka:ForAllCustomStatuses(function(opts, status, list)
            if not opts.assignto then return end
            for slot in pairs(opts.assignto) do
                if not list[slot] then
                    Aptechka:PrintDeadAssignmentWarning(slot, opts.name or status)
                end
            end
        end, false)
    end)
    ]]

    self.isInitialized = true
end  -- END PLAYER_LOGIN

function Aptechka:GenerateMergedConfig()
    AptechkaConfigMerged = CopyTable(AptechkaDefaultConfig)
    config = AptechkaConfigMerged

    local _, class = UnitClass("player")

    local function fixRemovedDefaultSpells(customConfig, defaultConfig)
        if not (customConfig and defaultConfig) then return end
        local toRemove = {}
        for spellID, opts in pairs(customConfig) do
            local dopts = defaultConfig[spellID]
            if not dopts and not opts.name then
                table.insert(toRemove, spellID)
            elseif opts.name then -- then it's a is probably an added spell
                opts.isAdded = true -- making sure it's marked as added
            end
        end
        for _, spellID in ipairs(toRemove) do
            customConfig[spellID] = nil
        end
    end

    local fixOldAuraFormat = function(customConfigPart)
        if not customConfigPart then return end
        for id, opts in pairs(customConfigPart) do
            if opts.id == nil then
                opts.id = id
            end
        end
    end

    local templateConfig = AptechkaConfigCustom["TEMPLATES"]
    Aptechka.util.MergeTable(AptechkaConfigMerged.templates, templateConfig)

    local globalConfig = AptechkaConfigCustom["GLOBAL"]
    if globalConfig then
        fixOldAuraFormat(globalConfig.auras)
        -- fixOldAuraFormat(globalConfig.traces)
        fixRemovedDefaultSpells(globalConfig.auras, config.GLOBAL.auras)
        -- fixRemovedDefaultSpells(globalConfig.traces, config.GLOBAL.traces)
    end
    Aptechka.util.MergeTable(AptechkaConfigMerged.GLOBAL, globalConfig)

    local classConfig = AptechkaConfigCustom[class]
    if classConfig then
        fixOldAuraFormat(classConfig.auras)
        -- fixOldAuraFormat(classConfig.traces)
        fixRemovedDefaultSpells(classConfig.auras, config[class].auras)
        -- fixRemovedDefaultSpells(classConfig.traces, config[class].traces)
    end
    Aptechka.util.MergeTable(AptechkaConfigMerged[class], classConfig)

    local widgetConfig = AptechkaConfigCustom["WIDGET"]
    Aptechka.util.MergeTable(AptechkaConfigMerged, widgetConfig)

    -- Merge GLOBAL anc CLASS into one
    config.auras = config.GLOBAL.auras
    config.secure_auras = config.GLOBAL.secure_auras
    -- config.traces = config.GLOBAL.traces
    Aptechka.util.MergeTable(config.auras, config[class].auras)
    Aptechka.util.MergeTable(config.secure_auras, config[class].secure_auras)
    -- Aptechka.util.MergeTable(config.traces, config[class].traces)
    config.GLOBAL = nil
    config[class] = nil


    -- Template application
    -- helpers.UnwrapConfigTemplates(AptechkaConfigMerged.traces)
    helpers.UnwrapConfigTemplates(AptechkaConfigMerged.auras)

    -- Updating upvalues
    config.DebuffTypes = config.DebuffTypes or {}
    config.DebuffDisplay = config.DebuffDisplay or {}
    config.auras = config.auras or {}
    config.secure_auras = config.secure_auras or {}
    config.traces = config.traces or {}
    auras = config.auras
    traceheals = config.traces

    -- filling up ranks for auras
    local cloneIDs = {}
    -- local rankCategories = { "auras", "traces" }
    local rankCategories = { "auras", "secure_auras" }
    local tempTable = {}
    for _, category in ipairs(rankCategories) do
        table_wipe(tempTable)
        for spellID, opts in pairs(config[category]) do
            if not cloneIDs[spellID] and opts.clones then
                opts.clones[spellID] = nil -- Removing possible input of original spell ID into clone list
                for additionalSpellID, enabled in pairs(opts.clones) do
                    -- if clone spell ID is at the same time a root ID of another spell
                    if config[category][additionalSpellID] then
                        local spellName = GetSpellName(additionalSpellID)
                        if spellName then
                            print(string.format("[Aptechka] Conflicting spell IDs: %d (%s) already exists as root ID", additionalSpellID, spellName))
                        end
                    else
                        if enabled then
                            tempTable[additionalSpellID] = opts
                            cloneIDs[additionalSpellID] = true
                        end
                    end
                end
            end
        end
        for spellID, opts in pairs(tempTable) do
            config[category][spellID] = opts
        end
    end
    AptechkaConfigMerged.spellClones = cloneIDs

    for spellID, originalSpell in pairs(traceheals) do
        if not cloneIDs[spellID] and originalSpell.clones then
            for additionalSpellID, enabled in pairs(originalSpell.clones) do
                if enabled then
                    traceheals[additionalSpellID] = originalSpell
                    cloneIDs[additionalSpellID] = true
                end
            end
        end
    end

    Aptechka:GenerateWhitelists()
end

local uniqueToken = 0
local function makeUnique()
    uniqueToken = uniqueToken + 1
    return uniqueToken
end

function Aptechka:ToggleCompactRaidFrames()
    local v = IsAddOnLoaded("Blizzard_CompactRaidFrames")
    local f = v and DisableAddOn or EnableAddOn
    f("Blizzard_CompactRaidFrames")
    f("Blizzard_CUFProfiles")
    ReloadUI()
end

function Aptechka:UpdateMissingAuraList()
    table_wipe(missingFlagSpells)
    for spellID, opts in pairs(auras) do
        if opts.isMissing and not opts.disabled then
            missingFlagSpells[opts.id] = opts
        end
    end
end


function Aptechka:CreatePetGroup()
    local lastHeader = group_headers[#group_headers]
    if lastHeader.isPetGroup then return end -- already exists
    local pets  = Aptechka:CreateHeader(9,true)
    table.insert(group_headers, pets)
    group_headers.pet = pets
    pets:Show()
end
function Aptechka:UpdatePetGroupConfig()
    if self.db.profile.petGroup then
        Aptechka:CreatePetGroup()
    end

    if group_headers.pet then
        group_headers.pet:UpdateVisibility()
    end
end

function Aptechka:GenerateWhitelists()
    local whitelists = {}
    -- Regenerate spell lists for aura containers
    for spellID, opts in pairs(config.secure_auras) do
        local slot = opts.slot
        if slot then
            local list = whitelists[slot]
            if not list then
                list = {}
                whitelists[slot] = list
            end
            whitelists[slot][spellID] = true
        end
    end
    Aptechka.auraWhitelists = whitelists
end

function Aptechka:GetSpellsForAuraSlot(slotName)
    local list = Aptechka.auraWhitelists[slotName] or {}
    return list
end

function Aptechka.FrameUpdateName(frame, unit)
    local name = frame.state.nameFull

    if canaccessvalue(name) and name then
        if Aptechka.db.global.translitCyrillic then
            name = C_Intl.Transliterate(name, "Russian-Latin/BGN; Any-Latin; Latin-ASCII")
        end
        frame.state.name = utf8sub(name,1, AptechkaDB.profile.cropNamesLen) or "Unknown"
    else
        frame.state.name = name
    end
    frame.text1.text:SetText(frame.state.name)
    -- FrameSetJob(frame, config.UnitNameStatus, true, nil, frame.state.name, makeUnique())
end

function Aptechka.GetWidgetListRaw()
    local list = {}
    for slot in pairs(Aptechka.optional_widgets) do
        list[slot] = string.format("|cffbbbbbb%s|r",slot)--slot
    end
    for slot, opts in pairs(Aptechka.db.global.widgetConfig) do
        if config.DefaultWidgets[slot] then
            list[slot] = slot
        else
            list[slot] = string.format("|cff77ff77%s|r",slot)
        end
    end
    list["border"] = "border"
    list["healthColor"] = "HealthColor"
    list["mouseoverHighlight"] = "MouseoverHighlight"
    -- list["frameAlpha"] = "FrameAlpha"
    return list
end

function Aptechka.GetWidgetList()
    local list = Aptechka.GetWidgetListRaw()
    list["statusIcon"] = nil
    list["raidTargetIcon"] = nil
    -- list["roleIcon"] = nil
    list["debuffIcons"] = nil
    list["mindcontrol"] = nil
    -- list["unhealable"] = nil
    -- list["vehicle"] = nil
    -- list["text1"] = nil
    list["incomingCastIcon"] = nil
    list["floatingIcon"] = nil
    return list
end


function Aptechka:Reconfigure()
    if not self.isInitialized then return end
    if InCombatLockdown() then self.shouldReconfAFterCombat = true; return end
    self:ReconfigureProtected()
    self:ReconfigureUnprotected()
    self:ReconfigureAllWidgets()

    self:UpdateRaidIconsConfig()
    self:UpdateAggroConfig()
    self:UpdateIncomingCastsConfig()
end
function Aptechka:RefreshAllUnitsHealth()
    Aptechka:ForEachFrame(Aptechka.FrameUpdateHealth)
    Aptechka:ForEachFrame(function(frame, unit)
        Aptechka.FrameUpdatePower(frame, unit, "MANA")
    end)
end
function Aptechka.FrameUpdateUnitColor(frame, unit)
    Aptechka.FrameColorize(frame, unit)
    if not frame.power.disabled then
        Aptechka.FrameUpdatePowerColor(frame, unit, frame.power.powerType)
    end
end
function Aptechka:RefreshAllUnitsColors()
    Aptechka:ForEachFrame(Aptechka.FrameUpdateName)
    Aptechka:ForEachFrame(Aptechka.FrameUpdateUnitColor)
end

function Aptechka:ReconfigureAllWidgets()
    for widgetName in pairs(Aptechka.db.global.widgetConfig) do
        self:ReconfigureWidget(widgetName)
    end
end

function Aptechka:ReconfigureAuraSlot(slotName)
    Aptechka:ForEachFrame(function(frame, unit)
        local buffs = frame.BuffContainer
        local widgetOptions = Aptechka.db.global.auraSlots[slotName]
        if slotName == "bars" then
            local count = buffs:GetAuraGroupFrameCount(slotName)
            if count and count > 0 then
                for i = 1, count do
                    local auraButton = buffs:GetAuraGroupFrame(slotName, i)
                    if auraButton then
                        if auraButton:CanBeAccessedInContext() then
                            auraButton:Configure(widgetOptions)
                        else
                            print("Can not change Aura Slots during UI lockdown")
                            return
                        end
                    end
                end
            end
        else
            local auraButton = buffs:GetAuraSlotFrame(slotName)
            if auraButton then
                if auraButton:CanBeAccessedInContext() then
                    auraButton:Configure(widgetOptions)
                else
                    print("Can not change Aura Slots during UI lockdown")
                    return
                end
            end
        end
    end)
end

function Aptechka:ReconfigureWidget(widgetName)
    local gopts = Aptechka.db.global.widgetConfig[widgetName]
    local popts = Aptechka.db.profile.widgetConfig[widgetName]
    local reconfFunc = Aptechka.Widget[gopts.type].Reconf
    if reconfFunc then
        Aptechka:ForEachFrame(function(frame)
            local widget = frame[widgetName]
            if widget then
                reconfFunc(frame, widget, popts, gopts)
            end
        end)
    end
end

function Aptechka:ReconfigureUnprotected()
    self:UpdateUnprotectedUpvalues()
    for group, header in ipairs(group_headers) do
        for _, f in ipairs({ header:GetChildren() }) do
            f:ReconfigureUnitFrame()
            Aptechka:SafeCall("PostFrameUpdate", f)
        end
    end
    self:RefreshAllUnitsColors()
    self:RefreshAllUnitsHealth() -- Updates health with new settings fg/bg settings after switch
end
function Aptechka:UpdateUnprotectedUpvalues()
    ignoreplayer = config.incomingHealIgnorePlayer or false
    fgShowMissing = Aptechka.db.profile.fgShowMissing
    gradientHealthColor = Aptechka.db.profile.gradientHealthColor
    damageEffect = Aptechka.db.profile.damageEffect
    alphaOutOfRange = Aptechka.db.profile.alphaOutOfRange
end
function Aptechka:ReconfigureProtected()
    if InCombatLockdown() then self.shouldReconfAFterCombat = true; return end

    self:RepositionAnchors()
    self:UpdatePetGroupConfig()
    self:ReconfigureTestHeaders()

    local _scale = AptechkaDB.profile.scale or config.scale
    -- local strata = config.frameStrata or "LOW"
    -- self.initConfSnippet = self.makeConfSnippet(width, height, strata)
    for groupId, header in ipairs(group_headers) do
        local scale = _scale
        if header.isPetGroup then
            -- width = pixelperfect(AptechkaDB.profile.petwidth)
            -- height = pixelperfect(AptechkaDB.profile.petheight)
            scale = scale * AptechkaDB.profile.petScale
        end


        header:SetScale(scale)
        helpers.SetPixelPerfectScaleRegion(header)
        local width = pixelperfect(AptechkaDB.profile.width or config.width)
        local height = pixelperfect(AptechkaDB.profile.height or config.height)

        if header:CanChangeAttribute() then
            -- header:SetAttribute("frameWidth", width)
            -- header:SetAttribute("frameHeight", height)
            helpers.setAttributesWithoutResponse(header,
                            "frameWidth", width,
                            "frameHeight", height)

        end
        for _, f in ipairs({ header:GetChildren() }) do
            f:SetWidth(width)
            f:SetHeight(height)
            -- if apiLevel <= 3 then Aptechka:SetClassicClickcastAttributes(f) end
        end

        header:UpdateVisibility() -- checks if group is enabled in group filter
        if Aptechka.db.global.singleHeaderMode or header.isPetGroup then
            header:SetAttribute("groupFilter", Aptechka:GetGroupFilterAsString())
        end

        header:UpdateSortingMethod()
    end

    local unitGrowth = AptechkaDB.profile.unitGrowth or config.unitGrowth
    local groupGrowth = AptechkaDB.profile.groupGrowth or config.groupGrowth
    Aptechka:SetGrowth(group_headers, unitGrowth, groupGrowth)

    Aptechka:UpdateBorder()
end


function Aptechka.FrameUpdateHealPrediction(frame, unit)
    local healCalc = frame.health.healCalc
    UnitGetDetailedHealPrediction(unit, nil, healCalc)

    local incomingHeal = healCalc:GetIncomingHeals()
    frame.health.incoming:SetValue(incomingHeal)
end
function Aptechka.UNIT_HEAL_PREDICTION(self,event,unit)
    Aptechka:ForEachUnitFrame(unit, Aptechka.FrameUpdateHealPrediction)
end

local AbsorbBarDisable = function(f)
    f.absorbOverflow:Hide()
end
local AbsorbBarEnable = function(f)
    f.absorbOverflow:Show()
end
function Aptechka:UpdateAbsorbBarConfig()
    if Aptechka.db.global.disableAbsorbBar then
        self:ForEachFrame(AbsorbBarDisable)
    else
        self:ForEachFrame(AbsorbBarEnable)
        self:ForEachFrame(Aptechka.FrameUpdateAbsorb)
    end
end
function Aptechka.FrameUpdateAbsorb(frame, unit)
    local healCalc = frame.health.healCalc
    UnitGetDetailedHealPrediction(unit, nil, healCalc)

    local absorb, isOverabsorb = healCalc:GetDamageAbsorbs()
    frame.absorb:SetValue(absorb, 1)
    local unclampedAbsorb = healCalc:GetTotalDamageAbsorbs()
    frame.absorbOverflow:SetValue(unclampedAbsorb, 1)
    frame.absorbOverflow:SetAlphaFromBoolean(isOverabsorb, 1, 0)
end
function Aptechka.UNIT_ABSORB_AMOUNT_CHANGED(self, event, unit)
    Aptechka:ForEachUnitFrame(unit, Aptechka.FrameUpdateAbsorb)
end
function Aptechka.FrameUpdateHealAbsorb(frame, unit)
    local healCalc = frame.health.healCalc
    UnitGetDetailedHealPrediction(unit, nil, healCalc)

    local healAbsorb, isHealOverabsorb = healCalc:GetHealAbsorbs()
    frame.healabsorb:SetValue(healAbsorb, 1)
end
function Aptechka.UNIT_HEAL_ABSORB_AMOUNT_CHANGED(self, event, unit)
    Aptechka:ForEachUnitFrame(unit, Aptechka.FrameUpdateHealAbsorb)
end

local function GetForegroundSeparation(unit, showMissing)
    if showMissing then
        return UnitHealthPercent("player", false, CurveConstants.Reverse), UnitHealthPercent(unit)
    else
        return UnitHealthMissing(unit), UnitHealthPercent(unit)
    end
end

function Aptechka.FrameUpdateHealthMaxModifiersChanged(self, unit, event, mod)
    local healthMaxMod = GetUnitTotalModifiedMaxHealthPercent(unit)
    -- healthMaxMod = 0.25
    self.health.temploss:SetValue(healthMaxMod)

    self:ReanchorForTempLoss(healthMaxMod)
end
function Aptechka:UNIT_MAX_HEALTH_MODIFIERS_CHANGED(event, unit, mod)
    Aptechka:ForEachUnitFrame(unit, Aptechka.FrameUpdateHealthMaxModifiersChanged, event, mod)
end


function Aptechka.FrameUpdateHealthMax(self, unit, event)
    local hm = UnitHealthMax(unit)

    self.healabsorb:SetMinMaxValues(0, hm)
    self.absorb:SetMinMaxValues(0, hm)
    self.absorbOverflow:SetMinMaxValues(0, hm)
    self.health:SetMinMaxValues(0, hm)
    self.health.fade:SetMinMaxValues(0, hm)
    self.health.incoming:SetMinMaxValues(0, hm)
end
function Aptechka:UNIT_MAXHEALTH(event, unit)
    Aptechka:ForEachUnitFrame(unit, Aptechka.FrameUpdateHealthMax, event)
end

local healthTextCurve = C_CurveUtil.CreateCurve();
healthTextCurve:SetType(Enum.LuaCurveType.Step)
healthTextCurve:AddPoint(0.0, 1);
healthTextCurve:AddPoint(0.95, 0);
healthTextCurve:AddPoint(1.0, 0);

local function UpdateHealthForeground(self, health, healthMissing)
    if fgShowMissing then
        self.health:SetValue(healthMissing, 1)
        self.health.fade:SetValue(healthMissing)
    else
        self.health:SetValue(health)
        self.health.fade:SetValue(health, 1)
    end
end

function Aptechka.FrameUpdateHealth(self, unit, event)
    local healCalc = self.health.healCalc
    UnitGetDetailedHealPrediction(unit, nil, healCalc)
    local health = healCalc:GetCurrentHealth()
    local healthPercent = healCalc:GetCurrentHealthPercent()
    local healthMissing = healCalc:GetMissingHealth()
    local incomingHeal = healCalc:GetIncomingHeals()
    local absorb, isOverabsorb = healCalc:GetDamageAbsorbs()
    local healAbsorb, isHealOverabsorb = healCalc:GetHealAbsorbs()
    local unclampedAbsorb = healCalc:GetTotalDamageAbsorbs()

    -- self.health:SetValue(health)
    -- self.health.fade:SetValue(health, 1)
    UpdateHealthForeground(self, health, healthMissing)
    self.health.incoming:SetValue(incomingHeal)
    self.healabsorb:SetValue(healAbsorb)
    self.absorb:SetValue(absorb)
    self.absorbOverflow:SetValue(unclampedAbsorb)
    self.absorbOverflow:SetAlphaFromBoolean(isOverabsorb, 1, 0)

    -- self.healabsorb:SetValue(10000)
    -- self.absorb:SetValue(10000)

    --[[
    if enableLowHealthStatus then
        local old_perc = state.healthPercent or 1
        local wasLow = old_perc < 0.35
        local isLow = perc < 0.35
        if wasLow ~= isLow then
            FrameSetJob(self, config.LowHealthStatus, isLow)
        end
    end
    ]]


    local state = self.state
    -- state.healthPercent = perc

    local healthTextAlpha = UnitHealthPercent(unit, nil, healthTextCurve)
    FrameSetJob(self, config.HealthTextStatus, true, nil, healthMissing, healthPercent, healthTextAlpha)

    if not event then return end -- no death checks on CLH

    local isDead = UnitIsDeadOrGhost(unit) --or h == 0
    if isDead then
        FrameSetJob(self, config.AggroStatus, false)
        local isGhost = UnitIsGhost(unit)
        local deadorghost = isGhost and config.GhostStatus or config.DeadStatus
        Aptechka.FrameUpdateHealthColor(self, unit)
        FrameSetJob(self, deadorghost, true)
        FrameSetJob(self,config.HealthTextStatus, false )
        state.isDead = true
        state.isGhost = isGhost
        Aptechka.FrameUpdateDisplayPower(self, unit)
    elseif state.wasDead ~= isDead then
        state.isDead = nil
        state.isGhost = nil
        Aptechka.FrameUpdateHealthColor(self, unit)
        FrameSetJob(self, config.GhostStatus, false)
        FrameSetJob(self, config.DeadStatus, false)
        Aptechka.FrameUpdateDisplayPower(self, unit)
    end
    state.wasDead = isDead
end
function Aptechka.UNIT_HEALTH(self, event, unit)
    -- local beginTime1 = debugprofilestop();

    Aptechka:ForEachUnitFrame(unit, Aptechka.FrameUpdateHealth, event)

    -- local timeUsed1 = debugprofilestop();
    -- print("UNIT_HEALTH", timeUsed1 - beginTime1)
end

function Aptechka.FrameUpdateIncomingRes(frame, unit)
    FrameSetJob(frame, config.IncResStatus, UnitHasIncomingResurrection(unit), "RESURRECTION")
end
function Aptechka.INCOMING_RESURRECT_CHANGED(self, event, unit)
    Aptechka:ForEachUnitFrame(unit, Aptechka.FrameUpdateIncomingRes)
end

do
function Aptechka.FrameCheckPhase(frame, unit)
    --[[
    elseif HasIncomingSummon(unit) then
        local status = C_IncomingSummon.IncomingSummonStatus(unit);
        if(status == Enum.SummonStatus.Pending) then
            frame.centericon.texture:SetAtlas("Raid-Icon-SummonPending");
        elseif( status == Enum.SummonStatus.Accepted ) then
            frame.centericon.texture:SetAtlas("Raid-Icon-SummonAccepted");
        elseif( status == Enum.SummonStatus.Declined ) then
            frame.centericon.texture:SetAtlas("Raid-Icon-SummonDeclined");
        end
        frame.centericon.texture:SetTexCoord(0,1,0,1);
        frame.centericon:Show()
    ]]
    if not UnitIsPlayer(unit) then
        frame.phasedIcon:Hide()
    else
        if UnitPhaseReason(unit) then -- it's secret but nil check should work in combat
            frame.phasedIcon:Show()
        else
            frame.phasedIcon:Hide()
        end
    end
    -- frame.state.isPhased = isPhased
    -- FrameSetJob(frame, config.PhasedStatus, isPhased, "PHASED")
end
end

function Aptechka.UNIT_PHASE(self, event, unit)
    Aptechka:ForEachUnitFrame(unit, Aptechka.FrameCheckPhase)
end

function Aptechka.FrameUpdateMindControl(frame, unit)
    --[[
    -- local currentUnit = SecureButton_GetModifiedUnit(frame)
    local ownerUnit = SecureButton_GetUnit(frame)
    -- if a button is currently overridden by pet(vehicle) unit, it'll report as charmed
    -- so always using owner unit to check
    local isMindControlled = UnitIsCharmed(ownerUnit)

    FrameSetJob(frame, config.MindControlStatus, isMindControlled)
    ]]
end
function Aptechka:UpdateMindControl(unit)
    Aptechka:ForEachUnitFrame(unit, Aptechka.FrameUpdateMindControl)
end


local function WidgetStartTrace(widget, slot, frame, opts, ...)
    if not widget then
        widget = Aptechka:CreateDynamicWidget(frame, slot)
    end
    if widget then
        widget:StartTrace(opts, ...)
    end
end
local function FrameStartTrace(frame, unit, opts, ...)
    Aptechka:ForEachFrameOptsWidget(frame, opts, WidgetStartTrace, frame, opts, ...)
end
Aptechka.FrameStartTrace = FrameStartTrace

--[==[
local function FrameBumpAuraEvent(frame, unit, spellID)
    frame.auraEvents[spellID] = GetTime()
end
]==]

local function FrameLaunchFloatingIcon(frame, unit, spellID)
    local widget = frame.floatingIcon
    if not widget then
        widget = Aptechka:CreateDynamicWidget(frame, "floatingIcon")
    end
    if widget then
        widget:StartTrace(nil, spellID)
    end
end
--[[
function Aptechka:COMBAT_LOG_EVENT_UNFILTERED(event)
    local timestamp, eventType, hideCaster,
    srcGUID, srcName, srcFlags, srcFlags2,
    dstGUID, dstName, dstFlags, dstFlags2,
    spellID, spellName, spellSchool, amount, overhealing, absorbed, critical = CombatLogGetCurrentEventInfo()
    if enableTraceheals and bit_band(srcFlags, COMBATLOG_OBJECT_AFFILIATION_MINE) == COMBATLOG_OBJECT_AFFILIATION_MINE then
        local traceSpellID -- separate var so it wouldn't interfere with aura events below
        if spellID == 0 then
            traceSpellID = spellNameToID[spellName]
        else
            traceSpellID = spellID
        end
        local opts = traceheals[traceSpellID]
        if opts and eventType == "SPELL_HEAL" then
            if guidMap[dstGUID] and not opts.disabled then
                local minamount = opts.minamount
                if not minamount or amount > minamount then
                    local unit = guidMap[dstGUID]
                    Aptechka:ForEachUnitFrame(unit, FrameStartTrace, opts, traceSpellID)
                end
            end
        end
    end
    if enableAuraEvents and bit_band(dstFlags, COMBATLOG_OBJECT_AFFILIATION_UPTORAID) > 0 then
        if  eventType == "SPELL_AURA_APPLIED" or
            eventType == "SPELL_AURA_REFRESH" or
            eventType == "SPELL_AURA_APPLIED_DOSE"
        then
            local unit = guidMap[dstGUID]

            local spellIdOrName = spellID
            if spellID == 0 then
                spellIdOrName = spellName
            end
            Aptechka:ForEachUnitFrame(unit, FrameBumpAuraEvent, spellIdOrName)
        end
    end
    if enableFloatingIcon and buffGainWhitelist[spellID] then
        local spell = buffGainWhitelist[spellID]
        if spell.events[eventType] then
            local GUID = spell.target == "SRC" and srcGUID or dstGUID
            local unit = guidMap[GUID]
            local iconSpellID = spell.forceIcon or spellID
            if unit then
                Aptechka:ForEachUnitFrame(unit, FrameLaunchFloatingIcon, iconSpellID)
            end
        end
    end
end
]]

function Aptechka.UNIT_FACTION(self, event, unit)
    self:UpdateMindControl(unit)
end

function Aptechka.UNIT_FLAGS(self, event, unit)
    self:UpdateMindControl(unit)
    -- Not sure if UNIT_FLAGS fires on death changes
    Aptechka:ForEachUnitFrame(unit, Aptechka.FrameUpdateHealth, event)
end

function Aptechka:PLAYER_ENTERING_WORLD(event)
    self:CheckShouldAurasBeSecret()
    Aptechka:LayoutUpdate()

    self:ForEachFrame(Aptechka.FrameUpdateIncomingSummon)
end

function Aptechka:CINEMATIC_STOP(event)
    Aptechka:ForEachFrame(function(frame, unit)
        Aptechka.FrameUpdatePower(frame, unit, "ALTERNATE")
    end)
end


-- Workaround for a bug when frames disappear when zoning into the Maw
function Aptechka:UNIT_TARGETABLE_CHANGED(event)
    if not InCombatLockdown() then
        for i, hdr in ipairs(group_headers) do
            hdr:CycleAttribute()
        end
    end
end

function Aptechka.FrameUpdateIncomingSummon(frame, unit)
    if HasIncomingSummon(unit) then
        local status = C_IncomingSummon.IncomingSummonStatus(unit);
        if(status == Enum.SummonStatus.Pending) then
            FrameSetJob(frame, config.SummonPending, true)
        elseif( status == Enum.SummonStatus.Accepted ) then
            FrameSetJob(frame, config.SummonAccepted, true)
        elseif( status == Enum.SummonStatus.Declined ) then
            FrameSetJob(frame, config.SummonDeclined, true)
        end
    else
        FrameSetJob(frame, config.SummonPending, false)
        FrameSetJob(frame, config.SummonAccepted, false)
        FrameSetJob(frame, config.SummonDeclined, false)
    end
end
function Aptechka.INCOMING_SUMMON_CHANGED(self, event, unit)
    self:ForEachUnitFrame(unit, Aptechka.FrameUpdateIncomingSummon)
end

local afkPlayerTable = {}
function Aptechka.FrameUpdateAFK(frame, unit)
    --[[
    local guid = UnitGUID(unit)
    if UnitIsAFK(unit) then
        local startTime = afkPlayerTable[guid]
        if not startTime then
            startTime = GetTime()
            afkPlayerTable[guid] = startTime
        end

        FrameSetJob(frame, config.AwayStatus, true, "TIMER", startTime)
    else
        if guid then
            afkPlayerTable[guid] = nil
        end
        FrameSetJob(frame, config.AwayStatus, false)
    end
    ]]
end
function Aptechka.UNIT_AFK_CHANGED(self, event, unit)
    self:ForEachUnitFrame(unit, Aptechka.FrameUpdateAFK)
end
Aptechka.PLAYER_FLAGS_CHANGED = Aptechka.UNIT_AFK_CHANGED


local offlinePlayerTable = {}
function Aptechka.FrameUpdateConnection(frame, unit)
    local name = UnitGUID(unit)
    if not UnitIsConnected(unit) then
        if name then
            local startTime = offlinePlayerTable[name]
            if not startTime then
                startTime = GetTime()
                offlinePlayerTable[name] = startTime
            end
            FrameSetJob(frame, config.OfflineStatus, true, "TIMER", startTime)
        else
            FrameSetJob(frame, config.OfflineStatus, true)
        end
    else
        if name then
            offlinePlayerTable[name] = nil
        end
        FrameSetJob(frame, config.OfflineStatus, false)
    end
end
function Aptechka.UNIT_CONNECTION(self, event, unit)
    Aptechka:ForEachUnitFrame(unit, Aptechka.FrameUpdateConnection)
end

local function MakePowerHandlerForType(powerTypeIndex)
    return function(frame, unit, ptype)
        -- this one should abide by missing/inverted rules
        local power
        if fgShowMissing and not frame.power.disableInverted then
            power = UnitPowerMissing(unit, powerTypeIndex)
        else
            power = UnitPower(unit, powerTypeIndex)
        end
        frame.power:SetValue(power)
    end
end
local function MakeForcedPowerHandlerForType(powerTypeIndex)
    return function(frame, unit, ptype)
        -- this one always goes into one direction
        local power = UnitPower(unit, powerTypeIndex)
        frame.power:SetValue(power)
    end
end



-- local Enum_RunicPower = Enum.PowerType.RunicPower
-- local Enum_Alternate = Enum.PowerType.Alternate

-- local SpecialPowerTypeHandlers = {
--     RUNIC_POWER = function(frame, unit, ptype)
--         local powerMax = UnitPowerMax(unit, Enum_RunicPower)
--         local power = UnitPower(unit, Enum_RunicPower)
--         if not Aptechka:UnitIsTank(unit) then
--             return FrameSetJob(frame, config.RunicPowerStatus, false)
--         end
--         if power > 40 then
--             local p = power/powerMax
--             FrameSetJob(frame, config.RunicPowerStatus, true, "PROGRESS", power, powerMax, p)
--         else
--             FrameSetJob(frame, config.RunicPowerStatus, false)
--         end
--     end,
--     ALTERNATE = function(frame, unit, ptype)
--         local powerMax = UnitPowerMax(unit, Enum_Alternate)
--         local power = UnitPower(unit, Enum_Alternate)
--         if power > 0 then
--             local p = power/powerMax
--             FrameSetJob(frame, config.AltPowerStatus, true, "PROGRESS", power, powerMax, p)
--         else
--             FrameSetJob(frame, config.AltPowerStatus, false)
--         end
--     end,
-- }
local PowerTypeHandlers = {
    MANA = MakePowerHandlerForType(Enum.PowerType.Mana),
    RAGE = MakeForcedPowerHandlerForType(Enum.PowerType.Rage),
    FOCUS = MakePowerHandlerForType(Enum.PowerType.Focus),
    ENERGY = MakePowerHandlerForType(Enum.PowerType.Energy),
    RUNIC_POWER = MakeForcedPowerHandlerForType(Enum.PowerType.RunicPower),
    FURY = MakeForcedPowerHandlerForType(Enum.PowerType.Fury),
    PAIN = MakeForcedPowerHandlerForType(Enum.PowerType.Fury), -- Pain was merged with Fury in DF
    INSANITY = MakeForcedPowerHandlerForType(Enum.PowerType.Insanity),
    LUNAR_POWER = MakeForcedPowerHandlerForType(Enum.PowerType.LunarPower),
    MAELSTROM = MakeForcedPowerHandlerForType(Enum.PowerType.Maelstrom),
}

function Aptechka.FrameUpdatePower(frame, unit, ptype)
    -- local special = SpecialPowerTypeHandlers[ptype]
    -- if special then special(frame, unit, ptype) end
    if not ptype then
        ptype = frame.power.powerType
    end

    if ptype == frame.power.powerType then
        local handler = PowerTypeHandlers[ptype]
        if handler then handler(frame, unit, ptype) end
    end
end
function Aptechka.UNIT_POWER_UPDATE(self, event, unit, ptype)
    Aptechka:ForEachUnitFrame(unit, Aptechka.FrameUpdatePower, ptype)
end

function Aptechka.FrameUpdatePowerMax(frame, unit, ptype)
    if not ptype then
        ptype = frame.power.powerType
    end
    if ptype == frame.power.powerType then
        local currentPowerTypeIndex = frame.power.powerTypeIndex
        local powerMax = UnitPowerMax(unit, currentPowerTypeIndex)
        frame.power:SetMinMaxValues(0, powerMax)
    end
end
function Aptechka.UNIT_MAXPOWER(self, event, unit, ptype)
    Aptechka:ForEachUnitFrame(unit, Aptechka.FrameUpdatePowerMax, ptype)
end

do
    local healerClasses = {
        PRIEST = true,
        DRUID = true,
        SHAMAN = true,
        PALADIN = true,
        MONK = true,
        EVOKER = true,
    }
    local showHybridMana = true
    function Aptechka.FrameUpdateDisplayPower(frame, unit)
        local pindex, pname = UnitPowerType(unit)
        local _, unitClass = UnitClass(unit)
        if issecretvalue(unitClass) then unitClass = "UNKNOWN" end

        local showPowerTypesTank = Aptechka.db.profile.showPowerTypesTank
        local showPowerTypesDamage = Aptechka.db.profile.showPowerTypesDamage

        local showPowerBar = config.allowedPowerTypes[pname]
        if showPowerTypesTank then
            showPowerBar = showPowerBar or config.allowedPowerTypesTank[pname]
        end
        if showPowerTypesDamage then
            showPowerBar = showPowerBar or config.allowedPowerTypesDamage[pname]
        end
        if isMainline then
            if not healerClasses[unitClass] and pname == "MANA" then showPowerBar = false end
        end
        if isForever and not showPowerBar then
            if showHybridMana and healerClasses[unitClass] then
                pindex, pname = 0, "MANA"
                showPowerBar = true
            end
        end

        if UnitIsDeadOrGhost(unit) then
            showPowerBar = false
        end

        if showPowerBar then
            frame.power:OnPowerTypeChange(pname, false)
            frame.power.powerType = pname
            frame.power.powerTypeIndex = pindex
        else
            frame.power:OnPowerTypeChange(pname, true)
            frame.power.powerType = "NONE"
            frame.power.powerTypeIndex = nil
        end
        Aptechka.FrameUpdatePowerColor(frame, unit, frame.power.powerType)
    end
end

-- Aux function for GUI
function Aptechka.FrameUpdateDisplayPowerAndRefresh(frame, unit)
    Aptechka.FrameUpdateDisplayPower(frame, unit)
    Aptechka.FrameUpdatePowerMax(frame, unit)
    Aptechka.FrameUpdatePower(frame, unit)
end

function Aptechka.UNIT_DISPLAYPOWER(self, event, unit)
    self:ForEachUnitFrame(unit, Aptechka.FrameUpdateDisplayPower)
    self:ForEachUnitFrame(unit, Aptechka.FrameUpdatePowerMax)
    self:ForEachUnitFrame(unit, Aptechka.FrameUpdatePower)
end

function Aptechka.FrameOnEnteredVehicle(frame, unit)
    if not frame.vehicleUnit then
        local vehicleUnit = SecureButton_GetModifiedUnit(frame) -- grabbing the correct vehicle unit, we can only do it now in UNIT_ENTERED_VEHICLE
        local ownerUnit = SecureButton_GetUnit(frame)
        if unit ~= vehicleUnit then
            frame.ownerUnit = ownerUnit --original unit
            frame.vehicleUnit = vehicleUnit

            local vehicleGUID = UnitGUID(vehicleUnit)
            if not issecretvalue(vehicleGUID) then
                frame.guid = UnitGUID(vehicleUnit)
                if frame.guid then guidMap[frame.guid] = vehicleUnit end
            end

            --print(">>> Swapping", ownerUnit, ">>", vehicleUnit)
            Aptechka:AddFrameToUnitRoster(frame, vehicleUnit)
            Aptechka:RemoveFrameFromUnitRoster(frame, ownerUnit)

            -- Set in vehicle status
            Aptechka.FrameCheckRoles(frame, ownerUnit)
            -- UnitFrameUtil.UpdateUnitFrameRoleIcon in there checks for
            -- UnitInVehicle(unitToken) and UnitHasVehicleUI(unitToken) to switch roleIcon to vehicle
            -- but UnitInVehicle at this point is still false so it always fails when it's needed
            -- So i'll just manually do what it's supposed to here
            frame.roleIcon:SetAtlas("RaidFrame-Icon-Vehicle")
            frame.roleIcon:SetWidth(13)
            frame.roleIcon:Show()
            -- FrameSetJob(frame, config.InVehicleStatus,true)
            -- print("UnitInVehicle(unitToken) and UnitHasVehicleUI(unitToken):", UnitInVehicle(ownerUnit), UnitHasVehicleUI(ownerUnit))
            -- Update unitframe for the new vehicle unit
            Aptechka.FrameUpdateHealthMax(frame, vehicleUnit)
            Aptechka.FrameUpdateHealth(frame, vehicleUnit)
            Aptechka.FrameUpdateDisplayPower(frame, unit)
            Aptechka.FrameUpdatePowerMax(frame, unit)
            Aptechka.FrameUpdatePower(frame, unit)
            Aptechka.FrameUpdateAbsorb(frame, vehicleUnit)
            Aptechka.FrameUpdateHealAbsorb(frame, vehicleUnit)
            Aptechka.FrameCheckPhase(frame, vehicleUnit)
            Aptechka.FrameUpdateIncomingRes(frame, vehicleUnit)
            Aptechka.FrameScanAuras(frame, vehicleUnit)

            -- Aptechka.FrameUpdateMindControl(frame, vehicleUnit) -- pet unit will be marked as 'charmed'

            -- Except class color, it's still tied to owner
            Aptechka.FrameColorize(frame, ownerUnit)
            frame.BuffContainer:SetUnit(vehicleUnit)
            frame.DebuffContainer:SetUnit(vehicleUnit)
        end
    end
end
function Aptechka.UNIT_ENTERED_VEHICLE(self, event, unit)
    Aptechka:ForEachUnitFrame(unit, Aptechka.FrameOnEnteredVehicle)
end



-- This is getting called from [unithasvehicleui] conditional attribute change, not UNIT_EXITED_VEHICLE event
function Aptechka.FrameOnExitedVehicle(frame, unit)
    local vehicleUnit = frame.vehicleUnit
    if not vehicleUnit then return end
    local owner = frame:GetAttribute("unit") -- SecureButton_GetUnit wouldn't work here

    -- Restore owner unit in the roster, delete vehicle unit
    Aptechka:RemoveFrameFromUnitRoster(frame, frame.vehicleUnit)
    Aptechka:AddFrameToUnitRoster(frame, owner)
    frame.ownerUnit = nil
    frame.vehicleUnit = nil

    local ownerGUID = UnitGUID(owner)
    if not issecretvalue(ownerGUID) then
        frame.guid = UnitGUID(ownerGUID)
        if frame.guid then guidMap[frame.guid] = owner end
    end

    -- Remove vehicle status
    -- FrameSetJob(frame, config.InVehicleStatus,false)
    Aptechka.FrameCheckRoles(frame, owner)
    -- Update unitframe back to owner's unit health, etc.
    Aptechka.FrameUpdateHealthMax(frame, owner)
    Aptechka.FrameUpdateHealth(frame, owner)
    Aptechka.FrameUpdateDisplayPower(frame, owner)
    Aptechka.FrameUpdatePowerMax(frame, owner)
    Aptechka.FrameUpdatePower(frame, owner)
    Aptechka.FrameUpdateAbsorb(frame, owner)
    Aptechka.FrameUpdateHealAbsorb(frame, owner)
    Aptechka.FrameScanAuras(frame, owner)
    frame.BuffContainer:SetUnit(owner)
    frame.DebuffContainer:SetUnit(owner)
    -- Aptechka.FrameUpdateMindControl(frame, owner)
end

--[[
local function FrameUpdateRangeAlpha(frame, unit)
    local wasInRange = frame[1]
    local isInRange = AptechkaUnitInRange(unit)
    if wasInRange ~= isInRange then
        FrameSetJob(frame, config.RangeStatus, not isInRange, "OUTOFRANGE", alphaOutOfRange)
        frame[1] = isInRange
    end
end
local function FrameResetRangeAlpha(frame, unit)
    local wasInRange = frame[1]
    local isInRange = true
    if wasInRange ~= isInRange then
        FrameSetJob(frame, config.RangeStatus, not isInRange, "OUTOFRANGE", alphaOutOfRange)
        frame[1] = isInRange
    end
end
]]
local function FrameUpdateRangeAlpha(frame, unit)
    local inRange = AptechkaUnitInRange(unit)
    frame:SetAlphaFromBoolean(inRange, 1, alphaOutOfRange)
    frame.health.fade:SetAlphaFromBoolean(inRange, 1, 0)
end
local function FrameResetRangeAlpha(frame, unit)
    frame:SetAlpha(1)
    frame.health.fade:SetAlpha(1)
end
--Range check
Aptechka.OnRangeUpdate = function (self, time)

    --[[
    if enableStagger then
        Aptechka:UpdateStagger()
    end
    ]]

    if not IsInGroup() then --UnitInRange returns false when not grouped
        Aptechka:ForEachFrame(FrameResetRangeAlpha)
        return
    end

    if (RosterUpdateOccured) then
        if RosterUpdateOccured + 3 < GetTime() then
            if not InCombatLockdown() then
                RosterUpdateOccured = nil

                for i,hdr in pairs(group_headers) do
                    hdr:CycleAttribute()
                end
            end
        end
    end

    Aptechka:ForEachFrame(FrameUpdateRangeAlpha)
end

--Aggro
function Aptechka:UpdateAggroConfig()
    if not config.AggroStatus then return end
    if AptechkaDB.profile.showAggro then
        self:RegisterEvent("UNIT_THREAT_SITUATION_UPDATE")
    else
        self:UnregisterEvent("UNIT_THREAT_SITUATION_UPDATE")

        if self.isInitialized then
            self:ForEachFrame(function(frame)
                FrameSetJob(frame, config.AggroStatus, false)
            end)
        end
    end
end
function Aptechka.FrameUpdateThreat(frame, unit)
    local sit = UnitThreatSituation(unit)
    if sit and sit > 1 then
        FrameSetJob(frame, config.AggroStatus, true)
    else
        FrameSetJob(frame, config.AggroStatus, false)
    end
end
function Aptechka.UNIT_THREAT_SITUATION_UPDATE(self, event, unit)
    Aptechka:ForEachUnitFrame(unit, Aptechka.FrameUpdateThreat)
end

function Aptechka.UNIT_SPELLCAST_SENT(self, event, unit, targetName, lineID, spellID)
    if unit ~= "player" or not targetName then return end
    LastCastTargetName = string.match(targetName, "(.+)-") or targetName
    LastCastSentTime = GetTime()
end

do
local SpellFailedErrorMessages = {
    [SPELL_FAILED_LINE_OF_SIGHT] = true,
    [SPELL_FAILED_FIZZLE] = true,
    [SPELL_FAILED_BAD_TARGETS] = true, -- Invalid target
    -- [SPELL_FAILED_INTERRUPTED_COMBAT] = true, -- res interrupted by combat probably
    -- [SPELL_FAILED_INTERRUPTED] = true,
    -- [SPELL_FAILED_OUT_OF_RANGE] = true,
    [SPELL_FAILED_NOPATH] = true,
}
function Aptechka.UI_ERROR_MESSAGE(self, event, errcode, errtext)
    if SpellFailedErrorMessages[errtext] then
        if Aptechka.currentMouseoverFrame then
            local frame = Aptechka.currentMouseoverFrame
            local unit = frame.unit
            Aptechka:ForEachUnitFrame(unit, FrameStartTrace, config.LOSStatus)
        elseif Aptechka.previousTarget then
            local unit = Aptechka.previousTarget
            Aptechka:ForEachUnitFrame(unit, FrameStartTrace, config.LOSStatus)
        end
    end
end
end

function Aptechka.FrameUpdateStagger(frame, unit)
    local currentStagger = UnitStagger(unit)
    if not currentStagger then
        return FrameSetJob(frame, config.StaggerStatus, false)
    end
    local maxHP = UnitHealthMax(unit)
    local staggerPercent = currentStagger/maxHP
    frame.state.stagger = staggerPercent
    FrameSetJob(frame, config.StaggerStatus, currentStagger > 0, nil, staggerPercent)
end
function Aptechka:UpdateStagger()
    for unit in pairs(staggerUnits) do
        Aptechka:ForEachUnitFrame(unit, Aptechka.FrameUpdateStagger)
    end
end

local roleCoords = {
    TANK = { 0, 19/64, 22/64, 41/64 },
    HEALER = { 20/64, 39/64, 1/64, 20/64 },
}
function Aptechka.FrameCheckRoles(self, unit )
    local role = UnitGroupRolesAssigned(unit)
    if UnitFrameUtil and UnitFrameUtil.UpdateUnitFrameRoleIcon then
        UnitFrameUtil.UpdateUnitFrameRoleIcon(self)
    else
        if canaccessvalue(role) then
            self.roleIcon:SetTexture("Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES")
            local coords = roleCoords[role]
            if coords then
                self.roleIcon:SetTexCoord(unpack(roleCoords[role]))
                self.roleIcon:SetShown(true)
            end
        else
            self.roleIcon:Hide()
        end
    end

    local isLeader = UnitIsGroupLeader(unit)
    if canaccessvalue(isLeader) then
        FrameSetJob(self, config.LeaderStatus, isLeader, "LEADER")
    end

    if canaccessvalue(role) then
        local isRaidMaintank = GetPartyAssignment("MAINTANK", unit)
        local isTankRoleAssigned = role == "TANK"
        local isAnyTank = isRaidMaintank or isTankRoleAssigned
        if Aptechka.db.global.enableRoles and config.MainTankStatus then
            FrameSetJob(self, config.MainTankStatus, isAnyTank)
        end
    end


    --[=[
    local isRaidMaintank = GetPartyAssignment("MAINTANK", unit) -- gets updated on GROUP_ROSTER_UPDATE and PLAYER_ROLES_ASSIGNED
    local isTankRoleAssigned = UnitGroupRolesAssigned(unit) == "TANK"
    --[[
    if unit == "player" then
        local spec = GetSpecialization()
        local specRole = GetSpecializationRole(spec)
        if specRole == "TANK" then
            isTankRoleAssigned = true
        end
    end
    ]]
    local isAnyTank = isRaidMaintank or isTankRoleAssigned

    -- if isAnyTank and select(2, UnitClass(unit)) == "MONK" then
    --     staggerUnits[unit] = true
    --     enableStagger = true
    -- elseif staggerUnits[unit] then
    --     staggerUnits[unit] = nil
    --     enableStagger = next(staggerUnits) ~= nil
    --     FrameSetJob(self, config.StaggerStatus, false)
    -- end

    if Aptechka.db.global.enableRoles and config.displayRoles and config.MainTankStatus then
        FrameSetJob(self, config.MainTankStatus, isAnyTank)
    end

    if Aptechka.db.global.enableRoles and config.displayRoles then
        local isLeader = UnitIsGroupLeader(unit)
        local role = UnitGroupRolesAssigned(unit)

        FrameSetJob(self, config.LeaderStatus, isLeader, "LEADER")
        if config.AssistStatus then
            local isAssistant = UnitIsGroupAssistant(unit)
            FrameSetJob(self, config.AssistStatus, isAssistant)
        end

        if role == "HEALER" or role == "TANK" then
            FrameSetJob(self, config.RoleStatus, true, "ROLE", role)
        else
            FrameSetJob(self, config.RoleStatus, false)
        end
    end
    ]=]
end

function Aptechka:PLAYER_ROLES_ASSIGNED()
    Aptechka:ForEachFrame(Aptechka.FrameCheckRoles)
end

function Aptechka:CheckShouldAurasBeSecret()
    local wasAurasSecret = isAurasSecret
    isAurasSecret = C_Secrets.ShouldAurasBeSecret() or UnitAffectingCombat("player")
    if not showRaidBuffs then
        isAurasSecret = true
    end
    if wasAurasSecret ~= isAurasSecret then
        if isAurasSecret then
            self:UnregisterEvent("UNIT_AURA")
            Aptechka:ForEachFrame(Aptechka.FrameClearUnsafeAuras)
        else
            self:RegisterEvent("UNIT_AURA")
            Aptechka:ForEachFrame(Aptechka.FrameScanAuras)
        end
    end
end


function Aptechka:UpdateAuraContainersSpells()
    if isAurasSecret then
        self.shouldUpdateAuraContainers = true
        return
    else
        self.shouldUpdateAuraContainers = nil
        -- print("Updating containers")
        Aptechka:ForEachFrame(function(frame, unit)
            frame.BuffContainer:SetAuraGroupCandidateFilters("bars", {
                includeSpellIDs = Aptechka:GetSpellsForAuraSlot("bars")
            })
            frame.BuffContainer:SetAuraSlotCandidateFilters("bar4", {
                includeSpellIDs = Aptechka:GetSpellsForAuraSlot("bar4")
            })
            frame.BuffContainer:SetAuraSlotCandidateFilters("Protective", {
                includeSpellIDs = Aptechka:GetSpellsForAuraSlot("Protective")
            })
            frame.BuffContainer:SetAuraSlotCandidateFilters("ActiveMitigation", {
                includeSpellIDs = Aptechka:GetSpellsForAuraSlot("ActiveMitigation")
            })
        end)
    end
end


function Aptechka.PLAYER_REGEN_DISABLED(self,event)
    self:CheckShouldAurasBeSecret()
    if showRaidBuffs then
        --[=[
        Aptechka:ForEachFrame(function(frame, unit)
            frame.BuffContainer:SetAuraSlotFilterString("raidBuff1", "HELPFUL|RAID_IN_COMBAT")
            frame.BuffContainer:SetAuraSlotFilterString("raidBuff2", "HELPFUL|RAID_IN_COMBAT")
        end)
        ]=]
    end
end
function Aptechka.PLAYER_REGEN_ENABLED(self,event)
    self:CheckShouldAurasBeSecret()
    if showRaidBuffs then
        --[=[
        Aptechka:ForEachFrame(function(frame, unit)
            frame.BuffContainer:SetAuraSlotFilterString("raidBuff1", "HELPFUL") --|RAID
            frame.BuffContainer:SetAuraSlotFilterString("raidBuff2", "HELPFUL") --|RAID
        end)
        ]=]
    end

    if self.shouldUpdateAuraContainers then
        self:UpdateAuraContainersSpells()
    end

    if self.shouldReconfAFterCombat then
        self:LayoutUpdate()
        self:Reconfigure()
        self.shouldReconfAFterCombat = nil
    end
end

function Aptechka:UpdateRangeChecker()
    local spec = GetSpecialization() or 1
    if config.UnitInRangeFunctions and config.UnitInRangeFunctions[spec] then
        uir = UnitInRange
    else
        uir = UnitInRange
    end
end

function Aptechka.GROUP_ROSTER_UPDATE(self,event,arg1)
    RosterUpdateOccured = GetTime()

    Aptechka:UpdateBorder()

    --raid autoscaling
    Aptechka:LayoutUpdate()
    Aptechka:ForEachFrame(Aptechka.FrameCheckRoles)
end


function Aptechka:OnRoleChanged()
    if not InCombatLockdown() then
        -- Will switch profile immediately if possible
        Aptechka:LayoutUpdate()
    else
        -- Reconfigure in combat does nothing, but schedules LayoutUpdate and Reconf on combat exit
        Aptechka:Reconfigure()
    end
end
do
    local currentRole
    function Aptechka:SPELLS_CHANGED()
        Aptechka:UpdateRangeChecker()
        Aptechka:ForEachUnitFrame("player", Aptechka.FrameCheckRoles)
        -- enableLowHealthStatus = IsPlayerSpell(265259)

        local role = self:GetSpecRole()
        if role ~= currentRole then
            self:OnRoleChanged()
            currentRole = role
        end
    end
end

function Aptechka:GetCurrentGroupType()
    local _, instanceType = GetInstanceInfo()
    -- if math.random(2) == 1 then return "arena" end
    if instanceType == "arena" then
        return "arena"
    elseif IsInRaid() then
        local numMembers = GetNumGroupMembers()
        if numMembers > 30 then
            return "fullRaid"
        elseif numMembers > 22 then
            return "bigRaid"
        elseif numMembers > 10 then
            return "mediumRaid"
        elseif numMembers > 5 then
            return "smallRaid"
        else
            return "party"
        end
    elseif IsInGroup() then
        local numMembers = GetNumGroupMembers()
        if numMembers > 1 then
            return "party"
        else
            return "solo"
        end
    else
        return "solo"
    end
end

function Aptechka.LayoutUpdate(self)
    if not self.db.global.enableProfileSwitching then return end
    local numMembers = GetNumGroupMembers()
    local spec = GetSpecialization()
    local role = self:GetSpecRole()
    local groupType = self:GetCurrentGroupType()
    if groupType == "solo" then numMembers = 1 end

    local newProfileName = self.db.global.profileSelection[role][groupType]
    if Aptechka.ProfileLogicFunc then
        local _, class = UnitClass("player")
        local customProfileSelection = Aptechka:SafeCall("ProfileLogicFunc", newProfileName, role, class, groupType, numMembers)
        if customProfileSelection then
            if self.db.profiles[customProfileSelection] then
                newProfileName = customProfileSelection
            else
                Aptechka:Print(string.format("Profile '%s' doesn't exist", customProfileSelection))
            end
        end
    end

    self.db:SetProfile(newProfileName)
end

--raid icons
function Aptechka:UpdateRaidIconsConfig()
    if not Aptechka.db.profile.showRaidIcons then
        Aptechka:ForEachFrame(function(self) self.raidicon:Hide() end)
        Aptechka:UnregisterEvent("RAID_TARGET_UPDATE")
    else
        Aptechka:RAID_TARGET_UPDATE()
        Aptechka:RegisterEvent("RAID_TARGET_UPDATE")
    end
end

function Aptechka.FrameUpdateRaidTarget(frame, unit)
    local index = GetRaidTargetIndex(unit)
    if index then
		SetRaidTargetIconTexture(frame.raidicon.texture, index)
		frame.raidicon:Show()
	else
		frame.raidicon:Hide()
	end
end
function Aptechka.RAID_TARGET_UPDATE(self, event)
    if not AptechkaDB.profile.showRaidIcons then return end
    Aptechka:ForEachFrame(Aptechka.FrameUpdateRaidTarget)
end

function Aptechka:ForEachFrame(func)
    for unit, frames in pairs(Roster) do
        for frame in pairs(frames) do
            func(frame, unit)
        end
    end
end

function Aptechka:ForEachUnitFrame(unit, func, ...)
    local frames = Roster[unit]
    if not frames then return end
    for frame in pairs(frames) do
        func(frame, unit, ...)
    end
end

function Aptechka:UpdateTargetStatusConfig()
    if not self.db.global.enableTargetStatus then
        Aptechka:ForEachFrame(function(self) SetJob(self, config.TargetStatus, false) end)
        Aptechka:UnregisterEvent("PLAYER_TARGET_CHANGED")
        -- Aptechka:ForEachFrame(function(self) SetJob(self, config.FocusStatus, false) end)
        -- Aptechka:UnregisterEvent("PLAYER_FOCUS_CHANGED")
    else
        Aptechka:PLAYER_TARGET_CHANGED()
        Aptechka:RegisterEvent("PLAYER_TARGET_CHANGED")
        -- Aptechka:PLAYER_FOCUS_CHANGED()
        -- Aptechka:RegisterEvent("PLAYER_FOCUS_CHANGED")
    end
end
--Target Indicator
function Aptechka.PLAYER_TARGET_CHANGED(self, event)
    local newTargetUnit
    -- UnitGUID is secret when the unit isn't player-controlled or in the party/raid
    if not issecretvalue(UnitGUID("target")) then
        if UnitInParty("target") or UnitInRaid("target") or UnitIsUnit("target", "player") then
            newTargetUnit = guidMap[UnitGUID("target")]
        end
    end
    if newTargetUnit and Roster[newTargetUnit] then
        SetJob(Aptechka.previousTarget, config.TargetStatus, false)
        SetJob(newTargetUnit, config.TargetStatus, true)
        Aptechka.previousTarget = newTargetUnit
    else
        if Aptechka.previousTarget then
            SetJob(Aptechka.previousTarget, config.TargetStatus, false)
            Aptechka.previousTarget = nil
        end
    end
end
function Aptechka.PLAYER_FOCUS_CHANGED(self, event)
    local newFocusUnit = guidMap[UnitGUID("focus")]
    if newFocusUnit and Roster[newFocusUnit] then
        SetJob(Aptechka.previousFocus, config.FocusStatus, false)
        SetJob(newFocusUnit, config.FocusStatus, true)
        Aptechka.previousFocus = newFocusUnit
    else
        SetJob(Aptechka.previousFocus, config.FocusStatus, false)
    end
end

-- Readycheck
function Aptechka.FrameReadyCheckConfirm(frame, unit)
    local status = GetReadyCheckStatus(unit)
    local opts
    if status == 'ready' then
        FrameSetJob(frame, config.RCWaiting, false)
        FrameSetJob(frame, config.RCReady, true, "READY_CHECK", status)
    elseif status == 'notready' then
        FrameSetJob(frame, config.RCWaiting, false)
        FrameSetJob(frame, config.RCNotReady, true, "READY_CHECK", status)
    elseif status == 'waiting' then
        FrameSetJob(frame, config.RCWaiting, true, "READY_CHECK", status)
    else
        return Aptechka.FrameReadyCheckFinished(frame, unit)
    end
end
function Aptechka.FrameReadyCheckFinished(frame, unit)
    FrameSetJob(frame, config.RCReady, false)
    FrameSetJob(frame, config.RCNotReady, false)
    FrameSetJob(frame, config.RCWaiting, false)
end
function Aptechka:READY_CHECK(event)
    Aptechka:ForEachFrame(Aptechka.FrameReadyCheckConfirm)
end
function Aptechka:READY_CHECK_CONFIRM(event, unit)
    Aptechka:ForEachUnitFrame(unit, Aptechka.FrameReadyCheckConfirm)
end
function Aptechka:READY_CHECK_FINISHED(event)
    Aptechka:ForEachFrame(Aptechka.FrameReadyCheckFinished)
end

--applying UnitButton color


function Aptechka.FrameUpdateHealthColor(frame, unit)
    local profile = Aptechka.db.profile
    local r,g,b
    if UnitIsDeadOrGhost(unit) then
        r,g,b = 0.05,0.05,0.05
    elseif not UnitIsConnected(unit) then
        r,g,b = 0.5,0.5,0.5
    else
        r,g,b = frame.state.classcolor:GetRGB()
    end
    local r2,g2,b2 = r,g,b
    if profile.useCustomBackgroundColor then
        r2,g2,b2 = unpack(profile.customBackgroundColor)
    end

    local mulFG = profile.fgColorMultiplier or 1
    local mulBG = profile.bgColorMultiplier or 0.2

    if fgShowMissing then
        frame.healabsorb:SetStatusBarColor(r,g,b, 0.6)
    else
        frame.healabsorb:SetStatusBarColor(0,0,0, 1)
    end
    frame.health:SetStatusBarColor(r*mulFG, g*mulFG, b*mulFG, 1)
    frame.health.bg:SetVertexColor(r2*mulBG, g2*mulBG, b2*mulBG, profile.bgAlpha)

end

function Aptechka.FrameUpdatePowerColor(frame, unit, powerType)
    local r,g,b
    local showPowerTypeColors = true
    local profile = Aptechka.db.profile
    if showPowerTypeColors and (powerType ~= "MANA" and powerType ~= "NONE") then
        local c = PowerBarColor[powerType] -- Blizzard UI Global
        r,g,b = c.r, c.g, c.b
    else
        r,g,b = unpack(profile.powerColor)
    end

    local mulFG = profile.fgColorMultiplier or 1
    local mulBG = profile.bgColorMultiplier or 0.2
    -- if fgShowMissing and not frame.power.disableInverted then
    frame.power:SetStatusBarColor(r*mulFG, g*mulFG, b*mulFG, 1)
    frame.power.bg:SetVertexColor(r*mulBG, g*mulBG, b*mulBG, profile.bgAlpha)
end
function Aptechka.FrameColorize(frame, unit)
    -- if gradientHealthColor then
        -- frame.health:SetColor
        -- state.healthColor1 = profile.healthColor1
        -- end

        -- state.gradientHealthColor = profile.gradientHealthColor
        -- if profile.gradientHealthColor then
        --     state.healthColor2 = profile.healthColor2
        --     state.healthColor3 = profile.healthColor3
        -- end
    -- else
        local hdr = frame:GetParent()
        local profile = Aptechka.db.profile

        local _,class = UnitClass(unit)
        if not class then class = "DRUID" end
        local color = C_ClassColor.GetClassColor(class)

        if hdr.isPetGroup then
            color = CreateColor(unpack(profile.petColor))
        end
        frame.state.classcolor = color

        Aptechka.FrameUpdateHealthColor(frame, unit)

        frame.text1.text:SetTextColor(color.r, color.g, color.b)
    -- end
end

function Aptechka.Colorize(self, event, unit)
    Aptechka:ForEachUnitFrame(unit, Aptechka.FrameColorize)
end


local has_unknowns = true
local UNKNOWNOBJECT = UNKNOWNOBJECT


--[[
function Aptechka:RemoveFrameFromFullRoster(frame)
    for rosterUnit, frames in pairs(Roster) do
        if frames[frame] then
            print ("Removing frame", frame:GetName(), rosterUnit, "=>", unit)
            frames[frame] = nil
        end
    end
end
]]

function Aptechka:RemoveFrameFromUnitRoster(frame, unit)
    local frames = Roster[unit]
    if not frames then return end
    if frames[frame] then
        frames[frame] = nil
        return frame
    end
end
function Aptechka:AddFrameToUnitRoster(frame, unit)
    local frames = Roster[unit]
    if not frames then
        frames = {}
        Roster[unit] = frames
    end
    frames[frame] = true
    return true
end

local function updateUnitButton(self, unit)
    local owner = unit
    local state = self.state


    -- For whatever reason SecureButton_GetUnit or GetModfiedUnit don't work in OnAttrChanged handlers

    -- Why Roster is nested:
    -- Basically because of vehicles. There'll be a moment
    -- when 2 different frames will be assigned to a single 'pet' unit

    -- These checks protect the frame from remapping back from vehicle swap
    -- by a random group header update.
    -- And also when vehicle swap itself happens it jiggles the unit attribute
    -- First sets it to nil, then back to the owner unit, always owner unit
    -- Only then UNIT_ENTERING_VEHICLE and UNIT_ENTERED_VEHICLE events happen, same with exit
    -- So it's ok on entering, but when the frame is in a swapped state on Exiting and it randomly nils it that will cause problems

    local isInVehicle = self:GetAttribute("state-vehicleui") == "vehicle"

    if isInVehicle then -- which means the frame is in the swapped state
        if unit == self.ownerUnit then -- GH update for owner unit
            -- unit = self.ownerUnit
            -- owner = self.ownerUnit
            return -- we don't need it re-updating
        elseif unit == self.vehicleUnit then -- GH update is for the pet(vehicle) unit
            -- owner = self.ownerUnit
            return -- not sure if this actually happens but we can skip it too
        elseif unit == nil then
            return -- also skipping random nils, while swapped
            -- In theory it could be a legit nil, if unit gets removed from raid in a vehicle, but that's just gonna be a rare bug
        end
    end

    -- Each group header updates sequentially after GUILD_ROSTER_UPDATE, from 1 to 8
    -- Units tho can be in any order due to sorting and raid groups
    -- When something about unit order changes, it could happen that first new frame was associated with a unit
    -- But then the old frame is either hidden or updated with another unit
    -- And if was hidden, you can't just Roster[oldframe.unit] = nil,
    -- because this unit could already be using a different frame

    -- Removing frames that no longer associated with this unit from Roster
    for roster_unit, frames in pairs(Roster) do
        if frames[self] and (  self:GetAttribute("unit") ~= roster_unit   ) then
            -- print ("Removing frame", self:GetName(), roster_unit, "=>", self:GetAttribute("unit"))
            frames[self] = nil
        end
    end

    -- Header hidden the frame and unit is nil
    if not unit then return end

    local name, realm = UnitName(owner)
    if canaccessvalue(name) and name == UNKNOWNOBJECT or name == nil then
        has_unknowns = true
    end

    self.unit = unit
    Aptechka:AddFrameToUnitRoster(self, unit)

    self.guid = UnitGUID(unit)
    if self.guid then guidMap[self.guid] = unit end
    for guid, gunit in pairs(guidMap) do
        if not Roster[gunit] or guid ~= UnitGUID(gunit) then guidMap[guid] = nil end
    end

    Aptechka.FrameColorize(self, owner)
    self.state.nameFull = name
    Aptechka.FrameUpdateName(self, owner)

    -- HealthBar color update needs some unique value to force update
    if #self > 0 then
        self[1] = -1 -- reset range state to undefined
    end
    state.wasDead = nil
    Aptechka.FrameUpdateDisplayPower(self, unit)
    Aptechka.FrameUpdatePowerMax(self, unit)
    Aptechka.FrameUpdatePower(self, unit)
    Aptechka.FrameUpdateHealthMax(self, unit)
    Aptechka.FrameUpdateHealth(self, unit)
    Aptechka.FrameUpdateAbsorb(self, unit)
    Aptechka.FrameUpdateHealAbsorb(self, unit)
    Aptechka.FrameUpdateHealPrediction(self, unit)
    Aptechka.FrameUpdateHealthMaxModifiersChanged(self, unit)
    Aptechka.FrameUpdateConnection(self, owner)
    Aptechka.FrameUpdateIncomingSummon(self, owner)
    Aptechka.FrameScanAuras(self, unit)

    if AptechkaDB.global.showAFK then
        Aptechka.FrameUpdateAFK(self, owner)
    end
    Aptechka.FrameCheckPhase(self, unit)
    Aptechka.FrameUpdateIncomingRes(self, unit)
    Aptechka.FrameReadyCheckConfirm(self, unit)
    Aptechka.FrameUpdateThreat(self, unit)
    Aptechka.FrameUpdateMindControl(self, unit)
    Aptechka:RAID_TARGET_UPDATE()
    Aptechka.FrameCheckRoles(self, unit)
    Aptechka.FrameUpdateHealPrediction(self, unit)
    self.BuffContainer:SetUnit(unit)
    self.DebuffContainer:SetUnit(unit)

    if isInVehicle then
        Aptechka.FrameOnEnteredVehicle(self, owner)
    end
end

local delayedUpdateTimer = C_Timer.NewTicker(5, function()
    if has_unknowns then
        has_unknowns = false
        -- updateUnitButton may change has_unknowns back to true
        Aptechka:ForEachFrame(updateUnitButton)
    end
end)

-- For testing
function Aptechka:ShakeUnitButtons()
    Aptechka:ForEachFrame(updateUnitButton)
end


local function OnVehicleUpdate(frame, newstate)
    if newstate == "novehicle" then
        Aptechka.FrameOnExitedVehicle(frame)
    end
end

--UnitButton initialization
local OnAttributeChanged = function(self, attrname, newstate)
    -- if attrname == "statehidden" then return end
    -- if self:GetName():find("NugRaid[2-9]") then return end
    -- print("AttrChanged", attrname, newstate)
    if attrname == "unit" then
        updateUnitButton(self, newstate)
    end
    if attrname == "state-vehicleui" then
        OnVehicleUpdate(self, newstate)
    end
end


local AptechkaHeader = {}
helpers.AptechkaHeader = AptechkaHeader
function AptechkaHeader.MakePoints(prv_group, notreverse, unitGrowth, groupGrowth)
        local p1, p2
        local xgap = 0
        local ygap = AptechkaDB.profile.groupGap or config.groupGap
        local point, direction = reverse(unitGrowth or config.unitGrowth)
        local grgrowth = groupGrowth or (notreverse and reverse(config.groupGrowth) or config.groupGrowth)
        -- print(point, direction, grgrowth)
        if grgrowth == "TOP" then
            if direction == "VERTICAL" then point = "" end
            p1 = "BOTTOM"..point; p2 = "TOP"..point;
        elseif grgrowth == "BOTTOM" then
            if direction == "VERTICAL" then point = "" end
            p2 = "BOTTOM"..point; p1 = "TOP"..point
            ygap = -ygap
        elseif grgrowth == "RIGHT" then
            if direction == "HORIZONTAL" then point = "" end
            p1 = point.."LEFT"; p2 = point.."RIGHT"
            xgap, ygap = ygap, xgap
        elseif grgrowth == "LEFT" then
            if direction == "HORIZONTAL" then point = "" end
            p2 = point.."LEFT"; p1 = point.."RIGHT"
            xgap, ygap = -ygap, xgap
        end
        return p1, prv_group, p2, xgap, ygap
end
function AptechkaHeader.Disable(hdr)
    hdr:SetAttribute("showRaid", false)
    hdr:SetAttribute("showParty", false)
    hdr:SetAttribute("showSolo", false)
end
function AptechkaHeader.Enable(hdr)
    local groupID = hdr:GetID()
    hdr:SetAttribute("showRaid", AptechkaDB.profile.showRaid)
    if groupID >= 2 and groupID <= 8 then
        hdr:SetAttribute("showParty", false)
        hdr:SetAttribute("showSolo", false)
    else
        hdr:SetAttribute("showParty", AptechkaDB.profile.showParty)
        hdr:SetAttribute("showSolo", AptechkaDB.profile.showSolo)
    end
end
function AptechkaHeader:CycleAttribute() -- This is a way to force update on group header
    local showSolo = self:GetAttribute("showSolo")
    self:SetAttribute("showSolo", not showSolo)
    self:SetAttribute("showSolo", showSolo)
end
function AptechkaHeader.UpdateVisibility(header)
    local groupId = header:GetID()
    local groupEnabled = Aptechka:IsGroupEnabled(groupId)
    if header.isPetGroup then groupEnabled = Aptechka.db.profile.petGroup end
    if groupEnabled then
        header:Enable()
    else
        header:Disable()
    end
end

local function MakeUnitGapOffsets(unitGrowth)
    local xgap = AptechkaDB.profile.unitGap or config.unitGap
    local ygap = AptechkaDB.profile.unitGap or config.unitGap
    local unitgr = reverse(unitGrowth)
    if unitgr == "RIGHT" then
        xgap = -xgap
    elseif unitgr == "TOP" then
        ygap = -ygap
    end
    return xgap, ygap
end
function AptechkaHeader.UpdatePoints(hdr, unitGrowth, groupGrowth, maxGroupsInRow, prevRowIndex)
    local groupIndex = hdr:GetID()

    local anchorpoint = Aptechka:GetAnchorpointFromDirections(unitGrowth, groupGrowth)

    local xgap, ygap = MakeUnitGapOffsets(unitGrowth)

    local groupRowGrowth = unitGrowth
    local reverseUnitGrowth, unitDirection = reverse(unitGrowth)
    local reverseGroupGrowth, groupDirection = reverse(groupGrowth)
    -- Group Growth within a single row is typically the same as unit growth, but
    -- if for some reason both directions are on the same axis we use the other axis
    if unitDirection == groupDirection then
        groupRowGrowth = groupDirection == "VERTICAL" and "RIGHT" or "TOP"
    end

    if Aptechka.db.global.singleHeaderMode or hdr.isPetGroup then
        hdr:SetAttribute("columnSpacing", AptechkaDB.profile.unitGap)
        hdr:SetAttribute("unitsPerColumn", 5*maxGroupsInRow)
        local columnAnchorPoint = reverseGroupGrowth
        if hdr.isPetGroup and not Aptechka.db.profile.petGroupAnchorEnabled then
            columnAnchorPoint = groupGrowth
        end
        hdr:SetAttribute("columnAnchorPoint", columnAnchorPoint) -- the anchor point of each new column (ie. use LEFT for the columns to grow to the right)
        -- point attr controls unit growth: SetPoint(LEFT, prevButton or hdr, reverse(LEFT), xOffset, yOffset)
        -- columnAnchorPoint controls group/column growth: SetPoint(BOTTOM, prevColumnButton1, reverse(BOTTOM), 0, yOffset)
    end
    -- group header doesn't clear points when attribute value changes
    -- so it's important to manually clear them before setting the last attribte that affects what points are set
    for _,button in ipairs{ hdr:GetChildren() } do
        button:ClearAllPoints()
    end
    hdr:SetAttribute("point", reverseUnitGrowth)
    hdr:SetAttribute("xOffset", xgap)
    hdr:SetAttribute("yOffset", ygap)

    hdr:ClearAllPoints()
    if groupIndex == 1 then
        hdr:SetPoint(anchorpoint, anchors[1], reverse(anchorpoint),0,0)
    elseif hdr.isPetGroup then
        if Aptechka.db.profile.petGroupAnchorEnabled then
            hdr:SetPoint(anchorpoint, anchors[2], reverse(anchorpoint),0,0)
        else
            hdr:SetPoint(AptechkaHeader.MakePoints(group_headers[1], nil, unitGrowth, reverseGroupGrowth))
        end
    else
        if groupIndex >= prevRowIndex + maxGroupsInRow then
            local prevRowHeader = group_headers[prevRowIndex]
            hdr:SetPoint(AptechkaHeader.MakePoints(prevRowHeader, nil, unitGrowth, groupGrowth))
            prevRowIndex = groupIndex
        else
            local prevHeader = group_headers[groupIndex-1]
            hdr:SetPoint(AptechkaHeader.MakePoints(prevHeader, nil, groupGrowth, groupRowGrowth))
        end
    end

    return prevRowIndex
end

function AptechkaHeader:UpdateSortingMethod()
    -- setAttributesWithoutResponse skips OnAttrChanged callback
    if Aptechka.db.profile.sortMethod == "ROLE" then
        -- if apiLevel <= 2 then -- Roles are in Classic Era now
        --     helpers.setAttributesWithoutResponse(self,
        --                     "groupingOrder", "MAINTANK,MAINASSIST",
        --                     "groupBy", "ROLE")
        -- else
            helpers.setAttributesWithoutResponse(self,
                                "groupingOrder", "TANK,HEALER,DAMAGER,NONE",
                                "groupBy", "ASSIGNEDROLE")
        -- end
        self:SetAttribute("sortMethod", "INDEX")
    elseif Aptechka.db.profile.sortMethod == "NAME" then
        helpers.setAttributesWithoutResponse(self,
                            "groupingOrder", nil,
                            "groupBy", nil)
        self:SetAttribute("sortMethod", "NAME")
    elseif Aptechka.db.profile.sortMethod == "CLASS" then
        helpers.setAttributesWithoutResponse(self,
                                "groupingOrder", "WARRIOR,DEATHKNIGHT,DEMONHUNTER,PALADIN,DRUID,MONK,SHAMAN,PRIEST,HUNTER,ROGUE,WARLOCK,MAGE",
                                "groupBy", "CLASS")
        self:SetAttribute("sortMethod", "INDEX")
    else --if Aptechka.db.global.sortMethod == "NONE" then
        helpers.setAttributesWithoutResponse(self,
                            "groupingOrder", nil,
                            "groupBy", nil)
        self:SetAttribute("sortMethod", "INDEX")
    end
end

function Aptechka:GetGroupFilterAsString()
    local t = {}
    for i=1,8 do
        if Aptechka:IsGroupEnabled(i) then
            table.insert(t, i)
        end
    end
    return table.concat(t, ",")
end

function Aptechka:GetMaxGroupEnabled()
    for i=8,1,-1 do
        if helpers.CheckBit(self.db.profile.groupFilter, i) then
            return i
        end
    end
end
function Aptechka:IsGroupEnabled(id)
    return helpers.CheckBit(self.db.profile.groupFilter, id)
end
function Aptechka:GroupFilterSet(id, state)
    local filterBits = self.db.profile.groupFilter
    if state then
        self.db.profile.groupFilter = helpers.SetBit(filterBits, id)
    else
        self.db.profile.groupFilter = helpers.UnsetBit(filterBits, id)
    end
end
function Aptechka.CreateHeader(self,group,petgroup)
    local frameName = "NugRaid"..group

    local HeaderTemplate = petgroup and "SecureGroupPetHeaderTemplate" or "SecureGroupHeaderTemplate"
    local f = CreateFrame("Button",frameName, UIParent, HeaderTemplate)

    f:SetFrameStrata("BACKGROUND")

    -- NugRaidUnitButtonTemplate is SecureUnitButtonTemplate with precreated 2 AuraContainers
    f:SetAttribute("template", "NugRaidUnitButtonTemplate, SecureHandlerStateTemplate, SecureHandlerEnterLeaveTemplate, PingableUnitFrameTemplate")
    if(Clique) then
        SecureHandlerSetFrameRef(f, 'clickcast_header', Clique.header)
    end

    local xgap, ygap = MakeUnitGapOffsets(AptechkaDB.profile.unitGrowth)
    local reverseUnitGrowth = reverse(AptechkaDB.profile.unitGrowth)

    if petgroup then
        f.isPetGroup = true
        f:SetAttribute("isPetHeader", true)
    end
    if Aptechka.db.global.singleHeaderMode or f.isPetGroup then
        f:SetAttribute("maxColumns", 8 )
        f:SetAttribute("unitsPerColumn", 5)
        f:SetAttribute("columnSpacing", AptechkaDB.profile.unitGap)
        local groupGrowth = AptechkaDB.profile.groupGrowth
        local columnAnchorPoint = reverse(groupGrowth)
        if f.isPetGroup and not Aptechka.db.profile.petGroupAnchorEnabled then
            columnAnchorPoint = groupGrowth
        end
        f:SetAttribute("columnAnchorPoint", columnAnchorPoint)
    end

    f:SetID(group)
    Mixin(f, AptechkaHeader)

    f:SetAttribute("point", reverseUnitGrowth)
    f:SetAttribute("xOffset", xgap)
    f:SetAttribute("yOffset", ygap)

    if Aptechka.db.global.singleHeaderMode or f.isPetGroup then
        f:SetAttribute("groupFilter", Aptechka:GetGroupFilterAsString())
    else
        f:SetAttribute("groupFilter", group)
    end
    f:UpdateSortingMethod()
    --our group header doesn't really inherits SecureHandlerBaseTemplate

    f:UpdateVisibility()
    f:SetAttribute("showPlayer", true)
    f.SetupFrame = Aptechka.SetupFrame
    f:SetAttribute("initialConfigFunction", self.initConfSnippet)

    local width = pixelperfect(AptechkaDB.profile.width or config.width)
    local height = pixelperfect(AptechkaDB.profile.height or config.height)
    local scale = AptechkaDB.profile.scale or config.scale
    if f.isPetGroup then
        -- width = pixelperfect(AptechkaDB.profile.petwidth)
        -- height = pixelperfect(AptechkaDB.profile.petheight)
        scale = scale * AptechkaDB.profile.petScale
    end
    f:SetAttribute("frameWidth", width)
    f:SetAttribute("frameHeight", height)
    f:SetScale(scale)
    helpers.SetPixelPerfectScaleRegion(f)

    -- f:SetAttribute("auraContainerTemplate", "CustomAuraContainerTemplate") -- not using it because we have to use 2 separate containers from UnitButtonTemplate
    f:SetAttribute('_initialAttributeNames', '_onenter,_onleave,refreshUnitChange,_onstate-vehicleui')
    f:SetAttribute('_initialAttribute-_onenter', [[
        local snippet = self:GetAttribute('clickcast_onenter')
        if(snippet) then self:Run(snippet) end
        self:CallMethod("onenter")
    ]])
    f:SetAttribute('_initialAttribute-_onleave', [[
        local snippet = self:GetAttribute('clickcast_onleave')
        if(snippet) then self:Run(snippet) end
        self:CallMethod("onleave")
    ]])

    --[[
    f:SetAttribute('_initialAttribute-_onmousedown', [==[
        print("OnMouseDown", self:GetName(), button)
        if (button == "RightButton") then
            self:SetAttribute("mouselook", "started")
        end
        --self:CallMethod("onMouseDown", button)
    ]==])
    f:SetAttribute('_initialAttribute-_onmouseup', [==[
        print("OnMouseUp", self:GetName(), button)
        if (button == "RightButton") then
            self:SetAttribute("mouselook", "stopped")
        end
        --self:CallMethod("onMouseUp")
    ]==])
    ]]
    -- refreshUnitChange is a secure Snippet calleed by SecureGroupHeaderTemplate when it sets a new unit
    -- but it doesn't fire when unit becomes nil
    f:SetAttribute('_initialAttribute-refreshUnitChange', [[
        local unit = self:GetAttribute('unit')
        if(unit) then
            RegisterStateDriver(self, 'vehicleui', '[@' .. unit .. ',unithasvehicleui]vehicle; novehicle')
        else
            UnregisterStateDriver(self, 'vehicleui')
        end
    ]])
    f:SetAttribute('_initialAttribute-_onstate-vehicleui', [[
        local unit = self:GetAttribute('unit')
        if(newstate == 'vehicle' and unit and UnitPlayerOrPetInRaid(unit) and not UnitTargetsVehicleInRaidUI(unit)) then
            self:SetAttribute('toggleForVehicle', false)
        else
            self:SetAttribute('toggleForVehicle', true)
        end
    ]])

    -- Buttons will be created after Show
    f:Show()

    return f
end

do -- this function supposed to be called from layout switchers
    function Aptechka:SetGrowth(headers, unitGrowth, groupGrowth)

        local anchorpoint = self:GetAnchorpointFromDirections(unitGrowth, groupGrowth)

        local xgap, ygap = MakeUnitGapOffsets(unitGrowth)

        local maxGroupsInRow = self.db.profile.groupsInRow

        local numGroups = #headers

        local isPetGroupGrowthOverride = self.db.profile.petGroupAnchorEnabled

        local groupIndex = 1
        local prevRowIndex = 1

        while groupIndex <= numGroups do
            local hdr = headers[groupIndex]

            if hdr.isPetGroup and isPetGroupGrowthOverride then
                -- pet group is always on the last index 9 so it's fine to overwrite normal unit growth at this point
                unitGrowth = self.db.profile.petUnitGrowth
                groupGrowth = self.db.profile.petGroupGrowth
            end

            prevRowIndex = hdr:UpdatePoints(unitGrowth, groupGrowth, maxGroupsInRow, prevRowIndex)

            groupIndex = groupIndex + 1
        end
    end
end

function Aptechka:GetAnchorpointFromDirections(unitGrowth, groupGrowth)
    local ug = unitGrowth
    local gg = groupGrowth
    local rug, ud = reverse(ug)
    local rgg, gd = reverse(gg)
    if ud == gd then return rug
    elseif gd == "VERTICAL" and ud == "HORIZONTAL" then return rgg..rug
    elseif ud == "VERTICAL" and gd == "HORIZONTAL" then return rug..rgg
    end
end

function Aptechka:GetSpecRole()
    local spec = GetSpecialization()
    local role = GetSpecializationRole(spec)
    if role ~= "HEALER" then role = "DAMAGER" end
    return role
end

function Aptechka:RepositionAnchors()
    local anchorTable, san

    -- Main Anchor
    anchorTable = self.db.profile
    anchors[1].san = anchorTable
    san = anchorTable
    anchors[1]:ClearAllPoints()
    anchors[1]:SetPoint(san.point,UIParent,san.point,san.x,san.y)

    -- Pet Group Anchor
    anchorTable = self.db.profile.petGroupAnchor
    anchors[2].san = anchorTable
    san = anchorTable
    anchors[2]:ClearAllPoints()
    anchors[2]:SetPoint(san.point,UIParent,san.point,san.x,san.y)
    if not self.db.profile.petGroupAnchorEnabled then
        anchors[2]:Hide()
    end
end

function Aptechka.CreateAnchor(self, num)
    local f = CreateFrame("Frame","NugRaidAnchor"..num,UIParent)
    f:SetFrameStrata("HIGH")

    f:SetHeight(24)
    f:SetWidth(24)

    -- While the toplevel draggable frame has high strata to avoid becoming unreachable,
    -- this texture frame should appear below the unitframes
    local tf = CreateFrame("Frame", nil, f)
    tf:SetFrameStrata("BACKGROUND")
    tf:SetAllPoints(f)

    local t = tf:CreateTexture(nil,"BACKGROUND", nil, -5)
    t:SetAtlas("ShipMissionIcon-Bonus-Map")
    t:SetDesaturated(true)
    t:SetVertexColor(0.8, 0.8, 0.8)
    t:SetSize(30, 30)
    t:SetPoint("CENTER", tf, "CENTER", 8, 8)

    local t2 = tf:CreateTexture(nil,"BACKGROUND", nil, -4)
    t2:SetAtlas("hud-microbutton-communities-icon-notification")
    t2:SetSize(12, 12)
    t2:SetVertexColor(1, 0.5, 0.5)
    t2:SetPoint("CENTER", t, "CENTER", 0,0)

    f:RegisterForDrag("LeftButton")
    f:EnableMouse(true)
    f:SetMovable(true)

    anchors[num] = f
    f:Hide()

    f:SetScript("OnDragStart",function(self) self:StartMoving() end)
    f:SetScript("OnDragStop",function(self)
        self:StopMovingOrSizing();
        _,_, self.san.point, self.san.x, self.san.y = self:GetPoint(1)
    end)
end

local onenter = function(self)
    if self.OnMouseEnterFunc then self:OnMouseEnterFunc() end
    Aptechka.currentMouseoverFrame = self
    if AptechkaDB.global.enableMouseoverStatus then
        FrameSetJob(self, config.MouseoverStatus, true)
    end
    if AptechkaDB.global.disableTooltip or UnitAffectingCombat("player") then return end
    local unit = self:GetAttribute("unit")
    if unit and UnitExists(unit) then
        GameTooltip_SetDefaultAnchor(GameTooltip, self)
        GameTooltip:SetUnit(unit)
        GameTooltip:Show()
    end
end
local onleave = function(self)
    if self.OnMouseLeaveFunc then self:OnMouseLeaveFunc() end
    Aptechka.currentMouseoverFrame = nil
    FrameSetJob(self, config.MouseoverStatus, false)
    GameTooltip:Hide()
end

do
    local errorhandler = function(err)
        print("|cffff7777Aptechka Userconfig Error:|r")
        print(err)
    end
    function Aptechka:SafeCall(func, ...)
        if Aptechka[func] then
            local ok, ret = xpcall(Aptechka[func], errorhandler, ...)
            if ok then
                return ret
            else
                Aptechka[func] = nil
            end
        end
    end
    local errorhandler2 = function(err)
        print("|cffff7777Aptechka Error:|r")
        print(err)
    end
    function Aptechka:SafeCallDirect(func, ...)
        if func then
            local ok, ret = xpcall(func, errorhandler2, ...)
            if ok then
                return ret
            end
        end
    end
end

function Aptechka.SetupFrame(header, frameName)
    local f = _G[frameName]

    if #f == 0 then -- just placing any value into table's array part to use for range state
        table.insert(f, -1)
    end

    local width = pixelperfect(AptechkaDB.profile.width or config.width)
    local height = pixelperfect(AptechkaDB.profile.height or config.height)
    if header.isPetGroup then
        -- width = pixelperfect(AptechkaDB.profile.petwidth)
        -- height = pixelperfect(AptechkaDB.profile.petheight)
    end
    if InCombatLockdown() then
        Aptechka:ReconfigureProtected()
    end

    if not InCombatLockdown() then
        f:SetSize(width, height)
        -- if apiLevel <= 3 then Aptechka:SetClassicClickcastAttributes(f) end
    end

    f.onenter = onenter
    f.onleave = onleave

    f.pingIconFrame:SetGUIDMatch(function(guid)
        return f.guid == guid
    end)

    if AptechkaDB.global.RMBClickthrough then
        -- Another way of doing this:
        -- f:RegisterForClicks("AnyUp", "RightButtonDown")
        -- And then in button setup
        -- self:SetAttribute("type2","macro")
        -- self:SetAttribute("macrotext2", "/script MouselookStart()"
        -- But click on mouse down screws up unit's menu
        -- And using OnMouseDown allows it to still work with Clique, only breaking the nomodifier-RMB bind

        f:SetScript("OnMouseDown", function(self, button)
            if not IsModifierKeyDown() then
                if button == "RightButton" then
                    MouselookStart()
                -- elseif LMBClickThrough and button == "LeftButton" then
                --     MouselookStart()
                end
            end
        end)

        -- f:SetScript("OnMouseUp", function(self, button)
        --     print(GetTime(), "OnMouseUp", self:GetName(), button)
        --     if RMBClickthrough and button == "RightButton" then
        --         if (IsMouselooking()) then MouselookStop() end
        --     elseif LMBClickThrough and button == "LeftButton" then
        --         if (IsMouselooking()) then MouselookStop() end
        --     end
        -- end)
    end

    f.state = {
        widgets = {}
    }
    local state = f.state

    f.activeAuras = {}
    -- f.auraEvents = {}

    config.GridSkin(f)
    if Aptechka.db.global.disableAbsorbBar then
        AbsorbBarDisable(f)
    end
    f:ReconfigureUnitFrame()
    Aptechka:SafeCall("PostFrameCreate", f)
    Aptechka:SafeCall("PostFrameUpdate", f)

    f.self = f
    f.HideFunc = f.HideFunc or Aptechka.DummyFunction

    if config.disableManaBar or not f.power then
        Aptechka:UnregisterEvent("UNIT_POWER_UPDATE")
        Aptechka:UnregisterEvent("UNIT_MAXPOWER")
        Aptechka:UnregisterEvent("UNIT_DISPLAYPOWER")
        if f.power and f.power.OnPowerTypeChange then f.power:OnPowerTypeChange("MANA", true) end
        f.power = nil
    end

    f:HookScript("OnAttributeChanged", OnAttributeChanged)
end


local updateTable = function(tbl, ...)
    local numArgs = select("#", ...)
    local isChanged = false
    for i=1, numArgs do
        local newVal = select(i, ...)
        if issecretvalue(newVal) or tbl[i] ~= newVal then
            tbl[i] = newVal
            isChanged = true
        end
    end
    return isChanged
end

local jobSortFunc = function(a,b)
    local ap = a.job.priority or 80
    local bp = b.job.priority or 80
    if ap == bp then
        if not a[3] then return false end
        if not b[3] then return true end
        return a[3] > b[3] -- expirationTime
    else
        return ap > bp
    end
end


local function OrderedHashMap_Add(t, dataID, job, ...)
    local existingIndex = t[dataID]
    if existingIndex then
        local existingData = t[existingIndex]
        if not existingData then -- apparently this can happen
            local newData = { ... }
            newData.job = job
            t[existingIndex] = newData
            local isChanged = true
            return isChanged
        end

        local isChanged = updateTable(existingData, ...)
        if not isChanged then
            return false
        end
        -- print(dataID, "table update")
    else
        local newData = { ... }
        newData.job = job
        tinsert(t, newData)
        -- print(dataID, "new table")
    end

    tsort(t, jobSortFunc)

    -- check if after sorting with overwritten data job remained in the same place
    if not existingIndex or t[existingIndex].job.name ~= dataID then
        -- print("Updating hash part")
        for i=1, #t do
            local id = t[i].job.name
            t[id] = i
        end
    end
    return true
end

local function OrderedHashMap_Remove(t, dataID)
    local existingIndex = t[dataID]
    if existingIndex then
        tremove(t, existingIndex)
        t[dataID] = nil
        tsort(t, jobSortFunc)
        for i=1, #t do
            local id = t[i].job.name
            t[id] = i
        end
        return true
    end
    return false
end

local lastDeadAssignmentError = 0
function Aptechka:PrintDeadAssignmentWarning(slot, statusName)
    if GetTime() - lastDeadAssignmentError > 120 then
        Aptechka:Print(string.format("Widget '%s' called by '%s' doesn't exist. Use |cff88ff99/apt purge|r to clear dead assignments and reload UI.", slot, statusName))
        lastDeadAssignmentError = GetTime()
    end
end

local AssignToSlot = function(frame, opts, enabled, slot, contentType, ...)
    -- if widgetSet and not widgetSet[slot] then return end

    local widget = frame[slot]
    local state = frame.state

    if not widget then
        if not enabled then return end
        widget = Aptechka:CreateDynamicWidget(frame, slot)
        if not widget then
            Aptechka:PrintDeadAssignmentWarning(slot, opts.name)
            return
        end
    end

    local widgetState = state.widgets[widget]
    if not widgetState then
        widgetState = {}
        state.widgets[widget] = widgetState
    end


    -- short exit if disabling auras on already empty widget
    if not widget.currentJob and enabled == false then return end

    local jobName = opts.name
    if not jobName then return end

    if enabled then
        contentType = contentType or jobName
        local isChanged = OrderedHashMap_Add(widgetState, jobName, opts, contentType, ...)
        if not isChanged then
            -- print("|cff55ff55    Quitting|r", frame:GetName(), jobName, contentType, ...)
            -- If job was already assigned and it's args are the same as the new ones
            return
        -- else
            -- print("|cff55ff55Accept Change|r", frame:GetName(), jobName, contentType, ...)
        end

        if contentType == "AURA" and opts.realID and not opts.isMissing then
            frame.activeAuras[opts.realID] = opts
        end
    else
        local isChanged = OrderedHashMap_Remove(widgetState, jobName)
        if not isChanged then
            -- print("|cffff5555    Quitting|r", frame:GetName(), jobName, contentType, ...)
            return
        -- else
            -- print("|cffff5555Accept Change|r", frame:GetName(), jobName, contentType, ...)
        end
    end


    local currentJobData = widgetState[1]
    if currentJobData then
        widget.previousJob = widget.currentJob
        widget.currentJob = currentJobData.job -- important that it's before SetJob

        if widget ~= frame then -- Taint if :Show() protected unitbutton frame
            widget:Show()
            -- Quick solution to avoid widget state problems while it is disabled
            -- State is still fully updated, just the widget is not being displayed
            if widget.disabled then widget:Hide(); return end
        end
        widget:SetJob(currentJobData.job, state, unpack(currentJobData))
    else
        if widget ~= frame then widget:Hide() end
        widget.previousJob = widget.currentJob
        widget.currentJob = nil
    end

end
Aptechka.AssignToSlot = AssignToSlot

-- Partially duplicates the function above, used to refresh widget after trace animation override
function Aptechka:UpdateWidget(frame, widget)
    local state = frame.state
    local widgetState = state.widgets[widget]
    if not widgetState and widget ~= frame then
        widget:Hide()
        return
    end

    local currentJobData = widgetState[1]
    if currentJobData then
        widget.previousJob = widget.currentJob
        widget.currentJob = currentJobData.job -- important that it's before SetJob

        if widget ~= frame then
            widget:Show()
            if widget.disabled then widget:Hide(); return end
        end
        if widget.SetJob then
            widget:SetJob(currentJobData.job, state, unpack(currentJobData))
        end
    else
        if widget ~= frame then widget:Hide() end
        widget.previousJob = widget.currentJob
        widget.currentJob = nil
    end
end

--[[
function Aptechka:UpdateWidgetByName(frame, slotName)
    local widget = frame[slotName]
    if widget then
        self:UpdateWidget(frame, widget)
    end
end

function Aptechka:EnumWidgets()
    return pairs(Aptechka.db.global.widgetConfig)
end

function Aptechka:UpdateAllWidgets()
    Aptechka:ForEachFrame(function(frame, unit)
        for widgetName in self:EnumWidgets() do
            Aptechka:UpdateWidgetByName(frame, widgetName)
        end
    end)
end
]]

-- Clears and reapplies a job with the same args, used in statau list for dynamic updates
function Aptechka:ReapplyJob(opts)
    assert(opts)
    Aptechka:ForEachFrame(function(frame, unit)
        local args = Aptechka:GetJobArgs(frame, opts)
        if args then
            Aptechka.FrameSetJob(frame, opts, false)
            Aptechka.FrameSetJob(frame, opts, true, unpack(args))
        end
    end)
end


-- Doubles as a check whether a job is active
function Aptechka:GetJobArgs(frame, opts)
    if opts.assignto then
        for slot, slotEnabled in pairs(opts.assignto) do
            if slotEnabled then
                local widget = frame[slot]
                local state = frame.state
                local widgetState = state.widgets[widget]
                if not widgetState or not widgetState[opts.name] then
                    return nil
                end

                local index = widgetState[opts.name]
                return widgetState[index]
            end
        end
    end
end

function Aptechka.FrameSetJob(frame, opts, enabled, ...)
    if opts and opts.assignto then
        for slot, slotEnabled in pairs(opts.assignto) do
            if slotEnabled then
                AssignToSlot(frame, opts, enabled, slot, ...)
            end
        end
    end
end
FrameSetJob = Aptechka.FrameSetJob


local FSJProxy = function(frame, unit, ...)
    FrameSetJob(frame, ...)
end
function Aptechka.SetJob(unit, opts, enabled, ...)
    Aptechka:ForEachUnitFrame(unit, FSJProxy, opts, enabled, ...)
end
SetJob = Aptechka.SetJob

function Aptechka:ForEachFrameOptsWidget(frame, opts, func, ...)
    if opts and opts.assignto then
        for slot in pairs(opts.assignto) do
            func(frame[slot], slot, ...)
        end
    end
end


local GetRealID = function(id) return type(id) == "table" and id[1] or id end

local encountered = {}

-----------------------
-- AURAS
-----------------------

local function IndicatorAurasProc(frame, name, icon, count, debuffType, duration, expirationTime, caster, isStealable, nameplateShowSelf, spellID )
    -- local name, icon, count, _, duration, expirationTime, caster, _,_, spellID = UnitAura(unit, i, auraType)

    local opts = auras[spellID] or loadedAuras[spellID]
    if opts and not opts.disabled then
        local anySource = not opts.isMine
        if caster == "player" or anySource then
            local realID = GetRealID(opts.id)
            opts.realID = realID

            if anySource then
                local alreadyEncounteredCaster = encountered[realID]
                if alreadyEncounteredCaster and alreadyEncounteredCaster == "player" then
                    return
                end
            end

            encountered[realID] = caster or true

            local status = true
            if opts.isMissing then status = false end

            local minduration = opts.extend_below
            if minduration and duration < minduration then
                duration = minduration
            end
            -- local hash = GetAuraHash(spellID, duration, expirationTime, count, caster)

            FrameSetJob(frame, opts, status, "AURA", duration, expirationTime, count, icon, spellID, caster)
        end
    end
end

local function IndicatorAurasPostUpdate(frame, unit)
    for realID, opts in pairs(frame.activeAuras) do
        if not encountered[realID] then
            FrameSetJob(frame, opts, false)
            frame.activeAuras[realID] = nil
        end
    end
    for missingRealID, missingOpts in pairs(missingFlagSpells) do
        local isPresent
        for realID, _ in pairs(encountered) do
            if missingRealID == realID then
                isPresent = true
                break
            end
        end
        if not isPresent then
            local isKnown = true
            if missingOpts.isKnownCheck then
                isKnown = missingOpts.isKnownCheck(unit)
            end
            if isKnown then
                local duration, expirationTime, count, icon, spellID, caster = 0, 0, 0, GetSpellTexture(missingRealID), missingRealID
                FrameSetJob(frame, missingOpts, true, "AURA", duration, expirationTime, count, icon, spellID, caster)
            end
        end
    end
end

-- local function BuffProc(frame, unit, index, slot, filter, name, icon, count, debuffType, duration, expirationTime, caster, isStealable, nameplateShowSelf, spellID, canApplyAura, isBossAura)
--     if isBossAura and not blacklist[spellID] then
--         local prio = 60
--         tinsert(debuffList, { slot, index, prio, filter })
--         return 1
--     end
--     return 0
-- end
local function UnpackAuraData(auraData)
    return
     -- name, icon, count, debuffType, duration, expirationTime, caster, _,_, spellID, canApplyAura, isBossAura
        auraData.name,
        auraData.icon,
        auraData.applications,
        auraData.dispelName,
        auraData.duration,
        auraData.expirationTime,
        auraData.sourceUnit,
        nil,
        nil,
        auraData.spellId,
        nil,
        auraData.isBossAura
end

local handleBuffs = function(frame, unit, index, slot, filter, auraData)
    local name, icon, count, debuffType, duration, expirationTime, caster, _, _, spellID = UnpackAuraData(auraData)

    if canaccessvalue(spellID) then
        IndicatorAurasProc(frame, unit, index, slot, filter,    name, icon, count, debuffType, duration, expirationTime, caster, _, _, spellID)
    end
    -- BuffProc(frame, unit, index, slot, filter,    name, icon, count, debuffType, duration, expirationTime, caster, _, _, spellID)
end

--[[
local handleDebuffs = function(frame, unit, index, slot, filter, auraData)
    local name, icon, count, debuffType, duration, expirationTime, caster, _, _, spellID = UnpackAuraData(auraData)
    IndicatorAurasProc(frame, unit, index, slot, filter,      name, icon, count, debuffType, duration, expirationTime, caster, _, _, spellID)
    DebuffProc(frame, unit, index, slot, filter,      name, icon, count, debuffType, duration, expirationTime, caster, _, _, spellID)
    HighlightProc(frame, unit, index, slot, filter,      name, icon, count, debuffType, duration, expirationTime, caster, _, _, spellID)
    DispelTypeProc(frame, unit, index, slot, filter,      name, icon, count, debuffType, duration, expirationTime, caster, _, _, spellID)
    EffectListProc(frame, unit, index, slot, filter,      name, icon, count, debuffType, duration, expirationTime, caster, _, _, spellID)
end
]]

function Aptechka.FrameClearUnsafeAuras(frame, unit)
    for realID, opts in pairs(frame.activeAuras) do
        FrameSetJob(frame, opts, false)
        frame.activeAuras[realID] = nil
    end
    for missingRealID, missingOpts in pairs(missingFlagSpells) do
        FrameSetJob(frame, missingOpts, false)
    end
end

function Aptechka.FrameScanAuras(frame, unit)
    if isAurasSecret or ShouldAurasBeSecret() then return end

    -- indicator cleanup
    table_wipe(encountered)
    -- debuffTypeMask = 0
    -- maxDispelType = 0
    -- highlightedDebuffsBits = 0
    -- debuffs cleanup
    -- table_wipe(debuffList)
    -- CCListBits = 0
    -- table_fill(effectDataPrio, -100)


    -- visType = UnitAffectingCombat("player") and "RAID_INCOMBAT" or "RAID_OUTOFCOMBAT"

    ForEachAura(unit, "HELPFUL", nil, function(auraData)
        if not issecretvalue(auraData.spellId) then
            local name, icon, count, debuffType, duration, expirationTime, caster, _, _, spellID = UnpackAuraData(auraData)
            IndicatorAurasProc(frame, name, icon, count, debuffType, duration, expirationTime, caster, _, _, spellID)
        end
    end, true)

    -- New API (Universal)
    -- ForEachAura(frame, unit, "HELPFUL", 5, handleBuffs)
    -- ForEachAura(frame, unit, "HARMFUL", 5, handleDebuffs)

    IndicatorAurasPostUpdate(frame, unit)
    -- DebuffPostUpdate(frame, unit)
    -- DispelTypePostUpdate(frame, unit)
    -- EffectListPostUpdate(frame, unit)
    -- HighlightPostUpdate(frame, unit)
end
function Aptechka.ScanAuras(unit)
    Aptechka:ForEachUnitFrame(unit, Aptechka.FrameScanAuras)
end

local debugprofilestop = debugprofilestop
function Aptechka.UNIT_AURA(self, event, unit)
    if not Roster[unit] then return end
    -- local beginTime1 = debugprofilestop();
    Aptechka.ScanAuras(unit)
    -- local timeUsed1 = debugprofilestop();
    -- print("ScanAuras", timeUsed1 - beginTime1)
end

function Aptechka:TestProfileSwaps()
    local numMembers = math.random(40)
    local fakeRole = math.random(2) == 2 and "HEALER" or "DAMAGER"
    local origGetSpecRole = self.GetSpecRole
    self.GetSpecRole = function()
        return fakeRole
    end

    print("Group size:", numMembers, "Role:", fakeRole)
    GetNumGroupMembers = function()
        return numMembers
    end
    IsInGroup = function()
        return true
    end
    if numMembers > 5 then
        IsInRaid = function()
            return true
        end
    end

    Aptechka:LayoutUpdate()

    GetNumGroupMembers = _G.GetNumGroupMembers
    IsInGroup = _G.IsInGroup
    IsInRaid = _G.IsInRaid
    self.GetSpecRole = origGetSpecRole
end

function Aptechka:TestDebuffSlots()
    Aptechka:ForEachFrame(Aptechka.TestDebuffSlotsForUnit)
end

function Aptechka:TestDifferentClassColor()
    Aptechka:ForEachFrame(function(frame, unit)
        local classes = {
            "DEATHKNIGHT",
            "DEMONHUNTER",
            "DRUID",
            "EVOKER",
            "HUNTER",
            "MAGE",
            "MONK",
            "PALADIN",
            "PRIEST",
            "ROGUE",
            "SHAMAN",
            "WARLOCK",
            "WARRIOR",
        }
        local class = classes[math.random(1, #classes)]
        local color = C_ClassColor.GetClassColor(class)

        frame.state.classcolor = color
        Aptechka.FrameUpdateHealthColor(frame, unit)
        frame.text1.text:SetTextColor(color.r, color.g, color.b)
    end)
end

function Aptechka.TestDebuffSlotsForUnit(frame, unit)
    local shown = 0
    local fill = 0
    local debuffLineLength = frame.debuffIcons.maxChildren

    local numBossAuras = math.random(3)-1
    local now = GetTime()
    local debuffTypes = { "none", "Magic", "Poison", "Curse", "Disease" }
    local randomIDs = { 5211, 19577, 172, 408, 15286, 853, 980, 589, 118, 605 }
    for i=1,6 do
        local spellID = randomIDs[math.random(#randomIDs)]
        local name, _, icon = GetSpellName(spellID)
        local duration = math.random(20)+5
        local hasCount = math.random(3) == 1
        local count = hasCount and math.random(18) or 0
        local debuffType = debuffTypes[math.random(#debuffTypes)]
        local expirationTime = now + duration
        local isBossAura = shown < numBossAuras
        fill = fill + (isBossAura and Aptechka._BossDebuffScale or 1)

        -- print(fill, debuffLineLength, fill < debuffLineLength)

        if fill <= debuffLineLength then
            shown = shown + 1
            frame.debuffIcons:SetDebuffIcon(frame, unit, shown, "HARMFUL", i, name, debuffType, expirationTime, duration, icon, count, isBossAura, spellID, name)
        else
            break
        end
    end

    for i=shown+1, debuffLineLength do
        frame.debuffIcons:SetDebuffIcon(frame, unit, i, false)
    end

    -- local bitsSetups = { 14, 9, 20 }
    -- CCListBits = bitsSetups[math.random(#bitsSetups)]
    -- EffectListPostUpdate(frame, unit)
    -- CCListBits = 0
end
function Aptechka:TestBuffGains()
    local randomIDs = { 5211, 19577, 172, 408, 15286, 853, 980, 589, 118, 605 }
    for i=1,3 do
        local spellID = randomIDs[math.random(#randomIDs)]
        Aptechka:ForEachUnitFrame("player", FrameLaunchFloatingIcon, spellID)
    end
end

function Aptechka:TestCastBars()
    Aptechka:ForEachFrame(Aptechka.TestCastBar)
end
function Aptechka.TestCastBar(frame, unit)
    local spellID = 172
    local srcGUID = UnitGUID("player")
    local castType = "CAST"
    local name, _, icon = GetSpellName(spellID)
    local dstGUID = srcGUID
    local totalCasts = math.random(5)
    local duration = math.random(20)+5
    local startTime = GetTime()
    local endTime = startTime + duration
    FrameSetJob(frame, config.IncomingCastStatus, true, "CAST", castType, name, duration, endTime, totalCasts, icon, spellID)
end

local ParseOpts = function(str)
    local t = {}
    local capture = function(k,v)
        if type(v) == "string" then
            local v2 = v:lower()
            if v2 == "true" then v = true end
            if v2 == "false" then v = false end
            if v2 == "nil" then v = nil end
        end
        t[k:lower()] = tonumber(v) or v
        return ""
    end
    str = str:gsub("(%w+)%s*=%s*%[%[(.-)%]%]", capture)
    str = str:gsub("(%w+)%s*=%s*%\"(.-)%\"", capture)
    str:gsub("(%w+)%s*=%s*(%S+)", capture)
    return t
end
function Aptechka:PrintReloadUIWarning()
    print(AptechkaString..Aptechka.L"Changes will take effect after /reload")
    -- print("|cffffffff|Hgarrmission:APTECHKAReload:|h[/reload]|h|r")
end
-- hooksecurefunc("SetItemRef", function(link, text)
--     local _, linkType = strsplit(":", link)
--     if linkType == "APTECHKAReload" then
--         ReloadUI()
--     end
-- end)

function Aptechka:CreateNewWidget(wtype, wname)
    if not Aptechka.db.global.widgetConfig[wname] then
        Aptechka.db.global.widgetConfig[wname] = Aptechka.Widget[wtype].default
        print("Created", wtype, wname)
    else
        print("Widget already exists:", wname)
    end
end

function Aptechka:ClearWidgetProfileSettings(wname)
    if Aptechka.db.profile.widgetConfig then
        Aptechka.db.profile.widgetConfig[wname] = nil
    end
end

function Aptechka:ResetWidget(wname)
    for profileName, profile in pairs(Aptechka.db.profiles) do
        if profile.widgetConfig then
            profile.widgetConfig[wname] = nil
        end
    end
    local gopts = Aptechka.db.global.widgetConfig[wname]
    local defaultOpts = AptechkaDefaultConfig.DefaultWidgets[wname]
    for k,v in pairs(gopts) do
        gopts[k] = defaultOpts[k]
    end
end

function Aptechka:RemoveWidget(wname)
    if config.DefaultWidgets[wname] then
        print("Can't remove default widget")
        return
    end

    Aptechka.db.global.widgetConfig[wname] = nil
    for profileName, profile in pairs(Aptechka.db.profiles) do
        if profile.widgetConfig then
            profile.widgetConfig[wname] = nil
        end
    end

    Aptechka:ForEachFrame(function(frame)
        local widget = frame[wname]
        if widget then
            widget:SetScript("OnUpdate", nil)
            widget:Hide()
            frame[wname] = nil
        end
    end)
end

function Aptechka:OpenGUI()
    if not C_AddOns.IsAddOnLoaded("AptechkaOptions") then
        C_AddOns.LoadAddOn("AptechkaOptions")
    end
    AptechkaOptions.Open()
    -- InterfaceOptionsFrame_OpenToCategory("Aptechka")
    -- InterfaceOptionsFrame_OpenToCategory("Aptechka")
end


function Aptechka:EDIT_MODE_ENTER()
    self:Unlock()
end
function Aptechka:EDIT_MODE_EXIT()
    if not Aptechka.db.global.stayUnlocked then
        self:Lock()
    end
end

function Aptechka:Unlock()
    anchors[1]:Show()
    if Aptechka.db.profile.petGroupAnchorEnabled then
        anchors[2]:Show()
    end
end

function Aptechka:ToggleUnlock()
    if anchors[1]:IsShown() then
        Aptechka:Lock()
    else
        Aptechka:Unlock()
    end
end

function Aptechka:Lock()
    for _,anchor in pairs(anchors) do
        anchor:Hide()
    end
    Aptechka:DisableTestMode()
end

function Aptechka:ListSpellsForWidget(widgetName)
    local _,class = UnitClass("player")
    local cats = { "auras", "traces", "templates" }
    -- print(string.format("Spell Listing for '%s'", widgetName))
    local spells = {}
    for _, cat in pairs(cats) do
        local spellList = AptechkaConfigMerged[cat]
        -- print(string.upper(cat))
        for spellID, opts in pairs(spellList) do
            if not AptechkaConfigMerged.spellClones[spellID] then
                if opts.assignto and opts.assignto[widgetName] then
                    local name
                    local icon
                    if type(spellID) == "number" then
                        name = GetSpellName(spellID) or "<Unknown>"
                        icon = GetSpellTexture(spellID)
                    else
                        name = spellID
                        icon = 134400
                    end

                    if cat == "templates" then
                        icon = 135934
                    end

                    spells[cat] = spells[cat] or {}

                    table.insert(spells[cat], { name, icon })
                    -- print(string.format("    |T%d:0|t", icon),name)
                end
            end
        end
    end
    return spells
end

Aptechka.Commands = {
    ["unlockall"] = function()
        for _,anchor in pairs(anchors) do
            anchor:Show()
        end
    end,
    ["unlock"] = Aptechka.Unlock,
    ["lock"] = Aptechka.Lock,
    ["gui"] = Aptechka.OpenGUI,
    ["config"] = Aptechka.OpenGUI,
    ["reset"] = function()
        anchors[1].san.point = "CENTER"
        anchors[1].san.x = 0
        anchors[1].san.y = 0
        anchors[1]:ClearAllPoints()
        anchors[1]:SetPoint(anchors[1].san.point, UIParent, anchors[1].san.point, anchors[1].san.x, anchors[1].san.y)
    end,
    ["purge"] = function()
        Aptechka.PurgeDeadAssignments(true)
    end,
    ["togglegroup"] = function(v)
        local group = tonumber(v)
        if group then
            local hdr = group_headers[group]
            if hdr:IsVisible() then
                hdr:Hide()
            else
                hdr:Show()
            end
        end
    end,
    ["setrole"] = function(v) -- Classic and BCC manual role selection
        v = string.upper(v)
        if not AptechkaDB_Char.forcedClassicRole then
            AptechkaDB_Char.forcedClassicRole = {}
        end
        local tg = GetActiveSpecGroup()
        if v == "HEALER" then
            AptechkaDB_Char.forcedClassicRole[tg] = v
        else
            AptechkaDB_Char.forcedClassicRole[tg] = "DAMAGER"
        end
        print("Talent Group's Role changed to", AptechkaDB_Char.forcedClassicRole[tg])
        Aptechka:OnRoleChanged()
    end,
    ["createpets"] = function()
        if not AptechkaDB.profile.petGroup then
            if not InCombatLockdown() then
                Aptechka:CreatePetGroup()
            else
                local f = CreateFrame('Frame')
                f:SetScript("OnEvent",function(self)
                    Aptechka:CreatePetGroup()
                    self:SetScript("OnEvent",nil)
                end)
                f:RegisterEvent("PLAYER_REGEN_ENABLED")
            end
        end
    end,
    ["debug"] = function()
        if not Aptechka.debug then
            Aptechka.debug = CreateFrame("Frame")
            Aptechka.debug:SetScript("OnEvent",function( self, event )
                local timestamp, eventType, hideCaster,
                srcGUID, srcName, srcFlags, srcFlags2,
                dstGUID, dstName, dstFlags, dstFlags2,
                spellID, spellName, spellSchool, auraType, amount = CombatLogGetCurrentEventInfo()
                local isSrcPlayer = (bit_band(srcFlags, COMBATLOG_OBJECT_AFFILIATION_MINE) == COMBATLOG_OBJECT_AFFILIATION_MINE)
                if isSrcPlayer then
                    if string.sub(eventType, 1, 5) == "SPELL" then
                        print ("ID:", spellID, string.format("|cffff8800%s|r",spellName), eventType, srcFlags, srcGUID,"|cff00ff00==>|r", dstGUID, dstFlags, amount)
                    else
                        print ("ID:", spellID, spellName, eventType, srcFlags, srcGUID,"|cff00ff00==>|r", dstGUID, dstFlags, amount)
                    end
                end
            end)
        end
        if not Aptechka.debug.enabled then
            Aptechka.debug:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
            Aptechka.debug.enabled = true
            print("[Aptechka] Enabled combat log event display")
        else
            Aptechka.debug:UnregisterAllEvents()
            Aptechka.debug.enabled = false
            print("[Aptechka] Disabled combat log event display")
        end
    end,
    ["show"] = function()
        for i,hdr in pairs(group_headers) do
            hdr:Show()
        end
    end,
    ["hide"] = function()
        for i,hdr in pairs(group_headers) do
            hdr:Hide()
        end
    end,
    ["setpos"] = function(v)
        local fields = ParseOpts(v)
        if not next(fields) then print("Usage: /apt setpos point=center x=0 y=0") return end
        local point,x,y = string.upper(fields['point'] or "CENTER"), fields['x'] or 0, fields['y'] or 0
        anchors[1].san.point = point
        anchors[1].san.x = x
        anchors[1].san.y = y
        anchors[1]:ClearAllPoints()
        anchors[1]:SetPoint(point, UIParent, point, x, y)
    end,

    ["widget"] = function(cmdLine)
        local cmd,params = string.match(cmdLine, "([%w%+%-%=]+) ?(.*)")

        if cmd == "create" then
            local p = ParseOpts(params)
            local wtype = p.type

            -- wtype = wtype:upper()
            local wname = p.name
            if not wname then
                print("Widget name not specified")
                return
            end

            if wtype == "DebuffIcon" or wtype == "DebuffIconArray" then
                print("Custom DebuffIcons aren't allowed")
                return
            end

            if wtype and Aptechka.Widget[wtype] then
                Aptechka:CreateNewWidget(wtype, wname)
            else
                print("Unknown widget type:", wtype)
                print("Available types (case sensitive):")
                for k,v in pairs(Aptechka.Widget) do
                    print("  ", k)
                end
            end
        elseif cmd == "delete" or cmd == "remove" then
            local p = ParseOpts(params)
            local wname = p.name
            if wname and Aptechka.db.global.widgetConfig[wname] then
                Aptechka:RemoveWidget(wname)
                print("Removed", wname)
            else
                print("Widget doesn't exist:", wname)
            end
        elseif cmd == "pclear" then
            local p = ParseOpts(params)
            local wname = p.name
            local forAll = p.all
            if wname and Aptechka.db.global.widgetConfig[wname] then
                if forAll then
                    for profileName, profile in pairs(Aptechka.db.profiles) do
                        if profile.widgetConfig then
                            profile.widgetConfig[wname] = nil
                        end
                    end
                    print(string.format("Removed '%s' widget settings on all profiles.", wname))
                else
                    Aptechka:ClearWidgetProfileSettings(wname)
                    print(string.format("Removed '%s' widget settings on '%s' profile.", wname, Aptechka.db:GetCurrentProfile()))
                end

                Aptechka:ReconfigureWidget(wname)
            else
                print("Widget doesn't exist:", wname)
            end
        elseif cmd == "set" or cmd == "pset" then
            local p = ParseOpts(params)
            local forProfile = cmd == "pset"
            local wname = p.name
            local gconfig = Aptechka.db.global.widgetConfig
            local pconfig = Aptechka.db.profile.widgetConfig

            if not wname then
                print("Widget name not specified")
            end

            if gconfig[wname] then
                if forProfile then
                    if not Aptechka.db.profile.widgetConfig then
                        Aptechka.db.profile.widgetConfig = {}
                    end
                    if not Aptechka.db.profile.widgetConfig[wname] then
                        Aptechka.db.profile.widgetConfig[wname] = { }
                        print(string.format("Created '%s' settings for '%s' profile.", wname, Aptechka.db:GetCurrentProfile()))
                    end
                end

                local gopts = gconfig[wname]
                local popts = pconfig and pconfig[wname]
                local opts
                if forProfile then
                    opts = pconfig[wname]
                else
                    opts = gconfig[wname]
                end
                local wtype = gconfig[wname].type
                print("|cffffcc55===", wname, forProfile and "(profile) ===|r" or "===|r")

                for property in pairs(Aptechka.Widget[wtype].default) do
                    if p[property] ~= nil then
                        local oldvalue = tostring(opts[property]) or "NONE"
                        opts[property] = p[property]
                        local newvalue = tostring(opts[property])
                        local text = string.format("%s:     |cffff5555%s|r => |cff88ff88%s|r", property, oldvalue, newvalue)
                        if not forProfile and popts then
                            if popts[property] ~= opts[property] then
                                text = text.." (overriden by profile settings)"
                            end
                        end
                        print("  ", text)
                    end
                end

                Aptechka:ReconfigureWidget(wname)
            else
                print("Widget doesn't exist:", wname)
            end
        elseif cmd == "rename" then
            local p = ParseOpts(params)
            local wname = p.name
            if wname and Aptechka.db.global.widgetConfig[wname] then
                local to = p.to
                if not to then
                    print("New name not specified")
                    return
                end

                if config.DefaultWidgets[wname] or config.DefaultWidgets[to] then
                    print("Can't raname default widget")
                    return
                end

                Aptechka.db.global.widgetConfig[to] = Aptechka.db.global.widgetConfig[wname]
                Aptechka.db.global.widgetConfig[wname] = nil
                for profileName, profile in pairs(Aptechka.db.profiles) do
                    if profile.widgetConfig[wname] then
                        profile.widgetConfig[to] = profile.widgetConfig[wname]
                        profile.widgetConfig[wname] = nil
                    end
                end
                print("Renamed", wname, "to", to)
            else
                print("Widget doesn't exist:", wname)
            end
        elseif cmd == "info" then
            local p = ParseOpts(params)
            local wname = p.name
            if wname and Aptechka.db.global.widgetConfig[wname] then
                local gopts = Aptechka.db.global.widgetConfig[wname]
                print("|cffffcc55===", wname, "(default) ===|r")
                for k,v in pairs(gopts) do
                    print("  ", k, "=", v)
                end

                local popts = Aptechka.db.profile.widgetConfig and Aptechka.db.profile.widgetConfig[wname]
                if popts then
                    print("|cffffcc55===", wname, "(profile) ===|r")
                    for k,v in pairs(popts) do
                        if v ~= gopts[k] then
                            print("  ", k, "=", v)
                        end
                    end
                end
            else
                print("Widget doesn't exist:", wname)
            end
        elseif cmd == "trim" then
            for profileName, profile in pairs(Aptechka.db.profiles) do
                if profile.widgetConfig then
                    for wname, popts in pairs(profile.widgetConfig) do
                        local gopts = Aptechka.db.global.widgetConfig[wname]
                        Aptechka.RemoveDefaults(popts, gopts)
                    end
                end
            end
        elseif cmd == "copy" then
            local p = ParseOpts(params)
            local wname = p.name
            if wname and Aptechka.db.global.widgetConfig[wname] then
                local from = p.from
                local srcProfile = Aptechka.db.profiles[from]
                if srcProfile then
                    local srcpopts = srcProfile.widgetConfig and srcProfile.widgetConfig[wname]
                    if srcpopts then
                        Aptechka.db.profile.widgetConfig[wname] = CopyTable(srcpopts)
                    else
                        print(string.format("Profile %s doesn't have specific settings for %s", from, wname))
                    end
                else
                    print("Profile doesn't exist:", from)
                end
            else
                print("Widget doesn't exist:", wname)
            end
        elseif cmd == "list" then
            print("|cff99FF99Customizable Widgets:|r")
            for wname, opts in pairs(Aptechka.db.global.widgetConfig) do
                local cname = wname
                if config.DefaultWidgets[wname] then
                    cname = string.format("|cffaaaaaa%s|r", wname)
                end
                print(string.format("     %s [%s]", cname, opts.type))
            end
        end
    end,
    -- ["charspec"] = function()
    --     local user = UnitName("player").."@"..GetRealmName()
    --     if AptechkaDB_Global.charspec[user] then AptechkaDB_Global.charspec[user] = nil
    --     else AptechkaDB_Global.charspec[user] = true
    --     end
    --     print (AptechkaString..(AptechkaDB_Global.charspec[user] and "Enabled" or "Disabled").." character specific options for this toon. Will take effect after ui reload",0.7,1,0.7)
    -- end,
    ["listauras"] = function(v)
        local unit = v
        local h = false
        for i=1, 100 do
            local aura = C_UnitAuras.GetAuraDataByIndex(unit, i, "HELPFUL")
            if not aura then break end
            if not h then print("BUFFS:"); h = true; end
            print(string.format("    %s (id: %d) Duration: %s", aura.name, aura.spellId, aura.duration or "none" ))
        end
        h = false
        for i=1, 100 do
            local aura = C_UnitAuras.GetAuraDataByIndex(unit, i, "HARMFUL")
            if not aura then break end
            if not h then print("DEBUFFS:"); h = true; end
            print(string.format("    %s (id: %d) Duration: %s", aura.name, aura.spellId, aura.duration or "none" ))
        end

    end,
    ["blacklist"] = function(v)
        local cmd,args = string.match(v, "([%w%-]+) ?(.*)")
        if cmd == "add" then
            local spellID = tonumber(args)
            if spellID then
                Aptechka.db.global.customBlacklist[spellID] = true
                local spellName = GetSpellName(spellID) or "<Unknown spell>"
                print(string.format("%s (%d) added to debuff blacklist", spellName, spellID))
            end
        elseif cmd == "del" then
            local spellID = tonumber(args)
            if spellID then
                local val = nil
                if defaultBlacklist[spellID] then val = false end -- if nil it'll fallback on __index
                Aptechka.db.global.customBlacklist[spellID] = val
                local spellName = GetSpellName(spellID) or "<Unknown spell>"
                print(string.format("%s (%d) removed from debuff blacklist", spellName, spellID))
            end
        else
            print("Default blacklist:")
            for spellID in pairs(defaultBlacklist) do
                local spellName = GetSpellName(spellID) or "<Unknown spell>"
                print(string.format("    %s (%d)", spellName, spellID))
            end
            print("Custom blacklist:")
            for spellID in pairs(Aptechka.db.global.customBlacklist) do
                local spellName = GetSpellName(spellID) or "<Unknown spell>"
                print(string.format("    %s (%d)", spellName, spellID))
            end
        end
    end,
}
function Aptechka.SlashCmd(msg)
    local k,v = string.match(msg, "([%w%+%-%=]+) ?(.*)")
    if not k or k == "help" then print([=[Usage:
      |cff00ff00/aptechka|r lock
      |cff00ff00/aptechka|r unlock
      |cff00ff00/aptechka|r gui
      |cff00ff00/aptechka|r reset|r
      |cff00ff00/aptechka|r createpets
      |cff00ff00/aptechka|r blacklist add <spellID>
      |cff00ff00/aptechka|r blacklist del <spellID>
      |cff00ff00/aptechka|r blacklist show
      |cff00ff00/aptechka|r widget create type=<Type> name=<Name>
      |cff00ff00/aptechka|r widget list
      |cff00ff00/aptechka|r widget set name=<Name> |cffaaaaaapoint=TOPRIGHT width=5 height=15 x=-10 y=0 vertical=true|r
      |cff00ff00/aptechka|r widget pset name=<Name> |cffaaaaaa...|r - same but for current profile
      |cff00ff00/aptechka|r widget info name=<Name>
      |cff00ff00/aptechka|r widget delete name=<Name>
      |cff00ff00/aptechka|r widget pclear name=<Name> |cffaaaaaa[all=true]|r - Clear settings for profile
    ]=]
    )end

    if Aptechka.Commands[k] then
        Aptechka.Commands[k](v)
    end
end

local PARTY_CHAT = Enum.ChatChannelType.Private_Party
local INSTANCE_CHAT = Enum.ChatChannelType.Public_Party
function Aptechka:VOICE_CHAT_CHANNEL_ACTIVATED(event)
    local channelType = C_VoiceChat.GetActiveChannelType()
    if channelType == PARTY_CHAT or channelType == INSTANCE_CHAT then
        self:RegisterEvent("VOICE_CHAT_CHANNEL_MEMBER_SPEAKING_STATE_CHANGED")
    else
        self:UnregisterEvent("VOICE_CHAT_CHANNEL_MEMBER_SPEAKING_STATE_CHANGED")
    end
end

function Aptechka:VOICE_CHAT_CHANNEL_DEACTIVATED(event, channelID)
    self:UnregisterEvent("VOICE_CHAT_CHANNEL_MEMBER_SPEAKING_STATE_CHANGED")
end

function Aptechka:VOICE_CHAT_CHANNEL_MEMBER_SPEAKING_STATE_CHANGED(event, memberID, channelID, isSpeaking)
    local guid = C_VoiceChat.GetMemberGUID(memberID, channelID)
    local unit = guidMap[guid]
    if unit then
        SetJob(unit, config.VoiceChatStatus, isSpeaking)
    end
end

function Aptechka:UpdateTargetedCountConfig()
    --[[
    LibTargeted = LibStub("LibTargeted", true)
    if LibTargeted then
        if AptechkaDB.profile.showTargetedCount then
            LibTargeted.RegisterCallback("Aptechka", "TARGETED_COUNT_CHANGED", Aptechka.TARGETED_COUNT_CHANGED)
        else
            LibTargeted.UnregisterCallback("Aptechka", "TARGETED_COUNT_CHANGED")

            if self.isInitialized then
                self:ForEachFrame(function(frame)
                    FrameSetJob(frame, config.TargetedCountStatus, false)
                end)
            end
        end
    end
    ]]
end

function Aptechka:UpdateIncomingCastsConfig()
    LibTargetedCasts = LibStub("LibTargetedCasts", true)
    if LibTargetedCasts then
        if AptechkaDB.profile.showCasts then
            LibTargetedCasts.RegisterCallback("Aptechka", "SPELLCAST_UPDATE", Aptechka.SPELLCAST_UPDATE)
        else
            LibTargetedCasts.UnregisterCallback("Aptechka", "SPELLCAST_UPDATE")

            if self.isInitialized then
                self:ForEachFrame(function(frame)
                    FrameSetJob(frame, config.IncomingCastStatus, false)
                end)
            end
        end
    end
end

function Aptechka.FrameUpdateIncomingCast(frame, unit)
    local srcUnit, dstGUID, castType, name, text, texture, startTime, duration, isTradeSkill, castID, notInterruptible, spellID = LibTargetedCasts:GetUnitIncomingCast(unit)
    if srcUnit then
        local r,g,b, isReversed
        if castType == "CHANNEL" then
            r,g,b = 0.8, 1, 0.3
            isReversed = false
        else
            r,g,b = 1, 0.65, 0
            isReversed = true
        end
        frame.incomingCastIcon:Show()
        local icon = frame.incomingCastIcon
        icon.cd:SetReverse(isReversed)
        icon.cd:SetCooldownFromDurationObject(duration)
        icon.cd:Show()
        icon.cd:SetSwipeColor(r,g,b)

        icon.texture:SetTexture(texture)
        -- FrameSetJob(frame, config.IncomingCastStatus, true, "CAST", castType, name, duration, endTime, totalCasts, texture, spellID, castID)
    else
        frame.incomingCastIcon:Hide()
        -- FrameSetJob(frame, config.IncomingCastStatus, false)
    end
end

function Aptechka.SPELLCAST_UPDATE(event, GUID)
    local unit = guidMap[GUID]
    if unit then
        Aptechka:ForEachUnitFrame(unit, Aptechka.FrameUpdateIncomingCast)
    end
end

function Aptechka:Print(...)
    print(AptechkaString, ...)
end

function Aptechka:GetTemplateOpts(name)
    return AptechkaConfigMerged.templates[name]
end

--[[
function Aptechka:UpdateOutgoingCastsConfig()
    if AptechkaDB.profile.showGroupCasts then
        self:RegisterEvent("UNIT_SPELLCAST_START")
        self:RegisterEvent("UNIT_SPELLCAST_DELAYED")
        self:RegisterEvent("UNIT_SPELLCAST_STOP")
        self:RegisterEvent("UNIT_SPELLCAST_FAILED")
        self:RegisterEvent("UNIT_SPELLCAST_INTERRUPTED")
        self:RegisterEvent("UNIT_SPELLCAST_CHANNEL_START")
        self:RegisterEvent("UNIT_SPELLCAST_CHANNEL_UPDATE")
        self:RegisterEvent("UNIT_SPELLCAST_CHANNEL_STOP")
    else
        self:UnregisterEvent("UNIT_SPELLCAST_START")
        self:UnregisterEvent("UNIT_SPELLCAST_DELAYED")
        self:UnregisterEvent("UNIT_SPELLCAST_STOP")
        self:UnregisterEvent("UNIT_SPELLCAST_FAILED")
        self:UnregisterEvent("UNIT_SPELLCAST_INTERRUPTED")
        self:UnregisterEvent("UNIT_SPELLCAST_CHANNEL_START")
        self:UnregisterEvent("UNIT_SPELLCAST_CHANNEL_UPDATE")
        self:UnregisterEvent("UNIT_SPELLCAST_CHANNEL_STOP")

        if self.isInitialized then
            self:ForEachFrame(function(frame)
                FrameSetJob(frame, config.OutgoingCastStatus, false)
            end)
        end
    end
end


local function Frame_CastStart(frame, unit)
    local name, text, icon, startTime, endTime, isTradeSkill, castID2, notInterruptible, spellID = UnitCastingInfo(unit)
    if not name then
        return FrameSetJob(frame, config.OutgoingCastStatus, false)
    end
    local castType = "CAST"
    endTime = endTime / 1000
    startTime = startTime / 1000
    local duration = endTime-startTime
    frame.state.castID = castID2
    local count = 1
    FrameSetJob(frame, config.OutgoingCastStatus, true, "CAST", castType, name, duration, endTime, count, icon, spellID, castID2)
end
function Aptechka.UNIT_SPELLCAST_START(self,event, unit, castID, spellID)
    Aptechka:ForEachUnitFrame(unit, Frame_CastStart)
end

local function Frame_ChannelStart(frame, unit)
    local name, text, icon, startTime, endTime, isTradeSkill, castID2, notInterruptible, spellID = UnitChannelInfo(unit)
    if not name then
        return FrameSetJob(frame, config.OutgoingCastStatus, false)
    end
    local castType = "CHANNEL"
    endTime = endTime / 1000
    startTime = startTime / 1000
    local duration = endTime-startTime
    local count = 1
    FrameSetJob(frame, config.OutgoingCastStatus, true, "CAST", castType, name, duration, endTime, count, icon, spellID, castID2)
end
Aptechka.UNIT_SPELLCAST_DELAYED = Aptechka.UNIT_SPELLCAST_START
Aptechka.UNIT_SPELLCAST_CHANNEL_UPDATE = Aptechka.UNIT_SPELLCAST_CHANNEL_START
function Aptechka.UNIT_SPELLCAST_CHANNEL_START(self,event, unit, castID, spellID)
    Aptechka:ForEachUnitFrame(unit, Frame_ChannelStart)
end

local function Frame_CastStop(frame, unit)
    FrameSetJob(frame, config.OutgoingCastStatus, false)
end
function Aptechka.UNIT_SPELLCAST_STOP(self,event, unit, castID, spellID)
    Aptechka:ForEachUnitFrame(unit, Frame_CastStop)
end
Aptechka.UNIT_SPELLCAST_CHANNEL_STOP = Aptechka.UNIT_SPELLCAST_STOP

local function Frame_CastFailed(frame, unit, argCastID)
    if frame.state.castID == argCastID then
        FrameSetJob(frame, config.OutgoingCastStatus, false)
    end
end
function Aptechka.UNIT_SPELLCAST_FAILED(self, event, unit, castID)
    Aptechka:ForEachUnitFrame(unit, Frame_CastFailed, castID)
end
Aptechka.UNIT_SPELLCAST_INTERRUPTED = Aptechka.UNIT_SPELLCAST_FAILED
]]


--[[
do
    local function PingIconOnShowPing(icon, kit)
        if issecretvalue(kit) then return end
        local frame = icon:GetParent()
        local unit = frame.unit
        if not unit then return end
    end

    local function PingIconOnClearPing(icon)
    end

    local CUFFramesHooked = {}

    local HookCUFPingIcon = function(frame)
        if CUFFramesHooked[frame] then return end

        local icon = frame and frame.pingIconFrame
        if not icon then return end
        if icon:IsForbidden() then return end

        local unit = frame.unit
        if not unit then return end
        if string.find(unit, "nameplate") then return end

        hooksecurefunc(icon, "ShowPing", PingIconOnShowPing)
        hooksecurefunc(icon, "ClearPing", PingIconOnClearPing)

        CUFFramesHooked[frame] = true
    end

    if _G.CompactUnitFrame_SetUpFrame then
        hooksecurefunc("CompactUnitFrame_SetUpFrame", HookCUFPingIcon)
    end
end
]]


function Aptechka.InterfaceOptions_AddCategory(frame, addOn, position)
	-- cancel is no longer a default option. May add menu extension for this.
	frame.OnCommit = frame.okay;
	frame.OnDefault = frame.default;
	frame.OnRefresh = frame.refresh;

	if frame.parent then
		local category = Settings.GetCategory(frame.parent);
		local subcategory, layout = Settings.RegisterCanvasLayoutSubcategory(category, frame, frame.name, frame.name);
		subcategory.ID = frame.name;
		return subcategory, category;
	else
		local category, layout = Settings.RegisterCanvasLayoutCategory(frame, frame.name, frame.name);
		category.ID = frame.name;
		Settings.RegisterAddOnCategory(category);
		return category;
	end
end

-- Deprecated. Use Settings.OpenToCategory().
function Aptechka.InterfaceOptionsFrame_OpenToCategory(categoryIDOrFrame)
	if type(categoryIDOrFrame) == "table" then
		local categoryID = categoryIDOrFrame.name;
		return Settings.OpenToCategory(categoryID);
	else
		return Settings.OpenToCategory(categoryIDOrFrame);
	end
end


function Aptechka:CreateBlizzOptionsPanel()
    local f = CreateFrame('Frame', "AptechkaBlizzOptionsPanel", InterfaceOptionsFrame)
    f.name = "Aptechka"
    Aptechka.InterfaceOptions_AddCategory(f);

    local content = CreateFrame("Frame", "$parentContent", f)
    content:SetPoint("TOPLEFT", 10, -10)
    content:SetPoint("BOTTOMRIGHT", -10, 10)

    local label = content:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	label:SetPoint("TOPLEFT", 10, -15)
	label:SetPoint("BOTTOMRIGHT", content, "TOPRIGHT", 10, -45)
	label:SetJustifyH("LEFT")
	label:SetText("Aptechka Options")

    local optionsButton = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
    optionsButton:SetSize(200, 30)
    optionsButton:SetPoint("TOPLEFT", 10, -60)
    optionsButton:GetFontString():SetText("Open Options Panel")
    optionsButton:SetScript("OnClick", function()
        C_AddOns.LoadAddOn('AptechkaOptions')
        Aptechka:OpenGUI()
    end)
end

do
    function Aptechka:GetGridDimensions()
        local maxGroups = 1
        local maxGroupSize = 1
        local showSolo = self.db.profile.showSolo
        if IsInRaid() then
            local groups = {0,0,0,0, 0,0,0,0}
            local numMembers = GetNumGroupMembers();

            if self.db.global.singleHeaderMode then
                maxGroups = math.ceil(numMembers / 5)
                maxGroupSize = math.min(numMembers, 5)
            else
                for i=1, numMembers do
                    local name, _, subgroup, _, _, className, _, _, _, role, _, assignedRole = GetRaidRosterInfo(i);
                    groups[subgroup] = groups[subgroup] + 1
                end

                local i = 8
                while groups[i] == 0 do
                    i = i - 1
                end
                maxGroups = i

                for j=1,8 do
                    if groups[j] > maxGroupSize then
                        maxGroupSize = groups[j]
                        if maxGroupSize == 5 then break end
                    end
                end
            end
        elseif IsInGroup() then
            maxGroupSize = GetNumGroupMembers()
            if not showSolo then maxGroupSize = maxGroupSize - 1 end
        else
            maxGroupSize = 1
            if not showSolo then maxGroupSize = maxGroupSize - 1 end
        end

        return maxGroups, maxGroupSize
    end


    local offset = 7
    local Border_BackdropTable = {
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 16,
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        insets = {left = offset-4, right = offset-4, top = offset-4, bottom = offset-4},
    }


    local function Border_Update(border)
        local unitGrowth = Aptechka.db.profile.unitGrowth
        local groupGrowth = Aptechka.db.profile.groupGrowth
        local fwidth = pixelperfect(Aptechka.db.profile.width)
        local fheight = pixelperfect(Aptechka.db.profile.height)
        local anchorpoint = Aptechka:GetAnchorpointFromDirections(unitGrowth, groupGrowth)
        local xm, ym = helpers.GetMultipliersFromPoint(anchorpoint)
        -- local offset = 7
        local unitGap = Aptechka.db.profile.unitGap
        local groupGap = Aptechka.db.profile.groupGap
        -- border:SetPoint(anchorpoint, anchors[1], reverse(anchorpoint), -offset*xm, -offset*ym)

        border:SetScale(Aptechka.db.profile.scale)
        local groups, maxsize = Aptechka:GetGridDimensions()

        local gh, gw
        if unitGrowth == "TOP" or groupGrowth == "BOTTOM" then
            gh = maxsize*fheight + (maxsize-1)*unitGap
            gw = fwidth
        else
            gh = fheight
            gw = maxsize*fwidth + (maxsize-1)*unitGap
        end

        local bw, bh
        if groupGrowth == "TOP" or groupGrowth == "BOTTOM" then
            bh = groups * gh + (groups-1)*groupGap
            bw = gw
        else
            bh = gh
            bw = groups * gw + (groups-1)*groupGap
        end

        border:ClearAllPoints()
        border:SetPoint(anchorpoint, anchors[1], reverse(anchorpoint), -offset*xm, -offset*ym)
        border:SetSize(bw+offset*2, bh+offset*2)
    end

    local function Border_Create(parent, name)
        local border = CreateFrame("Frame", nil, parent, BackdropTemplateMixin and "BackdropTemplate")

        border:SetFrameStrata("BACKGROUND")

        border:SetBackdrop(Border_BackdropTable)
        border:SetBackdropBorderColor(0.55,0.55,0.55)
        border:SetBackdropColor(0,0,0, 0.8)
        border:Show()
        border.Update = Border_Update
        border:Update()
    end
    Aptechka.CreateBorder = Border_Create

    function Aptechka:UpdateBorder()
        if self.border then
            self.border:Update()
        end
    end
end
