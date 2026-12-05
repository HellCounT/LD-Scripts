-- @description Insert scale triad from mouse pitch using MIDI editor Key Snap
-- @author LD
-- @version 1.0
-- @changelog Initial ReaPack release
-- @about
--   Inserts a triad at the mouse position and pitch.
--   Requires the SWS extension (BR_ functions).

local reaper = reaper

local function msg(s)
  reaper.ShowMessageBox(s, "Triad from Key Snap", 0)
end

-- Проверка наличия SWS
if not reaper.BR_GetMouseCursorContext then
  msg("Этот скрипт требует SWS-расширение (BR_ функции).")
  return
end

-- --- scale utils ----------------------------------------------------------

local function buildScaleOffsets(scaleStr)
  local offsets = {}
  if not scaleStr or scaleStr == "" then
    for i = 0, 11 do offsets[#offsets+1] = i end
    return offsets
  end
  for i = 0, 11 do
    if scaleStr:sub(i+1, i+1) ~= "0" then
      offsets[#offsets+1] = i
    end
  end
  if #offsets == 0 then
    for i = 0, 11 do offsets[#offsets+1] = i end
  end
  return offsets
end

local function findDegreeIndex(scaleOffsets, norm)
  for i, off in ipairs(scaleOffsets) do
    if off == norm then return i end
  end
  local best, bestDist = 1, 999
  for i, off in ipairs(scaleOffsets) do
    local d = math.abs(off - norm)
    if d < bestDist then bestDist = d; best = i end
  end
  return best
end

local function buildTriadOffsets(scaleOffsets, degreeIndex)
  local triad, n = {}, #scaleOffsets
  for k = 0, 2 do
    local idx = ((degreeIndex - 1) + k*2) % n + 1
    triad[#triad+1] = scaleOffsets[idx]
  end
  return triad
end

-- --- main ------------------------------------------------------------------

local function main()
  local hwnd = reaper.MIDIEditor_GetActive()
  if not hwnd then msg("Нет активного MIDI-редактора."); return end

  local take = reaper.MIDIEditor_GetTake(hwnd)
  if not take then msg("Не удалось получить take."); return end

  -- Контекст мыши
  local window = reaper.BR_GetMouseCursorContext()
  if window ~= "midi_editor" then
    msg("Наведи мышь на MIDI-редактор.")
    return
  end

  -- Достаём MIDI-параметры мыши
  local ok_midi, isInline, take_mouse, noteRow =
    reaper.BR_GetMouseCursorContext_MIDI()

  -- Если take_mouse = nil, используем активный take (исправление!)
  if not (take_mouse and reaper.TakeIsMIDI(take_mouse)) then
    take_mouse = take
  end

  if not (noteRow and noteRow >= 0 and noteRow <= 127) then
    msg("Наведи мышь в область нот (piano roll).")
    return
  end

  -- Позиция мыши во времени проекта
  local projTime = reaper.BR_GetMouseCursorContext_Position()
  if not projTime then msg("Не удалось получить позицию мыши."); return end

  -- Key snap params
  local scale_root = reaper.MIDIEditor_GetSetting_int(hwnd, "scale_root")
  if scale_root < 0 or scale_root > 11 then scale_root = 0 end
  local ok_scale, scaleStr = reaper.MIDIEditor_GetSetting_str(hwnd, "scale")
  if not ok_scale then scaleStr = "" end

  local scaleOffsets = buildScaleOffsets(scaleStr)

  -- Анализ высоты под мышью
  local noteMod12   = noteRow % 12
  local normClicked = (noteMod12 - scale_root + 12) % 12
  local degreeIndex = findDegreeIndex(scaleOffsets, normClicked)
  local rootNorm    = scaleOffsets[degreeIndex]

  local shiftToRoot     = (rootNorm - normClicked + 12) % 12
  local chordRootMidi   = noteRow + shiftToRoot
  local triadNorms      = buildTriadOffsets(scaleOffsets, degreeIndex)

  -- Дефолты редактора
  local def_len  = reaper.MIDIEditor_GetSetting_int(hwnd, "default_note_len")
  if def_len <= 0 then def_len = 240 end
  local def_vel  = reaper.MIDIEditor_GetSetting_int(hwnd, "default_note_vel")
  if def_vel < 1 or def_vel > 127 then def_vel = 100 end
  local def_chan = reaper.MIDIEditor_GetSetting_int(hwnd, "default_note_chan")
  if def_chan < 0 or def_chan > 15 then def_chan = 0 end

  -- Вставка нот
  local startPPQ = reaper.MIDI_GetPPQPosFromProjTime(take_mouse, projTime)
  local endPPQ   = startPPQ + def_len

  reaper.Undo_BeginBlock()

  for _, norm in ipairs(triadNorms) do
    local delta = norm - rootNorm
    if delta < 0 then delta = delta + 12 end
    local pitch = chordRootMidi + delta
    if pitch >= 0 and pitch <= 127 then
      reaper.MIDI_InsertNote(
        take_mouse, true, false,
        startPPQ, endPPQ,
        def_chan, pitch, def_vel, true
      )
    end
  end

  reaper.MIDI_Sort(take_mouse)
  reaper.Undo_EndBlock("Insert scale triad from mouse pitch (Key Snap)", -1)
end

main()
