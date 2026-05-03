local LrApplication = import 'LrApplication'
local LrDialogs = import 'LrDialogs'
local LrPrefs = import 'LrPrefs'
local LrStringUtils = import 'LrStringUtils'
local LrTasks = import 'LrTasks'
local LrFileUtils = import 'LrFileUtils'
local LrView = import 'LrView'
local LrColor = import 'LrColor'
local LrLogger = import 'LrLogger'
local myLogger = LrLogger('driftly')
myLogger:enable('logfile')

local DriftlyAPI = require 'DriftlyAPI'

local exportServiceProvider = {}

exportServiceProvider.supportsVideo = false
exportServiceProvider.canRequestVideoExportDetails = false

function exportServiceProvider.sectionsForBottom(f, propertyTable)
	myLogger:info('sectionsForBottom called')
	local LW = LrView.share 'label_width'

	return {
		{
			title = 'Driftly Professional Delivery',
			f:column {
				bind_to_object = propertyTable,
				spacing = f:control_spacing(),
				fill_horizontal = 1,

				f:static_text {
					title = "Prepare your drone media pack for delivery. Driftly will analyze your files with AI and generate a secure payment link.",
					fill_horizontal = 1,
					font = 'small',
					text_color = LrColor(0.4, 0.4, 0.4),
				},

				f:spacer { height = 5 },

				f:group_box {
					title = "Gallery & Pricing",
					fill_horizontal = 1,
					spacing = f:control_spacing(),

					f:row {
						spacing = f:label_spacing(),
						f:static_text {
							title = 'Pack Name:',
							alignment = 'right',
							width = LW,
						},
						f:edit_field {
							value = LrView.bind 'galleryName',
							fill_horizontal = 1,
							placeholder_string = "e.g. Real Estate Cinematic Pack",
						},
					},

					f:row {
						spacing = f:label_spacing(),
						f:static_text {
							title = 'Price:',
							alignment = 'right',
							width = LW,
						},
						f:edit_field {
							value = LrView.bind 'priceUSD',
							width_in_chars = 10,
						},
						f:popup_menu {
							value = LrView.bind 'currency',
							items = {
								{ title = 'USD', value = 'USD' },
								{ title = 'EUR', value = 'EUR' },
								{ title = 'CAD', value = 'CAD' },
								{ title = 'GBP', value = 'GBP' },
							},
						},
					},
				},

				f:spacer { height = 5 },

				f:row {
					f:static_text {
						title = "ℹ️  The client will need to pay this amount via Square to unlock the high-res download.",
						font = 'small',
						fill_horizontal = 1,
					},
				},
			},
		},
	}
end

function exportServiceProvider.sectionsForPluginManager(f, propertyTable)
  return {
    {
      title = 'Driftly Configuration',
      f:row {
        f:push_button {
          title = 'Driftly Settings...',
          action = function()
            import 'LrTasks'.startAsyncTask(function()
              require 'Settings'.show()
            end)
          end,
        },
      },
    },
  }
end

local function buildMetadata(photo, fallbackFilename)
  local dims = photo:getRawMetadata('dimensions') or { width = 0, height = 0 }
  local width = dims.width or 0
  local height = dims.height or 0

  return {
    filename = fallbackFilename or photo:getFormattedMetadata('fileName') or 'unknown',
    resolution = string.format('%sx%s', width, height),
    date = photo:getFormattedMetadata('dateCreated')
      or photo:getFormattedMetadata('captureTime')
      or '',
  }
end

local function isPhotoFilename(filename)
  local ext = (filename:match('%.([^.]+)$') or ''):lower()
  return ext == 'jpg' or ext == 'jpeg' or ext == 'png' or ext == 'tif' or ext == 'tiff'
end

local function fetchThumbnailB64(photo)
  local jpegData = nil
  local done = false

  photo:requestJpegThumbnail(512, 512, function(data, _reason)
    jpegData = data
    done = true
  end)

  local waited = 0
  while not done and waited < 150 do
    LrTasks.sleep(0.1)
    waited = waited + 1
  end

  if not jpegData then
    return nil, 'Thumbnail request timed out.'
  end

  return LrStringUtils.encodeBase64(jpegData):gsub('[\r\n]', '')
end

local function applyAITags(catalog, photo, tags, description)
  if not photo or not tags or #tags == 0 then
    return
  end

  catalog:withWriteAccessDo('Driftly: Apply Export Tags', function()
    for _, tag in ipairs(tags) do
      local keyword = catalog:createKeyword(tag, {}, false, nil, true)
      photo:addKeyword(keyword)
    end

    if description and description ~= '' then
      photo:setRawMetadata('caption', description)
    end
  end)
end

function exportServiceProvider.exportPresetFields()
  return {
    { key = 'galleryName', default = 'New Drone Pack' },
    { key = 'priceUSD',    default = '29.99' },
    { key = 'currency',    default = 'USD' },
  }
end

function exportServiceProvider.startDialog(propertyTable)
  local prefs = LrPrefs.prefsForPlugin()
  
  -- Pre-calculate price based on selection
  local pricePerPhoto = tonumber(prefs.pricePerPhoto) or 0
  if pricePerPhoto > 0 then
    local catalog = LrApplication.activeCatalog()
    local nPhotos = #catalog:getTargetPhotos()
    propertyTable.priceUSD = string.format("%.2f", nPhotos * pricePerPhoto)
  end

  -- Default values for other fields
  if not propertyTable.galleryName or propertyTable.galleryName == '' then
    propertyTable.galleryName = 'Drone Media Pack'
  end
  if not propertyTable.currency or propertyTable.currency == '' then
    propertyTable.currency = 'USD'
  end
end

function exportServiceProvider.processRenderedPhotos(functionContext, exportContext)
  myLogger:info('processRenderedPhotos started')
  local prefs = LrPrefs.prefsForPlugin()
  local proxyUrl = prefs.proxyUrl
  local appSecret = prefs.appSecret

  if not proxyUrl or proxyUrl == '' or not appSecret or appSecret == '' then
    LrDialogs.message(
      'Configuration Missing',
      'Please configure the Proxy URL and App Secret in Driftly Settings first.',
      'critical'
    )
    return
  end

  local progressScope = exportContext.exportProgress
  if progressScope then
    progressScope:setCaption('Preparing Driftly Delivery...')
  end

  local exportedAssets = {}
  local renditionOptions = {
    stopIfCanceled = true,
  }

  for i, rendition in exportContext:renditions(renditionOptions) do
    local success, path = rendition:waitForRender()
    if success and path then
      local filename = rendition.photo:getFormattedMetadata('fileName')
      table.insert(exportedAssets, {
        filename = filename,
        path = path,
        photo = rendition.photo,
      })
      if progressScope then
        progressScope:setPortionComplete(i, 100) -- Placeholder progress
      end
    end
  end

  if #exportedAssets == 0 then
    return
  end

  if progressScope then
    progressScope:setCaption('Uploading to Driftly Cloud...')
  end

  local rawGalleryName = tostring(exportContext.propertyTable.galleryName or '')
  local galleryName = rawGalleryName:gsub('^%s+', ''):gsub('%s+$', '')
  if galleryName == '' then
    galleryName = 'Drone Media Pack'
  end

  local rawPrice = tostring(exportContext.propertyTable.priceUSD or '')
  local cleanPrice = rawPrice:gsub('[^%d%.]', '')
  local priceUSD = tonumber(cleanPrice)

  if (not priceUSD or priceUSD < 0.01) and #exportedAssets > 0 then
    local fallbackPricePerPhoto = tonumber(prefs.pricePerPhoto) or 0
    if fallbackPricePerPhoto > 0 then
      priceUSD = fallbackPricePerPhoto * #exportedAssets
      myLogger:info(string.format(
        'Falling back to prefs.pricePerPhoto: %.2f x %d = %.2f USD',
        fallbackPricePerPhoto,
        #exportedAssets,
        priceUSD
      ))
    end
  end

  if not priceUSD or priceUSD < 0.01 then
    LrDialogs.message('Invalid Price', 'Price must be at least 0.01.', 'critical')
    return
  end

  local priceInCents = math.floor((priceUSD * 100) + 0.5)
  if priceInCents < 1 then
    LrDialogs.message('Invalid Price', 'priceInCents must be greater than 0.', 'critical')
    return
  end

  local currency = tostring(exportContext.propertyTable.currency or 'USD'):upper()
  if currency:match('^%u%u%u$') == nil then
    LrDialogs.message('Invalid Currency', 'Currency must be a 3-letter code like USD, CAD, or EUR.', 'critical')
    return
  end

  local params = {
    galleryName = galleryName,
    priceInCents = priceInCents,
    currency = currency,
  }

  myLogger:info(string.format(
    'Delivery init payload: galleryName="%s", priceInCents=%d, currency=%s, files=%d',
    params.galleryName,
    params.priceInCents,
    params.currency,
    #exportedAssets
  ))

  local deliveryResult, deliveryErr = DriftlyAPI.createDelivery(
    proxyUrl,
    appSecret,
    params,
    exportedAssets,
    function(portion)
      if progressScope then
        progressScope:setPortionComplete(35 + portion * 45, 100)
      end
    end
  )

  if not deliveryResult or not deliveryResult.paymentUrl then
    myLogger:error('Delivery init/complete failed: ' .. tostring(deliveryErr))
    LrDialogs.message('Upload Failed', deliveryErr or 'Unknown upload error.', 'critical')
    return
  end

  myLogger:info('Square payment link generated: ' .. tostring(deliveryResult.paymentUrl))

  if progressScope then
    progressScope:setCaption('Syncing AI metadata back into Lightroom...')
  end

  local catalog = LrApplication.activeCatalog()
  local syncedCount = 0
  local syncErrors = {}

  for index, asset in ipairs(exportedAssets) do
    if isPhotoFilename(asset.filename or '') then
      local clipId = asset.filename or ('export-' .. tostring(index))
      local metadata = buildMetadata(asset.photo, asset.filename)
      local thumbnailBase64, thumbnailErr = fetchThumbnailB64(asset.photo)
      local tagResult, tagErr

      if thumbnailBase64 then
        tagResult, tagErr = DriftlyAPI.tag(proxyUrl, appSecret, clipId, thumbnailBase64, metadata)
      else
        tagErr = thumbnailErr
      end

      if tagResult and tagResult.tags then
        applyAITags(catalog, asset.photo, tagResult.tags, tagResult.description)
        DriftlyAPI.saveSync(proxyUrl, appSecret, {
          clipId = clipId,
          confidence = tagResult.confidence,
          description = tagResult.description,
          tags = tagResult.tags,
        })
        syncedCount = syncedCount + 1
      else
        table.insert(syncErrors, (asset.filename or 'unknown') .. ': ' .. (tagErr or 'Unknown tagging error'))
      end
    end

    if progressScope then
      progressScope:setPortionComplete(80 + (index / #exportedAssets) * 20, 100)
    end
  end

  local message = 'Payment Link generated:\n' .. deliveryResult.paymentUrl
  if syncedCount > 0 then
    message = message .. string.format('\n\nAI metadata synced for %d photo(s).', syncedCount)
  end
  if #syncErrors > 0 then
    message = message .. '\n\nSome metadata syncs failed:\n- ' .. table.concat(syncErrors, '\n- ')
  end

  if progressScope then
    progressScope:setPortionComplete(100, 100)
  end
  LrDialogs.message('Delivery Created!', message, 'info')
end

return exportServiceProvider
