-- LionTiger Trackers: компактные КД, дебаффы и баффы охотника (3.3.5a)
-- Только чтение состояния игры: ничего не кастует и не трогает защищённые функции.

local ADDON = "LionTigerTrackers"

-- Имена проверяются по очереди: первое совпадение с клиентом (ru/eng) побеждает.
local COOLDOWNS = {
    { label = "Конт",  names = { "Контузящий выстрел", "Concussive Shot" } },
    { label = "Ловк",  names = { "Замораживающая ловушка", "Freezing Trap" } },
    { label = "Взрыв", names = { "Взрывная ловушка", "Explosive Trap" } },
    { label = "Ракет", names = { "Осветительная ракета", "Flare" } },
    { label = "Быстр", names = { "Быстрая стрельба", "Rapid Fire" } },
    { label = "Отрыв", names = { "Отрыв", "Disengage" } },
    { label = "Фейк",  names = { "Притвориться мертвым", "Feign Death" } },
    { label = "Гнев",  names = { "Звериный гнев", "Bestial Wrath" } },
    { label = "Устр",  names = { "Устрашение", "Intimidation" } },
    { label = "Сдерж", names = { "Сдерживание", "Deterrence" } },
    -- ММ-таланты
    { label = "Готовн", names = { "Готовность", "Readiness" } },
    { label = "Глуш",  names = { "Глушащий выстрел", "Silencing Shot" } },
    { label = "Прицел", names = { "Прицельный выстрел", "Aimed Shot" } },
    { label = "Химера", names = { "Выстрел химеры", "Chimera Shot" } },
}

local DEBUFFS = {
    { label = "Змея",  names = { "Укус змеи", "Serpent Sting" } },
    { label = "Гадюк", names = { "Укус гадюки", "Viper Sting" } },
    { label = "Метка", names = { "Метка охотника", "Hunter's Mark" } },
    { label = "Скорп", names = { "Укус скорпида", "Scorpid Sting" } },
}

local BUFFS = {
    { label = "Улучш", names = { "Улучшенный верный выстрел", "Improved Steady Shot" } },
}

local ICON_SIZE, SPACING, GROUP_GAP = 32, 4, 10
local unresolved = {}

local function ResolveSpell(entry)
    for _, n in ipairs(entry.names) do
        local name, _, icon = GetSpellInfo(n)
        if name then
            entry.name, entry.icon = name, icon
            return true
        end
    end
    return false
end

local function MakeIcon(parent, x, entry, kind)
    local b = CreateFrame("Frame", nil, parent)
    b:SetWidth(ICON_SIZE)
    b:SetHeight(ICON_SIZE)
    b:SetPoint("LEFT", parent, "LEFT", x, 0)

    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    b.text:SetPoint("CENTER")
    b.text:SetTextColor(1, 0.85, 0.2)

    b.label = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    b.label:SetPoint("TOP", b, "BOTTOM", 0, -2)
    b.label:SetTextColor(0.85, 0.85, 0.85)
    b.label:SetText(entry.label)

    if kind == "cd" then
        b.dim = b:CreateTexture(nil, "OVERLAY")
        b.dim:SetAllPoints()
        b.dim:SetTexture(0, 0, 0, 0.55)
        b.dim:Hide()
    end

    b.entry = entry
    b.kind = kind
    return b
end

local function CreateTracker()
    -- показываем только выученные способности (у ММ нет талантов БМ и наоборот)
    local cds, debuffs, buffs = {}, {}, {}
    for _, e in ipairs(COOLDOWNS) do if e.name then cds[#cds + 1] = e end end
    for _, e in ipairs(DEBUFFS) do if e.name then debuffs[#debuffs + 1] = e end end
    for _, e in ipairs(BUFFS) do if e.name then buffs[#buffs + 1] = e end end

    local total = #cds + #debuffs + #buffs
    local width = total * (ICON_SIZE + SPACING) + 2 * GROUP_GAP

    local f = CreateFrame("Frame", "LionTigerTrackersFrame", UIParent)
    f:SetWidth(width)
    f:SetHeight(ICON_SIZE + 16)
    f:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 262)
    f:SetMovable(true)
    f:EnableMouse(false)
    f:SetClampedToScreen(true)
    f.icons = {}

    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetTexture(0, 0, 0, 0.25)

    local x = 0
    for _, entry in ipairs(cds) do
        f.icons[#f.icons + 1] = MakeIcon(f, x, entry, "cd")
        x = x + ICON_SIZE + SPACING
    end
    x = x + GROUP_GAP
    for _, entry in ipairs(debuffs) do
        f.icons[#f.icons + 1] = MakeIcon(f, x, entry, "debuff")
        x = x + ICON_SIZE + SPACING
    end
    x = x + GROUP_GAP
    for _, entry in ipairs(buffs) do
        f.icons[#f.icons + 1] = MakeIcon(f, x, entry, "buff")
        x = x + ICON_SIZE + SPACING
    end

    f:SetScript("OnUpdate", function(self, elapsed)
        self.t = (self.t or 0) + elapsed
        if self.t < 0.2 then return end
        self.t = 0

        for _, b in ipairs(self.icons) do
            local e = b.entry
            if e.name then
                if b.kind == "debuff" or b.kind == "buff" then
                    local name, _, icon, _, _, _, expiration
                    if b.kind == "debuff" then
                        name, _, icon, _, _, _, expiration = UnitDebuff("target", e.name)
                    else
                        name, _, icon, _, _, _, expiration = UnitBuff("player", e.name)
                    end
                    if name then
                        b.icon:SetTexture(icon or e.icon)
                        b.icon:SetAlpha(1)
                        local left = expiration and (expiration - GetTime()) or 0
                        b.text:SetText(left > 0 and string.format("%.0f", left) or "")
                    else
                        b.icon:SetTexture(e.icon)
                        b.icon:SetAlpha(0.25)
                        b.text:SetText("")
                    end
                else
                    b.icon:SetTexture(e.icon)
                    b.icon:SetAlpha(1)
                    local start, dur = GetSpellCooldown(e.name)
                    local left = 0
                    if start and dur and dur > 1.5 then
                        left = (start + dur) - GetTime()
                    end
                    if left > 0 then
                        b.text:SetText(left >= 10 and math.floor(left + 0.5) or string.format("%.1f", left))
                        b.dim:Show()
                    else
                        b.text:SetText("")
                        b.dim:Hide()
                    end
                end
            else
                b.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
                b.icon:SetAlpha(0.2)
            end
        end
    end)

    return f
end

local frame
local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function()
    -- разрешаем имена и запоминаем, что не нашлось
    for _, e in ipairs(COOLDOWNS) do
        if not ResolveSpell(e) then table.insert(unresolved, "КД: " .. e.label) end
    end
    for _, e in ipairs(DEBUFFS) do
        if not ResolveSpell(e) then table.insert(unresolved, "дебафф: " .. e.label) end
    end
    for _, e in ipairs(BUFFS) do
        if not ResolveSpell(e) then table.insert(unresolved, "бафф: " .. e.label) end
    end

    frame = CreateTracker()
    if LionTigerTrackersDB and LionTigerTrackersDB.point then
        local p = LionTigerTrackersDB.point
        frame:ClearAllPoints()
        frame:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    end

    if #unresolved > 0 then
        print("|cff33ff99LionTiger Trackers|r: не найдены заклинания — " .. table.concat(unresolved, ", ")
            .. ". Откройте LionTigerTrackers.lua и поправьте имена в списке names.")
    else
        print("|cff33ff99LionTiger Trackers|r загружен. /ltt — закрепить, /ltt move — двигать.")
    end
end)

SLASH_LIONTIGERTRACKERS1 = "/ltt"
SlashCmdList["LIONTIGERTRACKERS"] = function(msg)
    if not frame then return end
    msg = (msg or ""):lower()
    if msg == "move" then
        frame:EnableMouse(true)
        frame:SetMovable(true)
        frame:SetScript("OnMouseDown", function(self) self:StartMoving() end)
        frame:SetScript("OnMouseUp", function(self)
            self:StopMovingOrSizing()
            local p, _, rp, x, y = self:GetPoint()
            LionTigerTrackersDB = LionTigerTrackersDB or {}
            LionTigerTrackersDB.point = { p, rp, x, y }
        end)
        print("LionTiger Trackers: двигайте мышью, затем /ltt, чтобы закрепить.")
    else
        frame:EnableMouse(false)
        frame:SetScript("OnMouseDown", nil)
        frame:SetScript("OnMouseUp", nil)
        print("LionTiger Trackers: закреплено.")
    end
end
