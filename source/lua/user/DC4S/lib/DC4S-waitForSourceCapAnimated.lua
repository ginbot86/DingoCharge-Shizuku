--[[DingoCharge for Shizuku Platform - Wait-For-PD-Source-Capabilities Helper
https://github.com/ginbot86/DingoCharge-Shizuku February 10, 2026.

Version history:
1.9.0: Added an animation to the compatibility test wait screen and moved it into its own file (2026-02-10).]]

function waitForSourceCapAnimated()
  local function eject()
    animationFrames = nil
    waitForSourceCapAnimated = nil
    package.loaded["lua/user/DC4S/lib/DC4S-waitForSourceCapAnimated"] = nil
    collectgarbage("collect")
  end
  
  --local MAX_ATTEMPTS = 3
  local MAX_ATTEMPTS = 6
  local TIME_PER_TRY_MS = 2000
  local ANIMATION_DELAY_TIME_MS = 100
  local isProgressBarBold = false -- you can try bolding the characters used to "draw" the progress bar but it might not look great
  local frameIndex
  local attempt

  local animationFrames = {  "                    ",
                             "*                   ",
                             "**                  ",
                             "***                 ",
                             "****                ",
                             "*****               ",
                             " *****              ",
                             "  *****             ",
                             "   *****            ",
                             "    *****           ",
                             "     *****          ",
                             "      *****         ",
                             "       *****        ",
                             "        *****       ",
                             "         *****      ",
                             "          *****     ",
                             "           *****    ",
                             "            *****   ",
                             "             *****  ",
                             "              ***** ",
                             "               *****",
                             "                ****",
                             "                 ***",
                             "                  **",
                             "                   *",
                             "                    " }

  -- display a please-wait screen; can be visible for several seconds and could otherwise be perceived as a software hang
  screen.clear()
  screen.showDialog("Please Wait...","", 0, true, color.cyan)
  screen.showString(14, 20, "Communicating with the", font.f1212, color.cyan)
  screen.showString(14, 32, "adapter. This may take", font.f1212, color.cyan)
  screen.showString(14, 44, "a few seconds...", font.f1212, color.cyan)
  screen.showString(14, 94, "Do not connect battery", font.f1212, color.orange)
  screen.showString(14, 106,"until prompted to!", font.f1212, color.orange)

  attempt = 0
  frameIndex = 1
  while attempt < MAX_ATTEMPTS do
    local timerStart = sys.gTick()
    local timerEnd = timerStart + TIME_PER_TRY_MS
    if not fastChgTrig.isOpen() and fastChgTrig.open() ~= fastChgTrig.OK then -- note: fastChgTrig.isOpen() is an undocumented API call but it makes sense that it should've existed in the first place. fastChgTrig.open() is not idempotent, so calling it when the trigger is already open will throw an error
      eject()
      return false
    end
    pdSink.init()
    while sys.gTick() < timerEnd do
      -- draw an animated progress bar with ASCII art
      showStringExtended(20, 70, animationFrames[frameIndex % #animationFrames + 1], font.f1212, color.lightGreen, color.black, isProgressBarBold)
      screen.drawRect(18,69,140,81,color.grey)
      local delayTimerEnd = sys.gTick() + ANIMATION_DELAY_TIME_MS
      while sys.gTick() < delayTimerEnd do
        -- frequently check if we have the PDO list
        if pdSink.isSrcCapReceived() then
          eject()
          return true
        end
        delay.ms(1) -- block for as little time as possible
      end
      frameIndex = frameIndex + 1
    end
    -- this attempt timed out
    pdSink.sendHardReset() -- without external power, the tester will reboot
    closePdSession()
    attempt = attempt + 1
  end
  -- timed out completely
  eject()
  return false
end