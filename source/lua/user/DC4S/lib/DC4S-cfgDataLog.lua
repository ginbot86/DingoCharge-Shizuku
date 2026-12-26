--[[DingoCharge for Shizuku Platform - Data Log Configuration Menu
https://github.com/ginbot86/DingoCharge-Shizuku February 4, 2026.

Version history:
1.8.0: Added configuration panel to control data logging behaviour (2026-02-04).
1.9.0: Moved all user settings into a table for better organization (2026-02-06).
       Added ejection routine to default-setting code to conserve resources (2026-02-15).
       Added configuration panel to control log flushing behaviour (2026-02-16).
       Changed configuration panel layout to use two submenus (2026-02-16).
       Changed "Log Flushing" label in menu to "Log Auto-Save" (2026-03-16).]]

function cfgDataLog()
  local dataLogMenuSel = 0
  local dataLogMenuEntry = ""
  local logFlushMenuEntry = ""
  
  local function cfgDataLogSubmenu()
    local dataLogSubmenuSel = 0
    local dataLogSubmenuValue = ""
    
    while true do
      if settings.dataLogInterval == 0 then
        dataLogSubmenuValue = "Keep Current (Disabled)"
      else
        dataLogSubmenuValue = string.format("Keep Current (%ds)", settings.dataLogInterval)
      end
      dataLogSubmenuSel = screen.popMenu({dataLogSubmenuValue, "Disabled", "1s", "2s", "5s", "10s", "15s", "30s", "60s"})
      if dataLogSubmenuSel == 1 then
        settings.dataLogInterval = 0
        break
      elseif dataLogSubmenuSel == 2 then
        settings.dataLogInterval = 1
        break
      elseif dataLogSubmenuSel == 3 then
        settings.dataLogInterval = 2
        break
      elseif dataLogSubmenuSel == 4 then
        settings.dataLogInterval = 5
        break
      elseif dataLogSubmenuSel == 5 then
        settings.dataLogInterval = 10
        break
      elseif dataLogSubmenuSel == 6 then
        settings.dataLogInterval = 15
        break
      elseif dataLogSubmenuSel == 7 then
        settings.dataLogInterval = 30
        break
      elseif dataLogSubmenuSel == 8 then
        settings.dataLogInterval = 60
        break
      else
        break
      end
    end
    
    if settings.dataLogInterval == 0 then
      screen.popHint("Disabled", 1000)
    else
      screen.popHint(string.format("%ds", settings.dataLogInterval), 1000)
    end
  end
  
   local function cfgLogFlushSubmenu()
    local logFlushSubmenuSel = 0
    local logFlushSubmenuValue = ""
    
    while true do
      if settings.logFlushInterval == 0 then
        logFlushSubmenuValue = "Keep Current (Disabled)"
      else
        logFlushSubmenuValue = string.format("Keep Current (%ds)", settings.logFlushInterval)
      end
      logFlushSubmenuSel = screen.popMenu({logFlushSubmenuValue, "Disabled", "60s/1m", "120s/2m", "300s/5m", "600s/10m", "900s/15m", "1800s/30m", "3600s/1h"})
      if logFlushSubmenuSel == 1 then
        settings.logFlushInterval = 0
        break
      elseif logFlushSubmenuSel == 2 then
        settings.logFlushInterval = 60
        break
      elseif logFlushSubmenuSel == 3 then
        settings.logFlushInterval = 120
        break
      elseif logFlushSubmenuSel == 4 then
        settings.logFlushInterval = 300
        break
      elseif logFlushSubmenuSel == 5 then
        settings.logFlushInterval = 600
        break
      elseif logFlushSubmenuSel == 6 then
        settings.logFlushInterval = 900
        break
      elseif logFlushSubmenuSel == 7 then
        settings.logFlushInterval = 1800
        break
      elseif logFlushSubmenuSel == 8 then
        settings.logFlushInterval = 3600
        break
      else
        break
      end
    end
    
    if settings.logFlushInterval == 0 then
      screen.popHint("Disabled", 1000)
    else
      screen.popHint(string.format("%ds/%dm", settings.logFlushInterval, settings.logFlushInterval/60), 1000)
    end
  end
  
  -- start of function
  while true do
    if settings.dataLogInterval == 0 then
      dataLogMenuEntry = "Data Logging: Disabled"
    else
      dataLogMenuEntry = string.format("Data Logging: %ds", settings.dataLogInterval)
    end
    if settings.logFlushInterval == 0 then
      logFlushMenuEntry = "Log Auto-Save: Disabled"
    elseif settings.dataLogInterval == 0 then -- if data logging is disabled, then flushing doesn't really matter now, does it? :P
      logFlushMenuEntry = "Log Auto-Save: N/A"
    else
      logFlushMenuEntry = string.format("Log Auto-Save: %ds", settings.logFlushInterval)
    end
    
    dataLogMenuSel = screen.popMenu({"<       Advanced...     ", dataLogMenuEntry, logFlushMenuEntry, "Restore Defaults"})
    if dataLogMenuSel == 1 then
      cfgDataLogSubmenu()
    elseif dataLogMenuSel == 2 then
      cfgLogFlushSubmenu()
    elseif dataLogMenuSel == 3 then
      if (screen.popYesOrNo("Restore defaults?", color.yellow)) then
        loadLibrary("lua/user/DC4S/UserDefaults-DC4S")
        setDataLogDefaults()
        ejectDefaults()
        screen.popHint("Defaults Restored", 1000)
      end
    else
      break
    end
  end
  
  -- discard temporary variables and unload function
  dataLogMenuSel = nil
  dataLogMenuEntry = nil
  logFlushMenuEntry = nil
  cfgDataLog = nil
  package.loaded["lua/user/DC4S/lib/DC4S-cfgDataLog"] = nil
  collectgarbage("collect") -- clean up memory
end
