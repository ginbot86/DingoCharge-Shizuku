--[[DingoCharge for Shizuku Platform - Configuration Checker
https://github.com/ginbot86/DingoCharge-Shizuku December 15, 2022.

Version history:
1.4.0: Split off monolithic menu library functions into individual files (2022-12-15).
1.6.0: Streamlined configuration checker to reduce redundant code and unload itself when finished (2023-11-01).
       Added error sound if a configuration error is found (2023-11-01).
       Changed header to point directly to official GitHub repository (2023-12-15).
1.7.0: Added version mismatch checking for user defaults file (2026-01-10).
       Added wait-for-battery timeout checking (2026-01-10).
1.8.0: Added error string returns to aid in offline troubleshooting (2026-01-30).
1.9.0: Moved all user settings into a table for better organization (2026-02-06).
       Added missing variable checks to prevent crashes if a setting isn't defined (2026-02-06).
       Added string reformatting to improve error message handling (2026-02-07).
       Added checks for post-termination overvoltage clamp (2026-02-11).
       Added checks for data log flushing (2026-02-16).
       Refactored configuration checker to cut down redundant code (2026-12-25).
1.9.1: Fixed issue where a 5A charge current causes a configuration check failure (2026-12-26).
       Added "INCLUSIVE", "EXCLUSIVE", and "DONTCARE" as labels for easier readability (2026-12-26).]]

function checkConfigs()
  local returnStatus = false
  local errorString = "No error?!" -- this should never be displayed
  local errorDisplayTime = 5000
  local EXCLUSIVE = false
  local INCLUSIVE = true
  local DONTCARE = nil -- technically doesn't do anything but it's more readable this way
  
  -- #####################
  -- #  helper routines  #
  -- #####################
  
  -- friendly (variable) names should be kept at 19 characters or less to fit on one display line in screen.popYesOrNo() dialogs
  
  local function verifyType(variable, friendlyName, desiredType)
    if type(friendlyName) ~= "string" then
      error(string.format("Invalid friendly name: %s != string", type(friendlyName)), 2)
    elseif friendlyName == "" then
      error("Invalid friendly name: empty string", 2)
    end
    if type(variable) ~= desiredType then
      return false, string.format("Missing or corrupt\n%s!\n%s != %s", friendlyName, type(variable), desiredType)
    else
      return true, "Passed: " .. friendlyName
    end
  end
  
  local function verifyStringNotEmpty(variable, friendlyName)
    -- TODO: merge this friendly name validation into its own function instead of duping it?
    if type(friendlyName) ~= "string" then
      error(string.format("Invalid friendly name: %s != string", type(friendlyName)), 2)
    elseif friendlyName == "" then
      error("Invalid friendly name: empty string", 2)
    end
    if type(variable) ~= "string" then
      return false, string.format("Missing or corrupt\n%s!\n%s != string", friendlyName, type(variable))
    elseif #variable == 0 then
      return false, "Empty string:\n" .. friendlyName
    else
      return true, "Passed: " .. friendlyName
    end
  end

  local function verifyBounds(variable, friendlyName, unit, lowerBound, isLowerBoundInclusive, upperBound, isUpperBoundInclusive)
    local message = "Passed: " .. friendlyName

    -- checks for invalid arguments to the checker itself: treat those as bugs
    if type(lowerBound) ~= "number" and lowerBound ~= nil then
      error(string.format("Invalid lower bound (%s != number or nil)", type(lowerBound)), 2)
    elseif type(upperBound) ~= "number" and upperBound ~= nil then
      error(string.format("Invalid upper bound (%s != number or nil)", type(upperBound)), 2)
    elseif type(lowerBound) == "number" and type(upperBound) == "number" and lowerBound > upperBound then
      error(string.format("Invalid bounds: lower > upper bound (%.3f%s > %.3f%s)", lowerBound, unit, upperBound, unit), 2)
    elseif type(isLowerBoundInclusive) ~= "boolean" and lowerBound ~= nil then
      error(string.format("Invalid lower bound inclusivity: %s != boolean", type(isLowerBoundInclusive)), 2)
    elseif type(isUpperBoundInclusive) ~= "boolean" and upperBound ~= nil then
      error(string.format("Invalid upper bound inclusivity: %s != boolean", type(isUpperBoundInclusive)), 2)
    elseif type(friendlyName) ~= "string" then
      error(string.format("Invalid friendly name: %s != string", type(friendlyName)), 2)
    elseif #friendlyName == 0 then
      error("Invalid friendly name: empty string", 2)
    elseif type(unit) ~= "string" then
      error(string.format("Invalid unit: %s != string", type(unit)), 2)
    elseif #unit == 0 then
      error("Invalid friendly name: empty string", 2)
    elseif type(unit) ~= "string" then
      error(string.format("Invalid unit: %s != string", type(unit)), 2)
    -- regular checks
    elseif variable == nil then
      return false, string.format("Missing variable!\n%s\nvalue is nil", friendlyName)
    elseif type(variable) ~= "number" then
      return false, string.format("Invalid data type!\n%s\n%s != number", friendlyName, type(variable))
    else
      message = "Out of bounds:\n" .. friendlyName .. " \n"
      if lowerBound ~= nil then
        if isLowerBoundInclusive and variable < lowerBound then
          return false, message .. string.format("%.3f%s < %.3f%s", variable, unit, lowerBound, unit)
        elseif not isLowerBoundInclusive and variable <= lowerBound then
          return false, message .. string.format("%.3f%s <= %.3f%s", variable, unit, lowerBound, unit)
        end
      end
      if upperBound ~= nil then
        if isUpperBoundInclusive and variable > upperBound then
          return false, message .. string.format("%.3f%s > %.3f%s", variable, unit, upperBound, unit)
        elseif not isUpperBoundInclusive and variable >= upperBound then
          return false, message .. string.format("%.3f%s >= %.3f%s", variable, unit, upperBound, unit)
        end
      end
    end
    
    return true, "Passed: " .. friendlyName
  end
 
  local function checkSettingsTable()
    if type(settings) ~= "table" then
      errorString = string.format("Configuration tablemissing or corrupt!\n%s != table\n", type(settings))
    elseif (type(settings.configVerMajor) ~= "number" or type(settings.configVerMinor) ~= "number" or type(settings.configPatchVer) ~= "number") then
      errorString = "Config file versionvar(s) missing or\ncorrupt!\nBad variable(s):\n"
      if type(settings.configVerMajor) ~= "number" then
        errorString = errorString .. "configVerMajor\n"
      end
      if type(settings.configVerMinor) ~= "number" then
        errorString = errorString .. "configVerMinor\n"
      end
      if type(settings.configPatchVer) ~= "number" then
        errorString = errorString .. "configPatchVer"
      end
    elseif (scriptVerMajor ~= settings.configVerMajor or scriptVerMinor ~= settings.configVerMinor or scriptPatchVer ~= settings.configPatchVer) then
      errorString = string.format("Script/config file\nversion mismatch!\n\nv%d.%d.%d != v%d.%d.%d", scriptVerMajor, scriptVerMinor, scriptPatchVer, settings.configVerMajor, settings.configVerMinor, settings.configPatchVer)
    else
      return true
    end
    
    -- if an error occurred, fall through and indicate error
    return false
  end
  
  -- ############
  -- #  checks  #
  -- ############
  
  local function checkChargeCurrent()
    return verifyBounds(settings.chargeCurrent, "charging current", "A", 0, EXCLUSIVE, 5, INCLUSIVE)
  end
  
  local function checkCellCount()
    return verifyBounds(settings.numCells, "cell count", "S", 0, EXCLUSIVE, 8, INCLUSIVE)
  end
  
  local function checkTermRate()
    return verifyBounds(settings.termCRate, "termination rate", "C", 0, INCLUSIVE, 1, INCLUSIVE)
  end
  
  local function checkChargeVoltage()
    return verifyBounds(settings.voltsPerCell, "charge voltage", "V", 0, EXCLUSIVE, DONTCARE, DONTCARE)
  end
  
  local function checkPrechargeVoltage()
    return verifyBounds(settings.voltsPerCellPrecharge, "precharge voltage", "V", 0, EXCLUSIVE, settings.voltsPerCell, EXCLUSIVE)
  end
  
  local function checkPrechargeRate()
    return verifyBounds(settings.prechargeCRate, "precharge rate", "C", 0, EXCLUSIVE, 1, EXCLUSIVE)
  end
  
  local function checkPrechargeDeadband()
    return verifyBounds(settings.pcDeadband, "precharge deadband", "A", 0, INCLUSIVE, 1, EXCLUSIVE)
  end
  
  local function checkCcDeadband()
    return verifyBounds(settings.ccDeadband, "CC mode deadband", "A", 0, INCLUSIVE, 1, EXCLUSIVE)
  end
  
  local function checkCvDeadband()
    return verifyBounds(settings.cvDeadband, "CV mode deadband", "V", 0, INCLUSIVE, 1, EXCLUSIVE)
  end
  
  local function checkTermDeadband()
    return verifyBounds(settings.tcDeadband, "chg. term deadband", "A", 0, INCLUSIVE, 1, EXCLUSIVE)
  end
  
  local function checkCableResistance()
    return verifyBounds(settings.cableResistance, "cable resistance", "R", 0, INCLUSIVE, 1, EXCLUSIVE) -- larger UI font does not have the ohm glyph
  end
  
  local function checkCcFallbackRate()
    return verifyBounds(settings.ccFallbackRate, "CC fallback rate", "C", 1, INCLUSIVE, 2, EXCLUSIVE)
  end
  
  local function checkTempThresholds()
    local result, message
    
    result, message = verifyBounds(settings.overtemperatureThresholdC, "overtemp threshold", "\1", 25, INCLUSIVE, 100, INCLUSIVE) -- "\1" is degrees C in Shizuku UI font
    if not result then
      return result, message
    end
    result, message = verifyBounds(settings.undertemperatureThresholdC, "undertemp threshold", "\1", -50, INCLUSIVE, 20, INCLUSIVE)
    if not result then
      return result, message
    end
    if settings.undertemperatureThresholdC > settings.overtemperatureThresholdC then
      return false, "Invalid temp.\nthreshold! UTP>OTP"
    end
    
    return true, "Passed: UTP/OTP"
  end
  
  local function checkWaitForBattery()
    return verifyBounds(settings.waitForBatteryTimeout, "battery timeout", "s", 0, INCLUSIVE, DONTCARE, DONTCARE)
  end
  
  local function checkDataLogInterval()
    return verifyBounds(settings.dataLogInterval, "data log interval", "s", 0, INCLUSIVE, DONTCARE, DONTCARE)
  end
  
  local function checkDataLogFileName()
    return verifyStringNotEmpty(settings.dataLogFileName, "data log file name")
  end
  
  local function checkLogFlushInterval()
    return verifyBounds(settings.logFlushInterval, "log flush interval", "s", 0, INCLUSIVE, DONTCARE, DONTCARE)
  end
  
  local function checkSettingsDumpFileName()
    return verifyStringNotEmpty(settings.settingsDumpFileName, "cfg. dump filename")
  end
  
  local function checkOvervoltageClamp()
    return verifyBounds(settings.clampVpc, "post-term OV clamp", "V", 0, INCLUSIVE, 0.1, INCLUSIVE)
  end
  
  -- This function can only display one error at a time; the first matching error in the list will be displayed
  local checks = {
    checkSettingsTable,
    checkChargeCurrent,
    checkCellCount,
    checkTermRate,
    checkChargeVoltage,
    checkPrechargeVoltage,
    checkPrechargeRate,
    checkPrechargeDeadband,
    checkCcDeadband,
    checkCvDeadband,
    checkTermDeadband,
    checkCableResistance,
    checkCcFallbackRate,
    checkTempThresholds,
    checkWaitForBattery,
    checkDataLogInterval,
    checkDataLogFileName,
    checkLogFlushInterval,
    checkSettingsDumpFileName,
    checkOvervoltageClamp
  }

  returnStatus = true

  -- iterate through the checklist and stop at the first error
  for _, check in ipairs(checks) do
    local result, message = check()

    if not result then
      returnStatus = false
      errorString = message
      break
    end
  end
  
  if returnStatus == false then
    if settings.isSystemSoundsEnabled or true then -- if settings table is unavailable, default to playing the error sound
      buzzer.system(sysSound.alarm)
    end
    screen.showDialog("Config Error", errorString, errorDisplayTime, true, color.red)
  end
  
  errorDisplayTime = nil
  checkConfigs = nil
  package.loaded["lua/user/DC4S/lib/DC4S-checkConfigs"] = nil
  collectgarbage("collect") -- clean up memory
  return returnStatus, errorString
end