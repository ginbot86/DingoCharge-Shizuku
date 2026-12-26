--[[DingoCharge for Shizuku Platform - External Temperature Sensor Configuration Menu
https://github.com/ginbot86/DingoCharge-Shizuku December 15, 2022.

Version history:
1.4.0: Split off monolithic menu library functions into individual files (2022-12-15).
1.5.0: Fixed issue where configuration menu libraries remain resident in memory even when no longer needed (2023-01-21).
       Added LM135/LM235/LM335 support as external temperature sensors (2023-01-21).
1.6.0: Changed external temperature sensor setup exit display to use 'ºC' sign instead of just 'C' (2023-07-31).
       Changed header to point directly to official GitHub repository (2023-12-15).
1.9.0: Moved all user settings into a table for better organization (2026-02-06).
       Added ejection routine to default-setting code to conserve resources (2026-02-15).]]

function cfgExtTemp()
  local cfgExtTempMenuEntryExtEnable = " "
  local cfgExtTempMenuEntryOtp = " "
  local cfgExtTempMenuEntryOtpRecovery = " "
  local cfgExtTempMenuEntryUtp = " "
  local cfgExtTempMenuEntryUtpRecovery = " "
  local cfgExtTempSel = 0
  local cfgExtTempSelSubmenu = 0
  local cfgExtTempSelSubmenuText = " "
  
  while true do
    collectgarbage("collect") -- clean up memory
    screen.clear()  
    if settings.isExternalTemperatureEnabled then
      cfgExtTempMenuEntryExtEnable = "Ext Temp Sensor: On"
    else
      cfgExtTempMenuEntryExtEnable = "Ext Temp Sensor: Off"
    end
    if settings.isOvertemperatureEnabled then
      cfgExtTempMenuEntryOtp = string.format("Overtemp Protect: %.0f\1", settings.overtemperatureThresholdC)
    else
      cfgExtTempMenuEntryOtp = "Overtemp Protect: Off"
    end
    if settings.isOvertemperatureRecoveryEnabled then
      cfgExtTempMenuEntryOtpRecovery = string.format("OTP Recovery: On (%.0f\1)", settings.overtemperatureThresholdC - settings.temperatureProtectionHysteresisC)
    else
      cfgExtTempMenuEntryOtpRecovery = "OTP Recovery: Off"
    end
    if settings.isUndertemperatureEnabled then
      cfgExtTempMenuEntryUtp = string.format("Undertemp Protect: %.0f\1", settings.undertemperatureThresholdC)
    else
      cfgExtTempMenuEntryUtp = "Undertemp Protect: Off"
    end
    if settings.isUndertemperatureRecoveryEnabled then
      cfgExtTempMenuEntryUtpRecovery = string.format("UTP Recovery: On (%.0f\1)", settings.undertemperatureThresholdC + settings.temperatureProtectionHysteresisC)
    else
      cfgExtTempMenuEntryUtpRecovery = "UTP Recovery: Off"
    end

    cfgExtTempSel = screen.popMenu{"<       Advanced...     ", cfgExtTempMenuEntryExtEnable, string.format("Ext Offset: %+0.3fV", settings.externalTemperatureOffsetVoltage), string.format("Ext Gain: %0.3fx", settings.externalTemperatureGain), cfgExtTempMenuEntryOtp, cfgExtTempMenuEntryOtpRecovery, cfgExtTempMenuEntryUtp, cfgExtTempMenuEntryUtpRecovery, string.format("OTP/UTP Hyst: %.0f\1", settings.temperatureProtectionHysteresisC), "Test Sensor...", "Restore Defaults"}
    
    if cfgExtTempSel == 1 then
      screen.clear()
      if settings.isExternalTemperatureEnabled then
        cfgExtTempSelSubmenuText = "On"
      else
        cfgExtTempSelSubmenuText = "Off"
      end
      cfgExtTempSelSubmenu = screen.popMenu{string.format("Keep Current (%s)", cfgExtTempSelSubmenuText), "Ext Temp On", "Ext Temp Off"}
      if cfgExtTempSelSubmenu == 1 then
        settings.isExternalTemperatureEnabled = true
      elseif cfgExtTempSelSubmenu == 2 then
        settings.isExternalTemperatureEnabled = false
      end
      if settings.isExternalTemperatureEnabled then
        screen.popHint("Ext Temp On", 1000)
      else
        screen.popHint("Ext Temp Off", 1000)
      end
    elseif cfgExtTempSel == 2 then
      screen.clear()
      cfgExtTempSelSubmenu = screen.popMenu{string.format("Keep Current (%+0.3fV)", settings.externalTemperatureOffsetVoltage), "0V (TMP35, TMP37)", "-0.5V (TMP36)", "-2.7315 (LM1/2/335)"}
      if cfgExtTempSelSubmenu == 1 then
        settings.externalTemperatureOffsetVoltage = 0
      elseif cfgExtTempSelSubmenu == 2 then
        settings.externalTemperatureOffsetVoltage = -0.5
      elseif cfgExtTempSelSubmenu == 3 then
        settings.externalTemperatureOffsetVoltage = -2.7315
      end
      screen.popHint(string.format("%+0.3fV", settings.externalTemperatureOffsetVoltage), 1000)
    elseif cfgExtTempSel == 3 then
      screen.clear()
      cfgExtTempSelSubmenu = screen.popMenu{string.format("Keep Current (%0.3fx)", settings.externalTemperatureGain), "100x (TMP35, TMP36)", "50x (TMP37)"}
      if cfgExtTempSelSubmenu == 1 then
        settings.externalTemperatureGain = 100
      elseif cfgExtTempSelSubmenu == 2 then
        settings.externalTemperatureGain = 50
      end
      screen.popHint(string.format("%0.3fx", settings.externalTemperatureGain), 1000)
    elseif cfgExtTempSel == 4 then
      screen.clear()
      if settings.isOvertemperatureEnabled then
        cfgExtTempSelSubmenuText = string.format("%d\1", settings.overtemperatureThresholdC)
      else
        cfgExtTempSelSubmenuText = "Off"
      end
      cfgExtTempSelSubmenu = screen.popMenu{string.format("Keep Current (%s)", cfgExtTempSelSubmenuText), "40\1", "45\1", "50\1", "55\1", "60\1", "Off"}
      if cfgExtTempSelSubmenu > 0 and cfgExtTempSelSubmenu < 6 then
        settings.overtemperatureThresholdC = 35 + (cfgExtTempSelSubmenu * 5)
        settings.isOvertemperatureEnabled = true
      elseif cfgExtTempSelSubmenu == 6 then
        settings.isOvertemperatureEnabled = false
        settings.isOvertemperatureRecoveryEnabled = false -- implicitly turns off recovery if protection is disabled
      end
      if settings.isOvertemperatureEnabled then
        screen.popHint(string.format("%d\1", settings.overtemperatureThresholdC), 1000)
      else
        screen.popHint("Off", 1000)
      end
    elseif cfgExtTempSel == 5 then
      screen.clear()
      if settings.isOvertemperatureRecoveryEnabled then
        cfgExtTempSelSubmenuText = "On"
      else
        cfgExtTempSelSubmenuText = "Off"
      end
      cfgExtTempSelSubmenu = screen.popMenu{string.format("Keep Current (%s)", cfgExtTempSelSubmenuText), "OTP Recovery On", "OTP Recovery Off"}
      if cfgExtTempSelSubmenu == 1 then
        settings.isOvertemperatureRecoveryEnabled = true
        settings.isOvertemperatureEnabled = true -- implicitly turns on protection if recovery is enabled
      elseif cfgExtTempSelSubmenu == 2 then
        settings.isOvertemperatureRecoveryEnabled = false
      end
      if settings.isOvertemperatureRecoveryEnabled then
        screen.popHint("OTP Recovery On", 1000)
      else
        screen.popHint("OTP Recovery Off", 1000)
      end
    elseif cfgExtTempSel == 6 then
      screen.clear()
      if settings.isUndertemperatureEnabled then
        cfgExtTempSelSubmenuText = string.format("%d\1", settings.undertemperatureThresholdC)
      else
        cfgExtTempSelSubmenuText = "Off"
      end
      cfgExtTempSelSubmenu = screen.popMenu{string.format("Keep Current (%s)", cfgExtTempSelSubmenuText), "-10\1", "-5\1", "0\1", "5\1", "10\1", "Off"}
      if cfgExtTempSelSubmenu > 0 and cfgExtTempSelSubmenu < 6 then
        settings.undertemperatureThresholdC = -15 + (cfgExtTempSelSubmenu * 5)
        settings.isUndertemperatureEnabled = true
      elseif cfgExtTempSelSubmenu == 6 then
        settings.isUndertemperatureEnabled = false
        settings.isUndertemperatureRecoveryEnabled = false -- implicitly turns off recovery if protection is disabled
      end
      if settings.isUndertemperatureEnabled then
        screen.popHint(string.format("%d\1", settings.undertemperatureThresholdC), 1000)
      else
        screen.popHint("Off", 1000)
      end
    elseif cfgExtTempSel == 7 then
      screen.clear()
      if settings.isUndertemperatureRecoveryEnabled then
        cfgExtTempSelSubmenuText = "On"
      else
        cfgExtTempSelSubmenuText = "Off"
      end
      cfgExtTempSelSubmenu = screen.popMenu{string.format("Keep Current (%s)", cfgExtTempSelSubmenuText), "UTP Recovery On", "UTP Recovery Off"}
      if cfgExtTempSelSubmenu == 1 then
        settings.isUndertemperatureRecoveryEnabled = true
        settings.isUndertemperatureEnabled = true -- implicitly turns on protection if recovery is enabled
      elseif cfgExtTempSelSubmenu == 2 then
        settings.isUndertemperatureRecoveryEnabled = false
      end
      if settings.isUndertemperatureRecoveryEnabled then
        screen.popHint("UTP Recovery On", 1000)
      else
        screen.popHint("UTP Recovery Off", 1000)
      end
    elseif cfgExtTempSel == 8 then
      screen.clear()
      cfgExtTempSelSubmenu = screen.popMenu{string.format("Keep Current (%.0f\1)", settings.temperatureProtectionHysteresisC), "0\1", "5\1", "10\1", "15\1", "20\1"}
      if cfgExtTempSelSubmenu < 6 and cfgExtTempSelSubmenu > 0 then
        settings.temperatureProtectionHysteresisC = 5 * (cfgExtTempSelSubmenu - 1)
      end
      screen.popHint(string.format("%.0f\1", settings.temperatureProtectionHysteresisC), 1000)
    elseif cfgExtTempSel == 9 then
      local timer = 30
      while (timer > 0) do 
        timer = timer - 1
        screen.popHint(string.format("Ext Temp: %+.1f\1", readExternalTemperatureCelsius()), 100)
      end
      timer = nil
    elseif cfgExtTempSel == 10 then
      if (screen.popYesOrNo("Restore defaults?", color.yellow)) then
        loadLibrary("lua/user/DC4S/UserDefaults-DC4S")
        setExternalTemperatureDefaults()
        ejectDefaults()
        screen.popHint("Defaults Restored", 1000)    
      end
    else
      break
    end
  end
  -- discard temporary variables
  cfgExtTempMenuEntryExtEnable = nil
  cfgExtTempMenuEntryOtp = nil
  cfgExtTempMenuEntryOtpRecovery = nil
  cfgExtTempMenuEntryUtp = nil
  cfgExtTempMenuEntryUtpRecovery = nil
  cfgExtTempSel = nil
  cfgExtTempSelSubmenu = nil
  cfgExtTempSelSubmenuText = nil
  cfgExtTemp = nil
  package.loaded["lua/user/DC4S/lib/DC4S-cfgExtTemp"] = nil
  collectgarbage("collect") -- clean up memory
end