---@type boolean Whether screenshot-basic is available
local screenshotAvailable = GetResourceState("screenshot-basic") == "started"

---@type table<integer, number> Screenshot cooldowns per target source
local screenshotCooldowns = {}

---@type integer Screenshot cooldown in milliseconds
local SCREENSHOT_COOLDOWN = 5000

---Check if target is on screenshot cooldown
---@param targetSource integer Target player source
---@return boolean isOnCooldown
local function isOnScreenshotCooldown(targetSource)
    local now = GetGameTimer()
    if screenshotCooldowns[targetSource] and now < screenshotCooldowns[targetSource] then
        return true
    end
    return false
end

---Set screenshot cooldown for target
---@param targetSource integer Target player source
local function setScreenshotCooldown(targetSource)
    screenshotCooldowns[targetSource] = GetGameTimer() + SCREENSHOT_COOLDOWN
end

---Execute screenshot request and send directly to admin
---@param targetSource integer Target player source
---@param notifySource integer Source to notify on success/error
---@param reportId integer Report ID
---@param playerName string Player name
local function executeScreenshotRequest(targetSource, notifySource, reportId, playerName)
    Citizen.CreateThread(function()
        local success, err = pcall(function()
            exports["screenshot-basic"]:requestClientScreenshot(targetSource, {
                encoding = "jpg",
                quality = 0.85
            }, function(captureErr, data)
                if captureErr then
                    DebugPrint(("Screenshot capture failed: %s"):format(tostring(captureErr)))
                    NotifyPlayer(notifySource, L("screenshot_failed"), "error")
                    return
                end

                DebugPrint(("Screenshot captured, sending to admin"))

                -- Send screenshot directly to admin's NUI as base64
                TriggerClientEvent("sws-report:showScreenshotPopup", notifySource, {
                    imageData = data,
                    playerName = playerName,
                    reportId = reportId
                })

                NotifyPlayer(notifySource, L("screenshot_received", playerName), "success")
            end)
        end)

        if not success then
            PrintError(("Screenshot request failed: %s"):format(tostring(err)))
            NotifyPlayer(notifySource, L("screenshot_failed"), "error")
        end
    end)
end

---Take screenshot of player (admin action)
---@param adminSource integer Admin server ID
---@param reportId integer Report ID
function ScreenshotPlayer(adminSource, reportId)
    if not screenshotAvailable then
        NotifyPlayer(adminSource, L("screenshot_unavailable"), "error")
        return
    end

    local report = Reports[reportId]

    if not report then
        NotifyPlayer(adminSource, L("error_not_found"), "error")
        return
    end

    local playerData = GetPlayerByIdentifier(report:getPlayerId())

    if not playerData then
        NotifyPlayer(adminSource, L("player_offline"), "error")
        return
    end

    if isOnScreenshotCooldown(playerData.source) then
        NotifyPlayer(adminSource, L("screenshot_cooldown"), "error")
        return
    end

    setScreenshotCooldown(playerData.source)

    NotifyPlayer(adminSource, L("screenshot_requested"), "info")

    DebugPrint(("Admin %s requested screenshot from player %s (Report #%d)"):format(
        Players[adminSource].name,
        playerData.name,
        reportId
    ))

    executeScreenshotRequest(playerData.source, adminSource, reportId, playerData.name)

    TriggerEvent("sws-report:discord:adminAction", "screenshot_player", Players[adminSource], playerData, reportId)
end

---User requests to take their own screenshot (camera button in chat)
---@param reportId integer Report ID
RegisterNetEvent("sws-report:requestUserScreenshot", function(reportId)
    local source = source

    if not IsValidReportId(reportId) then
        return
    end

    if not screenshotAvailable then
        NotifyPlayer(source, L("screenshot_unavailable"), "error")
        return
    end

    local player = GetPlayerData(source)
    if not player then
        return
    end

    local report = Reports[reportId]
    if not report then
        NotifyPlayer(source, L("error_not_found"), "error")
        return
    end

    local isAdmin = IsPlayerAdmin(source)
    local isOwner = report:getPlayerId() == player.identifier

    if not isAdmin and not isOwner then
        NotifyPlayer(source, L("error_no_permission"), "error")
        return
    end

    if isOnScreenshotCooldown(source) then
        NotifyPlayer(source, L("screenshot_cooldown"), "error")
        return
    end

    setScreenshotCooldown(source)

    DebugPrint(("User %s taking screenshot for report %d"):format(player.name, reportId))

    -- Take screenshot and send as message with image
    Citizen.CreateThread(function()
        local success, err = pcall(function()
            exports["screenshot-basic"]:requestClientScreenshot(source, {
                encoding = "jpg",
                quality = 0.85
            }, function(captureErr, data)
                if captureErr then
                    NotifyPlayer(source, L("screenshot_failed"), "error")
                    return
                end

                -- Send screenshot as base64 message
                TriggerClientEvent("sws-report:screenshotCaptured", source, {
                    reportId = reportId,
                    imageData = data
                })

                NotifyPlayer(source, L("screenshot_uploaded"), "success")
            end)
        end)

        if not success then
            NotifyPlayer(source, L("screenshot_failed"), "error")
        end
    end)
end)