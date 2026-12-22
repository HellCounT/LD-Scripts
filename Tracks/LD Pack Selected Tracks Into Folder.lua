--[[
    @description Pack selected tracks into a named folder
    @author LD
    @version 1.0
    @changelog Initial release
    @about
      Creates a named folder above the topmost selected track and moves all
      selected tracks into it. Non-contiguous selections are grouped in their
      original order. The new folder remains selected after execution.
--]]

local reaper = reaper

local function select_tracks(tracks)
    reaper.SetOnlyTrackSelected(tracks[1])

    for i = 2, #tracks do
        reaper.SetTrackSelected(tracks[i], true)
    end
end

local function main()
    local selected_count = reaper.CountSelectedTracks(0)

    if selected_count == 0 then
        reaper.ShowMessageBox(
            "Выдели хотя бы один трек.",
            "LD Pack Selected Tracks Into Folder",
            0
        )
        return
    end

    local tracks = {}

    for i = 0, selected_count - 1 do
        tracks[#tracks + 1] = reaper.GetSelectedTrack(0, i)
    end

    local top_index = reaper.GetMediaTrackInfo_Value(
        tracks[1],
        "IP_TRACKNUMBER"
    ) - 1

    local retval, value = reaper.GetUserInputs(
        "LD Pack Selected Tracks Into Folder",
        1,
        "Название трек-папки (шины):",
        ""
    )

    if not retval then
        return
    end

    local folder_name = value:match("^%s*(.-)%s*$")

    if folder_name == "" then
        reaper.ShowMessageBox(
            "Введи название трек-папки.",
            "LD Pack Selected Tracks Into Folder",
            0
        )
        return
    end

    reaper.Undo_BeginBlock()
    reaper.PreventUIRefresh(1)

    reaper.InsertTrackAtIndex(top_index, true)

    local folder = reaper.GetTrack(0, top_index)

    reaper.GetSetMediaTrackInfo_String(
        folder,
        "P_NAME",
        folder_name,
        true
    )

    reaper.SetMediaTrackInfo_Value(folder, "I_FOLDERDEPTH", 1)

    -- Move the original selection above the top selected track and make it
    -- a child of the new folder immediately preceding that position.
    select_tracks(tracks)
    reaper.ReorderSelectedTracks(top_index + 1, 1)

    reaper.SetOnlyTrackSelected(folder)

    reaper.PreventUIRefresh(-1)
    reaper.TrackList_AdjustWindows(false)
    reaper.UpdateArrange()

    reaper.Undo_EndBlock("Pack selected tracks into folder", -1)
end

main()
