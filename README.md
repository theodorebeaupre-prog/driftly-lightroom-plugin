# Driftly Lightroom Plugin

A powerful Adobe Lightroom Classic plugin designed to streamline photo analysis and media delivery workflows.

## What is a Lightroom Plugin?

A Lightroom plugin (or "Plug-in") is an external module that extends the functionality of Adobe Lightroom Classic. Built using the Lua scripting language and the Lightroom SDK, plugins allow developers to automate tasks, integrate with external APIs, and add custom export or metadata management tools directly into the Lightroom interface.

## Features

- **Media Analysis**: Automated photo analysis directly within the Lightroom catalog.
- **API Integration**: Seamless handshake with Driftly services.
- **Custom Export**: Specialized export service provider for optimized delivery.
- **Settings Management**: Persistent plugin configurations and dashboard.

## Installation

1. **Download the Plugin**: Clone this repository or download the `.lrdevplugin` folder.
2. **Move to Plugins Folder (Optional)**: Move the `driftly.lrdevplugin` folder to your preferred location (e.g., `~/Documents/Lightroom Plugins`).
3. **Open Lightroom Classic**:
   - Go to `File` > `Plug-in Manager...`
   - Click the **Add** button in the bottom left.
   - Navigate to and select the `driftly.lrdevplugin` folder.
   - Ensure the Status shows "Installed and running".

## How to Use

- **Exporting**: Select photos and choose "Driftly" from the Export dialog.
- **Settings**: Access the Driftly settings via the Plug-in Manager or the custom dashboard menu.

## Development

This plugin is written in Lua. To modify the code:
- Ensure you have a Lua-compatible editor (VS Code with Lua extensions recommended).
- Refer to the [Adobe Lightroom SDK Documentation](https://console.adobe.com/downloads/lr) for API details.

---
Created by [theodorebeaupre-prog](https://github.com/theodorebeaupre-prog)
