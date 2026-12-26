--[[DingoCharge for Shizuku Platform - Data Log File Creation Helper
https://github.com/ginbot86/DingoCharge-Shizuku February 12, 2026.

Version history:
1.9.0: Moved createDataLogFile() into its own self-ejecting module (2026-02-12).
       Moved error dialog code out from runCharger() (2026-02-16).
       Consolidated all CSV fields into a single string (2026-12-20).]]

function createDataLogFile()
  local function eject()
    createDataLogFile = nil
    package.loaded["lua/user/DC4S/lib/DC4S-createDataLogFile"] = nil
    collectgarbage("collect")
  end
  
  local function doLog()
    logFile = io.open(settings.dataLogFileName, "w")
    if not logFile then
      return false
    end
    isDataLogAllowed = true
    -- combine all CSV fields into a single string to minimize buffer churn (encountered RTOS-level OOMs with separate log writes for each field)
    logFile:write("Row,Timestamp,Tick,Elapsed,Session,ChargeStarted,Vbus,Ibus,Pbus,Vtarget,SPdev,SPdband,Vcomp,Tint,Text,Stage,Qcum,Ecum,QcumTrue,EcumTrue,Mfree,Mlow,tPdLast,tPdWorst,tLogicLast,tLogicWorst,tUiLast,tUiWorst,nAgc,tAgcLast,tAgcWorst,nLoop,nStep,nChStgTrn,nPdFail,nCcFBack,nVclamp,tLogPrev,tSnapshot\n")
    logFile:flush()
    return true
  end

  -- start of function
  if settings.dataLogInterval == 0 then
    eject()
    return true -- even if we're not supposed to log, just signal success
  end
  printStatusbar("Creating data log...", color.lightGreen, color.lightGreen)
  screen.forceUpdate()
  if not doLog() then
    if settings.isSystemSoundsEnabled then
      buzzer.system(sysSound.alarm)
    end
    if screen.popYesOrNo("Can't create log!\n\n* Confirm: exit to\n  main menu\n* Cancel: ignore", color.red) then -- too bad I can't rename "Cancel" and "Confirm" on this dialog, or set a title >.>
      eject()
      return false
    end
  end
  eject()
  return true, logFile
end
