--[[
    @description MIDI Rhythm Cutter
    @author LD
    @version 1.0
    @changelog Initial ReaPack release

    Нарезает ноты одного или нескольких MIDI items по ритмике guide MIDI item.

    Использование:
    1. Выделить несколько MIDI items.
    2. Запустить скрипт.
    3. В списке посмотреть номера items.
    4. Указать номер Guide item.
    5. Указать номера Target items:
         all
         2 3 4
         2,3,4
       Guide автоматически исключается из Targets.

    Принцип:
    - ритмические окна строятся по нотам Guide;
    - одновременные ноты Guide считаются одним ритмическим событием;
    - если следующая нота Guide начинается раньше окончания предыдущей,
      предыдущее окно обрезается по новой атаке;
    - Target-ноты режутся по этим окнам;
    - pitch, velocity, MIDI channel, mute и selection сохраняются;
    - участки Target вне границ Guide item не изменяются.
]]

local r = reaper

------------------------------------------------------------
-- Helpers
------------------------------------------------------------

local function get_item_name(item, take, index)
    local _, item_name = r.GetSetMediaItemInfo_String(
        item,
        "P_NOTES",
        "",
        false
    )

    local _, take_name = r.GetSetMediaItemTakeInfo_String(
        take,
        "P_NAME",
        "",
        false
    )

    local track = r.GetMediaItemTrack(item)
    local _, track_name = r.GetTrackName(track)

    if take_name == "" then
        take_name = "(без имени)"
    end

    if track_name == "" then
        track_name = "(без имени)"
    end

    return string.format(
        "%d. %s  [Track: %s]",
        index,
        take_name,
        track_name
    )
end


local function parse_targets(text, item_count, guide_index)
    local result = {}
    local added = {}

    text = text:lower()

    if text:match("^%s*all%s*$") then
        for i = 1, item_count do
            if i ~= guide_index then
                result[#result + 1] = i
            end
        end

        return result
    end

    for number in text:gmatch("%d+") do
        local idx = tonumber(number)

        if idx
            and idx >= 1
            and idx <= item_count
            and idx ~= guide_index
            and not added[idx]
        then
            result[#result + 1] = idx
            added[idx] = true
        end
    end

    return result
end


------------------------------------------------------------
-- Get selected MIDI items
------------------------------------------------------------

local selected_count = r.CountSelectedMediaItems(0)

if selected_count < 2 then
    r.ShowMessageBox(
        "Выдели минимум два MIDI item:\n\n" ..
        "• один Guide\n" ..
        "• один или несколько Target",
        "MIDI Rhythm Cutter",
        0
    )
    return
end

local items = {}

for i = 0, selected_count - 1 do
    local item = r.GetSelectedMediaItem(0, i)
    local take = r.GetActiveTake(item)

    if take and r.TakeIsMIDI(take) then
        items[#items + 1] = {
            item = item,
            take = take
        }
    end
end

if #items < 2 then
    r.ShowMessageBox(
        "Среди выделенных items должно быть минимум два MIDI item.",
        "MIDI Rhythm Cutter",
        0
    )
    return
end


------------------------------------------------------------
-- Show item list
------------------------------------------------------------

local list = "Выбранные MIDI items:\n\n"

for i, data in ipairs(items) do
    list = list .. get_item_name(data.item, data.take, i) .. "\n"
end

list = list ..
    "\nGuide — item, ритм которого используется.\n" ..
    "Target — items, которые будут нарезаны."

local retval = r.ShowMessageBox(
    list,
    "MIDI Rhythm Cutter",
    1
)

if retval ~= 1 then
    return
end


------------------------------------------------------------
-- Ask Guide / Targets
------------------------------------------------------------

local ok, values = r.GetUserInputs(
    "MIDI Rhythm Cutter",
    2,
    "Guide item #,Target item #s (например 2 3 4 или all)",
    "1,all"
)

if not ok then
    return
end

local guide_text, target_text = values:match("([^,]*),(.*)")

local guide_index = tonumber(guide_text)

if not guide_index
    or guide_index < 1
    or guide_index > #items
then
    r.ShowMessageBox(
        "Некорректный номер Guide item.",
        "MIDI Rhythm Cutter",
        0
    )
    return
end

local target_indices = parse_targets(
    target_text or "",
    #items,
    guide_index
)

if #target_indices == 0 then
    r.ShowMessageBox(
        "Не выбрано ни одного корректного Target item.",
        "MIDI Rhythm Cutter",
        0
    )
    return
end


------------------------------------------------------------
-- Build Guide rhythm windows
------------------------------------------------------------

local guide_item = items[guide_index].item
local guide_take = items[guide_index].take

local guide_item_start = r.GetMediaItemInfo_Value(
    guide_item,
    "D_POSITION"
)

local guide_item_length = r.GetMediaItemInfo_Value(
    guide_item,
    "D_LENGTH"
)

local guide_item_end = guide_item_start + guide_item_length


local _, guide_note_count = r.MIDI_CountEvts(guide_take)

if guide_note_count == 0 then
    r.ShowMessageBox(
        "Guide item не содержит MIDI-нот.",
        "MIDI Rhythm Cutter",
        0
    )
    return
end


-- Собираем все guide notes в project time
local guide_notes = {}

for i = 0, guide_note_count - 1 do
    local retval,
          selected,
          muted,
          start_ppq,
          end_ppq,
          chan,
          pitch,
          vel = r.MIDI_GetNote(guide_take, i)

    if retval then
        local start_time =
            r.MIDI_GetProjTimeFromPPQPos(
                guide_take,
                start_ppq
            )

        local end_time =
            r.MIDI_GetProjTimeFromPPQPos(
                guide_take,
                end_ppq
            )

        guide_notes[#guide_notes + 1] = {
            start_time = start_time,
            end_time = end_time
        }
    end
end


-- Сортировка по атаке
table.sort(
    guide_notes,
    function(a, b)
        return a.start_time < b.start_time
    end
)


------------------------------------------------------------
-- Group simultaneous Guide notes
------------------------------------------------------------

-- Небольшой tolerance для нот, которые математически должны
-- начинаться одновременно
local EPS = 0.000001

local events = {}

for _, note in ipairs(guide_notes) do
    local last = events[#events]

    if last
        and math.abs(note.start_time - last.start_time) < EPS
    then
        -- Аккорд / несколько нот на одной атаке
        if note.end_time > last.end_time then
            last.end_time = note.end_time
        end

    else
        events[#events + 1] = {
            start_time = note.start_time,
            end_time = note.end_time
        }
    end
end


------------------------------------------------------------
-- Create rhythmic windows
------------------------------------------------------------

local windows = {}

for i, event in ipairs(events) do
    local window_start = event.start_time
    local window_end = event.end_time

    local next_event = events[i + 1]

    -- Новая атака Guide всегда перезапускает Target.
    if next_event
        and window_end > next_event.start_time
    then
        window_end = next_event.start_time
    end

    -- Ограничиваем физическими границами guide item
    window_start = math.max(
        window_start,
        guide_item_start
    )

    window_end = math.min(
        window_end,
        guide_item_end
    )

    if window_end > window_start + EPS then
        windows[#windows + 1] = {
            start_time = window_start,
            end_time = window_end
        }
    end
end


if #windows == 0 then
    r.ShowMessageBox(
        "Не удалось получить ритмические интервалы из Guide.",
        "MIDI Rhythm Cutter",
        0
    )
    return
end


------------------------------------------------------------
-- Cut one Target take
------------------------------------------------------------

local function process_target(take)

    local _, note_count = r.MIDI_CountEvts(take)

    if note_count == 0 then
        return
    end

    local old_notes = {}
    local new_notes = {}


    --------------------------------------------------------
    -- Read all Target notes
    --------------------------------------------------------

    for i = 0, note_count - 1 do
        local retval,
              selected,
              muted,
              start_ppq,
              end_ppq,
              chan,
              pitch,
              vel = r.MIDI_GetNote(take, i)

        if retval then
            local start_time =
                r.MIDI_GetProjTimeFromPPQPos(
                    take,
                    start_ppq
                )

            local end_time =
                r.MIDI_GetProjTimeFromPPQPos(
                    take,
                    end_ppq
                )

            old_notes[#old_notes + 1] = {
                selected = selected,
                muted = muted,

                start_time = start_time,
                end_time = end_time,

                chan = chan,
                pitch = pitch,
                vel = vel
            }
        end
    end


    --------------------------------------------------------
    -- Intersect Target notes with Guide rhythm
    --------------------------------------------------------

    for _, note in ipairs(old_notes) do

        ----------------------------------------------------
        -- Part before Guide item
        ----------------------------------------------------

        if note.start_time < guide_item_start then
            local part_end = math.min(
                note.end_time,
                guide_item_start
            )

            if part_end > note.start_time + EPS then
                new_notes[#new_notes + 1] = {
                    selected = note.selected,
                    muted = note.muted,

                    start_time = note.start_time,
                    end_time = part_end,

                    chan = note.chan,
                    pitch = note.pitch,
                    vel = note.vel
                }
            end
        end


        ----------------------------------------------------
        -- Parts inside Guide rhythmic windows
        ----------------------------------------------------

        for _, window in ipairs(windows) do

            local start_time = math.max(
                note.start_time,
                window.start_time
            )

            local end_time = math.min(
                note.end_time,
                window.end_time
            )

            if end_time > start_time + EPS then
                new_notes[#new_notes + 1] = {
                    selected = note.selected,
                    muted = note.muted,

                    start_time = start_time,
                    end_time = end_time,

                    chan = note.chan,
                    pitch = note.pitch,
                    vel = note.vel
                }
            end
        end


        ----------------------------------------------------
        -- Part after Guide item
        ----------------------------------------------------

        if note.end_time > guide_item_end then
            local part_start = math.max(
                note.start_time,
                guide_item_end
            )

            if note.end_time > part_start + EPS then
                new_notes[#new_notes + 1] = {
                    selected = note.selected,
                    muted = note.muted,

                    start_time = part_start,
                    end_time = note.end_time,

                    chan = note.chan,
                    pitch = note.pitch,
                    vel = note.vel
                }
            end
        end

    end


    --------------------------------------------------------
    -- Replace notes
    --------------------------------------------------------

    r.MIDI_DisableSort(take)

    -- Удаляем старые MIDI notes с конца
    for i = note_count - 1, 0, -1 do
        r.MIDI_DeleteNote(take, i)
    end


    -- Добавляем нарезанные
    for _, note in ipairs(new_notes) do

        local start_ppq =
            r.MIDI_GetPPQPosFromProjTime(
                take,
                note.start_time
            )

        local end_ppq =
            r.MIDI_GetPPQPosFromProjTime(
                take,
                note.end_time
            )

        if end_ppq > start_ppq then
            r.MIDI_InsertNote(
                take,
                note.selected,
                note.muted,
                start_ppq,
                end_ppq,
                note.chan,
                note.pitch,
                note.vel,
                true
            )
        end
    end

    r.MIDI_Sort(take)
end


------------------------------------------------------------
-- Run
------------------------------------------------------------

r.Undo_BeginBlock()
r.PreventUIRefresh(1)

for _, target_index in ipairs(target_indices) do
    process_target(
        items[target_index].take
    )
end

r.PreventUIRefresh(-1)

r.Undo_EndBlock(
    "Cut MIDI items by Guide MIDI rhythm",
    -1
)

r.UpdateArrange()
