--[[DingoCharge for Shizuku Platform - Main Battery Charger Loop
https://github.com/ginbot86/DingoCharge-Shizuku February 1, 2026.

Version history:
1.5.0: Split off charge control function into a separate file which unloads upon termination to conserve memory (2023-01-27).
1.6.0: Added check to verify that the battery voltage is at least 3 volts (no PPS adapter will likely support less than this) (2023-01-29).
       Removed redundant aggressive GC threshold check while charging (2023-02-02).
       Split off compatibility test into a separate file which unloads upon termination to conserve memory (2023-02-02).
       Added more system sounds for charge errors and prompts (2023-11-01).
       Added check to verify that the battery voltage does not already exceed the configured charging voltage (2023-11-01).
       Fixed issue where elapsed time (and Time Limit) advances 10x faster than intended on firmware v1.00.62 (2023-12-11).
       Fixed issue where the Chg. Set display does not flip between precharge current and voltage once the session timer stops (2023-12-11).
       Changed header to point directly to official GitHub repository (2023-12-15).
1.7.0: Fixed issue where error sound would not play if an initial PD request failed (2024-01-17).
       Fixed issue where "Ready to charge. Plug in battery now" modal dialog could cause a PD timeout if the dialog is not acknowledged in time (2026-01-10).
       Replaced aforementioned modal dialog with an interstitial "Ready to charge" screen that maintains PD requests until battery connection is detected, or automatic timeout to enter the charge session (2026-01-10).
       Added PD request latency measurement in statusbar (2026-01-10).
       Tweaked charge stage transition thresholds (2026-01-10).
1.8.0: Added bold font to active charge stage indicator (2026-01-24).
       Changed cable resistance statusbar display to "disabled" instead of showing all-zero calculations (2026-01-30).
       Tweaked overvoltage clamp threshold with per-cell scaling (2026-01-30).
       Clarified session timer reset prompt (2026-01-30).
       Clarified code sections by naming each step (2026-01-30).
1.8.1: Fixed issue where very low termination currents (≤ termination deadband) would prevent CV termination from triggering (2026-01-31).
1.9.0: Split off main charger loop into its own file; all version changes to charger code will be recorded in the DC4S-runCharger.lua source (2026-02-01).
       Refactored charge stage code with a helper function and named constants (2026-02-02).
       Simplified charge stage indicator's bold text display (2026-02-02).
       Added performance-tracking indicators to statusbar and Lua console (2026-02-03).
       Removed forced framebuffer flushing from UI renderer (2026-02-04).
       Added data logging functionality to save live data to onboard storage (2026-02-04).
       Moved all user settings into a table for better organization (2026-02-07).
       Migrated "require" library loads to new DingoCharge protected runtime-provided loadLibrary() function (2026-02-10).
       Added dedicated setting for post-termination overvoltage clamp (2026-02-11).
       Added functionality to dump user settings to disk if data logging is enabled (2026-02-11).
       Added intra-initialization statusbar updates before the main UI is displayed (2026-02-16).
       Moved logging error dialog code out of runCharger() (2026-02-16).
       Added periodic data log flushing with a statusbar indicator (2026-02-16).
       Added PD request automatic retry logic (2026-02-26).
       Fixed issue where an edge case causes charge current to oscillate from a positive current above the termination threshold, and negative current whose absolute value is also above the termination threshold (meter.readCurrent() returns absolute current) would stall termination in CV mode until the safety timer expires (2026-04-12).
       Modified snapshot table initializer to only create a blank table if the table does not yet exist (2026-05-29).
       Added logging when a charge stage transition occurs (2026-12-10).
       Fixed issue where PD3.1 EPR-enabled setups encounter session timeouts during log creation (2026-12-15).
       Simplified (pre)charge settings references to use a precalculated variable instead of calculating on every loop iteration (2026-12-20).]]

function runCharger()
  local function eject()
    runCharger = nil
    package.loaded["lua/user/DC4S/lib/DC4S-runCharger"] = nil
    collectgarbage("collect")
  end
  -- Constants
  local CHARGE_STAGE_FAULT = 0
  local CHARGE_STAGE_PRECHARGE = 1
  local CHARGE_STAGE_CC = 2
  local CHARGE_STAGE_CV = 3
  local CHARGE_STAGE_IDLE = 4
  
  local LOOP_MODE_CC = 0
  local LOOP_MODE_CV = 1
  
  -- Local variables
  local isStatusbarOverridden = false
  local statusbarOverrideColor = color.red
  local statusbarOverrideText = "oops uwu" -- will only appear if override text is not defined before displaying it, and that would be a bug!

  local lastRenderTime = sys.gTick() - 2000 -- allow screen to be updated on first loop iteration
  
  local isOvertemperatureFault = false
  local isUndertemperatureFault = false
  local lastChargeStage = 0
  
  -- Performance counters/instrumentation
  lastLogTime = 0
  lastLogDuration = 0
  logDurationStart = 0
  renderDurationStart = 0
  lastRenderDuration = 0
  worstRenderDuration = 0
  lastLogicDuration = 0
  worstLogicDuration = 0
  pdRequestDurationStart = 0
  lastPdRequestDuration = 0
  worstPdRequestDuration = 0
  lastAggressiveGcDuration = 0
  worstAggressiveGcDuration = 0
  loopIterationTimerStart = 0

  loopIterationCount = 0
  stageChangeCount = 0
  aggressiveGcCount = 0
  pdStepCount = 0
  pdFailCount = 0
  ccFallbackCount = 0
  voltageClampCount = 0
  if not snapshot then snapshot = {} end
  
  loadLibrary("lua/user/DC4S/lib/DC4S-libDataLog")
  
  -- Session data
  dataLogRow = 0
  local lastLogFlush = -999999 -- force a log flush on first iteration
  isImmediateLogRequest = false
  isManualFlushRequest = false
  local isSessionTimerEnabled = isSessionTimerEnabled or false
  sessionTimerStart = sessionTimerStart or sys.gTick()
  sessionTimerNow = sessionTimerNow or sys.gTick()
  cumCharge = cumCharge or 0
  cumEnergy = cumEnergy or 0
  trueCumCharge = 0
  trueCumEnergy = 0
  trueSessionTimerStart = sys.gTick()

  -- Local helper functions 
  local function changeStage(newStage)
    if newStage == CHARGE_STAGE_PRECHARGE then
      chargeStage = CHARGE_STAGE_PRECHARGE
      regLoopMode = LOOP_MODE_CC
      setpointDeadband = settings.pcDeadband
      regLoopCurrent = presetPrechargeCurrent
      regLoopVoltage = presetPrechargeVoltage -- regLoopVoltage in precharge or CC mode is used to hold the voltage that will determine when to change to the next stage (PC->CC, CC->CV)
    elseif newStage == CHARGE_STAGE_CC then
      chargeStage = CHARGE_STAGE_CC
      regLoopMode = LOOP_MODE_CC
      regLoopCurrent = settings.chargeCurrent
      regLoopVoltage = presetChargeVoltage
      setpointDeadband = settings.ccDeadband
    elseif newStage == CHARGE_STAGE_CV then
      chargeStage = CHARGE_STAGE_CV
      regLoopMode = LOOP_MODE_CV
      regLoopCurrent = settings.termCRate * settings.chargeCurrent -- regLoopCurrent in CV mode is used to hold the current that will determine when to change to idle stage
      regLoopVoltage = presetChargeVoltage
      setpointDeadband = settings.cvDeadband 
    elseif newStage == CHARGE_STAGE_IDLE then
      chargeStage = CHARGE_STAGE_IDLE
      regLoopMode = LOOP_MODE_CC
      regLoopCurrent = 0
      setpointDeadband = settings.tcDeadband
    else
      chargeStage = CHARGE_STAGE_FAULT
      regLoopMode = LOOP_MODE_CC
      regLoopCurrent = 0
      setpointDeadband = settings.tcDeadband
    end
    stageChangeCount = stageChangeCount + 1
    isImmediateLogRequest = true -- record the moment a stage change is performed
  end
  
  local function startSessionTimer()
    sessionTimerStart = sys.gTick() / 1000 -- Shizuku firmware v1.00.62 caused os.date() to advance 10 times faster than it should, so all calls to os.date() are now replaced with calls to sys.gTick() which has a 1ms granularity
    sessionTimerNow = sessionTimerStart
    isSessionTimerEnabled = true
    
    cumCharge = 0
    cumEnergy = 0
  end

  local function stopSessionTimer()
    isSessionTimerEnabled = false
  end

  local function resumeSessionTimer()
    isSessionTimerEnabled = true
    sessionTimerNow = sys.gTick() / 1000
  end

  local function updateSessionTimer()
    if isSessionTimerEnabled then
      sessionTimerNow = sys.gTick() / 1000
    else
      sessionTimerStart = (sessionTimerStart - sessionTimerNow) + (sys.gTick() / 1000) -- advance start timer to compensate for time spent while session timer stopped
      -- sessionTimerStart = (sessionTimerStart - settings.sessionTimerNow) + (sys.gTick() / 1000) -- deliberate bug
      sessionTimerNow = sys.gTick() / 1000
    end
  end
  
  -- *** Start of function ***
  do -- force all init into a do-end block whose memory can be reclaimed by the garbage collector
    local function initCharger()
      pdSink.request(bestPdo, targetVoltage, maxCurrent) -- ignore if this fails, this just keeps the session alive if data log initialization takes a while
      if settings.dataLogInterval > 0 then
        loadLibrary("lua/user/DC4S/lib/DC4S-dumpSettings")
        if not dumpSettings() then
          return false
        end
        pdSink.request(bestPdo, targetVoltage, maxCurrent) -- ignore if this fails, this just keeps the session alive if data log initialization takes a while
        loadLibrary("lua/user/DC4S/lib/DC4S-createDataLogFile")
        if not createDataLogFile() then
          return false
        end
        updateSnapshot(snapshot)
        pdSink.request(bestPdo, targetVoltage, maxCurrent) -- ignore if this fails, this just keeps the session alive if data log initialization takes a while
      end

      printStatusbar("Initializing charger...", color.lightGreen, color.lightGreen)
      screen.forceUpdate()
      if (initialVbat < (presetPrechargeVoltage)) then
        changeStage(CHARGE_STAGE_PRECHARGE)
      else
        changeStage(CHARGE_STAGE_CC)
      end
      --initialVbat = nil -- we can discard this global now that we don't need it anymore (refactor this later >.>)

      isChargeStarted = true
      if isSessionTimerClearable then
        startSessionTimer()
      else
        updateSessionTimer()
        resumeSessionTimer()
      end
      return true
    end

    if not initCharger() then
      eject()
      return false
    end
    initCharger = nil
  end
  collectgarbage("collect")
  
  -- time for takeoff!
  -- *** Start of main loop ***
  while true do
    loopIterationTimerStart = sys.gTick()
    loopIterationCount = loopIterationCount + 1
    
    -- #######################
    -- #  charge regulation  #
    -- #######################
    if regLoopMode == LOOP_MODE_CC then -- constant-current mode
      -- test for transfer to CC or CV mode
      if (meter.readVoltage() > (regLoopVoltage + (readCurrentSigned() * settings.cableResistance))) then -- try transitioning in the middle of the setpoint deadband range rather than as soon as possible
        if chargeStage == CHARGE_STAGE_PRECHARGE then -- move to CC stage
          changeStage(CHARGE_STAGE_CC)
        elseif chargeStage == CHARGE_STAGE_CC then -- move to CV stage
          changeStage(CHARGE_STAGE_CV)
        end
      end
      -- alternate CC->CV transition check for an edge case: if we are in CC stage, our CV AND PD request voltages are maxed out, and present current going into the battery is less than 80% of CC current, then we are effectively in CV stage (so we need to start thinking like it)
      if chargeStage == CHARGE_STAGE_CC and presetChargeVoltage == maxVoltage and targetVoltage == maxVoltage and meter.readCurrent() < settings.chargeCurrent * 0.8 then
        changeStage(CHARGE_STAGE_CV)
      end
      setpointDeviation = readCurrentSigned() - regLoopCurrent
    elseif regLoopMode == LOOP_MODE_CV then
    -- test for transfer to idle mode upon termination
      local termCurrent = regLoopCurrent > settings.tcDeadband and (regLoopCurrent - settings.tcDeadband) or regLoopCurrent -- delay termination until we're at the lower edge of the deadband; if offsetting by tcDeadband pushes the threshold to or below zero, then don't apply the offset
      if readCurrentSigned() < termCurrent and termCurrent > 0 then -- use signed current; any desync between meter.readCurrentDirection() and meter.readCurrent() in the readCurrentSigned() function should be fine since this test runs every loop iteration... it'll work within a few loop cycles
        isChargeStarted = false -- clear the flag that indicates a charge session was previously in progress
        changeStage(CHARGE_STAGE_IDLE)
        stopSessionTimer()
        if settings.isSystemSoundsEnabled then
          buzzer.system(sysSound.finished)
        end
        isStatusbarOverridden = true
        statusbarOverrideColor = color.green
        statusbarOverrideText = "Stopped: Term rate reached"
      end
      setpointDeviation = meter.readVoltage() - regLoopVoltage - (readCurrentSigned() * settings.cableResistance)
    else  -- this should never happen
      changeStage(CHARGE_STAGE_FAULT)
      isStatusbarOverridden = true
      statusbarOverrideColor = color.red        
      statusbarOverrideText = "Stopped: Loop mode error"
      if settings.isSystemSoundsEnabled then
        buzzer.system(sysSound.alarm)
      end
      stopSessionTimer()
    end
    
    if (math.abs(setpointDeviation) > setpointDeadband) then
      if setpointDeviation > 0 then
        targetVoltage = targetVoltage - 0.02 -- we are limited to 20mV granularity as per PPS specifications
      else
        targetVoltage = targetVoltage + 0.02
      end

      if (targetVoltage > maxVoltage) then -- ensure requested voltage is within PDO bounds
        targetVoltage = maxVoltage
      elseif (targetVoltage < minVoltage) then
        targetVoltage = minVoltage
      end
      pdStepCount = pdStepCount + 1
    end
    
    -- ####################
    -- #   safety logic   #
    -- ####################   
    -- safety check: prevent voltage from drifting too high after charge termination
    if (chargeStage == CHARGE_STAGE_IDLE or chargeStage == CHARGE_STAGE_FAULT) and meter.readVoltage() > (settings.voltsPerCell + settings.clampVpc) * settings.numCells then -- try relaxing the threshold a bit instead of kicking in immediately past the charge voltage limit; scales with number of cells
      targetVoltage = targetVoltage - 0.04 -- 40mV = 2 steps, so this will always take precedence over the regulation's +/- 1 step
      voltageClampCount = voltageClampCount + 1
    end

     -- safety check: prevent excessive current overshoot when switching from CC to CV stage
    if chargeStage == CHARGE_STAGE_CV and meter.readCurrent() > (settings.ccFallbackRate * settings.chargeCurrent) then
      changeStage(CHARGE_STAGE_CC)
      ccFallbackCount = ccFallbackCount + 1
    end
    
     -- safety check: prevent battery from charging if temperature out of range
    if chargeStage > CHARGE_STAGE_FAULT and chargeStage < CHARGE_STAGE_IDLE and settings.isExternalTemperatureEnabled and ((settings.isOvertemperatureEnabled and readExternalTemperatureCelsius() > settings.overtemperatureThresholdC) or (settings.isUndertemperatureEnabled and readExternalTemperatureCelsius() < settings.undertemperatureThresholdC)) then
      lastChargeStage = chargeStage
      changeStage(CHARGE_STAGE_FAULT)
      isStatusbarOverridden = true
      if readExternalTemperatureCelsius() > settings.overtemperatureThresholdC - settings.temperatureProtectionHysteresisC then
        isOvertemperatureFault = true
        if settings.isOvertemperatureRecoveryEnabled then
          statusbarOverrideColor = color.orange
          statusbarOverrideText = "Paused: Overtemperature"
        else
          statusbarOverrideColor = color.red
          statusbarOverrideText = "Stopped: Overtemperature"
        end
      elseif readExternalTemperatureCelsius() < settings.undertemperatureThresholdC + settings.temperatureProtectionHysteresisC then
        isUndertemperatureFault = true
        if settings.isUndertemperatureRecoveryEnabled then
          statusbarOverrideColor = color.orange
          statusbarOverrideText = "Paused: Undertemperature"
        else
          statusbarOverrideColor = color.red
          statusbarOverrideText = "Stopped: Undertemperature"
        end
      else
        statusbarOverrideText = "Stopped: Temperature fault" -- if somehow the temperature fixes itself as we try to determine what the fault was
        isOvertemperatureFault = true
        isUndertemperatureFault = true -- set both because the exact temperature fault was "forgotten"
      end
      if settings.isSystemSoundsEnabled then
        buzzer.system(sysSound.alarm)
      end
      stopSessionTimer()
    end
    
     -- safety check: stop charging if it's taking too long to finish
    if chargeStage > CHARGE_STAGE_FAULT and chargeStage < CHARGE_STAGE_IDLE and settings.termCRate > 0 and settings.timeLimitHours > 0 and ((sessionTimerNow - sessionTimerStart) / 3600) > settings.timeLimitHours then
      changeStage(CHARGE_STAGE_FAULT)
      isStatusbarOverridden = true
      statusbarOverrideColor = color.red
      statusbarOverrideText = string.format("Stopped: Timed out (%dh)", settings.timeLimitHours)
      if settings.isSystemSoundsEnabled then
        buzzer.system(sysSound.alarm)
      end
      stopSessionTimer()          
    end
    
     -- if recovery is enabled, resume charging if the conditions are met
    if chargeStage == CHARGE_STAGE_FAULT and ((isOvertemperatureFault and isOvertemperatureRecoveryEnabled) or (isUndertemperatureFault and isUndertemperatureRecoveryEnabled)) then
      if (isOvertemperatureFault and readExternalTemperatureCelsius() < settings.overtemperatureThresholdC - settings.temperatureProtectionHysteresisC) or (isUndertemperatureFault and readExternalTemperatureCelsius() > settings.undertemperatureThresholdC + settings.temperatureProtectionHysteresisC) then
        if isOvertemperatureFault then
          isOvertemperatureFault = false
        elseif isUndertemperatureFault then
          isUndertemperatureFault = false
        end
        resumeSessionTimer()
        isStatusbarOverridden = false
        changeStage(lastChargeStage) -- restore the charge stage from before the temperature fault occurred
      end
    end
    
    lastLogicDuration = sys.gTick() - loopIterationTimerStart -- we can reuse the loop iteration timer since charger logic (for now) always happens at the start of the loop
    if lastLogicDuration > worstLogicDuration then
      worstLogicDuration = lastLogicDuration
    end
    

    -- ########################
    -- #   send PPS request   #
    -- ########################

    pdRequestDurationStart = sys.gTick()
    if (pdSink.request(bestPdo, targetVoltage, maxCurrent) ~= pdSink.OK) then
      pdFailCount = pdFailCount + 1
      printStatusbar("Retrying PD request...", color.yellow, color.yellow)
      updateSnapshot(snapshot)
      writeDataLogRow(snapshot, true)
      if (pdSink.request(bestPdo, targetVoltage, maxCurrent) ~= pdSink.OK) then
        pdFailCount = pdFailCount + 1
        if settings.isSystemSoundsEnabled then
          buzzer.system(sysSound.alarm)
        end
        updateSnapshot(snapshot)
        writeDataLogRow(snapshot, true) -- force a flush since we might not be coming back to this charge session
        if screen.popYesOrNo("PD request failed!\n\n* Confirm: exit to\n  main menu\n* Cancel: retry", color.red) then -- this is the only way to allow exiting the charge session, but also breaks the regulation since new PD requests cannot be sent while waiting for user input...
          break
        end
      end
      lastPdRequestDuration = -1 -- disqualify a retried PD request so it won't contaminate the worst-case PD duration
    else
      lastPdRequestDuration = sys.gTick() - pdRequestDurationStart
    end
    if lastPdRequestDuration > worstPdRequestDuration then
      worstPdRequestDuration = lastPdRequestDuration
    end
    
    -- ######################
    -- #   status display   #
    -- ######################
    
    if ((sys.gTick() - lastRenderTime) >= settings.refreshInterval) then
      renderDurationStart = sys.gTick()
      screen.clear()
      -- volts, amps, watts
      drawMeter(0, 0, "Voltage", meter.readVoltage(), "V", color.yellow)
      drawMeter(0, 39, "Current", readCurrentSigned(), "A", color.cyan)
      drawMeter(0, 78, "Power", readPowerSigned(), "W", color.red)
      -- drawMeter(0, 0, "Voltage", readVoltageFiltered(5), "V", color.yellow)
      -- drawMeter(0, 39, "Current", readCurrentFiltered(5), "A", color.cyan)
      -- drawMeter(0, 78, "Power", readPowerFiltered(5), "W", color.red)
      -- charge settings
      screen.drawRect(94, 3, 159, 58, color.lightGreen)
      screen.showString(97, 0, "-Chg. Set", font.f0508, color.lightGreen) -- preceding hyphen creates 1 pixel space between border and title text on left
      if (isSessionTimerEnabled and (((sys.gTick() / 1000) - sessionTimerStart) % 10) or ((sys.gTick() / 1000) % 10)) < 5 then -- alternate between showing precharge voltage and current. if session timer is stopped, then ignore the session timer start time (this line would otherwise freeze on either PC or PV display). there may be a transient effect where the display flips between PC and PV for a brief moment when the session timer stops, but this is purely a cosmetic glitch that occurs during the start->stop transition. Shizuku firmware v1.00.62 caused os.date() to advance 10 times faster than it should, so all calls to os.date() are now replaced with calls to sys.gTick() which has a 1ms granularity
        showStringExtended(103, 9, string.format("PC %0.3fA", presetPrechargeCurrent), font.f1212, color.lightGreen, color.black, chargeStage == CHARGE_STAGE_PRECHARGE) -- bold font if it's the active charge stage
      else
        if ((presetPrechargeVoltage) < 10) then
          showStringExtended(103, 9, string.format("PV %0.3fV", presetPrechargeVoltage), font.f1212, color.lightGreen, color.black, chargeStage == CHARGE_STAGE_PRECHARGE) -- bold font if it's the active charge stage
        else
          showStringExtended(103, 9, string.format("PV %0.2fV", presetPrechargeVoltage), font.f1212, color.lightGreen, color.black, chargeStage == CHARGE_STAGE_PRECHARGE) -- bold font if it's the active charge stage
        end
      end
      showStringExtended(103, 21, string.format("CC %0.3fA", settings.chargeCurrent), font.f1212, color.lightGreen, color.black, chargeStage == CHARGE_STAGE_CC) -- bold font if it's the active charge stage
      if ((presetChargeVoltage) < 10) then
        showStringExtended(103, 33, string.format("CV %0.3fV", presetChargeVoltage), font.f1212, color.lightGreen, color.black, chargeStage == CHARGE_STAGE_CV) -- bold font if it's the active charge stage
      else
        showStringExtended(103, 33, string.format("CV %0.2fV", presetChargeVoltage), font.f1212, color.lightGreen, color.black, chargeStage == CHARGE_STAGE_CV) -- bold font if it's the active charge stage
      end
      showStringExtended(103, 45, string.format("TC %0.3fA", settings.termCRate * settings.chargeCurrent), font.f1212, color.lightGreen, color.black, chargeStage == CHARGE_STAGE_IDLE) -- bold font if it's the active charge stage
      if (chargeStage > CHARGE_STAGE_FAULT) then -- show marker to indicate which charge stage is active
        showStringExtended(96, 9 + (12 * (chargeStage - 1)), ">", font.f1212, color.lightGreen, color.black, true) -- use the charge stage value as the multiplier of the y-offset to make marker movement automatic. and make it bold!!
      end
      -- misc info (session timer, PD request voltage, tester temperature)
      screen.drawRect(94, 70, 159, 114, color.lightPurple)
      screen.showString(97, 67, "-MiscInfo", font.f0508, color.lightPurple)
      updateSessionTimer()
      screen.showString(103, 76, formatDuration(sessionTimerNow - sessionTimerStart), font.f1212, color.lightPurple) -- format total seconds to hh:mm:ss
      screen.showString(103, 88, string.format("%0.2fVpd", targetVoltage), font.f1212, color.lightPurple)
      if settings.isTempDisplayF then
        if settings.isExternalTemperatureEnabled then
          screen.showString(97, 101, string.format("%+0.2f\2ex", (readExternalTemperatureCelsius() * 1.8) + 32), font.f1212, color.lightPurple)
        else
          screen.showString(97, 101, string.format("%+0.2f\2in", (sys.gBoardTempK() * 1.8) + 32), font.f1212, color.lightPurple)
        end
      else
        if settings.isExternalTemperatureEnabled then
          screen.showString(97, 101, string.format("%+0.2f\1ex", readExternalTemperatureCelsius()), font.f1212, color.lightPurple)
        else  
          screen.showString(97, 101, string.format("%+0.2f\1in", sys.gBoardTempK()), font.f1212, color.lightPurple) -- it's actually in Celsius, not Kelvin (or "kevin" according to the API docs)
        end
      end
      -- dynamic statusbar that changes periodically
      if not isStatusbarOverridden then
        if (((sys.gTick() / 1000) - sessionTimerStart) % 30) < 3 then
          printStatusbar(string.format("Free mem: %d/%dB", sys.gFreeHeap(), sys.gFreeHeapEver()), color.grey, color.grey) -- testing shows that sometimes, when aggressive GC is disabled, free mem only really decrements if we're watching it?! getting real schrodinger's cat vibes here 
        elseif (((sys.gTick() / 1000) - sessionTimerStart) % 30) < 6 then
          if settings.cableResistance > 0 then
            printStatusbar(string.format("IR comp: %.3fV @ %.3f\3", readCurrentSigned() * settings.cableResistance, settings.cableResistance), color.grey, color.grey)
          else
            printStatusbar("IR comp: Disabled", color.grey, color.grey)
          end
        elseif (((sys.gTick() / 1000) - sessionTimerStart) % 30) < 9 then
          printStatusbar(string.format("Cum: %.3fAh/%.3fWh", cumCharge, cumEnergy), color.grey, color.grey)
        elseif (((sys.gTick() / 1000) - sessionTimerStart) % 30) < 12 then
          if regLoopMode == 1 then
            printStatusbar(string.format("Setpoint: %.3f/%.3fV", setpointDeviation, setpointDeadband), color.grey, color.grey)
          else
            printStatusbar(string.format("Setpoint: %.3f/%.3fA", setpointDeviation, setpointDeadband), color.grey, color.grey)
          end
        elseif (((sys.gTick() / 1000) - sessionTimerStart) % 30) < 15 then
          printStatusbar(string.format("PD: %d<=%dms/%d fails", lastPdRequestDuration, worstPdRequestDuration, pdFailCount), color.grey, color.grey)
        elseif (((sys.gTick() / 1000) - sessionTimerStart) % 30) < 18 then
          printStatusbar(string.format("Charger logic: %d<=%dms", lastLogicDuration, worstLogicDuration), color.grey, color.grey)
        elseif (((sys.gTick() / 1000) - sessionTimerStart) % 30) < 21 then
          printStatusbar(string.format("UI rendering: %d<=%dms", lastRenderDuration, worstRenderDuration), color.grey, color.grey) -- gating by session duration ensures that an invalid render time on the first UI frame rendered will never be displayed
        elseif (((sys.gTick() / 1000) - sessionTimerStart) % 30) < 24 then
          printStatusbar(string.format("AGC@%dk: %dx %d<=%dms", settings.aggressiveGcThreshold/1024, aggressiveGcCount, lastAggressiveGcDuration, worstAggressiveGcDuration), color.grey, color.grey)
        elseif (((sys.gTick() / 1000) - sessionTimerStart) % 30) < 27 then
          printStatusbar(string.format("Loops: %d", loopIterationCount), color.grey, color.grey)
        else
          printStatusbar(string.format("Steps/dCStg: %d/%d", pdStepCount, stageChangeCount), color.grey, color.grey)
        end
      else
        if ((sys.gTick() / 1000) % 10) < 5 then -- alternate between override text and cumulative charge
          printStatusbar(statusbarOverrideText, statusbarOverrideColor, statusbarOverrideColor)
        else  
          printStatusbar(string.format("Cum: %.3fAh/%.3fWh", cumCharge, cumEnergy), statusbarOverrideColor, statusbarOverrideColor)
        end
      end
      
      -- reset the render timer so we can wait until it's time to update the screen again
      lastRenderDuration = sys.gTick() - renderDurationStart
      if lastRenderDuration > worstRenderDuration then
        worstRenderDuration = lastRenderDuration
      end
      lastRenderTime = sys.gTick()
    end 
    
    -- #################################
    -- #   housekeeping & accounting   #
    -- #################################
    updateSnapshot(snapshot)
    if settings.dataLogInterval > 0 and (isImmediateLogRequest or isManualFlushRequest or ((sys.gTick()/1000) - lastLogTime) >= settings.dataLogInterval) then
      logDurationStart = sys.gTick()
      writeDataLogRow(snapshot, false) -- do not force a flush (hundreds of ms penalty!)
      lastLogDuration = sys.gTick() - logDurationStart
      if settings.logFlushInterval > 0 and (isManualFlushRequest or ((sys.gTick()/1000) - lastLogFlush) > settings.logFlushInterval) then
        if logFile then
          printStatusbar("Saving data log...", color.grey, color.grey)
          screen.forceUpdate()
          logFile:flush()
        end
        if isManualFlushRequest then
          isManualFlushRequest = false -- clear the flag but don't update the last log time, so the timing cadence is unaffected
        end
        if ((sys.gTick()/1000) - lastLogFlush) > settings.logFlushInterval then
          lastLogFlush = sys.gTick() / 1000
        end
      else
        lastLogTime = sys.gTick() / 1000
      end
      if isImmediateLogRequest then
        isImmediateLogRequest = false -- clear the flag but don't update the last log time, so the timing cadence is unaffected
      end
    end
    
    if sys.gFreeHeap() < settings.aggressiveGcThreshold then -- can't rely on automatic GC to save us if we run low on RAM
      lastAggressiveGcDuration = sys.gTick()
      collectgarbage("collect") -- YEET THE GARBAGE
      lastAggressiveGcDuration = sys.gTick() - lastAggressiveGcDuration -- we can skip the need to hold a separate start value since this isn't gated by the last time an aggressive GC was run nor has any special conditions that would require worst-case duration checks to be disqualified
      if lastAggressiveGcDuration > worstAggressiveGcDuration then
        worstAggressiveGcDuration = lastAggressiveGcDuration
      end
      aggressiveGcCount = aggressiveGcCount + 1
    end
    
    -- keep a real running log even when the session timer is not enabled
    local deltaCumCharge = ((((sys.gTick() - loopIterationTimerStart) / 1000) * readCurrentSigned()) / 3600) -- Shizuku Lua API does not expose built-in accumulation group functionality; need to implement it ourselves
    trueCumCharge = trueCumCharge + deltaCumCharge
    if isSessionTimerEnabled then
      cumCharge = cumCharge + deltaCumCharge
    end
    local deltaCumEnergy = ((((sys.gTick() - loopIterationTimerStart) / 1000) * readPowerSigned()) / 3600) -- as an aside... why does deltaCumEnergy sound like some kind of fraternity? XD
    trueCumEnergy = trueCumEnergy + deltaCumEnergy
    if isSessionTimerEnabled then
      cumEnergy = cumEnergy + deltaCumEnergy -- does this kinda duplicate what cumCharge is doing? yes, but this is more for timing accuracy in case there's too long of a delay between these lines
    end
  end
  -- *** End of main loop ***
  
  closeDataLog()
  eject()
  return true
end