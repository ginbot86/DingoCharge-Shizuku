--[[DingoCharge for Shizuku Platform - Data Log Infrastructure
https://github.com/ginbot86/DingoCharge-Shizuku February 4, 2026.

Version history:
1.9.0: Added logging infrastructure to save log data to onboard storage (2026-02-04).
       Moved all user settings into a table for better organization (2026-02-08).
       Moved createDataLogFile() into its own self-ejecting module (2026-02-12).
       Consolidated data log row writer into a single file write (2026-12-20).]]

-- be sure to create snapshot = {} in the file that uses this

function updateSnapshot(snapshot)
  local timerStart = sys.gTick()
  snapshot.Row = dataLogRow
  snapshot.Timestamp = os.date("%Y-%m-%d %H:%M:%S UTC")
  snapshot.Tick = sys.gTick()
  snapshot.Elapsed = (sys.gTick() - trueSessionTimerStart) / 1000
  snapshot.Session = sessionTimerNow - sessionTimerStart
  snapshot.ChargeStarted = tostring(isChargeStarted)
  snapshot.Vbus = meter.readVoltage()
  snapshot.Ibus = readCurrentSigned()
  snapshot.Pbus = readPowerSigned()
  -- snapshot.Vbus = readVoltageFiltered(5)
  -- snapshot.Ibus = readCurrentSignedFiltered(5)
  -- snapshot.Pbus = readPowerSignedFiltered(5)
  snapshot.Vtarget = targetVoltage
  snapshot.SPdev = setpointDeviation
  snapshot.SPdband = setpointDeadband
  if settings.cableResistance > 0 then
    snapshot.Vcomp = readCurrentSignedFiltered(5) * settings.cableResistance
  else
    snapshot.Vcomp = "#N/A"
  end
  snapshot.Tint = sys.gBoardTempK()
  if settings.isExternalTemperatureEnabled then
    snapshot.Text = readExternalTemperatureCelsius()
  else
    snapshot.Text = "#N/A"
  end
  snapshot.Stage = chargeStage
  snapshot.Qcum = cumCharge
  snapshot.Ecum = cumEnergy
  snapshot.QcumTrue = trueCumCharge
  snapshot.EcumTrue = trueCumEnergy
  snapshot.Mfree = sys.gFreeHeap()
  snapshot.Mlow = sys.gFreeHeapEver()
  snapshot.tPdLast = lastPdRequestDuration
  snapshot.tPdWorst = worstPdRequestDuration
  snapshot.tLogicLast = lastLogicDuration
  snapshot.tLogicWorst = worstLogicDuration
  snapshot.tUiLast = lastRenderDuration
  snapshot.tUiWorst = worstRenderDuration
  snapshot.nAgc = aggressiveGcCount
  snapshot.tAgcLast = lastAggressiveGcDuration
  snapshot.tAgcWorst = worstAggressiveGcDuration
  snapshot.nLoop = loopIterationCount
  snapshot.nStep = pdStepCount
  snapshot.nChStgTrn = stageChangeCount
  snapshot.nPdFail = pdFailCount
  snapshot.nCcFBack = ccFallbackCount
  snapshot.nVclamp = voltageClampCount
  snapshot.tLogPrev = lastLogDuration -- applies to the log row before this one
  snapshot.tSnapshot = sys.gTick() - timerStart
end

-- createDataLogFile() lives in its own file

function writeDataLogRow(snapshot, doFlush)
  if not logFile or settings.dataLogInterval == 0 then
    return
  end
  if sys.gFreeHeap() < 4096 then
    logFile:write("Insufficient free memory to write log row: " .. tostring(sys.gFreeHeap()) .. "B free\n")
    print("Can't log row: too little free mem (" .. tostring(sys.gFreeHeap()) .. " < 4096B)")
    return
  end
  logFile:write(table.concat( { tostring(snapshot.Row),
                                tostring(snapshot.Timestamp),
                                tostring(snapshot.Tick),
                                tostring(snapshot.Elapsed),
                                tostring(snapshot.Session),
                                tostring(snapshot.ChargeStarted),
                                tostring(snapshot.Vbus),
                                tostring(snapshot.Ibus),
                                tostring(snapshot.Pbus),
                                tostring(snapshot.Vtarget),
                                tostring(snapshot.SPdev),
                                tostring(snapshot.SPdband),
                                tostring(snapshot.Vcomp),
                                tostring(snapshot.Tint),
                                tostring(snapshot.Text),
                                tostring(snapshot.Stage),
                                tostring(snapshot.Qcum),
                                tostring(snapshot.Ecum),
                                tostring(snapshot.QcumTrue),
                                tostring(snapshot.EcumTrue),
                                tostring(snapshot.Mfree),
                                tostring(snapshot.Mlow),
                                tostring(snapshot.tPdLast),
                                tostring(snapshot.tPdWorst),
                                tostring(snapshot.tLogicLast),
                                tostring(snapshot.tLogicWorst),
                                tostring(snapshot.tUiLast),
                                tostring(snapshot.tUiWorst),
                                tostring(snapshot.nAgc),
                                tostring(snapshot.tAgcLast),
                                tostring(snapshot.tAgcWorst),
                                tostring(snapshot.nLoop),
                                tostring(snapshot.nStep),
                                tostring(snapshot.nChStgTrn),
                                tostring(snapshot.nPdFail),
                                tostring(snapshot.nCcFBack),
                                tostring(snapshot.nVclamp),
                                tostring(snapshot.tLogPrev),
                                tostring(snapshot.tSnapshot) }, ",") .. "\n")

  if doFlush then
    logFile:flush()
  end
  dataLogRow = dataLogRow + 1 -- update the global, not the snapshot copy
end

function closeDataLog()
  if not logFile or settings.dataLogInterval == 0 then
    return
  end
  logFile:close()
  
  lastLogTime = nil
  lastLogDuration = nil
  logDurationStart = nil
  renderDurationStart = nil
  lastRenderDuration = nil
  worstRenderDuration = nil
  lastLogicDuration = nil
  worstLogicDuration = nil
  pdRequestDurationStart = nil
  lastPdRequestDuration = nil
  worstPdRequestDuration = nil
  lastAggressiveGcDuration = nil
  worstAggressiveGcDuration = nil
  loopIterationTimerStart = nil

  loopIterationCount = nil
  stageChangeCount = nil
  aggressiveGcCount = nil
  pdStepCount = nil
  pdFailCount = nil
  ccFallbackCount = nil
  voltageClampCount = nil
  
  dataLogRow = nil
  isImmediateLogRequest = nil

  trueCumCharge = nil
  trueCumEnergy = nil
  trueSessionTimerStart = nil
  
  chargeStage = nil
  regLoopMode = nil
  setpointDeadband = nil
  regLoopCurrent = nil
  regLoopVoltage = nil
  
  updateSnapshot = nil
  writeDataLogRow = nil
  package.loaded["lua/user/DC4S/lib/DC4S-libDataLog"] = nil
  collectgarbage("collect")
end

-- dumpSettingsToFile() lives in its own file

-- function printSessionStats(snapshot)
  -- print("Row:", snapshot.Row)
  -- print("Timestamp:", snapshot.Timestamp)
  -- print("Tick: ", snapshot.Tick)
  -- print("Elapsed: ", formatDuration(snapshot.Elapsed))
  -- print("Session: ", formatDuration(snapshot.Session))
  -- print("Charge started: ", snapshot.ChargeStarted)
  -- print("Vbus: ", snapshot.Vbus)
  -- print("Ibus: ", snapshot.Ibus)
  -- print("Pbus: ", snapshot.Pbus)
  -- print("Vtarget: ", snapshot.Vtarget)
  -- print("SPdev: ", snapshot.Vtarget)
  -- print("SPdband: ", snapshot.Vtarget)
  -- print("Vcomp: ", snapshot.Vcomp)
  -- print("Tint: ", snapshot.Tint)
  -- print("Text: ", snapshot.Text)
  -- print("Stage: ", snapshot.Stage)
  -- print("Qcum: ", snapshot.Qcum)
  -- print("Ecum: ", snapshot.Ecum)
  -- print("QcumTrue: ", snapshot.QcumTrue)
  -- print("EcumTrue: ", snapshot.EcumTrue)
  -- print("Mfree: ", snapshot.Mfree)
  -- print("Mlow: ", snapshot.Mlow)
  -- print("tPdLast: ", snapshot.tPdLast)
  -- print("tPdWorst: ", snapshot.tPdWorst)
  -- print("tLogicLast: ", snapshot.tLogicLast)
  -- print("tLogicWorst: ", snapshot.tLogicWorst)
  -- print("tUiLast: ", snapshot.tUiLast)
  -- print("tUiWorst: ", snapshot.tUiWorst)
  -- print("nAgc: ", snapshot.nAgc)
  -- print("tAgcLast: ", snapshot.tAgcLast)
  -- print("tAgcWorst: ", snapshot.tAgcWorst)
  -- print("nLoop: ", snapshot.nLoop)
  -- print("nStep: ", snapshot.nStep)
  -- print("nChStgTrn: ", snapshot.nChStgTrn)
  -- print("nPdFail: ", snapshot.nPdFail)
  -- print("nCcFBack: ", snapshot.nCcFBack)
  -- print("nVclamp: ", snapshot.nVclamp)
  -- print("tLogPrev: ", snapshot.tLogPrev)
  -- print("#####")
-- end