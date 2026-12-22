local canaccessvalue = canaccessvalue
local hooksecurefunc = hooksecurefunc
local ipairs = ipairs
local pcall = pcall
local setmetatable = setmetatable
local type = type

local CVarCallbackRegistry = CVarCallbackRegistry
local GetAuraDuration = C_UnitAuras.GetAuraDuration
local DURATION_ICON_MARGIN = 2

-- Guard secret values because canaccessvalue can raise from tainted code.
local function CanAccess(value)
    if type(value) == "nil" then return true end
    local ok, accessible = pcall(canaccessvalue, value)
    return ok and accessible == true
end

local function CreateDurationFormatter()
    local rounding = Enum.NumericRuleFormatRounding
    local formatter = C_StringUtil.CreateNumericRuleFormatter()
    formatter:SetBreakpoints({
        {
            threshold = 0,
            min = 0,
            step = 1,
            rounding = rounding.Down,
            format = "%ds",
        },
        {
            threshold = BUFF_DURATION_WARNING_TIME,
            format = "%dm",
            components = {
                { div = 60, step = 1, rounding = rounding.Up },
            },
        },
        {
            threshold = 86400,
            step = 3600,
            rounding = rounding.Down,
            format = "%dd",
            components = {
                { div = 86400, step = 1, rounding = rounding.Up },
            },
        },
    })
    assert(
        formatter:FormatNumber(0) == "0s"
            and formatter:FormatNumber(89.9) == "89s"
            and formatter:FormatNumber(90) == "2m"
            and formatter:FormatNumber(6960) == "116m"
            and formatter:FormatNumber(7200) == "120m"
            and formatter:FormatNumber(86400) == "1d",
        "SimpleBuffTimers: duration formatter check failed"
    )
    return formatter
end

local durationFormatter = CreateDurationFormatter()
local cachedButtonDurations = setmetatable({}, { __mode = "k" })

local function ClearCachedDuration(auraButton)
    cachedButtonDurations[auraButton] = nil
end

local function FetchAuraDuration(auraButton)
    local buttonInfo = auraButton.buttonInfo
    local unit = auraButton.unit
    local auraInstanceID = buttonInfo and buttonInfo.auraInstanceID
    if type(unit) ~= "string" or type(auraInstanceID) == "nil" then
        return false
    end
    if not (CanAccess(unit) and CanAccess(auraInstanceID)) then
        return false
    end
    local ok, durationObject = pcall(GetAuraDuration, unit, auraInstanceID)
    return (ok and durationObject) or false
end

local function UpdateAuraDurationText(auraButton, timeLeft)
    if auraButton.isExample or type(timeLeft) ~= "number" then return end
    if not CVarCallbackRegistry:GetCVarValueBool("buffDurations") then return end

    if CanAccess(timeLeft) then
        auraButton.Duration:SetText(durationFormatter:FormatNumber(timeLeft < 0 and 0 or timeLeft))
        return
    end

    local durationObject = cachedButtonDurations[auraButton]
    if durationObject == nil then
        durationObject = FetchAuraDuration(auraButton)
        cachedButtonDurations[auraButton] = durationObject
    end
    if not durationObject then return end

    local ok, formattedText = pcall(durationObject.FormatRemainingDuration, durationObject, durationFormatter)
    if ok and type(formattedText) ~= "nil" then
        auraButton.Duration:SetText(formattedText)
    end
end

local function ApplyDurationMargin(auraContainer, auras)
    if not (auraContainer and auras) then return end
    local point, relativePoint, offsetX, offsetY
    if auraContainer.isHorizontal then
        point = auraContainer.addIconsToTop and "BOTTOM" or "TOP"
        relativePoint = auraContainer.addIconsToTop and "TOP" or "BOTTOM"
        offsetX = 0
        offsetY = auraContainer.addIconsToTop and DURATION_ICON_MARGIN or -DURATION_ICON_MARGIN
    else
        point = auraContainer.addIconsToRight and "LEFT" or "RIGHT"
        relativePoint = auraContainer.addIconsToRight and "RIGHT" or "LEFT"
        offsetX = auraContainer.addIconsToRight and DURATION_ICON_MARGIN or -DURATION_ICON_MARGIN
        offsetY = 0
    end
    for _, auraButton in ipairs(auras) do
        if not auraButton.isAuraAnchor and auraButton.Duration and auraButton.Icon then
            auraButton.Duration:ClearAllPoints()
            auraButton.Duration:SetPoint(point, auraButton.Icon, relativePoint, offsetX, offsetY)
        end
    end
end

local function HookAuraContainerFrame(auraFrame)
    if not (auraFrame and auraFrame.auraFrames) then return end
    for _, auraButton in ipairs(auraFrame.auraFrames) do
        if not auraButton.isAuraAnchor and auraButton.UpdateDuration then
            hooksecurefunc(auraButton, "UpdateDuration", UpdateAuraDurationText)
            if auraButton.Update then
                hooksecurefunc(auraButton, "Update", ClearCachedDuration)
            end
            if auraButton.HookScript then
                auraButton:HookScript("OnHide", ClearCachedDuration)
            end
        end
    end
    local auraContainer = auraFrame.AuraContainer
    if auraContainer and auraContainer.UpdateGridLayout then
        hooksecurefunc(auraContainer, "UpdateGridLayout", ApplyDurationMargin)
        ApplyDurationMargin(auraContainer, auraFrame.auraFrames)
    end
end

HookAuraContainerFrame(BuffFrame)
HookAuraContainerFrame(DebuffFrame)
HookAuraContainerFrame(
    BuffFrame
        and BuffFrame.ConsolidatedBuffs
        and BuffFrame.ConsolidatedBuffs.Tooltip
        and BuffFrame.ConsolidatedBuffs.Tooltip.Auras
)
