local menuItem = { title = "Markierte Fotos exportieren", file = "ExportMarked.lua" }

return {
  LrSdkVersion = 13.0,
  LrSdkMinimumVersion = 8.0,
  LrToolkitIdentifier = "at.lrexport.sichern",
  LrPluginName = "Bearbeitete Fotos sichern",
  LrPluginInfoUrl = "https://github.com/roviga/lr-export",
  LrPluginInfoProvider = "PluginInfo.lua",
  LrLibraryMenuItems = { menuItem },
  LrExportMenuItems = { menuItem },
  LrExportServiceProvider = { title = "Bearbeitete Fotos sichern", file = "ExportProvider.lua" },
  VERSION = { major = 1, minor = 0, revision = 0 },
}
