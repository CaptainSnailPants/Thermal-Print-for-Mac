<img src="Icon/icon_1024.png" alt="Thermal Print icon" width="128">

# Thermal Print for Mac

A Mac app for printing text and photos on small Bluetooth thermal printers, the kind sold as "mini printers" or "cat printers".

<img src="docs/printer.jpg" alt="A white mini thermal printer" width="420">

I have one of these printers, but it only came with a phone app. I wanted to lay out notes, labels and photos on my computer and print them from there, so I built this.

![Thermal Print](docs/screenshot.png)

## Requirements

- macOS 14 Sonoma or later, on a Mac with Apple silicon
- Bluetooth
- A cat printer with 57 mm paper (384 dots per line). Tested on the X6h. Other models in the same family (GB0x, GT0x, MX0x, YT0x and similar) should work but are untested.

## Install

1. Download `ThermalPrint.zip` from [Releases](../../releases/latest), unzip it and move Thermal Print to Applications.
2. Open it. macOS blocks the app the first time because it isn't notarized. Go to System Settings > Privacy & Security and click Open Anyway.
3. Turn on the printer and allow Bluetooth when asked.

MIT license.
