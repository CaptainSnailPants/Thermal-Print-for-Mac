<img src="Icon/icon_1024.png" alt="Thermal Print icon" width="128">

# Thermal Print for Mac

Thermal Print is a Mac app for the small Bluetooth thermal printers sold as "mini printers" or "cat printers". You lay out text and photos on a strip of paper, see the exact dots the printer will produce, and print over Bluetooth. You don't need a phone.

![Thermal Print with a text and photo strip](docs/screenshot.png)

## What it does

You can put several text and photo items on one strip. Drag them to move them, or nudge them with the arrow keys, and drag the handles to resize. Text is edited directly on the paper, with 12 fonts, sizes from 10 to 150 px, bold, italic, underline, alignment and line spacing. Text always prints sharp.

Photos can be inserted or dropped onto the paper, and you can adjust brightness and contrast. They are converted to black and white with Jarvis-Judice-Ninke dithering by default. You can switch to Floyd–Steinberg or Atkinson in Settings (⌘,).

The preview is the print: the app shows the same 1-bit image it sends to the printer, so what you see on screen is what comes out. The paper grows with the content, and the bottom bar shows the strip length in millimetres.

Before printing you pick a quality preset (Fast, Normal or Best) or set the darkness yourself from 1 to 10. While a strip prints, a progress bar and a Stop button replace the Print button.

Everything on the paper can be undone. The common actions have menu shortcuts: ⌘T new text, ⌘O insert photo, ⌘D duplicate, ⌘P print and ⌘. stop.

## Printers

Thermal Print has been tested on an X6h printer with 57 mm paper and 384 dots per line.

It also lists other printers from the same family: printers that advertise the Bluetooth service `AF30` or `AE30`, and printers whose names start with X5 to X8, GB0, GT0, MX0, MX1 or YT0. These are untested. Models with a different paper width will print incorrectly, and the GB03 (compressed data) and MXW01 (different protocol) are not supported.

If you try it with another printer, please open an issue with the model name and whether it worked.

## Install

You need macOS 14 Sonoma or later on an Apple silicon or Intel Mac.

1. Download `ThermalPrint.zip` from the latest [release](../../releases/latest).
2. Unzip it and move Thermal Print to your Applications folder.
3. Open Thermal Print. macOS will say it can't check the app for malicious software, because the app is not notarized by Apple. Go to System Settings > Privacy & Security, scroll down to Security and click Open Anyway. You only have to do this once.
4. Turn on the printer and click the search button. macOS asks for Bluetooth access the first time.

## Build from source

You don't need Xcode, only the Command Line Tools (`xcode-select --install`).

```sh
./build.sh          # builds Thermal Print.app for Apple silicon
./build.sh test     # runs the self-tests
./build.sh release  # builds for Apple silicon and Intel and creates ThermalPrint.zip
```

The app icon is drawn in code. Run `Icon/build_icon.sh` after changing `Icon/main.swift` to regenerate `Icon/AppIcon.icns`.

The comments in the source code are in Danish.

## How the printing works

The printers use a simple packet format, `51 78 CMD 00 LEN 00 DATA CRC8 FF`, written to the Bluetooth characteristic `AE01`. Each line is 48 bytes (384 dots, least significant bit first, 1 means black). The printer asks the app to pause and resume through notifications on `AE02` when its buffer fills up. The protocol was worked out by the [Cat-Printer](https://github.com/NaitLee/Cat-Printer) project, among others.

## License

MIT. See [LICENSE](LICENSE).

Thermal Print is not affiliated with any printer manufacturer.
