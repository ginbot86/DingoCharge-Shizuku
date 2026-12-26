--[[DingoCharge for Shizuku Platform - Lua to LC Converter (Compiler)
https://github.com/ginbot86/DingoCharge-Shizuku February 4, 2026.

Version history:
1.9.0: Initial public release. This unified compiler tool replaces the DC4S-CompileMain and DC4S-CompileLibs tools (2026-02-04).]]

-- Build List & Settings
runtimeFilePath = "0:/lua/user/"
runtimeFileNames = {"DingoCharge-Shizuku"}
appFilePath = "0:/lua/user/DC4S/lib/DC4S-"
appFileNames = {"main",
                "advancedMenu",
                "cfgAggressiveGc",
                "cfgCableRes",
                "cfgCcFallbackRate",
                "cfgCells",
                "cfgClampVpc",
                "cfgCRate",
                "cfgCurr",
                "cfgDataLog",
                "cfgDeadband",
                "cfgDeadbandEntry",
                "cfgExtTemp",
                "cfgPChgCRate",
                "cfgPChgVpc",
                "cfgPreChg",
                "cfgRefreshRate",
                "cfgSounds",
                "cfgTempDisplay",
                "cfgTimeLimit",
                "cfgVpc",
                "cfgWaitForBattery",
                "chargerSetup",
                "checkConfigs",
                "createDataLogFile",
                "dumpSettings",
                "getInitialVbat",
                "initPpsAdapter",
                "initProgram",
                "libDataLog",
                "libUtils",
                "parseAndValidatePdos",
                "runCharger",
                "startCharging",
                "testCompatibility",
                "waitForBattery",
                "waitForSourceCapAnimated"}
fileExtension = ".lua"

local isDebugBuild = false -- default if screen unavailable
local isTargetApp = true -- false if we're building the (protected) runtime

-- Start of script
local successCount = 0
local failedCount = 0
local skippedCount = 0
local initialFreeHeapEver = sys.gFreeHeapEver()
if not screen.isOpen() and screen.open() ~= screen.OK then -- note: screen.isOpen() is an undocumented API call but it makes sense that it should've existed in the first place
  print("Warning: screen.open() failed. Continuing without on-screen UI.")
end

if screen.isOpen() then
  while true do
    local menuTable = {"Compile App (Release)", "Compile App (Debug)", "Compile Runtime", "Exit"}
    local menuSel = screen.popMenu(menuTable)
    if menuSel == 0 then
      isDebugBuild = false
      break
    elseif menuSel == 1 then
      isDebugBuild = true
      break
    elseif menuSel == 2 then
      isTargetApp = false
      isDebugBuild = false
      break
    else
      os.exit(0)
    end
  end
  menuTable = nil
  menuSel = nil

  screen.popHint("Compiler Started", 1000, color.cyan)
  if isDebugBuild then
    screen.popHint("Build w/ Debug", 1000, color.yellow)
  end
end

if isTargetApp then
  filePath = appFilePath
  fileNames = appFileNames
else
  filePath = runtimeFilePath
  fileNames = runtimeFileNames
end

-- First things first, try to save a log
local logFile = io.open("DC4S-BuildLog.txt", "w")
if logFile then
  logFile:write("DingoCharge Compiler Report\n")
  logFile:write("HW: ", sys.verToString(sys.gHWVer()), "\n")
  logFile:write("FW: ", sys.verToString(sys.gFWVer()), "\n")
  logFile:write("API: ", sys.verToString(sys.gLuaAPIVer()), "\n")
  logFile:write("Mem (free/lowest): ", sys.gFreeHeap(), "/", sys.gFreeHeapEver(), "\n")
  logFile:write("Tick: ", sys.gTick(), "\n")
  logFile:write("Timestamp: ", os.date("%Y-%m-%d %H:%M:%S UTC"), "\n")
  logFile:write("Build Target: ")
  if isTargetApp then
    logFile:write("Application\n")
  else
    logFile:write("Runtime\n")
  end
  logFile:write("Build Type: ") 
  if isDebugBuild then
    logFile:write("Debug\n")
  else
    logFile:write("Release\n")
  end
  if not screen.isOpen() then logFile:write("Warning: screen unavailable; running headless\n") end
else
  buzzer.system(sysSound.alarm)
  error("Cannot save a compile log!")
end
buzzer.system(sysSound.started)

notFoundMessage = "File not found"
local function convertLua(filename)
  if screen.isOpen() then
    local displayedFile = filename
    if #displayedFile > 17 then -- truncate an excessively long filename so screen.popHint() won't choke on it
      displayedFile = string.sub(displayedFile, 1, 14) .. "..."
    end
    screen.popHint(displayedFile, 0, color.cyan)
    displayedFile = nil
  end
  
  local debugOption
  if isDebugBuild then
    debugOption = sys.RESERVE_DEBUG_INFO
  else
    debugOption = sys.STRIP_DEBUG_INFO
  end
  
  local compileFile = filePath .. filename .. fileExtension
  local fileCheck = io.open(compileFile, "r")
  if fileCheck == nil then
    error(notFoundMessage)
  else
    io.close(fileCheck)
  end
  collectgarbage("collect")
  sys.gByteCode(compileFile, debugOption)
  collectgarbage("collect")
  if not os.remove(compileFile) then
    if screen.isOpen() then screen.popHint(".lua delete failed", 1000, color.red) end
    error("Compiled but failed to delete .lua")
  end
  if screen.isOpen() then
    screen.popHint("Created bytecode", 500, color.green)
  end
end

for loopIndex, currentFile in ipairs(fileNames) do
  logFile:write("[#", loopIndex, "/", #fileNames, ", FreeMem = ", sys.gFreeHeap(), "/", sys.gFreeHeapEver(), "] Compiling ", currentFile, ": ")
  logFile:flush()
  local isCompileSuccessful, errorMessage = pcall(function() convertLua(currentFile) end) -- encapsulate the compilation step with pcall() so that a syntax or other error won't crash the entire script
  if isCompileSuccessful then
    logFile:write("OK\n")
    successCount = successCount + 1
  else
    if not string.match(errorMessage, notFoundMessage) then
      if screen.isOpen() then
        screen.popHint("Failed", 500, color.red)
      end
      errorMessage = errorMessage:gsub("^[^:]+:(/.+/)([^/:]+:%d+:)", "%2") -- remove the compiler's file and line from the message first
      logFile:write("*** Failed (", errorMessage, ") ***\n")
      if string.match(errorMessage, "control structure too long") then
        logFile:write("  ### Warning: the previous compile failure may be transient. Try running the compilation process again. ###\n")
      elseif failedCount == 0 and #fileNames > 1 then
        logFile:write("  ### Warning: subsequent compile failures may be transient. Fix the above file first before any other errors. ###\n")
      end

      failedCount = failedCount + 1
    else
      logFile:write("Skipped (not present)\n")
      skippedCount = skippedCount + 1
    end
  end
  logFile:flush()
  collectgarbage("collect")
end

if sys.gFreeHeapEver() < initialFreeHeapEver and #fileNames > 1 then
  logFile:write("Note: Lowest free memory watermark is caused by the file *above* the line where the number drops.\n")
end
logFile:write("Compilation complete.\n")
logFile:write("Success: ", successCount, "\n")
logFile:write("Skipped: ", skippedCount, "\n")
logFile:write("Failed: ", failedCount)
logFile:close()
buzzer.system(sysSound.finished)
if screen.isOpen() then
  screen.popHint(string.format("Success: %d", successCount), 1000, color.green)
  screen.popHint(string.format("Skipped: %d", skippedCount), 1000, color.yellow)
  if failedCount > 0 then
    buzzer.system(sysSound.alarm)
  end
  screen.popHint(string.format("Failed: %d", failedCount), 1000, color.red)
  screen.popHint("Build Log Saved", 1000, color.cyan)
  screen.popHint("/DC4S-BuildLog.txt", 1500, color.cyan)
end
os.exit(0)