--[[DC4S: DingoCharge for Shizuku Platform (YK-Lab YK001, AVHzY CT-3, Power-Z KT002, ATORCH UT18, Helpers Lab XB001A) - Protected Runtime (Launcher & Crash Handler)
Li-ion CC/CV Charger via USB-C PD PPS, by Jason Gin.
https://github.com/ginbot86/DingoCharge-Shizuku November 16, 2021.

Version history:
1.8.0: Moved main code into a separate file; all new version changes will be recorded in DC4S-main.lua source (2026-01-30).
       Replaced main code with a crash handler that will save a log and can print error information on-screen if desired (2026-01-30).
1.9.0: Tweaked crash log timestamp; removed extraneous "UTC" marker and newline (2026-02-01).
       Changed comments header to reflect that the launcher/crash handler is effectively a protected runtime (2026-02-04).
       Added a stack traceback to the crash log for enhanced debugging (2026-02-04).
       Added a charging state snapshot for more context in the event of a crash (2026-02-07).
       Added a check if screen.open() was previously called to prevent a "screen.open() failed" crash (2026-02-07).
       Added library loader function (2026-02-07).
       Moved all user settings into a table for better organization (2026-02-06).
       Added safeguards to skip the detailed error screen if free memory is too low (2026-02-08).
       Added charge settings dump support (2026-02-11).
       Added memory margin safeguards to ensure crash gracefully instead of attempting a risky library load that consumes too much memory (2026-02-12).
       Added global and PDO table dumping for offline diagnostics (2026-02-18).
       Fixed issue where snapshot table would always indicate that session data was unavailable (2026-05-29).
       Added dumping of the last live PDO table received from the adapter to help diagnose if it changed unexpectedly (2026-12-15).
       Added detailed error logs for dofile() errors in precompiled code (2026-12-17).]]

-- Global functions, accessible to apps running in the protected runtime
function loadLibrary(path, isPermissive)
  isPermissive = isPermissive or false
  local isLoaded, message
  local MEM_MARGIN = 1.6 -- multiplier for predicted peak
  local MEM_FLOOR = 4096 -- refuse to load even a small module if we have less than this available
  local ERR_NOT_FOUND, ERR_LOW_MEM = -1, -2

  -- helper function: get file size and check against memory budget
  local function getSize(filePath)
    local testFile = io.open(filePath, "rb")
    if not testFile then
      return ERR_NOT_FOUND
    end
    local size = testFile:seek("end")
    testFile:close()
    if sys.gFreeHeap() < size * MEM_MARGIN then
      return ERR_LOW_MEM, size
    end
    return size, size -- first return for ease of later code reuse
  end
  
  local function countGlobals()
    local n = 0
    for _ in pairs(_G) do n = n + 1 end
    return n
  end

  -- try to load direct path first, then append .lc, then .lua as a fallback
  -- local extensions = {"", ".lc", ".lua"}
  -- or... maybe .lua first for prototyping?
  local extensions = {"", ".lua", ".lc"}

  for _, extension in ipairs(extensions) do
    local fullPath = path .. extension
    local check, fileSize = getSize(fullPath)

    if check == ERR_NOT_FOUND then
      -- skip missing files silently; will be handled later in the function
    elseif check == ERR_LOW_MEM then
      error("Insufficient memory to load '" .. fullPath .. "': " .. tostring(sys.gFreeHeap()) .. " < budgeted " .. tostring(math.floor(fileSize * MEM_MARGIN)), 2) -- formats like "Insufficient memory to load 0:/path/to/lua.lc: 1234 < budgeted 4567"
    elseif sys.gFreeHeap() < MEM_FLOOR then
      error("Insufficient memory to load '" .. fullPath .. "': " .. tostring(sys.gFreeHeap()) .. " < " .. tostring(MEM_FLOOR))
    else
      print("Size of '" .. fullPath .. "': " .. tostring(fileSize) .. "; free mem: " .. tostring(sys.gFreeHeap()) .. "/" .. tostring(sys.gFreeHeapEver()) .. "; globals count: " .. tostring(countGlobals()))
    end

    -- Attempt to load and bail out if dofile() fails with an explicit error
    isLoaded, message = pcall(dofile, fullPath)
    if isLoaded then
      if extension == ".lua" then
        print("Warning: loaded '" .. fullPath .. "' from source. Compile to .lc to reduce memory use.")
      end
      print("Loaded successfully; free mem " .. tostring(sys.gFreeHeap()) .. "/" .. tostring(sys.gFreeHeapEver()) .. "; globals count: " .. tostring(countGlobals()))
      return true, message
    elseif not string.match(message, "No error") then -- missing files say "No error (errno = 0)" so we can exclude that
      error("dofile() failed: " .. message, 2)
    end
  end

  -- If we get here, neither source nor bytecode files could be found
  message = "Cannot find '" .. path .. "'"
  if not isPermissive then
    error(message, 2)
  else
    print("Warning: " .. message .. ". Continuing by request.")
    return false, nil
  end
end

-- Start of protected runtime functionality
function launch() -- wrap the main code so xpcall() can catch any errors that would normally crash to the Shizuku MainUI
  if not screen.isOpen() and screen.open() ~= screen.OK then -- note: screen.isOpen() is an undocumented API call but it makes sense that it should've existed in the first place. screen.open() is not idempotent, so re-calling it when it's been previously opened will cause a runtime error/crash
    error("screen.open() failed") -- we can't show the error on-screen if screen.open() fails, but a log will still be saved
  end
  -- Main code is stored in a separate file:
  print("Preparing to load main routine; free mem = " .. tostring(sys.gFreeHeap()) .. "/" .. tostring(sys.gFreeHeapEver()))
  require "lua/user/DC4S/lib/DC4S-main"
  print("Load successful; free mem = " .. tostring(sys.gFreeHeap()) .. "/" .. tostring(sys.gFreeHeapEver()))
  main()
end

local runtimeStatus = 0 -- will be passed to os.exit()

local function enhancedErrorHandler(errorInfo)
  if sys.gFreeHeap() < 4096 then -- we probably could still handle a traceback, but if we're this low on RAM then it's best to just get a basic error instead
    return errorInfo
  end
  return debug.traceback(errorInfo, 2)  -- skip xpcall frames so that only the calling function(s) are visible and not the handler itself
end

 -- run the main code and invoke crash handler if any fatal error occurs
 print("Launching DingoCharge protected runtime; free mem = " .. tostring(sys.gFreeHeap()) .. "/" .. tostring(sys.gFreeHeapEver()))
local isNormalExit, crashMessage = xpcall(function() launch() end, enhancedErrorHandler)

if not isNormalExit then
  if _G.__crashActive then os.exit(-1) end -- just in case there's another background crash handler, if so then we'll back off
  _G.__crashActive = true
  local function v(x) -- just in case version variables weren't set, print a '?' instead of crashing the crash handler
    return tostring(x or "?")
  end

  -- First things first, try to save a crash log
  local logFile = io.open("DC4S-CrashLog.txt", "w")
  if type(settings) ~= "table" then
    settings = {configVerMajor = "X",
                configVerMinor = "X",
                configPatchVer = "X",
                errorMessage = "Settings table unavailable"} -- avoid nil reference crash in handler
  end
  if logFile then
    logFile:write("DingoCharge Crash Report\n")
    logFile:write("Error message: ", tostring(crashMessage), "\n")
    logFile:write("Script: v", v(scriptVerMajor), ".", v(scriptVerMinor), ".", v(scriptPatchVer), "\n")
    logFile:write("Config: v", v(settings.configVerMajor), ".", v(settings.configVerMinor), ".", v(settings.configPatchVer), "\n")
    logFile:write("HW: ", sys.verToString(sys.gHWVer()), "\n")
    logFile:write("FW: ", sys.verToString(sys.gFWVer()), "\n")
    logFile:write("API: ", sys.verToString(sys.gLuaAPIVer()), "\n")
    logFile:write("Mem (free/lowest): ", sys.gFreeHeap(), "/", sys.gFreeHeapEver(), "\n")
    logFile:write("Tick: ", sys.gTick(), "\n")
    logFile:write("Timestamp: ", os.date("%Y-%m-%d %H:%M:%S UTC\n"))
    logFile:flush() -- in case we OOM trying to dump the snapshot table and our free-RAM safeguard fails
    
    collectgarbage("collect")
    delay.ms(50)
    collectgarbage("collect") -- maximize chances we have enough free memory to dump the snapshot table
    
    if type(snapshot) ~= "table" then
      logFile:write("Charging state snapshot (free mem = ", tostring(sys.gFreeHeap()), "B):\n  (charge session never started: table not in memory)\n")
    elseif sys.gFreeHeap() < 4096 then -- 2k free memory margin + 2k to format the snapshot table as text
      logFile:write("Charging state snapshot:\n  (not enough free memory to record snapshot: " .. tostring(sys.gFreeHeap()) .. " < 4096)\n")
    else
      logFile:write("Charging state snapshot (free mem = " .. tostring(sys.gFreeHeap()) .. "B):\n")
      for item, value in pairs(snapshot) do
        logFile:write("  " .. tostring(item), " = ", tostring(value), "\n")
      end
      logFile:flush()
    end
    
    if sys.gFreeHeap() < 4096 then
      snapshot = nil -- need to free up memory to save settings, so jettison the snapshot table now that it's already been saved to disk
      collectgarbage("collect")
    end
    
    if type(settings) ~= "table" then
      logFile:write("Charge settings (free mem = ", tostring(sys.gFreeHeap()), "B):\n  (settings never loaded or data unavailable)\n")
    elseif sys.gFreeHeap() < 4096 then -- 2k free memory margin + 2k to format the snapshot table as text
      logFile:write("Charge settings:\n  (not enough free memory to record settings: " .. tostring(sys.gFreeHeap()) .. " < 4096)")
    else
      logFile:write("Charge settings (free mem = " .. tostring(sys.gFreeHeap()) .. "B):\n")
      for item, value in pairs(settings) do
        logFile:write("  " .. tostring(item), " = ", tostring(value), "\n")
      end
      logFile:flush()
    end

    -- dump the cached PDO table
    if type(pdos) ~= "table" then
      logFile:write("Cached PDO table (free mem = ", tostring(sys.gFreeHeap()), "B):\n  (PDOs never loaded or data unavailable)\n")
    elseif sys.gFreeHeap() < 4096 then -- 2k free memory margin + 2k to format the snapshot table as text
      logFile:write("Cached PDO table:\n  (not enough free memory to record PDOs: " .. tostring(sys.gFreeHeap()) .. " < 4096)")
    else
      logFile:write("Cached PDO table (free mem = " .. tostring(sys.gFreeHeap()) .. "B):\n")     
      local function getPdoInfo(pdo)
        local outputString = "  PDO " .. tostring(pdo) .. "/" .. tostring(#pdos) ..": "
        if pdos[pdo].type == pdSink.FIXED then
          outputString = outputString .. "Fix " .. string.format("%.2fV ", pdos[pdo].voltage)
        elseif pdos[pdo].type == pdSink.AUGMENTED then
          outputString = outputString .. "PPS " .. string.format("%.2fV~%.2fV ", pdos[pdo].voltage, pdos[pdo].voltageMax)
        else
          return outputString .. "??? "
        end
        return outputString .. string.format("%.2fA\n", pdos[pdo].currentMax)
      end
      for pdoIndex = 0, #pdos do
        logFile:write(getPdoInfo(pdoIndex))
      end
      logFile:flush()
      if sys.gFreeHeap() < 4096 then
        pdos = nil -- if the PDO table is dumped then we can discard it from memory if we're running low
        collectgarbage("collect")
      end
    end

    -- dump the adapter PDO table (maybe it changed from under our feet?)
    if not pdSink.isInited() then
      logFile:write("PDO table from adapter (free mem = ", tostring(sys.gFreeHeap()), "B):\n  (pdSink module is not open)\n")
    else
      if not pdSink.isSrcCapReceived() then
        logFile:write("PDO table from adapter (free mem = ", tostring(sys.gFreeHeap()), "B):\n  (PPS not supported upon refresh or data unavailable)\n")
      elseif sys.gFreeHeap() < 4096 then -- 2k free memory margin + 2k to format the snapshot table as text
        logFile:write("PDO table from adapter:\n  (not enough free memory to record PDOs: " .. tostring(sys.gFreeHeap()) .. " < 4096)")
      else
        logFile:write("PDO table from adapter (free mem = " .. tostring(sys.gFreeHeap()) .. "B):\n")
        local function getPdoInfo(pdo)
          local outputString = "  PDO " .. tostring(pdo) .. "/" .. tostring(pdSink.getNumofSrcCap() - 1) ..": "
          if pdSink.getSrcCap(pdo).type == pdSink.FIXED then
            outputString = outputString .. "Fix " .. string.format("%.2fV ", pdSink.getSrcCap(pdo).voltage)
          elseif pdSink.getSrcCap(pdo).type == pdSink.AUGMENTED then
            outputString = outputString .. "PPS " .. string.format("%.2fV~%.2fV ", pdSink.getSrcCap(pdo).voltage, pdSink.getSrcCap(pdo).voltageMax)
          else
            return outputString .. "??? "
          end
          return outputString .. string.format("%.2fA\n", pdSink.getSrcCap(pdo).currentMax)
        end
        for pdoIndex = 0, (pdSink.getNumofSrcCap() - 1) do -- reading out of bounds can return stale PDO data
          logFile:write(getPdoInfo(pdoIndex))
        end
        logFile:flush()   
      end      
    end
    collectgarbage("collect")
    
    if sys.gFreeHeap() < 4096 then -- 2k free memory margin + 2k to format the global table as text
      logFile:write("Global table:\n  (not enough free memory to record global table: " .. tostring(sys.gFreeHeap()) .. " < 4096)")
    else
      logFile:write("Global table (free mem = " .. tostring(sys.gFreeHeap()) .. "B):\n")
      for item, value in pairs(_G) do
        logFile:write("  " .. (item), " = ", tostring(value), "\n")
      end
      logFile:flush()
    end
    
    logFile:close()
  else
    print("Failed to save crash log (today is not a good day x.x)")
  end

  collectgarbage("collect")-- if we're low on memory, increase our chances we have enough that we can provide the option for detailed on-screen error info
  
  buzzer.system(sysSound.finished) -- play sound regardless of user preference to indicate failure condition. if this throws its own exception then at least all pertinent crash data is already dumped
  
  if sys.gFreeHeap() < 3072 then -- this little free memory has a chance it'd kill the system hard if we try to get fancy with the error screen (2k once resulted in a successful error screen but with ~560 bytes to spare... too close for comfort. we're too big for full debug builds now... >.>)
    screen.popHint("Crash Log Saved", 1000, color.red)
    screen.popHint("/DC4S-CrashLog.txt", 1500, color.red)
    print("Insufficient free memory to show detailed error screen")
    os.exit(-1) -- just bail out now and let Shizuku API exit cleanup do the rest
  end
  
  local function stripPathAndClean(errorStr)
    errorStr = tostring(errorStr)
    -- stripped modules will have "?:0" to indicate no debug file/line
    if errorStr:match("^%?:0: ") then
      return errorStr:sub(5) -- remove "?:0: "
    end
    
    -- if a debug-built module is the direct cause of the crash, strip away the leading file path and show only the file name and line at the start of the message
    local cleaned = errorStr:gsub("0:/", "")
    cleaned = cleaned:gsub("lua/user/", "")
    cleaned = cleaned:gsub("DC4S/", "")
    cleaned = cleaned:gsub("lib/", "")
    cleaned = cleaned:gsub("^[^:]+:(/.+/)([^/:]+:%d+:)", "%2")
    return cleaned
  end
  
  local screenLines = { -- yes, this duplicates the previous log, but this one needs to be length-limited to fit on screen
    "DingoCharge Crash Report",
    "Error message:",
    string.sub(stripPathAndClean(crashMessage:match("([^\n]+)")), 1, 52),
    "Script: v" .. v(scriptVerMajor) .. "." .. v(scriptVerMinor) .. "." .. v(scriptPatchVer),
    "Config: v" .. v(settings.configVerMajor) .. "." .. v(settings.configVerMinor) .. "." .. v(settings.configPatchVer),
    "HW: " .. sys.verToString(sys.gHWVer()),
    "FW: " .. sys.verToString(sys.gFWVer()),
    "API: " .. sys.verToString(sys.gLuaAPIVer()),
    "Mem: " .. sys.gFreeHeap() .. "/" .. sys.gFreeHeapEver(),
    "Tick: " .. sys.gTick(),
    os.date("%Y-%m-%d %H:%M:%S UTC"),
    "Log: /DC4S-CrashLog.txt" }
  local crashBuffer = table.concat(screenLines, "\n")
  print(crashBuffer) -- Shizuku PC software gets a copy of the on-screen error message if it's running and connected via USB at crash time ("Lua Script" tab -> "Terminal" sub-tab)

  -- only attempt to present an error UI if screen.open() was successful; prevents crashing the crash handler
  if not screen.isOpen() then
    print("Cannot display error prompt: screen.open() failed")
  else
    if screen.popYesOrNo(":(\nOops, DingoCharge\ncrashed!\n\nView error details?", color.red) then
      screen.printInBox(0,0,159,127, crashBuffer, font.f0508, color.red, color.black)
      delay.ms(10000)
    else
      screen.popHint("Crash Log Saved", 1000, color.red)
      screen.popHint("/DC4S-CrashLog.txt", 1500, color.red)
    end
  end
  runtimeStatus = -1
end

screen.close()
pdSink.deinit()
os.exit(runtimeStatus)