--[[DingoCharge for Shizuku Platform - Adapter Compatibility Checker Wizard
https://github.com/ginbot86/DingoCharge-Shizuku February 2, 2023.

Version history:
1.6.0: Split off compatibility test into a separate file which unloads upon termination to conserve memory (2023-02-02).
       Changed header to point directly to official GitHub repository (2023-12-15).
1.9.0: Moved all user settings into a table for better organization (2026-02-08).
       Refactored compatibility test flow for better readability and maintainability (2026-02-09).
       Moved minimum battery voltage check into compatibility test to avoid a "compatible" message followed by a "charge failed" error (2026-02-09).
       Added safeguard to the fast-charge trigger initialization routine to prevent non-idempotency issues (2026-02-09).
       Moved the new combined animated please-wait screen and wait-for-source-capabilities routine into its own file (2026-02-10).
       Moved the PD PPS PDO parser and validator into its own module (2026-02-10).
       Changed file header to represent that testCompatibility() is more of a wizard now that larger functions are moved into separate modules (2026-02-10).
       Migrated "require" library loads to new DingoCharge protected runtime-provided loadLibrary() function (2026-02-10).
       Added ability to skip the "Adapter compatible!" message during charger initialization (2026-12-15).]]

function testCompatibility(isPdClosedOnFinish, initialVbat, isSuccessMessageDisplayed)
  isPdClosedOnFinish = isPdClosedOnFinish or false
  isSuccessMessageDisplayed = isSuccessMessageDisplayed or false
  local EJECT_CLOSE_NORMAL = 0
  local EJECT_CLOSE_PD = 1
  local EJECT_CLOSE_FASTCHGTRIG = 2
  local EJECT_CLOSE_BOTH = 3
  local function eject(closeType)
    closeType = closeType or EJECT_CLOSE_NORMAL
    testCompatibility = nil
    if closeType == EJECT_CLOSE_PD or closeType == EJECT_CLOSE_BOTH then
      pdSink.deinit()
    end
    if closeType == EJECT_CLOSE_FASTCHGTRIG or closeType == EJECT_CLOSE_BOTH and fastChgTrig.isOpen() then -- isOpen check is required or else "fastChgTrig not open" crash will occur if fastChgTrig isn't already open
      fastChgTrig.close()
    end
    package.loaded["lua/user/DC4S/lib/DC4S-testCompatibility"] = nil
    collectgarbage("collect")
  end
  
  local FAIL_TEST = 0
  local FAIL_INTERNAL_ERROR = 1
  local function showFailure(failType, content, dwellTime)
    local DEFAULT_DWELL_TIME = 5000
    local title
    dwellTime = dwellTime or DEFAULT_DWELL_TIME
    if failType == FAIL_TEST then
      title = "Test Failed"
    elseif failType == FAIL_INTERNAL_ERROR then
      title = "Internal Error"
    else
      title = "Unknown Error"
    end
    if settings.isSystemSoundsEnabled then
      buzzer.system(sysSound.alarm)
    end
    screen.clear()
    screen.showDialog(title, content, dwellTime, true, color.red)
  end
  
  local function openFastChgTrig()
    if not fastChgTrig.isOpen() and fastChgTrig.open() ~= fastChgTrig.OK then -- note: fastChgTrig.isOpen() is an undocumented API call but it makes sense that it should've existed in the first place. fastChgTrig.open() is not idempotent, so calling it when the trigger is already open will throw an error
    showFailure(FAIL_INTERNAL_ERROR, "Failed to open\nfastChgTrig module!\nTry power cycling\nor rebooting tester")
      return false
    end
    return true
  end
  
  -- *** start of test ***
  -- check that the configs are valid; no point testing adapter if the settings are bad
  screen.clear()
  loadLibrary("lua/user/DC4S/lib/DC4S-checkConfigs")
  if not checkConfigs() then
    eject()
    return false
  end
  screen.clear()
  if not screen.popYesOrNo("Ready to test\ncompatibility.\nUnplug battery and\nconnect adapter now",color.yellow) then
    eject()
    return false
  end

  -- check that the tester has external power
  if not sys.gIsUSBPowered() then -- sending a PD hard reset will cause Vbus to drop to 0 volts
    -- TODO: Implement a method to retain preferences and relaunch upon reset.
    screen.clear()
    if not screen.popYesOrNo("Warning! External\npower not detected\non micro-USB port;\nmay reboot suddenly",color.yellow) then
      eject()
      return false
    end
  end
  
  -- check if USB Vbus is present; keep prompting until we see it, or the user bails out
  while (meter.readVoltage() < 4.5 or meter.readVoltage() > 5.5) do -- only 5 volts is expected on Vbus at this time
    if settings.isSystemSoundsEnabled then
      buzzer.system(sysSound.alarm)
    end
    screen.clear()
    if screen.popYesOrNo("Adapter is not\nplugged in!\n\n* Confirm: go back\n* Cancel: retry", color.red) then
      eject()
      return false
    end
  end

  if not openFastChgTrig() then
    eject()
    return false
  end
  
  -- check for USB-C attachment
  pdSink.init()
  while (pdSink.getCCStatus() == pdSink.NO_SRC_ATTACHED) do
    if settings.isSystemSoundsEnabled then
      buzzer.system(sysSound.alarm)
    end
    if screen.popYesOrNo("USB-C CC detached!\nPD COM switch on?\n\n* Confirm: go back\n* Cancel: retry", color.red) then
      eject(EJECT_CLOSE_PD)
      return false
    end
    pdSink.init() -- pdSink.getCCStatus() only refreshes output upon PD sink module initialization
  end
  
  -- try to get the source capability list (PDOs) and show an animated wait screen in the meantime
  pdSink.init()
  loadLibrary("/lua/user/DC4S/lib/DC4S-waitForSourceCapAnimated")
  if not waitForSourceCapAnimated() then
    showFailure(FAIL_TEST, "Incompatible!\nNo USB PD support\n\nUnable to retrieve\nsource capability\nlist from adapter")
    eject(EJECT_CLOSE_PD)
    return false      
  end
  
  -- process the PDO list and validate if charge settings are compatible
  loadLibrary("/lua/user/DC4S/lib/DC4S-parseAndValidatePdos")
  local isPdoValid, validationMessage, messageDwellTime = parseAndValidatePdos() -- TODO: use a table containing the min/max voltage, max current, PDO number
  if not isPdoValid then
    showFailure(FAIL_TEST, validationMessage, messageDwellTime)
    eject(EJECT_CLOSE_PD)
    return false
  end
  
  -- adapter check passed! 

  -- TODO: add a voltage range check to see if the voltage outputted by the adapter is also within range, and is sufficiently linear/monotonic in output (some adapters don't have a uniform step size at certain voltage ranges despite the spec requiring 20mV/step!)
  
  -- preflight check: make sure the battery voltage is greater or equal to the adapter's minimum PPS voltage for our selected PDO (not applicable if running the test from the Charger Setup menu)
  if (initialVbat ~= nil and initialVbat < minVoltage) then
    showFailure(FAIL_TEST, string.format("Battery voltage is\ntoo low to charge!\n\nVbat < PPS min out:%.3fV < %.3fV", initialVbat, minVoltage))
    eject(EJECT_CLOSE_PD)
    return false
  end
  
  if isSuccessMessageDisplayed then
    screen.clear()
    screen.showDialog("Test Passed", string.format("Adapter compatible!PD Max Voltage:\n%.2fV >= %.2fV\nPD Max Current:\n%.2fA >= %.2fA\nBest PDO: %d/%d", maxVoltage, presetChargeVoltage, maxCurrent, settings.chargeCurrent, bestPdo+1, numPdos), 4000, true, color.green)
  end
  
  if isPdClosedOnFinish then
    closePdSession()
  end
  
  eject()
  return true
end