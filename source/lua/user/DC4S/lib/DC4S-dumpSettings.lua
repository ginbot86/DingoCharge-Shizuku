--[[DingoCharge for Shizuku Platform - User Settings Dump Helper
https://github.com/ginbot86/DingoCharge-Shizuku February 4, 2026.

Version history:
1.9.0: Added a function to dump present settings to disk (2026-02-11).
       Moved error dialog code out from runCharger() (2026-02-16).
       Added PDO table dumping for offline diagnostics (2026-02-18).
       Removed unnecessary two-space indent for first configuration row (2026-12-10).]]

function dumpSettings()
  local dumpFile
  local function eject()
    if dumpFile then
      dumpFile:close()
      dumpFile = nil
    end
    dumpSettings = nil
    package.loaded["lua/user/DC4S/lib/DC4S-dumpSettings"] = nil
    collectgarbage("collect")
  end

  local function doDump()
    local returnString = "SOMETHING broke..." -- be sure to limit string length to 18 chars so auto-wrap won't overflow the screen.popYesOrNo() input
    collectgarbage("collect")
    dumpFile = io.open(settings.settingsDumpFileName, "w")
    if not dumpFile then
      returnString = "Can't create file!"
      return false, returnString
    end
    
    -- dump the settings table
    if sys.gFreeHeap() < 4096 then -- 2k free memory margin + 2k to format the snapshot table as text
      dumpFile:write("Charge settings:\n  (not enough free memory to record settings: " .. tostring(sys.gFreeHeap()) .. " < 10240B)")
      returnString = "Not enough memory!"
      return false, returnString
    end
    dumpFile:write("Charge settings (free mem = " .. tostring(sys.gFreeHeap()) .. "B):\n")
    for item, value in pairs(settings) do
      dumpFile:write("  " .. tostring(item), " = ", tostring(value), "\n")
    end
    collectgarbage("collect")
    
    -- dump the PDO table
    if type(pdos) ~= "table" then
      dumpFile:write("PDO table (free mem = ", tostring(sys.gFreeHeap()), "B):\n  (PDOs never loaded or data unavailable)\n")
    elseif sys.gFreeHeap() < 4096 then -- 2k free memory margin + 2k to format the snapshot table as text
      dumpFile:write("PDO table:\n  (not enough free memory to record PDOs: " .. tostring(sys.gFreeHeap()) .. " < 4096)")
    else
      dumpFile:write("PDO table (free mem = " .. tostring(sys.gFreeHeap()) .. "B):\n")     
      local function getPdoInfo(pdo)
        local outputString = "  PDO " .. tostring(pdo) .. "/" .. tostring(#pdos) ..": "
        if pdos[pdo].type == pdSink.FIXED then
          outputString = outputString .. "Fix " .. string.format("%.2fV ", pdos[pdo].voltage)
        elseif pdos[pdo].type == pdSink.AUGMENTED then
          outputString = outputString .. "PPS " .. string.format("%.2fV~%.2fV ", pdos[pdo].voltage, pdos[pdo].voltageMax)
        else
          return outputString .. "???"
        end
        return outputString .. string.format("%.2fA\n", pdos[pdo].currentMax)
      end
      for pdoIndex = 0, #pdos do
        dumpFile:write(getPdoInfo(pdoIndex))
      end
      dumpFile:flush()
    end
    return true
  end

  -- start of function
  if settings.dataLogInterval == 0 then
    eject()
    return true -- even if we're not supposed to log, just signal success
  end
  printStatusbar("Creating config log...", color.lightGreen, color.lightGreen)
  screen.forceUpdate()
  local isDumped, errorString = doDump()
  if not isDumped then
    if settings.isSystemSoundsEnabled then
      buzzer.system(sysSound.alarm)
    end
    if screen.popYesOrNo("Can't log config:\n" .. errorString .. "\n* Confirm: exit to\n  main menu\n* Cancel: ignore", color.red) then -- too bad I can't rename "Cancel" and "Confirm" on this dialog, or set a title >.>
      eject()
      return false
    end
  end
  eject() -- all ejects will close the dump file if it was successfully opened and written
  return true
end