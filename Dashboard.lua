local LrView = import 'LrView'
local LrDialogs = import 'LrDialogs'
local LrHttp = import 'LrHttp'
local LrTasks = import 'LrTasks'
local LrPrefs = import 'LrPrefs'
local LrShell = import 'LrShell'
local LrFunctionContext = import 'LrFunctionContext'
local LrBinding = import 'LrBinding'

local Dashboard = {}

function Dashboard.show()
    LrFunctionContext.callWithContext('DriftlyDashboard', function(context)
        local f = LrView.osFactory()
        local props = LrBinding.makePropertyTable(context)
        local prefs = LrPrefs.prefsForPlugin()

        props.cloudStatus = "Checking..."
        props.macStatus = "Checking..."
        props.cloudColor = import 'LrColor'(0.5, 0.5, 0.5)
        props.macColor = import 'LrColor'(0.5, 0.5, 0.5)

        -- Background check
        LrTasks.startAsyncTask(function()
            -- Check Cloud Proxy
            local cloudUrl = prefs.proxyUrl or ""
            if cloudUrl ~= "" then
                local res = LrHttp.get(cloudUrl .. "/")
                if res and res:find('"ok"') then
                    props.cloudStatus = "Online ✅"
                    props.cloudColor = import 'LrColor'(0, 0.8, 0)
                else
                    props.cloudStatus = "Offline ❌"
                    props.cloudColor = import 'LrColor'(1, 0, 0)
                end
            else
                props.cloudStatus = "Not Configured"
            end

            -- Check Mac Pro (Tailscale)
            -- Note: We check if the home server is reachable
            -- In a real scenario, we might need a specific health endpoint
        end)

        local contents = f:column {
            bind_to_object = props,
            spacing = f:control_spacing(),
            fill_horizontal = 1,

            f:row {
                f:static_text {
                    title = "DRIFTLY DASHBOARD",
                    font = "<system/bold>",
                    size = "large",
                },
                f:spacer { fill_horizontal = 1 },
                f:static_text {
                    title = "v1.2.0",
                    font = "<system/small>",
                },
            },

            f:separator { fill_horizontal = 1 },

            f:group_box {
                title = "System Status",
                fill_horizontal = 1,
                f:column {
                    spacing = f:label_spacing(),
                    f:row {
                        f:static_text { title = "Cloud Proxy:", width = 100, alignment = "right" },
                        f:static_text { 
                            title = LrView.bind 'cloudStatus',
                            text_color = LrView.bind 'cloudColor',
                            font = "<system/bold>",
                        },
                    },
                    -- Add more status lines if needed
                }
            },

            f:spacer { height = 10 },

            f:group_box {
                title = "Quick Actions",
                fill_horizontal = 1,
                f:row {
                    f:push_button {
                        title = "🔍 Analyze Selected Photos",
                        fill_horizontal = 1,
                        action = function()
                            LrTasks.startAsyncTask(function()
                                require 'AnalyzePhotos'
                            end)
                        end,
                    },
                    f:push_button {
                        title = "⚙️ Settings",
                        fill_horizontal = 1,
                        action = function()
                            require 'Settings'.show()
                        end,
                    },
                },
                f:row {
                    f:push_button {
                        title = "📂 Open Local Storage",
                        fill_horizontal = 1,
                        action = function()
                            LrShell.revealInFinder(import 'LrPathUtils'.getStandardFilePath('home') .. "/DriftlyDeliveries")
                        end,
                    },
                    f:push_button {
                        title = "🌐 View Cloud Dashboard",
                        fill_horizontal = 1,
                        action = function()
                            LrHttp.openUrlInBrowser(prefs.proxyUrl or "https://driftly.app")
                        end,
                    },
                }
            },

            f:spacer { height = 10 },
            
            f:static_text {
                title = "Tip: Use the Export menu to send full media packs to clients.",
                font = "small",
                fill_horizontal = 1,
            }
        }

        LrDialogs.presentModalDialog {
            title = "Driftly Hub",
            contents = contents,
            actionVerb = "Done",
            cancelVerb = "<exclude>",
        }
    end)
end

Dashboard.show()

return Dashboard
