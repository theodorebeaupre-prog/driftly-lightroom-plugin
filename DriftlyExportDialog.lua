local LrView = import 'LrView'
local LrColor = import 'LrColor'

local DriftlyExportDialog = {}

function DriftlyExportDialog.sectionsForBottom(f, propertyTable)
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
							validate = function(view, value)
								local num = tonumber(value)
								if num and num >= 0 then
									return true, value
								end
								return false, value, "Please enter a valid price."
							end,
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

return DriftlyExportDialog
