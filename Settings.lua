local LrView           = import 'LrView'
local LrDialogs        = import 'LrDialogs'
local LrPrefs          = import 'LrPrefs'
local LrBinding        = import 'LrBinding'
local LrFunctionContext = import 'LrFunctionContext'
local LrTasks          = import 'LrTasks'
local LrHttp           = import 'LrHttp'

local Settings = {}

function Settings.show()
  LrFunctionContext.callWithContext('DriftlySettings', function(context)
    local prefs = LrPrefs.prefsForPlugin()
    local f     = LrView.osFactory()
    local props = LrBinding.makePropertyTable(context)

    props.proxyUrl  = prefs.proxyUrl  or 'https://driftly-proxy.workers.dev'
    props.appSecret = prefs.appSecret or ''
    props.pricePerPhoto = prefs.pricePerPhoto or '1.00'
    props.status    = ''
    props.statusOk  = false

    local LW = LrView.share 'label_width'

    local contents = f:column {
      bind_to_object = props,
      spacing        = f:control_spacing(),
      fill_horizontal = 1,

      f:static_text {
        title           = 'Configure the Driftly proxy connection.',
        fill_horizontal = 1,
      },
      f:separator { fill_horizontal = 1 },

      f:row {
        spacing = f:label_spacing(),
        f:static_text { title = 'Proxy URL', width = LW, alignment = 'right' },
        f:edit_field {
          value           = LrView.bind 'proxyUrl',
          fill_horizontal = 1,
          width_in_chars  = 44,
          placeholder_string = 'https://driftly-proxy.workers.dev',
        },
      },

      f:row {
        spacing = f:label_spacing(),
        f:static_text { title = 'App Secret', width = LW, alignment = 'right' },
        f:edit_field {
          value           = LrView.bind 'appSecret',
          fill_horizontal = 1,
          width_in_chars  = 44,
          placeholder_string = 'your DRIFTLY_APP_SECRET value',
        },
      },

      f:separator { fill_horizontal = 1 },

      f:row {
        spacing = f:label_spacing(),
        f:static_text { title = 'Price per Photo', width = LW, alignment = 'right' },
        f:edit_field {
          value           = LrView.bind 'pricePerPhoto',
          width_in_chars  = 10,
        },
        f:static_text { title = '(Used for auto-pricing in exports)', font = 'small' },
      },

      f:row {
        f:spacer { fill_horizontal = 1 },
        f:push_button {
          title  = 'Test Connection',
          action = function()
            local url = props.proxyUrl
            if not url or url == '' then
              props.status  = 'Enter a proxy URL first.'
              props.statusOk = false
              return
            end
            props.status   = 'Connecting\226\128\166'
            props.statusOk = false
            LrTasks.startAsyncTask(function()
              local response = LrHttp.get(
                url .. '/',
                { { field = 'Accept', value = 'application/json' } }
              )
              if response and response:find('"ok"') then
                props.status   = '\226\156\147 Connected'
                props.statusOk = true
              else
                props.status   = '\226\157\140 Could not reach proxy \226\128\148 check the URL.'
                props.statusOk = false
              end
            end)
          end,
        },
      },

      f:static_text {
        title           = LrView.bind 'status',
        fill_horizontal = 1,
        height_in_lines = 1,
      },
    }

    local result = LrDialogs.presentModalDialog {
      title       = 'Driftly Settings',
      contents    = contents,
      actionVerb  = 'Save',
      cancelVerb  = 'Cancel',
      resizable   = false,
    }

    if result == 'ok' then
      prefs.proxyUrl  = props.proxyUrl
      prefs.appSecret = props.appSecret
      prefs.pricePerPhoto = props.pricePerPhoto
    end
  end)
end

return Settings
