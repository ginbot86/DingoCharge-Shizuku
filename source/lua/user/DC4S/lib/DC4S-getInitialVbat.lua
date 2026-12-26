--[[DingoCharge for Shizuku Platform - Battery Voltage Probe Helper
https://github.com/ginbot86/DingoCharge-Shizuku February 1, 2026.

Version history:
1.9.0: Split off battery voltage probe into a separate file which unloads upon termination to conserve memory (2026-02-01).
       Moved all user settings into a table for better organization (2026-02-07).]]

function getInitialVbat()
  local function eject()
    getInitialVbat = nil
    package.loaded["lua/user/DC4S/lib/DC4S-getInitialVbat"] = nil
    collectgarbage("collect")
  end
  
  -- let the user back out if they're not ready to start the charge process
  if not screen.popYesOrNo("Unplug adapter thenplug in battery\n\nNo battery voltage?Plug in adapter", color.cyan) then
    eject()
    return false
  else

  meter.setDataSource(meter.INSTANT) -- using the API's meter filtering modes causes regulation instability

  -- make sure the battery is connected
  while (meter.readVoltage() < 3) do -- 3.3v is the usual minimum for PPS so anything below 3 volts definitely won't work
    if settings.isSystemSoundsEnabled then
      buzzer.system(sysSound.alarm)
    end
    if screen.popYesOrNo(string.format("Battery is not\nplugged in! (%.2fV)\n* Confirm: go back\n* Cancel: retry", meter.readVoltage()), color.red) then
      eject()
      return false
    end
  end
  
  -- preflight check: verify battery voltage does not already exceed the configured charging voltage
  if (meter.readVoltage() > settings.voltsPerCell * settings.numCells) then 
    if settings.isSystemSoundsEnabled then
      buzzer.system(sysSound.alarm)
    end
    screen.showDialog("Config Error", string.format("Battery voltage toohigh!\n\n%.3fV > %.3fV", meter.readVoltage(), settings.voltsPerCell * settings.numCells), 3000, true, color.red)
    eject()
    return false
  end
    
  -- measure the initial battery voltage and save it for the next steps
  initialVbat = meter.readVoltage()
  screen.popHint(string.format("Vbat = %.3fV", initialVbat), 1000)
  end

  eject()
  return true, initialVbat
end