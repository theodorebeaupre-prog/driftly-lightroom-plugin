return {
	LrSdkVersion = 15.0,
	LrSdkMinimumVersion = 15.0,

	LrToolkitIdentifier = 'com.driftly.lightroom',
	LrPluginName = 'Driftly Delivery',
	LrPluginInfoUrl = 'https://driftly.app',

	LrExportServiceProvider = {
		title = 'Driftly Delivery',
		file = 'DriftlyExportServiceProvider.lua',
	},

	LrLibraryMenuItems = {
		{
			title = 'Driftly Dashboard',
			file = 'Dashboard.lua',
		},
		{
			title = 'Driftly Settings...',
			file = 'ShowSettings.lua',
		},
		{
			title = 'Analyze with Driftly',
			file = 'AnalyzePhotos.lua',
		},
	},

	LrContextMenuItems = {
		{
			title = 'Analyze with Driftly',
			file = 'AnalyzePhotos.lua',
		},
	},

	LrMetadataTagSets = {
		{
			title = 'Driftly AI Results',
			file = 'MetadataTagSet.lua',
		},
	},

	VERSION = { major = 1, minor = 2, revision = 0, build = 1 },
}
