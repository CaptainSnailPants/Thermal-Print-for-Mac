<img src="Icon/icon_1024.png" alt="Thermal Print icon" width="128">

# Thermal Print for Mac

A Mac app for printing text and photos on small Bluetooth thermal printers, the kind sold on AliExpress, Temu and Amazon as "mini printers", "cat printers" or "pocket printers".

<img src="docs/printer.jpg" alt="A white mini thermal printer with a strip printed by Thermal Print" width="420">

I bought this printer on AliExpress several years ago. It only works with a phone app, and I couldn't find any software for the Mac that worked with it. I wanted to lay out notes, labels and photos on my computer and print them from there, so I built this.

![Thermal Print](docs/screenshot.png)

## What it does

- Put text and photos on a paper strip, move and resize them, and print.
- The preview shows the exact dots the printer will produce.
- Photos are dithered with Jarvis-Judice-Ninke by default. Floyd-Steinberg and Atkinson are in Settings.
- Fast, Normal and Best quality, plus a darkness slider.
- Talks to the printer directly over Bluetooth LE. You don't need a phone, an account or an internet connection.

## Supported printers

Tested on the X6h. The app also finds printers from the same family, which share one Bluetooth protocol: GB01, GB02, GB03, GT01, MX05, MX06, MX08, MX10, YT01, X5, X7, X8 and others that advertise the AE30 or AF30 service. They should work but are untested. The MXW01 uses a different protocol and isn't supported.

If your printer takes 57 mm paper and works with phone apps like iPrint, Fun Print or Tiny Print, it's probably one of these.

## Requirements

- macOS 14 Sonoma or later, on a Mac with Apple silicon
- Bluetooth
- A cat printer with 57 mm paper (384 dots per line)

## Install

1. Download `ThermalPrint.zip` from [Releases](../../releases/latest), unzip it and move Thermal Print to Applications.
2. Open it. macOS blocks the app the first time because it isn't notarized. Go to System Settings > Privacy & Security and click Open Anyway.
3. Turn on the printer and allow Bluetooth when asked.

## Build from source

You only need the Xcode Command Line Tools (`xcode-select --install`).

```
./build.sh          # builds Thermal Print.app
./build.sh test     # runs the tests
./build.sh release  # builds ThermalPrint.zip
```

MIT license.
