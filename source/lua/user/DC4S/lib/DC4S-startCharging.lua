--[[DingoCharge for Shizuku Platform - Charge Wizard
https://github.com/ginbot86/DingoCharge-Shizuku January 27, 2023.

Version history:
1.9.0: Split off setup steps into separate files which unload upon termination to conserve memory (2026-02-01).
       Split off main charger loop into its own file; all version changes to charger code will be recorded in the DC4S-runCharger.lua source (2026-02-01).
       Migrated "require" library loads to new DingoCharge protected runtime-provided loadLibrary() function (2026-02-10).]]

function startCharging()
  local function eject()
    startCharging = nil
    package.loaded["lua/user/DC4S/lib/DC4S-startCharging"] = nil
    collectgarbage("collect")
  end
  
  -- step 0: see if we're starting or resuming a charge session
  isSessionTimerClearable = true
  if isChargeStarted then -- allow session timer to be reset before starting the actual charge cycle
    if not screen.popYesOrNo("Detected previous\ncharge cycle. Starta new session?", color.lightGreen) then
      isSessionTimerClearable = false
    end
  end

  -- step 1: check Vbat
  loadLibrary("lua/user/DC4S/lib/DC4S-getInitialVbat")
  local isVbatAcquired, initialVbat = getInitialVbat()
  if not isVbatAcquired then -- if Vbus is valid, it'll be stored in initialVbat. a return of false means one or more checks failed, or the user selected "cancel" at the first prompt
    eject()
    return false
  end

  -- step 2: check adapter, init PPS, prepare Vbus for battery detection
  loadLibrary("lua/user/DC4S/lib/DC4S-initPpsAdapter")
  if not initPpsAdapter(initialVbat) then
    eject()       
    return false
  end 

  -- step 3: wait for battery insertion
  loadLibrary("lua/user/DC4S/lib/DC4S-waitForBattery")
  if not waitForBattery(targetVoltage) then -- display modified UI, keep PD requests alive, and wait until charge current is detected, or timer runs out
    closePdSession()
    eject()
    return false
  end
  
  -- step 4: run main program/UI loop
  loadLibrary("lua/user/DC4S/lib/DC4S-runCharger")
  runCharger()

  closePdSession()
  eject()
  return true
end