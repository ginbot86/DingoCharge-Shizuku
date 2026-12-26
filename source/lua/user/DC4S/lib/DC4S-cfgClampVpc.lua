--[[DingoCharge for Shizuku Platform - (Over)Voltage Clamp Configuration Menu
https://github.com/ginbot86/DingoCharge-Shizuku February 11, 2026.

Version history:
1.9.0: Added configuration panel to control post-termination/fault overvoltage clamping behaviour (2026-02-11).
       Added ejection routine to default-setting code to conserve resources (2026-02-15).]]

function cfgClampVpc()
  local clampVpcSel = 0

  while true do
    clampVpcSel = screen.popMenu({string.format("Keep Current (+%dmV)", settings.clampVpc * 1000), "+0mV", "+5mV", "+10mV", "+20mV", "+25mV", "+30mV", "+40mV", "+50mV", "+75mV", "+100mV", "Restore Defaults"})
    if clampVpcSel == 1 then
      settings.clampVpc = 0
      break
    elseif clampVpcSel == 2 then
      settings.clampVpc = 0.005
      break
    elseif clampVpcSel == 3 then
      settings.clampVpc = 0.01
      break
    elseif clampVpcSel == 4 then
      settings.clampVpc = 0.02
      break
    elseif clampVpcSel == 5 then
      settings.clampVpc = 0.025
      break
    elseif clampVpcSel == 6 then
      settings.clampVpc = 0.03
      break
    elseif clampVpcSel == 7 then
      settings.clampVpc = 0.04
      break
    elseif clampVpcSel == 8 then
      settings.clampVpc = 0.05
      break
    elseif clampVpcSel == 9 then
      if (screen.popYesOrNo("Are you sure?\nCheck your cell's\nspecifications if\nthis is safe!", color.yellow)) then
        settings.clampVpc = 0.075
        break
      end
    elseif clampVpcSel == 10 then
      if (screen.popYesOrNo("Are you sure?\nCheck your cell's\nspecifications if\nthis is safe!", color.yellow)) then
        settings.clampVpc = 0.1
        break
      end
    elseif clampVpcSel == 11 then
      if (screen.popYesOrNo("Restore defaults?", color.yellow)) then
        loadLibrary("lua/user/DC4S/UserDefaults-DC4S")
        setClampVpcDefaults()
        ejectDefaults()
        screen.popHint("Defaults Restored", 1000)
      end
    else
      break
    end
  end
  
  screen.popHint(string.format("+%dmV/cell", settings.clampVpc * 1000), 1000)
  
  -- discard temporary variables and unload function
  clampVpcSel = nil
  cfgClampVpc = nil
  package.loaded["lua/user/DC4S/lib/DC4S-cfgClampVpc"] = nil
  collectgarbage("collect") -- clean up memory
end