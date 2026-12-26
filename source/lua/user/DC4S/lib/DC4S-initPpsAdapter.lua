--[[DingoCharge for Shizuku Platform - PPS Adapter Check/Initialization Helper
https://github.com/ginbot86/DingoCharge-Shizuku February 1, 2026.

Version history:
1.9.0: Split off PPS adapter check/initialization into a separate file which unloads upon termination to conserve memory (2026-02-01).
       Refactored charging setup flow for better readability and maintainability (2026-02-01).
       Moved all user settings into a table for better organization (2026-02-07).
       Moved minimum battery voltage check into compatibility test to avoid a "compatible" message followed by a "charge failed" error (2026-02-09).
       Migrated "require" library loads to new DingoCharge protected runtime-provided loadLibrary() function (2026-02-10).
       Added retry support to the initial PPS request (2026-12-12).
       Fixed issue where an adapter does not change Vbus immediately, causing a Vbus overshoot due to offset overcompensation (2026-12-15).]]

function initPpsAdapter(initialVbat)
  local PD_REQUEST_COOLDOWN_MS = 100
  local MAX_RETRIES = 10
  local VBUS_OFFSET_THRESHOLD = 0.5

  local function eject()
    initPpsAdapter = nil
    package.loaded["lua/user/DC4S/lib/DC4S-initPpsAdapter"] = nil
    collectgarbage("collect")
  end
  
  local function doPpsRequest(requestVoltage)
    while true do
      -- display a please-wait screen; can be visible for several seconds and could otherwise be perceived as a software hang
      screen.clear()
      screen.showDialog("Please Wait...","", 0, true, color.cyan)
      screen.showString(26, 38, "Stabilizing adapter", font.f1212, color.cyan)
      screen.showString(26, 52, "output voltage...", font.f1212, color.cyan)
      screen.showString(14, 82, "Do not connect battery", font.f1212, color.orange)
      screen.showString(14, 94, "until prompted to!", font.f1212, color.orange)
      if (pdSink.request(bestPdo, requestVoltage, maxCurrent) == pdSink.OK) then
        return true
      else
        if settings.isSystemSoundsEnabled then
          buzzer.system(sysSound.alarm)
        end
        if screen.popYesOrNo("PD request failed!\n\n* Confirm: exit to\n  main menu\n* Cancel: retry", color.red) then
          closePdSession()
          return false
        end
      end
    end
  end
  
  -- *** start of function ***

  -- preflight check: make sure the adapter is capable of our desired charge settings; if it is, the compatibility test will give us our PPS settings to use (min/max voltage, max current, PDO number). if the battery is too low to safely precharge (voltage less than PPS minimum), that's considered a compatibility failure as well
  loadLibrary("lua/user/DC4S/lib/DC4S-testCompatibility")
  if not testCompatibility(false, initialVbat, false) then -- skip the "Adapter compatible!" message
    eject()
    return false
  end

  -- minimum battery voltage check used to live here, but it makes more sense to put it in the compatibility test

  -- preflight checks complete; prepare for takeoff!
  
  initialVbusRetries = 0

  repeat
    -- request initial battery voltage from the adapter
    if not doPpsRequest(initialVbat) then
      eject()
      return false
    end

    initialVbus = meter.readVoltage()
    vbusOffset = initialVbus - initialVbat
    targetVoltage = (math.ceil((initialVbat - vbusOffset) / 0.02) * 0.02) + 0.04 -- round up to nearest 0.02 and go up 2 steps. this will allow current flow into the battery to be used as a battery detection mechanism
    if math.abs(vbusOffset) < VBUS_OFFSET_THRESHOLD then
      break
    else
      initialVbusRetries = initialVbusRetries + 1
    end
    delay.ms(PD_REQUEST_COOLDOWN_MS) -- "FUSB302 IIC Timeout!!" could occur with some PD3.1 EPR setups
  until initialVbusRetries > MAX_RETRIES
  
  -- make sure the adjusted target voltage is within range of our selected PDO
  if (targetVoltage > maxVoltage) then
    targetVoltage = maxVoltage
  elseif (targetVoltage < minVoltage) then
    targetVoltage = minVoltage
  end

  -- final check: request the adjusted target from the adapter
  if not doPpsRequest(targetVoltage) then
    eject()
    return false
  end

  --vbusOffset = nil
  --initialVbus = nil
  eject()
  return true
end