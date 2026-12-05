-- @description Auto rename item takes when track is renamed
-- @version 1.0
-- @author OpenAI
-- @changelog Initial ReaPack release
-- @about
--   Background ReaScript for REAPER.
--   Watches track names in the current project.
--   When a track is renamed, all media items on that track get their
--   active take renamed to match the new track name.
--
--   Important:
--   - Items are renamed ONLY when the track name actually changes.
--   - Manual item/take names are therefore not constantly overwritten.
--   - Items without an active take are ignored.
--   - Added/removed tracks are handled while the script is running.

local track_names = {}
local running = true

local function get_track_guid(track)
  return reaper.GetTrackGUID(track)
end

local function get_track_name(track)
  local _, name = reaper.GetSetMediaTrackInfo_String(track, "P_NAME", "", false)
  return name or ""
end

local function rename_items_on_track(track, new_name)
  local item_count = reaper.CountTrackMediaItems(track)

  for i = 0, item_count - 1 do
    local item = reaper.GetTrackMediaItem(track, i)
    local take = reaper.GetActiveTake(item)

    if take then
      reaper.GetSetMediaItemTakeInfo_String(take, "P_NAME", new_name, true)
    end
  end
end

local function scan_tracks()
  if not running then return end

  local current_guids = {}
  local track_count = reaper.CountTracks(0)

  for i = 0, track_count - 1 do
    local track = reaper.GetTrack(0, i)
    local guid = get_track_guid(track)
    local name = get_track_name(track)

    current_guids[guid] = true

    -- First time we see this track: remember its current name only.
    -- This avoids renaming all existing items when the script is first started.
    if track_names[guid] == nil then
      track_names[guid] = name

    -- Track already existed and its name changed:
    -- rename all active takes on that track.
    elseif track_names[guid] ~= name then
      reaper.Undo_BeginBlock2(0)

      rename_items_on_track(track, name)
      track_names[guid] = name

      reaper.UpdateArrange()
      reaper.Undo_EndBlock2(0, "Rename item takes with track", -1)
    end
  end

  -- Remove deleted tracks from the cache.
  for guid, _ in pairs(track_names) do
    if not current_guids[guid] then
      track_names[guid] = nil
    end
  end

  reaper.defer(scan_tracks)
end

local function cleanup()
  running = false
end

reaper.atexit(cleanup)

scan_tracks()
