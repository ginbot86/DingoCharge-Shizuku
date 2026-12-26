--[[DingoCharge for Shizuku Platform - Precharge Configuration Parent Menu
https://github.com/ginbot86/DingoCharge-Shizuku December 15, 2022.

Version history:
1.4.0: Split off monolithic menu library functions into individual files (2022-12-15).
1.5.0: Fixed issue where configuration menu libraries remain resident in memory even when no longer needed (2023-01-21).
1.6.0: Changed header to point directly to official GitHub repository (2023-12-15).
1.9.0: Moved all user settings into a table for better organization (2026-02-06).
       Migrated "require" library loads to new DingoCharge protected runtime-provided loadLibrary() function (2026-02-10).
Added ejection routine to default-setting code to conserve resources (2026-02-15).]]

function cfgPreChg()
  local preChgSel = 0
  while true do
    screen.clear()
    preChgSel = screen.popMenu({"<       Advanced...     ", string.format("PChg Volt: %0.2fV/%0.2fV",settings.voltsPerCellPrecharge,(settings.voltsPerCellPrecharge * settings.numCells)), string.format("PChg Rate: %0.2fC/%.3fA",settings.prechargeCRate, settings.prechargeCRate * settings.chargeCurrent), "Restore Defaults"})
    screen.clear()
    if preChgSel == 1 then
      loadLibrary("lua/user/DC4S/lib/DC4S-cfgPChgVpc")
      cfgPChgVpc()
    elseif preChgSel == 2 then
      loadLibrary("lua/user/DC4S/lib/DC4S-cfgPChgCRate")
      cfgPChgCRate()
    elseif preChgSel == 3 then
      if (screen.popYesOrNo("Restore defaults?",color.yellow)) then
      loadLibrary("lua/user/DC4S/UserDefaults-DC4S")
      setPChgDefaults()
      ejectDefaults()
      screen.popHint("Defaults Restored", 1000)
      end
    else
      break
    end
  end
  -- discard temporary variables
  preChgSel = nil
  cfgPreChg = nil
  package.loaded["lua/user/DC4S/lib/DC4S-cfgPreChg"] = nil
  collectgarbage("collect") -- clean up memory
end