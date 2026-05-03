local LrApplication     = import 'LrApplication'
local LrTasks           = import 'LrTasks'
local LrProgressScope   = import 'LrProgressScope'
local LrFunctionContext = import 'LrFunctionContext'
local LrDialogs         = import 'LrDialogs'
local LrView            = import 'LrView'
local LrBinding         = import 'LrBinding'
local LrPrefs           = import 'LrPrefs'
local LrStringUtils     = import 'LrStringUtils'
local LrPathUtils       = import 'LrPathUtils'

local API = require 'DriftlyAPI'

local unpack = table.unpack or unpack

-- ── Helpers ───────────────────────────────────────────────────────────────────

local function buildMetadata(photo)
  local dims = photo:getRawMetadata('dimensions') or { width = 0, height = 0 }
  local res  = (dims.width or 0) .. 'x' .. (dims.height or 0)

  local date     = photo:getFormattedMetadata('dateCreated')
                or photo:getFormattedMetadata('captureTime')
                or ''
  local filename = photo:getFormattedMetadata('fileName') or 'unknown'

  return {
    filename   = filename,
    resolution = res,
    date       = date,
  }
end

-- Requests a JPEG thumbnail from Lightroom and returns a base64 string.
-- Must be called from inside an async task (uses LrTasks.sleep to yield).
local function fetchThumbnailB64(photo)
  local jpegData = nil
  local done     = false

  photo:requestJpegThumbnail(512, 512, function(data, _reason)
    jpegData = data
    done     = true
  end)

  local waited = 0
  while not done and waited < 150 do  -- 15 s max
    LrTasks.sleep(0.1)
    waited = waited + 1
  end

  if not jpegData then
    return nil, 'Thumbnail request timed out.'
  end

  -- encodeBase64 may insert newlines; strip them for JSON transport.
  local b64 = LrStringUtils.encodeBase64(jpegData):gsub('[\r\n]', '')
  return b64
end

-- Writes tags as Lightroom keywords and optionally fills the IPTC caption.
local function applyResults(catalog, photo, tags, description)
  catalog:withWriteAccessDo('Driftly: Apply Tags', function()
    for _, tag in ipairs(tags) do
      local kw = catalog:createKeyword(tag, {}, false, nil, true)
      photo:addKeyword(kw)
    end
    if description and description ~= '' then
      -- Only write caption if the field is currently empty.
      if (photo:getFormattedMetadata('caption') or '') == '' then
        photo:setRawMetadata('caption', description)
      end
    end
  end)
end

-- Writes captions to ~/Desktop/driftly-captions.txt
local function saveCaptionsFile(results)
  local desktop = LrPathUtils.getStandardFilePath('desktop')
  if not desktop or desktop == '' then
    return nil
  end
  local outPath = LrPathUtils.child(desktop, 'driftly-captions.txt')

  local lines = { 'Driftly Captions', string.rep('=', 50), '' }
  for _, r in ipairs(results) do
    if not r.err then
      table.insert(lines, '## ' .. r.filename)
      table.insert(lines, 'Tags: ' .. table.concat(r.tags or {}, ', '))
      if r.description and r.description ~= '' then
        table.insert(lines, 'Description: ' .. r.description)
      end
      if r.captions then
        table.insert(lines, '')
        table.insert(lines, 'Instagram:')
        table.insert(lines, r.captions.instagram or '')
        table.insert(lines, '')
        table.insert(lines, 'TikTok:')
        table.insert(lines, r.captions.tiktok or '')
        table.insert(lines, '')
        table.insert(lines, 'YouTube:')
        table.insert(lines, r.captions.youtube or '')
      end
      table.insert(lines, string.rep('-', 50))
      table.insert(lines, '')
    end
  end

  local f = io.open(outPath, 'w')
  if f then
    f:write(table.concat(lines, '\n'))
    f:close()
    return outPath
  end
  return nil
end

-- ── Results dialog ────────────────────────────────────────────────────────────

local function showResultsDialog(results)
  LrFunctionContext.callWithContext('DriftlyResults', function(context)
    local f     = LrView.osFactory()
    local props = LrBinding.makePropertyTable(context)
    local rows  = {}

    for _, r in ipairs(results) do
      table.insert(rows, f:separator { fill_horizontal = 1 })

      -- Filename header
      table.insert(rows, f:static_text {
        title           = r.filename,
        font            = '<system/bold>',
        fill_horizontal = 1,
      })

      if r.err then
        table.insert(rows, f:static_text {
          title           = 'Error: ' .. r.err,
          text_color      = LrView.kColorRed,
          fill_horizontal = 1,
          height_in_lines = 2,
        })
      else
        -- Tags row
        table.insert(rows, f:row {
          f:static_text { title = 'Tags: ', font = '<system/bold>' },
          f:static_text {
            title           = table.concat(r.tags or {}, '  |  '),
            fill_horizontal = 1,
            height_in_lines = 2,
          },
        })

        if r.captionErr then
          table.insert(rows, f:static_text {
            title           = 'Captions unavailable: ' .. r.captionErr,
            fill_horizontal = 1,
          })
        elseif r.captions then
          local propBase = 'r_' .. tostring(r.filename:gsub('%W','_'))
          props[propBase .. '_ig']  = r.captions.instagram or ''
          props[propBase .. '_tt']  = r.captions.tiktok    or ''
          props[propBase .. '_yt']  = r.captions.youtube   or ''

          for _, platform in ipairs {
            { label = 'Instagram', key = propBase .. '_ig' },
            { label = 'TikTok',    key = propBase .. '_tt' },
            { label = 'YouTube',   key = propBase .. '_yt' },
          } do
            table.insert(rows, f:row {
              bind_to_object = props,
              spacing        = f:label_spacing(),
              f:static_text {
                title = platform.label,
                width = LrView.share 'caption_label',
                font  = '<system/small/bold>',
                alignment = 'right',
              },
              f:edit_field {
                value           = LrView.bind(platform.key),
                fill_horizontal = 1,
                height_in_lines = 2,
              },
            })
          end
        end
      end
    end

    table.insert(rows, f:separator { fill_horizontal = 1 })

    LrDialogs.presentModalDialog {
      title      = 'Driftly \xe2\x80\x94 Analysis Complete',
      contents   = f:scrolled_view {
        width  = 620,
        height = 480,
        f:column {
          bind_to_object  = props,
          spacing         = f:control_spacing(),
          fill_horizontal = 1,
          unpack(rows),
        },
      },
      actionVerb = 'Done',
      cancelVerb = '< exclude >',
    }
  end)
end

-- ── Entry point ───────────────────────────────────────────────────────────────

LrTasks.startAsyncTask(function()
  local prefs     = LrPrefs.prefsForPlugin()
  local proxyUrl  = prefs.proxyUrl  or ''
  local appSecret = prefs.appSecret or ''

  if proxyUrl == '' or appSecret == '' then
    LrDialogs.message(
      'Driftly: Not Configured',
      'Open Library \xe2\x80\xba Driftly Settings and enter your proxy URL and app secret.',
      'info'
    )
    return
  end

  local catalog = LrApplication.activeCatalog()
  local photos  = catalog:getTargetPhotos()

  if #photos == 0 then
    LrDialogs.message(
      'Driftly',
      'No photos selected. Select one or more clips in the Library grid.',
      'info'
    )
    return
  end

  local results = {}

  LrFunctionContext.callWithContext('DriftlyAnalyze', function(context)
    local progress = LrProgressScope {
      title            = 'Analyzing with Driftly',
      functionContext  = context,
    }

    for i, photo in ipairs(photos) do
      if progress:isCanceled() then break end

      local filename = photo:getFormattedMetadata('fileName') or ('photo ' .. i)
      progress:setCaption(filename)
      progress:setPortionComplete(i - 1, #photos)

      local r      = { filename = filename }
      local clipId = tostring(photo.localIdentifier)

      -- 1. Thumbnail
      local b64, thumbErr = fetchThumbnailB64(photo)
      if not b64 then
        r.err = thumbErr
        table.insert(results, r)
        progress:setPortionComplete(i, #photos)
      else
        -- 2. Metadata
        local meta = buildMetadata(photo)

        -- 3. Tag
        local tagData, tagErr = API.tag(proxyUrl, appSecret, clipId, b64, meta)
        if not tagData then
          r.err = tagErr
          table.insert(results, r)
        else
          r.tags        = tagData.tags
          r.description = tagData.description
          r.confidence  = tagData.confidence

          -- Write keywords + caption to catalog
          applyResults(catalog, photo, tagData.tags, tagData.description)

          -- 4. Caption
          local capData, capErr = API.caption(
            proxyUrl, appSecret, clipId, tagData.tags, meta
          )
          if capData then
            r.captions = capData.captions
          else
            r.captionErr = capErr
          end

          table.insert(results, r)
        end

        progress:setPortionComplete(i, #photos)
      end
    end
  end)

  if #results == 0 then return end

  -- Save captions text file (best-effort)
  saveCaptionsFile(results)

  -- Show interactive results dialog
  showResultsDialog(results)
end)
