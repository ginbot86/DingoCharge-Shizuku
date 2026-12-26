--[[DingoCharge for Shizuku Platform - Program Initialization Helper
https://github.com/ginbot86/DingoCharge-Shizuku February 1, 2026.

Version history:
1.9.0: Split off initialization code into a separate file which unloads upon termination to conserve memory (2026-02-01).
       Moved all user settings into a table for better organization (2026-02-07).
       Added safeguard to the fast-charge trigger initialization routine to prevent non-idempotency issues (2026-02-09).
       Migrated "require" library loads to new DingoCharge protected runtime-provided loadLibrary() function (2026-02-10).
       Added ejection routine to default-setting code to conserve resources (2026-02-15).]]

function initProgram()
  -- Default settings are stored in a separate file:
  loadLibrary("lua/user/DC4S/UserDefaults-DC4S")
  resetAllDefaults()
  ejectDefaults()

  -- check if configuration is valid
  loadLibrary("lua/user/DC4S/lib/DC4S-checkConfigs")
  local isConfigValid, configError = checkConfigs()
  if not isConfigValid then
    error("Initial configuration check failed!\n" .. configError)
  end
  isConfigValid = nil
  configError = nil

  -- check fastChgTrig at startup so the user isn't surprised after going through much of the charger setup only to end up at an error
  if not fastChgTrig.isOpen() and fastChgTrig.open() ~= fastChgTrig.OK then -- note: fastChgTrig.isOpen() is an undocumented API call but it makes sense that it should've existed in the first place. fastChgTrig.open() is not idempotent, so calling it when the trigger is already open will throw an error
    if settings.isSystemSoundsEnabled then
      buzzer.system(sysSound.alarm)
    end
    screen.showDialog("Startup Failed", "Unable to open the\nfastChgTrig module!\nTry power cycling\nor rebooting tester", 5000, true, color.red)
    error("fastChgTrig.open() failed")
  end
  fastChgTrig.close()

  if settings.isSystemSoundsEnabled then
    buzzer.system(sysSound.started)
  end

  -- show splash screen
  screen.clear()
  screen.popHint(string.format("DingoCharge v%d.%d", scriptVerMajor, scriptVerMinor), 1000)

  initProgram = nil
  package.loaded["lua/user/DC4S/lib/DC4S-initProgram"] = nil
  collectgarbage("collect") -- clean up memory after all configs loaded
end