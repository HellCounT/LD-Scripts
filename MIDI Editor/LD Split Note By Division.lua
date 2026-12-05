-- @description Split selected MIDI notes by musical subdivisions depending on time signature
-- @version 1.1
-- @author Aithwel
-- @changelog Initial ReaPack release

local function msg(s)
  reaper.ShowMessageBox(s, "Split MIDI notes", 0)
end

-- Get active MIDI editor
local editor = reaper.MIDIEditor_GetActive()
if not editor then
  msg("No active MIDI editor found.")
  return
end

local take = reaper.MIDIEditor_GetTake(editor)
if not take or not reaper.TakeIsMIDI(take) then
  msg("The active take is not MIDI.")
  return
end

-- Ask user for number of beat subdivisions
local ret, input = reaper.GetUserInputs(
  "Split Notes",
  1,
  "Beat subdivisions (4,8,16,32,64):",
  "8"
)

if not ret then return end

local userDiv = tonumber(input or "")
local allowed = {2,4,8,16,32,64}
local ok = false
for _,v in ipairs(allowed) do
  if userDiv == v then ok = true break end
end

if not ok then
  msg("Invalid value. Use one of: 2, 4, 8, 16, 32, 64")
  return
end

-- Collect selected notes
local selectedNotes = {}
local idx = -1
while true do
  idx = reaper.MIDI_EnumSelNotes(take, idx)
  if idx == -1 then break end
  selectedNotes[#selectedNotes+1] = idx
end

if #selectedNotes == 0 then
  msg("No selected notes found.")
  return
end

reaper.Undo_BeginBlock()
reaper.MIDI_DisableSort(take)

-- Process from the end so indices stay valid
for i = #selectedNotes, 1, -1 do
  local noteIdx = selectedNotes[i]

  local retval, sel, muted, startPPQ, endPPQ, chan, pitch, vel =
    reaper.MIDI_GetNote(take, noteIdx)

  if retval and sel and startPPQ < endPPQ then
    -- Convert to quarter-note units (QN)
    local startQN = reaper.MIDI_GetProjQNFromPPQPos(take, startPPQ)
    local endQN   = reaper.MIDI_GetProjQNFromPPQPos(take, endPPQ)
    local noteLenQN = endQN - startQN

    if noteLenQN > 0 then
      -- Get time signature at note position
      local projTime = reaper.MIDI_GetProjTimeFromPPQPos(take, startPPQ)
      local _, measures, cml, fullbeats, cdenom =
        reaper.TimeMap2_timeToBeats(0, projTime)

      local ts_num = cml or 4
      local ts_denom = cdenom or 4
      if ts_num <= 0 then ts_num = 4 end
      if ts_denom <= 0 then ts_denom = 4 end

      -- Bar length in quarter-notes
      local barLenQN = ts_num * (4.0 / ts_denom)

      -- Estimate number of note segments
      local nParts = math.floor(userDiv * noteLenQN / barLenQN + 0.5)
      if nParts < 1 then nParts = 1 end

      if nParts > 1 then
        local stepQN = noteLenQN / nParts

        for part = 0, nParts - 1 do
          local segStartQN = startQN + stepQN * part
          local segEndQN

          -- Last segment reaches original end
          if part == nParts - 1 then
            segEndQN = endQN
          else
            segEndQN = segStartQN + stepQN
          end

          local segStartPPQ = reaper.MIDI_GetPPQPosFromProjQN(take, segStartQN)
          local segEndPPQ   = reaper.MIDI_GetPPQPosFromProjQN(take, segEndQN)

          if segEndPPQ > segStartPPQ then
            if part == 0 then
              -- First segment reuses original note
              reaper.MIDI_SetNote(
                take,
                noteIdx,
                true,
                muted,
                segStartPPQ,
                segEndPPQ,
                chan,
                pitch,
                vel,
                true
              )
            else
              -- Insert new notes
              reaper.MIDI_InsertNote(
                take,
                true,
                muted,
                segStartPPQ,
                segEndPPQ,
                chan,
                pitch,
                vel,
                true
              )
            end
          end
        end
      end
    end
  end
end

reaper.MIDI_Sort(take)
reaper.Undo_EndBlock("Split selected MIDI notes by subdivisions", -1)
