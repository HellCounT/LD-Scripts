-- @description Bounce selected item to new track with FX
-- @author LD
-- @version 1.0
-- @changelog Initial ReaPack release

local r = reaper

-- Settings
local MUTE_ORIGINAL = true
local TRACK_SUFFIX = " [Bounce]"

local item = r.GetSelectedMediaItem(0, 0)
if not item then return end

local original_take = r.GetActiveTake(item)
if not original_take then return end

local source_track = r.GetMediaItemTrack(item)
local track_index = r.GetMediaTrackInfo_Value(
    source_track, "IP_TRACKNUMBER"
)

local _, track_name = r.GetTrackName(source_track)
local track_color = r.GetTrackColor(source_track)

local success, original_chunk =
    r.GetItemStateChunk(item, "", false)

if not success then return end

r.Undo_BeginBlock()
r.PreventUIRefresh(1)

local restored = false

local ok, err = xpcall(function()

    -- Select only the source item
    r.SelectAllMediaItems(0, false)
    r.SetMediaItemSelected(item, true)

    -- Apply track/take FX as a new stereo take
    r.Main_OnCommand(40209, 0)

    local rendered_take = r.GetActiveTake(item)

    assert(
        rendered_take
        and rendered_take ~= original_take
        and not r.TakeIsMIDI(rendered_take),
        "Rendering failed or was cancelled."
    )

    local source = r.GetMediaItemTake_Source(rendered_take)
    local filename = r.GetMediaSourceFileName(source, "")

    local position = r.GetMediaItemInfo_Value(item, "D_POSITION")
    local length = r.GetMediaItemInfo_Value(item, "D_LENGTH")
    local offset = r.GetMediaItemTakeInfo_Value(
        rendered_take, "D_STARTOFFS"
    )

    local pcm = r.PCM_Source_CreateFromFile(filename)
    assert(pcm, "Unable to open rendered audio.")

    -- Restore the original item and its takes
    restored = r.SetItemStateChunk(item, original_chunk, false)
    assert(restored, "Unable to restore original item.")

    -- Create a new track below the source
    local depth = r.GetMediaTrackInfo_Value(
        source_track, "I_FOLDERDEPTH"
    )

    r.InsertTrackAtIndex(track_index, true)

    local new_track = r.GetTrack(0, track_index)

    r.GetSetMediaTrackInfo_String(
        new_track,
        "P_NAME",
        track_name .. TRACK_SUFFIX,
        true
    )

    r.SetTrackColor(new_track, track_color)

    -- Preserve folder closing boundaries
    if depth < 0 then
        r.SetMediaTrackInfo_Value(
            source_track, "I_FOLDERDEPTH", 0
        )
        r.SetMediaTrackInfo_Value(
            new_track, "I_FOLDERDEPTH", depth
        )
    end

    -- Create a clean audio item
    local new_item = r.AddMediaItemToTrack(new_track)
    local new_take = r.AddTakeToMediaItem(new_item)

    r.SetMediaItemTake_Source(new_take, pcm)

    r.SetMediaItemInfo_Value(
        new_item, "D_POSITION", position
    )
    r.SetMediaItemInfo_Value(
        new_item, "D_LENGTH", length
    )
    r.SetMediaItemInfo_Value(
        new_item, "B_LOOPSRC", 0
    )
    r.SetMediaItemInfo_Value(
        new_item, "D_FADEINLEN", 0
    )
    r.SetMediaItemInfo_Value(
        new_item, "D_FADEOUTLEN", 0
    )
    r.SetMediaItemTakeInfo_Value(
        new_take, "D_STARTOFFS", offset
    )

    r.GetSetMediaItemTakeInfo_String(
        new_take, "P_NAME", track_name .. TRACK_SUFFIX, true
    )

    -- Mute original item to prevent doubled playback
    if MUTE_ORIGINAL then
        r.SetMediaItemInfo_Value(item, "B_MUTE", 1)
    end

    -- Select rendered item and destination track
    r.SelectAllMediaItems(0, false)
    r.SetMediaItemSelected(new_item, true)
    r.SetOnlyTrackSelected(new_track)

    r.UpdateItemInProject(item)
    r.UpdateItemInProject(new_item)

end, debug.traceback)

if not ok then
    if not restored then
        r.SetItemStateChunk(item, original_chunk, false)
    end
    r.ShowMessageBox(err, "Bounce error", 0)
end

r.PreventUIRefresh(-1)
r.TrackList_AdjustWindows(false)
r.UpdateArrange()
r.Undo_EndBlock("Bounce item to new track with FX", -1)

