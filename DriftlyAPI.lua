local LrHttp = import 'LrHttp'
local LrPathUtils = import 'LrPathUtils'
local LrFileUtils = import 'LrFileUtils'
local LrStringUtils = import 'LrStringUtils'
local JSON = require 'JSON'

local API = {}

local TIMEOUT = 120
local CHUNK_SIZE = 8 * 1024 * 1024

local function normalizeBaseUrl(url)
  if not url then
    return ''
  end

  return (url:gsub('/+$', ''))
end

local function readJsonResponse(response, hdrs)
  if not response then
    return nil, 'No response from server.'
  end

  local status = tonumber(hdrs and (hdrs.status or hdrs.code)) or 200
  local data, parseErr = JSON.decode(response)
  if not data then
    return nil, 'Parse error: ' .. (parseErr or 'unknown')
  end
  if status >= 400 then
    return nil, data.error or ('HTTP ' .. status)
  end

  return data
end

local function postJson(proxyUrl, appSecret, path, body)
  local jsonBody = JSON.encode(body)
  local response, hdrs = LrHttp.post(
    normalizeBaseUrl(proxyUrl) .. path,
    jsonBody,
    {
      { field = 'Authorization', value = 'Bearer ' .. appSecret },
      { field = 'Content-Type',  value = 'application/json' },
      { field = 'Accept',        value = 'application/json' },
    },
    'POST',
    TIMEOUT
  )

  return readJsonResponse(response, hdrs)
end

local function getFileSizeBytes(path)
  local attrs = LrFileUtils.fileAttributes(path)
  if attrs and type(attrs.fileSize) == 'number' and attrs.fileSize > 0 then
    return attrs.fileSize
  end

  local file = io.open(path, 'rb')
  if not file then
    return nil
  end

  local size = file:seek('end')
  file:close()
  return size
end

local function readChunk(path, offset, length)
  local file = io.open(path, 'rb')
  if not file then
    return nil, 'Unable to open file: ' .. path
  end

  file:seek('set', offset)
  local data = file:read(length)
  file:close()

  if not data then
    return nil, 'Unable to read file chunk.'
  end

  return data
end

local function guessContentType(filename)
  local ext = (filename:match('%.([^.]+)$') or ''):lower()
  local map = {
    jpg = 'image/jpeg',
    jpeg = 'image/jpeg',
    png = 'image/png',
    tif = 'image/tiff',
    tiff = 'image/tiff',
    mp4 = 'video/mp4',
    mov = 'video/quicktime',
  }
  return map[ext] or 'application/octet-stream'
end

local function validateDeliveryPayload(params, files)
  local galleryName = type(params.galleryName) == 'string' and params.galleryName or ''
  galleryName = galleryName:gsub('^%s+', ''):gsub('%s+$', '')
  if galleryName == '' then
    return nil, 'Missing galleryName for /api/delivery/init.'
  end

  local priceInCents = tonumber(params.priceInCents)
  if not priceInCents or priceInCents < 1 or priceInCents ~= math.floor(priceInCents) then
    return nil, 'priceInCents must be an integer greater than 0 for /api/delivery/init.'
  end

  local currency = type(params.currency) == 'string' and params.currency:upper() or ''
  if currency:match('^%u%u%u$') == nil then
    return nil, 'currency must be a 3-letter ISO code for /api/delivery/init.'
  end

  if type(files) ~= 'table' or #files == 0 then
    return nil, 'files must contain at least one exported asset for /api/delivery/init.'
  end

  for index, file in ipairs(files) do
    local filename = type(file.filename) == 'string' and file.filename or ''
    local contentType = type(file.contentType) == 'string' and file.contentType or ''
    local sizeBytes = tonumber(file.sizeBytes)

    if filename == '' then
      return nil, 'files[' .. index .. '].filename is missing.'
    end
    if contentType == '' then
      return nil, 'files[' .. index .. '].contentType is missing.'
    end
    if not sizeBytes or sizeBytes < 1 or sizeBytes ~= math.floor(sizeBytes) then
      return nil, 'files[' .. index .. '].sizeBytes must be a positive integer.'
    end
  end

  return {
    galleryName = galleryName,
    priceInCents = priceInCents,
    currency = currency,
    redirectUrl = params.redirectUrl,
    files = files,
  }
end

local function postBinary(proxyUrl, appSecret, path, body)
  local response, hdrs = LrHttp.post(
    normalizeBaseUrl(proxyUrl) .. path,
    body,
    {
      { field = 'Authorization', value = 'Bearer ' .. appSecret },
      { field = 'Content-Type',  value = 'application/octet-stream' },
      { field = 'Accept',        value = 'application/json' },
    },
    'POST',
    TIMEOUT
  )

  return readJsonResponse(response, hdrs)
end

function API.tag(proxyUrl, appSecret, clipId, thumbnailBase64, metadata)
  return postJson(proxyUrl, appSecret, '/api/tag', {
    clipId = clipId,
    thumbnailBase64 = thumbnailBase64,
    metadata = metadata,
  })
end

function API.caption(proxyUrl, appSecret, clipId, tags, metadata)
  return postJson(proxyUrl, appSecret, '/api/caption', {
    clipId = clipId,
    tags = tags,
    metadata = metadata,
  })
end

function API.createDelivery(proxyUrl, appSecret, params, exports, onProgress)
  local files = {}
  for _, exportInfo in ipairs(exports) do
    local filename = exportInfo.filename or LrPathUtils.leafName(exportInfo.path)
    local sizeBytes = getFileSizeBytes(exportInfo.path)
    if not sizeBytes then
      return nil, 'Unable to determine file size for ' .. filename
    end

    table.insert(files, {
      filename = filename,
      contentType = guessContentType(filename),
      sizeBytes = sizeBytes,
    })
  end

  local payload, payloadErr = validateDeliveryPayload(params, files)
  if not payload then
    return nil, payloadErr
  end

  local initResult, initErr = postJson(proxyUrl, appSecret, '/api/delivery/init', payload)

  if not initResult then
    return nil, initErr
  end

  local totalBytes = 0
  for _, file in ipairs(files) do
    totalBytes = totalBytes + file.sizeBytes
  end

  local uploadedBytes = 0
  for index, exportInfo in ipairs(exports) do
    local remoteFile = initResult.files[index]
    if not remoteFile then
      return nil, 'Upload session did not return file metadata for index ' .. tostring(index)
    end

    local sizeBytes = files[index].sizeBytes
    local offset = 0
    local partNumber = 1

    while offset < sizeBytes do
      local remaining = sizeBytes - offset
      local chunkLength = math.min(CHUNK_SIZE, remaining)
      local chunk, chunkErr = readChunk(exportInfo.path, offset, chunkLength)
      if not chunk then
        return nil, chunkErr
      end

      local uploadPath = string.format(
        '/api/delivery/%s/upload-part?fileId=%s&partNumber=%d',
        initResult.deliveryId,
        remoteFile.fileId,
        partNumber
      )

      -- IMPORTANT: We use initResult.macProBaseUrl (the Mac Pro) for the binary upload, 
      -- NOT the Cloudflare Proxy URL.
      local _, uploadErr = postBinary(initResult.macProBaseUrl, appSecret, uploadPath, chunk)
      if uploadErr then
        return nil, uploadErr
      end

      offset = offset + chunkLength
      partNumber = partNumber + 1
      uploadedBytes = uploadedBytes + chunkLength

      if onProgress and totalBytes > 0 then
        onProgress(uploadedBytes / totalBytes)
      end
    end
  end

  local completeResult, completeErr = postJson(
    proxyUrl,
    appSecret,
    '/api/delivery/' .. initResult.deliveryId .. '/complete',
    {}
  )

  if not completeResult then
    return nil, completeErr
  end

  return completeResult
end

function API.tagExport(proxyUrl, appSecret, clipId, metadata, filePath)
  local data = io.open(filePath, 'rb')
  if not data then
    return nil, 'Unable to open exported file for tagging.'
  end

  local binary = data:read('*a')
  data:close()

  if not binary or binary == '' then
    return nil, 'Exported file is empty.'
  end

  return API.tag(
    proxyUrl,
    appSecret,
    clipId,
    LrStringUtils.encodeBase64(binary):gsub('[\r\n]', ''),
    metadata
  )
end

function API.saveSync(proxyUrl, appSecret, payload)
  return postJson(proxyUrl, appSecret, '/api/sync/save', payload)
end

return API
