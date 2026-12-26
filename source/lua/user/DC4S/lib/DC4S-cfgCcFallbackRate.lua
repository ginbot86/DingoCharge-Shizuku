--[[DingoCharge for Shizuku Platform - Constant-Current Fallback Configuration Menu
https://github.com/ginbot86/DingoCharge-Shizuku December 15, 2022.

Version history:
1.4.0: Split off monolithic menu library functions into individual files (2022-12-15).
1.5.0: Fixed issue where configuration menu libraries remain resident in memory even when no longer needed (2023-01-21).
1.6.0: Changed header to point directly to official GitHub repository (2023-12-15).
1.9.0: Moved all user settings into a table for better organization (2026-02-06).
       Added ejection routine to default-setting code to conserve resources (2026-02-15).]]

function cfgCcFallbackRate()
  screen.clear()
  local cfgCcFallbackSel = 0
  local tmpCcRate = 0
  
  while true do
    cfgCcFallbackSel = screen.popMenu({string.format("Keep Current (%.2fC)",settings.ccFallbackRate),"Set CC Fallback Rate...", "Restore Defaults"})
    tmpCcRate = settings.ccFallbackRate
    if cfgCcFallbackSel == 1 then
      -- Integer, always >= 1C
      tmpCcRate = 1
      -- Tenths
      tmpCcRate = tmpCcRate + (0.1 * screen.popMenu({string.format("%0.1fxC",tmpCcRate),string.format("%0.1fxC",tmpCcRate + 0.1),string.format("%0.1fxC",tmpCcRate + 0.2),string.format("%0.1fxC",tmpCcRate + 0.3),string.format("%0.1fxC",tmpCcRate + 0.4),string.format("%0.1fxC",tmpCcRate + 0.5),string.format("%0.1fxC",tmpCcRate + 0.6),string.format("%0.1fxC",tmpCcRate + 0.7),string.format("%0.1fxC",tmpCcRate + 0.8),string.format("%0.1fxC",tmpCcRate + 0.9)}))    
     -- Hundredths
      tmpCcRate = tmpCcRate + (0.01 * screen.popMenu({string.format("%0.2fC",tmpCcRate),string.format("%0.2fC",tmpCcRate + 0.01),string.format("%0.2fC",tmpCcRate + 0.02),string.format("%0.2fC",tmpCcRate + 0.03),string.format("%0.2fC",tmpCcRate + 0.04),string.format("%0.2fC",tmpCcRate + 0.05),string.format("%0.2fC",tmpCcRate + 0.06),string.format("%0.2fC",tmpCcRate + 0.07),string.format("%0.2fC",tmpCcRate + 0.08),string.format("%0.2fC",tmpCcRate + 0.09)}))  
      break
    elseif cfgCcFallbackSel == 2 then
      if (screen.popYesOrNo("Restore defaults?",color.yellow)) then
        loadLibrary("lua/user/DC4S/UserDefaults-DC4S")
        setCcFallbackDefaults()
        ejectDefaults()
        screen.popHint("Defaults Restored", 1000)    
      end
    else
      break
    end
  end
  settings.ccFallbackRate = tmpCcRate
  screen.popHint(string.format("%0.2fC", settings.ccFallbackRate), 1000)
  -- discard temporary variables
  cfgCcFallbackSel = nil
  tmpCcRate = nil
  cfgCcFallbackRate = nil
  package.loaded["lua/user/DC4S/lib/DC4S-cfgCcFallbackRate"] = nil
  collectgarbage("collect") -- clean up memory
end