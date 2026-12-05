-- @description Fix note ends to nearest SWING grid (safe extend, polished cut)
-- @version 2.0
-- @author Aithwel
-- @changelog Initial ReaPack release
-- @about
--   Only fixes note lengths (ENDS). No start quantize.
--   End snaps to NEAREST swing-grid line:
--     - if nearest is backward: trim to it
--     - if nearest is forward: extend ONLY if no overlap with ANY note in take
--       else cut to earliest blocking note START; then try snap that cut backward to swing-grid line (polish)
--   Works on selected notes; if none selected, works on all notes in active MIDI take.

------------------------------------------------------------
-- Active take + QN/PPQ
------------------------------------------------------------
local function get_active_take()
  local ed = reaper.MIDIEditor_GetActive()
  if not ed then return nil end
  local take = reaper.MIDIEditor_GetTake(ed)
  if not take or not reaper.TakeIsMIDI(take) then return nil end
  return take
end

local function qn_from_ppq(take, ppq) return reaper.MIDI_GetProjQNFromPPQPos(take, ppq) end
local function ppq_from_qn(take, qn) return reaper.MIDI_GetPPQPosFromProjQN(take, qn) end

------------------------------------------------------------
-- Swing grid params (arrange/project grid)
------------------------------------------------------------
local function get_grid_params_qn()
  local _, divisionQN, swingmode, swingamt = reaper.GetSetProjectGrid(0, false)
  if not divisionQN or divisionQN <= 0 then divisionQN = 0.25 end
  swingmode = swingmode or 0
  swingamt  = swingamt  or 0.0
  if swingmode ~= 1 then swingamt = 0.0 end
  return divisionQN, swingamt
end

local function swing_grid_line_qn(k, gridQN, swingamt)
  local base = k * gridQN
  if swingamt ~= 0 and (k % 2 ~= 0) then
    return base + (swingamt * gridQN * 0.5)
  end
  return base
end

local function swing_prev_next_qn(qn, gridQN, swingamt)
  local k = math.floor(qn / gridQN)
  local bestPrev, bestNext = nil, nil
  for kk = k-3, k+3 do
    if kk >= 0 then
      local line = swing_grid_line_qn(kk, gridQN, swingamt)
      if line <= qn + 1e-12 then if not bestPrev or line > bestPrev then bestPrev = line end end
      if line >= qn - 1e-12 then if not bestNext or line < bestNext then bestNext = line end end
    end
  end
  if not bestPrev then bestPrev = swing_grid_line_qn(math.max(0, k), gridQN, swingamt) end
  if not bestNext then bestNext = swing_grid_line_qn(math.max(0, k+1), gridQN, swingamt) end
  return bestPrev, bestNext
end

local function swing_round_qn(qn, gridQN, swingamt)
  local prev, next = swing_prev_next_qn(qn, gridQN, swingamt)
  if math.abs(qn - prev) <= math.abs(next - qn) then return prev else return next end
end

local function swing_floor_qn(qn, gridQN, swingamt)
  local prev, _ = swing_prev_next_qn(qn, gridQN, swingamt)
  return prev
end

------------------------------------------------------------
-- Overlap logic: ANY pitch/channel
------------------------------------------------------------
local function overlap(a0,a1,b0,b1)
  return (a0 < b1) and (a1 > b0) -- [start,end)
end

local function build_notes(take)
  local _, cnt = reaper.MIDI_CountEvts(take)
  local t, anySel = {}, false
  for i = 0, cnt - 1 do
    local ok, sel, _, s, e = reaper.MIDI_GetNote(take, i)
    if ok then
      t[i] = { idx=i, sel=sel, s=s, e=e }
      if sel then anySel = true end
    end
  end
  return t, anySel
end

local function process_list(notes, anySel)
  local l = {}
  for i,n in pairs(notes) do
    if (anySel and n.sel) or (not anySel) then l[#l+1] = i end
  end
  -- sort by start helps a bit with determinism
  table.sort(l, function(a,b) return notes[a].s < notes[b].s end)
  return l
end

local function first_blocker_start(notes, cur, s, e)
  local min
  for i,n in pairs(notes) do
    if i ~= cur and overlap(s,e,n.s,n.e) then
      if not min or n.s < min then min = n.s end
    end
  end
  return min
end

local function can_place(notes, cur, s, e)
  return not first_blocker_start(notes, cur, s, e)
end

------------------------------------------------------------
-- Main
------------------------------------------------------------
local take = get_active_take()
if not take then
  reaper.ShowMessageBox("Открой MIDI-редактор и выбери MIDI item/take.", "Fix note ends (swing)", 0)
  return
end

local gridQN, swingamt = get_grid_params_qn()
local notes, anySel = build_notes(take)
local list = process_list(notes, anySel)
if #list == 0 then return end

reaper.Undo_BeginBlock()
reaper.MIDI_DisableSort(take)

for _,i in ipairs(list) do
  local n = notes[i]
  if n.e > n.s + 1 then
    local qnE = qn_from_ppq(take, n.e)
    local nearQN = swing_round_qn(qnE, gridQN, swingamt)
    local nearPPQ = math.floor(ppq_from_qn(take, nearQN) + 0.5)

    if nearPPQ ~= n.e then
      local newEnd = n.e

      if nearPPQ < n.e then
        -- nearest backward => trim
        newEnd = math.max(nearPPQ, n.s + 1)

      else
        -- nearest forward => try extend safely
        if nearPPQ > n.s + 1 and can_place(notes, i, n.s, nearPPQ) then
          newEnd = nearPPQ
        else
          -- blocked: cut to earliest blocker start
          local blk = first_blocker_start(notes, i, n.s, nearPPQ)
          if blk then
            -- polished cut: snap blocker-start LEFT to previous swing-grid line (if safe)
            local blkQN = qn_from_ppq(take, blk)
            local leftQN = swing_floor_qn(blkQN, gridQN, swingamt)
            local leftPPQ = math.floor(ppq_from_qn(take, leftQN) + 0.5)

            if leftPPQ > n.s + 1 and leftPPQ < blk and can_place(notes, i, n.s, leftPPQ) then
              newEnd = leftPPQ
            else
              newEnd = math.max(blk, n.s + 1)
            end
          end
        end
      end

      if newEnd ~= n.e then
        reaper.MIDI_SetNote(take, i, nil,nil, nil,newEnd, nil,nil,nil, true)
        n.e = newEnd
      end
    end
  end
end

reaper.MIDI_Sort(take)
reaper.Undo_EndBlock("Fix note ends to nearest SWING grid (safe/polished)", -1)
