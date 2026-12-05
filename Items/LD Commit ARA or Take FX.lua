-- @description Commit ARA or Take FX
-- @author LD
-- @version 1.0
-- @changelog Initial ReaPack release
-- @about
--   Mono remains mono, stereo remains stereo.
--   Track FX are temporarily bypassed.
--   Original take is removed after successful render.
--   Multiple selected items supported.

local CMD_APPLY_FX_STEREO = 40209
local CMD_APPLY_FX_MONO   = 40361
local CMD_CROP_ACTIVE_TAKE = 40131

------------------------------------------------------------
-- Determine output channel count
------------------------------------------------------------

local function is_take_mono(take)
    if not take then return true end

    local source = reaper.GetMediaItemTake_Source(take)
    if not source then return true end

    local channels = reaper.GetMediaSourceNumChannels(source)

    -- Real mono source
    if channels <= 1 then
        return true
    end

    -- Take channel mode:
    -- 0 = Normal
    -- 1 = Reverse stereo
    -- 2 = Mono downmix
    -- 3 = Mono left
    -- 4 = Mono right
    local chanmode = math.floor(
        reaper.GetMediaItemTakeInfo_Value(take, "I_CHANMODE")
    )

    if chanmode == 2
    or chanmode == 3
    or chanmode == 4 then
        return true
    end

    return false
end

------------------------------------------------------------
-- Save and bypass Track FX
------------------------------------------------------------

local function bypass_track_fx(track)
    local states = {}
    local count = reaper.TrackFX_GetCount(track)

    for i = 0, count - 1 do
        local enabled = reaper.TrackFX_GetEnabled(track, i)
        states[i] = enabled

        if enabled then
            reaper.TrackFX_SetEnabled(track, i, false)
        end
    end

    return states
end

------------------------------------------------------------
-- Restore Track FX
------------------------------------------------------------

local function restore_track_fx(track, states)
    for i = 0, #states do
        if states[i] ~= nil then
            reaper.TrackFX_SetEnabled(track, i, states[i])
        end
    end
end

------------------------------------------------------------
-- Main
------------------------------------------------------------

local selected_count = reaper.CountSelectedMediaItems(0)

if selected_count == 0 then
    reaper.ShowMessageBox(
        "Select at least one audio item.",
        "Commit ARA",
        0
    )
    return
end

local items = {}

for i = 0, selected_count - 1 do
    items[#items + 1] = reaper.GetSelectedMediaItem(0, i)
end

reaper.Undo_BeginBlock()
reaper.PreventUIRefresh(1)

for _, item in ipairs(items) do

    if reaper.ValidatePtr(item, "MediaItem*") then

        local take = reaper.GetActiveTake(item)

        -- Skip empty / MIDI items
        if take and not reaper.TakeIsMIDI(take) then

            local mono = is_take_mono(take)
            local track = reaper.GetMediaItem_Track(item)

            ------------------------------------------------
            -- Remember how many takes existed before render
            ------------------------------------------------

            local takes_before = reaper.GetMediaItemNumTakes(item)

            ------------------------------------------------
            -- Prevent Track FX being printed
            ------------------------------------------------

            local track_fx_states = bypass_track_fx(track)

            ------------------------------------------------
            -- Select only current item
            ------------------------------------------------

            reaper.SelectAllMediaItems(0, false)
            reaper.SetMediaItemSelected(item, true)

            ------------------------------------------------
            -- Render ARA / Take FX
            ------------------------------------------------

            if mono then
                reaper.Main_OnCommand(CMD_APPLY_FX_MONO, 0)
            else
                reaper.Main_OnCommand(CMD_APPLY_FX_STEREO, 0)
            end

            ------------------------------------------------
            -- Verify render actually created a new take
            ------------------------------------------------

            local takes_after = reaper.GetMediaItemNumTakes(item)

            if takes_after > takes_before then

                -- Rendered take becomes active.
                -- Remove original ARA take(s).
                reaper.Main_OnCommand(CMD_CROP_ACTIVE_TAKE, 0)

            end

            ------------------------------------------------
            -- Restore Track FX
            ------------------------------------------------

            restore_track_fx(track, track_fx_states)

        end
    end
end

------------------------------------------------------------
-- Restore original item selection
------------------------------------------------------------

reaper.SelectAllMediaItems(0, false)

for _, item in ipairs(items) do
    if reaper.ValidatePtr(item, "MediaItem*") then
        reaper.SetMediaItemSelected(item, true)
    end
end

reaper.PreventUIRefresh(-1)
reaper.UpdateArrange()

reaper.Undo_EndBlock(
    "Commit ARA preserving mono/stereo",
    -1
)
