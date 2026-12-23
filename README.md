# Plustek OpticBook 3600 on Ubuntu

The installation script builds a patched version of SANE's `genesys` driver. Tested with a single scanner running Ubuntu 26.04. Use at your own risk.

## Installation

Connect and switch on the scanner, make sure you have an internet connection, and run the following command in the directory containing the script:

## All resolution bellow was tested and working

* 75 DPI
* 150 DPI
* 300 DPI
* 600 DPI
* 1200 DPI

All works with xSane.

```bash
sudo bash installera-plustek.sh
```

Then restart your computer.

## Scanning a page

```
skanna [mode] [dpi] [filename] [size] [position]
```

| Parameter | Options | Default if omitted |
|---|---|---|
| mode | `farg` (color), `gra` (greyscale), `svartvit` (binarized) | `farg` |
| dpi | `75`, `100`, `150`, `200`, `300`, `600`, `1200` | `300` |
| filename | Must end in `.png`, `.jpg`, `.tif` or `.pdf` | Date and time, `.png` |
| size | `a4`, `a5`, `a6` or `WIDTHxHEIGHT` in mm | Entire glass |
| position | `vanster`, `mitten`, `hoger` or `X,Y` in mm | Far left |

The order is fixed. To specify a later parameter, all preceding parameters must also be included.

```bash
skanna                                        # color, 300 dpi, entire glass
skanna gra 600 brev.pdf                       # grayscale to PDF
skanna svartvit 300 kvitto.png a6             # small paper
skanna farg 300 bild.jpg a5 hoger             # A5 on the right
skanna farg 300 utsnitt.png 100x150 20,30     # 20 mm in, 30 mm down
```

The file is saved in the current working directory.

**Left and right** refer to the left and right edges of the image. Which side of the glass this corresponds to depends on how you are standing in front of the scanner. Perform a test scan using `vanster` to see which area is captured. When scanning the entire glass, the position does not matter. `a4` is 210 mm wide and can only be moved a few millimetres.

## Scanning a book

```
skannabok [dpi] [pause in seconds] [size] [position]
```

```bash
skannabok                             # 300 dpi, 5-second pause
skannabok 300 8                       # 8 seconds to turn the page
skannabok 300 5 170x240               # smaller area scans faster
skannabok 300 5 170x240 vanster
```

1. Place the first page on the glass and start the command.
2. When **Turn page** appears, turn the page. The next scan starts when the pause has elapsed.
3. **Finish:** type `q` and press Enter during the pause (this also works while a page is being scanned). The pages will then be combined into `bok.pdf`.

Everything is saved in a new folder in your home directory, named `bok-date-time`, containing `sida_001.jpg`, `sida_002.jpg`, and so on, together with `bok.pdf`. The book is scanned in color, one glass area at a time. A full two-page spread is not automatically split.

Avoid using `Ctrl+C`: no PDF will be created, and an interrupted scan may require restarting the scanner. If this happens, you can create the PDF manually in the book folder:

```bash
img2pdf sida_*.jpg -o bok.pdf
```

If the pages are sideways, rotate them and recreate the PDF (`-90` rotates in the opposite direction):

```bash
mogrify -rotate 90 sida_*.jpg && img2pdf sida_*.jpg -o bok.pdf
```

## XSane and Document Scanner

SANE is the underlying system. `skanna`, `skannabok`, XSane and Document Scanner all use the same driver.

- Select the mode, resolution and scan area in the application's own settings.
- Preview scans may require a new calibration. If calibration fails, scan directly without using the preview function.
- If XSane displays "Is Not Responding" during calibration, select "Wait".
- `skanna` retains the calibration indefinitely. If your application has an "Expiration time" setting, set it to `-1`.

## Calibration and troubleshooting

```bash
skanna kalibrera
```

This moves the saved calibration file aside so that the next scan performs a new calibration. Only do this if image quality has deteriorated, as a new calibration may fail.

If you encounter "Document feeder jammed" (the scanner has read black), switch off the scanner, disconnect the power and USB cables, wait two minutes, and try again.

To restore the previous calibration:

```bash
mv ~/.sane/plustek-opticbook-3600.cal.bak ~/.sane/plustek-opticbook-3600.cal
```

To display all settings supported by the driver: `scanimage -A`.

If the motor knocks or squeaks, disconnect the power immediately.

## Uninstallation

```bash
sudo bash installera-plustek.sh --avinstallera
```
