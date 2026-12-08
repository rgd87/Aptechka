local addonName, ns = ...

local L = Aptechka.L

local newFeatureIcon = "|TInterface\\OptionsFrame\\UI-OptionsFrame-NewFeatureIcon:0:0:0:-1|t"
-- local isClassic = WOW_PROJECT_ID == WOW_PROJECT_CLASSIC

-- local LSM = LibStub("LibSharedMedia-3.0")

local orderCounter = 0
local function clearOrder()
    orderCounter = 0
end
local function nextOrder()
    orderCounter = orderCounter + 1
    return orderCounter
end

local function MakeSlotGroup(name, label, order, options)
    local opt = {
        type = 'group',
        name = label,
        order = order,
        args = {

        },
    }
    clearOrder()
    opt.args.reset = {
        name = L"Reset",
        type = 'execute',
        order = nextOrder(),
        width = 2.4,
        func = function(info)
            Aptechka.db.global.auraSlots[name] = CopyTable(AptechkaDefaultConfig.auraSlots[name])
            Aptechka:ReconfigureAuraSlot(name)
        end,
    }
    if options.size then
        opt.args.width = {
                name = L"Width",
                type = "range",
                width = 1.2,
                get = function(info) return  Aptechka.db.global.auraSlots[name].width end,
                set = function(info, v)
                    Aptechka.db.global.auraSlots[name].width = v
                    Aptechka:ReconfigureAuraSlot(name)
                end,
                min = 3,
                max = 50,
                step = 0.1,
                order = nextOrder(),
        }
        opt.args.height = {
            name = L"Height",
            type = "range",
            width = 1.2,
            get = function(info) return Aptechka.db.global.auraSlots[name].height end,
            set = function(info, v)
                Aptechka.db.global.auraSlots[name].height = v
                Aptechka:ReconfigureAuraSlot(name)
            end,
            min = 1,
            max = 15,
            step = 0.1,
            order = nextOrder(),
        }
    end

    if options.anchor then
        opt.args.anchorPoint = {
            name = L"Anchor Point",
            type = 'select',
            order = nextOrder(),
            width = 0.75,
            values = {
                ["TOPLEFT"] = "TOPLEFT",
                ["TOP"] = "TOP",
                ["TOPRIGHT"] = "TOPRIGHT",
                ["RIGHT"] = "RIGHT",
                ["BOTTOMRIGHT"] = "BOTTOMRIGHT",
                ["BOTTOM"] = "BOTTOM",
                ["BOTTOMLEFT"] = "BOTTOMLEFT",
                ["LEFT"] = "LEFT",
            },
            get = function(info) return Aptechka.db.global.auraSlots[name].point end,
            set = function(info, v)
                Aptechka.db.global.auraSlots[name].point = v
                Aptechka:ReconfigureAuraSlot(name)
            end,
        }
        opt.args.xOffset = {
            name = L"X Offset",
            type = "range",
            width = 0.8,
            get = function(info) return Aptechka.db.global.auraSlots[name].x end,
            set = function(info, v)
                Aptechka.db.global.auraSlots[name].x = v
                Aptechka:ReconfigureAuraSlot(name)
            end,
            min = -50,
            max = 50,
            step = 0.1,
            order = nextOrder(),
        }
        opt.args.yOffset = {
            name = L"Y Offset",
            type = "range",
            width = 0.8,
            get = function(info) return Aptechka.db.global.auraSlots[name].y end,
            set = function(info, v)
                Aptechka.db.global.auraSlots[name].y = v
                Aptechka:ReconfigureAuraSlot(name)
            end,
            min = -50,
            max = 50,
            step = 0.1,
            order = nextOrder(),
        }
    end

    return opt
end

function ns.MakeAuraSlotsSettings()
    local opt = {
        type = 'group',
        name = "Aptechka "..L"Aura Slots Config",
        order = 1,
        args = {
            bars = MakeSlotGroup("bars", "Main Bars", 1, { size = true }),
            bar4 = MakeSlotGroup("bar4", "Core Spell Bar", 2, { size = true, anchor = true }),
            BigDefensive = MakeSlotGroup("BigDefensive", "Big Icon", 3, { size = true, anchor = true }),
            PersonalDefensive = MakeSlotGroup("PersonalDefensive", "PersonalDefensive Icon", 3, { size = true, anchor = true }),
            OffensiveCD = MakeSlotGroup("OffensiveCD", "OffensiveCD Icon", 3, { size = true, anchor = true }),
            Protective = MakeSlotGroup("Protective", "Protective Icon", 3, { size = true, anchor = true }),
        },
    }

    local AceConfigRegistry = LibStub("AceConfigRegistry-3.0")
    AceConfigRegistry:RegisterOptionsTable("AptechkaAuraSlotsSettings", opt)

    return "AptechkaAuraSlotsSettings", L"Aura Slots"
end
