--[[
    @description Add Guitar Doubletrack
    @author LD
    @version 1.0
    @changelog Initial ReaPack release

    Creates:

    Guitar Doubletrack     [ARM] [MONITOR] [INPUT]
      ├── Guitar L         [PAN -100%]
      └── Guitar R         [PAN +100%]

    The folder track remains selected after execution.
--]]

local reaper = reaper

------------------------------------------------------------
-- CONFIG
------------------------------------------------------------

local FOLDER_NAME = "Guitar Doubletrack"
local LEFT_NAME   = "Guitar L"
local RIGHT_NAME  = "Guitar R"

------------------------------------------------------------
-- Ask user for input
------------------------------------------------------------

local function choose_input()
    local retval, value = reaper.GetUserInputs(
        "LD Add Guitar Doubletrack — выбор входа гитары",
        1,
        "Номер mono-входа гитары (например 1 или 2):\n\nВАЖНО: записывайте на трек-папку Guitar Doubletrack.\nПосле записи перетащите дубли на Guitar L или Guitar R.",
        ""
    )

    if not retval then
        return nil
    end

    local input_num = tonumber(value)

    if not input_num then
        reaper.ShowMessageBox(
            "Укажи номер mono-входа, например 1 или 2.",
            "LD Add Guitar Doubletrack",
            0
        )
        return nil
    end

    input_num = math.floor(input_num)

    if input_num < 1 then
        reaper.ShowMessageBox(
            "Номер входа должен быть 1 или больше.",
            "LD Add Guitar Doubletrack",
            0
        )
        return nil
    end

    -- REAPER numbers mono inputs internally from 0
    return input_num - 1
end

------------------------------------------------------------
-- Main
------------------------------------------------------------

local function main()

    local input_index = choose_input()
    
    if input_index == nil then
        return
    end

    reaper.Undo_BeginBlock()
    reaper.PreventUIRefresh(1)

    --------------------------------------------------------
    -- Determine insertion position
    --------------------------------------------------------

    local track_count = reaper.CountTracks(0)

    local selected = reaper.GetSelectedTrack(0, 0)

    local insert_index

    if selected then
        insert_index =
            reaper.GetMediaTrackInfo_Value(selected, "IP_TRACKNUMBER")
    else
        insert_index = track_count
    end

    --------------------------------------------------------
    -- Create tracks
    --------------------------------------------------------

    reaper.InsertTrackAtIndex(insert_index, true)
    reaper.InsertTrackAtIndex(insert_index + 1, true)
    reaper.InsertTrackAtIndex(insert_index + 2, true)

    local folder =
        reaper.GetTrack(0, insert_index)

    local left =
        reaper.GetTrack(0, insert_index + 1)

    local right =
        reaper.GetTrack(0, insert_index + 2)

    --------------------------------------------------------
    -- Names
    --------------------------------------------------------

    reaper.GetSetMediaTrackInfo_String(
        folder,
        "P_NAME",
        FOLDER_NAME,
        true
    )

    reaper.GetSetMediaTrackInfo_String(
        left,
        "P_NAME",
        LEFT_NAME,
        true
    )

    reaper.GetSetMediaTrackInfo_String(
        right,
        "P_NAME",
        RIGHT_NAME,
        true
    )

    --------------------------------------------------------
    -- Folder structure
    --------------------------------------------------------

    -- Folder begins
    reaper.SetMediaTrackInfo_Value(
        folder,
        "I_FOLDERDEPTH",
        1
    )

    -- Normal child
    reaper.SetMediaTrackInfo_Value(
        left,
        "I_FOLDERDEPTH",
        0
    )

    -- Last child closes folder
    reaper.SetMediaTrackInfo_Value(
        right,
        "I_FOLDERDEPTH",
        -1
    )

    --------------------------------------------------------
    -- Pan
    --------------------------------------------------------

    -- 100% Left
    reaper.SetMediaTrackInfo_Value(
        left,
        "D_PAN",
        -1.0
    )

    -- 100% Right
    reaper.SetMediaTrackInfo_Value(
        right,
        "D_PAN",
        1.0
    )

    --------------------------------------------------------
    -- Child track inputs
    --------------------------------------------------------

    -- Hardware input is assigned only to the folder track.
    reaper.SetMediaTrackInfo_Value(
        left,
        "I_RECINPUT",
        -1
    )

    reaper.SetMediaTrackInfo_Value(
        right,
        "I_RECINPUT",
        -1
    )

    --------------------------------------------------------
    -- Folder input
    --------------------------------------------------------

    -- Mono hardware input.
    --
    -- REAPER:
    -- 0    = Input 1
    -- 1    = Input 2
    -- etc.
    --
    reaper.SetMediaTrackInfo_Value(
        folder,
        "I_RECINPUT",
        input_index
    )

    --------------------------------------------------------
    -- Arm folder
    --------------------------------------------------------

    reaper.SetMediaTrackInfo_Value(
        folder,
        "I_RECARM",
        1
    )

    --------------------------------------------------------
    -- Enable input monitoring
    --------------------------------------------------------

    -- 0 = off
    -- 1 = on
    -- 2 = tape auto style
    reaper.SetMediaTrackInfo_Value(
        folder,
        "I_RECMON",
        1
    )

    --------------------------------------------------------
    -- Normal audio recording mode
    --------------------------------------------------------

    reaper.SetMediaTrackInfo_Value(
        folder,
        "I_RECMODE",
        0
    )

    --------------------------------------------------------
    -- Select only folder
    --------------------------------------------------------

    reaper.SetOnlyTrackSelected(folder)

    --------------------------------------------------------
    -- Finish
    --------------------------------------------------------

    reaper.TrackList_AdjustWindows(false)
    reaper.UpdateArrange()

    reaper.PreventUIRefresh(-1)

    reaper.Undo_EndBlock(
        "LD Add Guitar Doubletrack",
        -1
    )
end

main()
