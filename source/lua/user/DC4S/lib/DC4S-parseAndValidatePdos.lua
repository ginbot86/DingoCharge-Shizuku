--[[DingoCharge for Shizuku Platform - PDO Parser & Validator
https://github.com/ginbot86/DingoCharge-Shizuku February 10, 2026.

Version history:
1.9.0: Moved the PD PPS PDO parser and validator into its own module (2026-02-10).
       Preserved the PDO table in memory instead of discarding it to enable offline diagnostics (2026-02-18).]]

function parseAndValidatePdos()
  local function eject()
    parseAndValidatePdos = nil
    package.loaded["lua/user/DC4S/lib/DC4S-parseAndValidatePdos"] = nil
    collectgarbage("collect")
  end
  
  -- USB PD list received; time to sift through it and pick the best PDO to use
  numPdos = pdSink.getNumofSrcCap()
  local numPpsPdos = 0
  minVoltage = 42069 -- there is no way USB PD can go this high, so any new value is guaranteed to overwrite the placeholder
  maxVoltage = 0
  maxCurrent = 0
  
  -- these presets could be helpful to simplify code in other modules too?
  presetChargeVoltage = settings.voltsPerCell * settings.numCells
  presetPrechargeVoltage = settings.voltsPerCellPrecharge * settings.numCells
  presetPrechargeCurrent = settings.prechargeCRate * settings.chargeCurrent
  
  pdos = {} -- keep the PDO table global for diagnostics
  bestPdo = -1 -- -1 if no usable PPS PDOs

  for pdoIndex = 0, numPdos - 1 do
    pdos[pdoIndex] = pdSink.getSrcCap(pdoIndex)
    if (pdos[pdoIndex].type == pdSink.AUGMENTED) then
      numPpsPdos = numPpsPdos + 1
      if (pdos[pdoIndex].voltage < minVoltage) then
        minVoltage = pdos[pdoIndex].voltage
      end
      if (pdos[pdoIndex].voltageMax > maxVoltage) then
        maxVoltage = pdos[pdoIndex].voltageMax
      end
      if (pdos[pdoIndex].currentMax > maxCurrent) then
        maxCurrent = pdos[pdoIndex].currentMax
      end
      if ((presetChargeVoltage <= pdos[pdoIndex].voltageMax) and (presetChargeVoltage >= pdos[pdoIndex].voltage) and (presetPrechargeVoltage >= pdos[pdoIndex].voltage) and (presetPrechargeVoltage <= pdos[pdoIndex].voltageMax) and (pdos[pdoIndex].currentMax >= settings.chargeCurrent)) then
        bestPdo = pdoIndex
        maxVoltage = pdos[pdoIndex].voltageMax -- if, say, both PDO A and B are both compatible, the one with the highest voltage will still be considered the "best"
        maxCurrent = pdos[pdoIndex].currentMax
      end
    end
  end
  collectgarbage("collect") -- clean up memory
  
  -- if there is no good PPS PDO(s), tell the user why we can't proceed
  if (numPpsPdos == 0) then -- if PDO table only contains fixed PDOs
    eject()
    return false, "Incompatible!\nNo PPS support\n\nAdapter supports\nonly fixed PDOs"
  end
  if (bestPdo == -1) then -- note: the "too high" or "too low" refers to the PD requested voltage/current vs. what the adapter supports as per PDO(s)
  -- if multiple incompatibilities are found, then only the first matching incompatibility in this list will be shown
    local failureReason = "Test failure reasonnot specified!\n(This is a bug!)" -- there should always be a reason specified, but if not, there's this message instead
    local isLongFailure = false -- default: 5 seconds dwell w/ 2 newlines, long is 7 seconds w/ 1 newline
    local failureDwellTimeMs
    local failureExtraNewlines
    if ((presetChargeVoltage < minVoltage) and (presetPrechargeVoltage >= minVoltage)) then
      failureReason = string.format("Voltage too low:\n%.2fV < %.2fV", presetChargeVoltage, minVoltage)
    elseif ((presetChargeVoltage >= minVoltage) and (presetPrechargeVoltage < minVoltage)) then
      failureReason = string.format("PChgV too low:\n%.2fV < %.2fV", presetPrechargeVoltage, minVoltage)
    elseif ((presetChargeVoltage < minVoltage) and (presetPrechargeVoltage < minVoltage)) then
      isLongFailure = true
      failureReason = string.format("PChgV and voltage\n too low:\n%.2fV < %.2fV\n%.2fV < %.2fV", presetPrechargeVoltage, minVoltage, presetChargeVoltage, minVoltage)
    elseif ((presetChargeVoltage > maxVoltage) and (presetPrechargeVoltage <= maxVoltage)) then
      failureReason = string.format("Voltage too high:\n%.2fV > %.2fV", settings.voltsPerCell * settings.numCells, maxVoltage)
    elseif ((presetChargeVoltage <= maxVoltage) and (presetPrechargeVoltage > maxVoltage)) then
      failureReason = string.format("PChgV too high:\n%.2fV > %.2fV", settings.voltsPerCellPrecharge * settings.numCells, maxVoltage)
    elseif ((presetChargeVoltage > maxVoltage) and (presetPrechargeVoltage > maxVoltage)) then
      isLongFailure = true
      failureReason = string.format("PChgV and voltage\n too high:\n%.2fV > %.2fV\n%.2fV > %.2fV", presetPrechargeVoltage, maxVoltage, presetChargeVoltage, maxVoltage)
    elseif (settings.chargeCurrent > maxCurrent) and (presetPrechargeCurrent <= maxCurrent) then
      failureReason = string.format("Current too high:\n%.3fA > %.3fA", settings.chargeCurrent, maxCurrent)
    elseif (settings.chargeCurrent <= maxCurrent) and (presetPrechargeCurrent > maxCurrent) then -- just an extra check, as there should not be a way for only precharge current to be too high
      failureReason = string.format("PChgCur too high:\n%.3fA > %.3fA", settings.prechargeCRate * settings.chargeCurrent, maxCurrent)
    elseif (settings.chargeCurrent > maxCurrent) and (presetPrechargeCurrent > maxCurrent) then
      isLongFailure = true
      failureReason = string.format("Current and PchgCurtoo high:\n%.3fA > %.3fA\n%.3fA > %.3fA", settings.chargeCurrent, maxCurrent, presetPrechargeCurrent, maxCurrent)
    elseif ((maxVoltage < presetChargeVoltage) and (maxCurrent >= settings.chargeCurrent)) then
      failureReason = string.format("Voltage too low:\n%.2fV < %.2fV", maxVoltage, presetChargeVoltage)
    elseif ((maxVoltage < presetChargeVoltage) and (maxCurrent < settings.chargeCurrent)) then
      isLongFailure = true
      failureReason = string.format("Voltage and currenttoo low:\n%.2fV < %.2fV\n%.3fA < %.3fA", maxVoltage, presetChargeVoltage, maxCurrent, settings.chargeCurrent)
    else -- if current requirement is satisfied in, e.g. PDO A but not B, and voltage is satisfied in PDO B but not A
      isLongFailure = true
      failureReason = string.format("\nNo single PDO meetsboth volt & currentrequirements") -- has extra newline beyond the usual long failure
    end
    
    failureHeader = "Incompatible!\nNo usable PPS PDOs"
    if isLongFailure then
      failureDwellTimeMs = 7000
      failureExtraNewlines = 0
    else
      failureDwellTimeMs = 5000
      failureExtraNewlines = 1
    end
    for newlines = 0, failureExtraNewlines, 1 do -- always will have at least one newline appended
      failureHeader = failureHeader .. "\n"
    end
    eject()
    return false, failureHeader .. failureReason, failureDwellTimeMs
  end

  eject()
  return true -- TODO: return a table containing the min/max voltage, max current, PDO number
end