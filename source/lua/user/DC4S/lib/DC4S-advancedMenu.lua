--[[DingoCharge for Shizuku Platform - Advanced Configuration Menu
https://github.com/ginbot86/DingoCharge-Shizuku December 15, 2022.

Version history:
1.4.0: Split off monolithic menu library functions into individual files (2022-12-15).
1.5.0: Changed how aggressive GC is enabled/disabled; set aggressiveGcThreshold to 0 instead of isAggressiveGcEnabled to false (not that you should do this anyway...) (2023-01-08).
1.6.0: Changed header to point directly to official GitHub repository (2023-12-15).
1.7.0: Added configuration panel to control wait-for-battery timeout behaviour (2026-01-10).
1.9.0: Moved all user settings into a table for better organization (2026-02-06).
       Migrated "require" library loads to new DingoCharge protected runtime-provided loadLibrary() function (2026-02-10).
       Added configuration panel to control post-termination/fault overvoltage clamping behaviour (2026-02-11).
       Added ejection routine to default-setting code to conserve resources (2026-02-15).
       Changed data logging configuration panel layout to use two submenus (2026-02-16).]]

function advancedMenu()
  local advMenuSel = 0
  local gcMenuEntry = " "
  local soundMenuEntry = " "
  local tempDisplayMenuEntry = " "
  local timeLimitMenuEntry = " "
  local waitForBatteryMenuEntry = " "
  local dataLogMenuEntry = " "
  
  while true do
      collectgarbage("collect") -- clean up memory before we get into the menus
    if settings.aggressiveGcThreshold == 0 then
      gcMenuEntry = "Aggressive GC: Disabled"
    else
      gcMenuEntry = string.format("Aggressive GC: %.0fK", settings.aggressiveGcThreshold / 1024)
    end
    if settings.isSystemSoundsEnabled then
      soundMenuEntry = "System Sounds: On"
    else
      soundMenuEntry = "System Sounds: Off"
    end
    if settings.isTempDisplayF then
      tempDisplayMenuEntry = "Temperature Display: \2" -- degF
    else
      tempDisplayMenuEntry = "Temperature Display: \1" -- degC
    end
    if settings.timeLimitHours == 0 then
      timeLimitMenuEntry = "Time Limit: Disabled"
    else
      timeLimitMenuEntry = string.format("Time Limit: %dh", settings.timeLimitHours)
    end
    if settings.waitForBatteryTimeout == 0 then
      waitForBatteryMenuEntry = "Wait for Batt: Disabled"
    else
      waitForBatteryMenuEntry = string.format("Wait for Batt: %ds", settings.waitForBatteryTimeout)
    end

    screen.clear()
    advMenuSel = screen.popMenu({"<       Main Menu       ", "Battery Precharge...", string.format("Cable Resistance: %.3f\3", settings.cableResistance), string.format("CC Fallback: %.2fC", settings.ccFallbackRate),"Chg Reg Deadband...", tempDisplayMenuEntry, "Ext Temp Sensor...", timeLimitMenuEntry, string.format("Refresh Rate: %d ms",settings.refreshInterval), gcMenuEntry, soundMenuEntry, waitForBatteryMenuEntry, "Data Logging...", string.format("TC OVC: %.3fV/%.3fV", settings.clampVpc, settings.clampVpc * settings.numCells), "Restore All Defaults"})
    screen.clear()
    if advMenuSel == 1 then
      loadLibrary("lua/user/DC4S/lib/DC4S-cfgPreChg")
      cfgPreChg()
    elseif advMenuSel == 2 then
      loadLibrary("lua/user/DC4S/lib/DC4S-cfgCableRes")
      cfgCableRes()
    elseif advMenuSel == 3 then
      loadLibrary("lua/user/DC4S/lib/DC4S-cfgCcFallbackRate")
      cfgCcFallbackRate()
    elseif advMenuSel == 4 then
      loadLibrary("lua/user/DC4S/lib/DC4S-cfgDeadband")
      cfgDeadband() 
    elseif advMenuSel == 5 then
      loadLibrary("lua/user/DC4S/lib/DC4S-cfgTempDisplay")
      cfgTempDisplay()
    elseif advMenuSel == 6 then
      loadLibrary("lua/user/DC4S/lib/DC4S-cfgExtTemp")
      cfgExtTemp()
    elseif advMenuSel == 7 then
      loadLibrary("lua/user/DC4S/lib/DC4S-cfgTimeLimit")
      cfgTimeLimit()
    elseif advMenuSel == 8 then
      loadLibrary("lua/user/DC4S/lib/DC4S-cfgRefreshRate")
      cfgRefreshRate()
    elseif advMenuSel == 9 then
      loadLibrary("lua/user/DC4S/lib/DC4S-cfgAggressiveGc")
      cfgAggressiveGc()
    elseif advMenuSel == 10 then
      loadLibrary("lua/user/DC4S/lib/DC4S-cfgSounds")
      cfgSounds()
    elseif advMenuSel == 11 then
      loadLibrary("lua/user/DC4S/lib/DC4S-cfgWaitForBattery")
      cfgWaitForBattery()
    elseif advMenuSel == 12 then
      loadLibrary("lua/user/DC4S/lib/DC4S-cfgDataLog")
      cfgDataLog()
    elseif advMenuSel == 13 then
      loadLibrary("lua/user/DC4S/lib/DC4S-cfgClampVpc")
      cfgClampVpc()
    elseif advMenuSel == 14 then
      if (screen.popYesOrNo("Restore defaults?",color.yellow)) then
        loadLibrary("lua/user/DC4S/UserDefaults-DC4S")
        resetAllDefaults()
        ejectDefaults()
        screen.popHint("Defaults Restored", 1000)
      end
    else
      break
    end
  end
  advancedMenu = nil
  package.loaded["lua/user/DC4S/lib/DC4S-advancedMenu"] = nil
  collectgarbage("collect") -- clean up memory
end