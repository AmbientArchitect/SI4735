# V4.1 firmware for the ATS-100 receiver

This branch adapts Ralph Xavier's [V4.1 sketch](../TTGO_T-Display/Si473x_Rotary_Encoder_Interface_V4.1)
(Jan 2022, based on Gert Baak's V3.4 and Ricardo Caratti's PU2CLR SI4735 library) to the Chinese
**ATS-100** kit. The kit is an ESP32-D0WD-V3 with 4 MB flash, an Si4732, a 240×135 ST7789 screen and
one rotary encoder with a push button. Its stock firmware is the V3 sketch from this repository
("SOFTWARE V1 ALPHA - NEW MENU INTERFACE"). V3 and V4.1 use the same pins.

## Changes from upstream V4.1

All changes are in `Si473x_Rotary_Encoder_Interface_V4.1.ino`.

| Change | Where | Why |
| --- | --- | --- |
| `tft.setRotation(3)` instead of `1` | `setup()` | With 1 the screen is upside down on the ATS-100. Stock V3 used `setRotation(-1)`, which is the same as 3. |
| FM stereo blend lowered: RSSI stereo 49→40 dBµV, mono 30→24 dBµV; SNR stereo 27→22 dB, mono 14→10 dB | `useBand()`, FM branch | Gives stereo on weaker stations, with a little more hiss. |
| FM seek settings re-applied: 100 kHz spacing, RSSI 5 dBµV, SNR 3 dB | `useBand()`, FM branch, and `setup()` | `setFM()` power-cycles the chip, which resets seek to 200 kHz spacing and RSSI 20 dBµV. Seek then skipped every station on an odd 100 kHz frequency. |
| New "CB UK" band (band 30): 27.601–27.991 MHz, AM, always a 1 kHz step, starts on channel 19 (27.781). It is listed after CB in the BROAD menu | `band[]`, `bb[]`, `useBand()` | UK 27/81 CB channels sit 1 kHz off the 5 kHz shortwave grid. The Si4732 has no FM on shortwave, so listen in AM and tune 2–3 kHz off the channel (slope detection). The band's manual BFO isn't saved, to keep the saved-settings layout unchanged. |
| FM presets replaced with 10 Oxford/Oxfordshire stations | `preset[]` | The upstream list is the author's local stations in Brazil. |

The presets are for the Oxford (Beckley) transmitter, from Wikipedia's transmitter and UK station lists (Dec 2026):

| No. | Station | MHz |
| --- | --- | --- |
| 0 | BBC Radio 1 | 99.2 |
| 1 | BBC Radio 2 | 89.5 |
| 2 | BBC Radio 3 | 91.7 |
| 3 | BBC Radio 4 | 93.9 |
| 4 | BBC Radio Oxford | 95.2 |
| 5 | Classic FM | 101.3 |
| 6 | Heart | 102.6 |
| 7 | Greatest Hits Radio | 106.8 |
| 8 | Hits Radio Oxfordshire | 107.9 |
| 9 | BBC Radio Berkshire (Henley relay, south Oxfordshire) | 94.6 |

## Building

The build uses `ATS-100\build.ps1` (Windows PowerShell 5.1 or later). It needs `git`, and `esptool` on PATH
(`python -m pip install esptool`).

```powershell
.\ATS-100\build.ps1                 # compile and write ATS-100\ATS100-V4.1-merged.bin
.\ATS-100\build.ps1 -Flash          # compile and flash the radio on COM3
.\ATS-100\build.ps1 -Flash -Port COM5
.\ATS-100\build.ps1 -Setup          # reinstall the toolchain
```

On first use, the script installs the toolchain in `%USERPROFILE%\ats100-build` (about 4 GB). It installs:

- arduino-cli
- ESP32 Arduino core 2.0.17
- PU2CLR SI4735 2.1.8
- TFT_eSPI 2.5.43, switched to `Setup25_TTGO_T_Display.h`
- Battery18650Stats

The build uses board `esp32:esp32:esp32` with the Huge APP partition scheme, 4 MB DIO flash at 80 MHz. This matches the stock firmware's partition table for nvs, otadata and app0, so saved settings stay in the same place.

The output is one image to flash at offset `0x0`:

```powershell
esptool --chip esp32 --port COM3 write-flash 0x0 ATS-100\ATS100-V4.1-merged.bin
```

## Changing the FM presets

Edit `preset[]` near the top of the sketch: one `frequency , "name" ,` line per station. Then rebuild.

- **Frequency:** MHz × 100, so 98.8 MHz is `9880`.
- **Name:** keep it to about 8 characters, or it runs off the screen.
- **Count and order:** any number of entries works. They're numbered from 0 in the order listed.

## Before flashing

Back up the radio's original firmware first. You need it to go back:

```powershell
esptool --chip esp32 --port COM3 read-flash 0 0x400000 original-flash.bin
esptool --chip esp32 --port COM3 write-flash 0x0 original-flash.bin
```

The first command saves the backup; the second restores it. After switching firmware, hold the encoder button while switching the radio on. That clears the settings saved by the old firmware.

As upstream says, there is no guarantee this works on every ATS-100 kit. Use it at your own risk.
