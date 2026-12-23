# Plustek OpticBook 3600 on Ubuntu

The installation script builds a patched version of SANE's `genesys` driver. Tested with a single scanner running Ubuntu 26.04. Use at your own risk.
Please note that the scanner needs some time to warm up its lamp before scanning. If scanning does not start immediately, please wait while the lamp warms up. Scanning will begin automatically once it is ready.

## Installation

Connect and switch on the scanner, make sure you have an internet connection, and run the following command in the directory containing the script:

```bash
sudo bash install-plustek.sh
```

Then restart your computer.

## Graphical applications

The script installs both applications below. **Skanpage is recommended.**

### Skanpage (recommended)

```bash
sudo apt install skanpage
```

Install it with `apt` as above. Snap and Flatpak versions run isolated and may not use the patched driver. If you have one of those, remove it first:

```bash
sudo snap remove skanpage
flatpak uninstall org.kde.skanpage
```

**Scanning several pages with a pause:** in the scan options, enable **Batch mode with time delay** and set **Batch mode time delay** (for example 1 second, or 5–8 seconds to have time to turn a page). Start the scan, and cancel when you are done. Cancelling during the countdown may duplicate the last page in some Skanpage versions; if so, delete it before saving.

### XSane (alternative)

```bash
sudo apt install xsane
```

## Resolutions

75, 100, 150, 200, 300 and 600 DPI work with the driver, in Skanpage and XSane too.

400 and 1200 DPI produced overlapping images and have been removed from the driver. `scanpage` still accepts them: it scans at 600 DPI and resizes the image, so 1200 DPI adds no detail. Brightness may differ between resolutions.

The Swedish words `farg`, `gra`, `svartvit`, `vanster`, `mitten`, `hoger` and the commands `skanna` and `skannabok` also work.

## Scanning a page

```
scanpage [mode] [dpi] [filename] [size] [position]
```

| Parameter | Options | Default if omitted |
|---|---|---|
| mode | `color`, `gray`, `bw` (black and white) | `color` |
| dpi | `75`, `100`, `150`, `200`, `300`, `400`, `600`, `1200` | `300` |
| filename | Must end in `.png`, `.jpg`, `.tif` or `.pdf` | Date and time, `.png` |
| size | `a4`, `a5`, `a6` or `WIDTHxHEIGHT` in mm | Entire glass |
| position | `left`, `center`, `right` or `X,Y` in mm | Far left |

The order is fixed. To specify a later parameter, all preceding parameters must also be included.

```bash
scanpage                                        # color, 300 dpi, entire glass
scanpage gray 600 letter.pdf                       # grayscale to PDF
scanpage bw 300 receipt.png a6             # small paper
scanpage color 300 image.jpg a5 right             # A5 on the right
scanpage color 300 detail.png 100x150 20,30     # 20 mm in, 30 mm down
```

The file is saved in the current working directory.

**Left and right** refer to the left and right edges of the image. Perform a test scan using `left` to see which side of the glass that is. When scanning the entire glass, the position does not matter. `a4` is 210 mm wide and can only be moved a few millimetres.

## Scanning a book

```
scanbook [dpi] [pause in seconds] [size] [position]
```

```bash
scanbook                             # 300 dpi, 5-second pause
scanbook 300 8                       # 8 seconds to turn the page
scanbook 300 5 170x240               # smaller area scans faster
scanbook 300 5 170x240 left
```

1. Place the first page on the glass and start the command.
2. When **Turn the page** appears, turn the page. The next scan starts when the pause has elapsed.
3. **Finish:** type `q` and press Enter during the pause (this also works while a page is being scanned). The pages are then combined into `book.pdf`.

Everything is saved in a new folder in your home directory, named `book-date-time`, containing `page_001.jpg`, `page_002.jpg`, and so on, together with `book.pdf`. The book is scanned in color, one glass area at a time. A two-page spread is not automatically split.

Avoid using `Ctrl+C`: no PDF will be created, and an interrupted scan may require restarting the scanner. If this happens, you can create the PDF manually in the book folder:

```bash
img2pdf page_*.jpg -o book.pdf
```

If the pages are sideways, rotate them and recreate the PDF (`-90` rotates in the opposite direction):

```bash
mogrify -rotate 90 page_*.jpg && img2pdf page_*.jpg -o book.pdf
```

## SANE

SANE is the underlying system. `scanpage`, `scanbook`, Skanpage, XSane and Document Scanner all use the same driver. Run only one of them at a time.

- Preview scans may require a new calibration. If calibration fails, scan directly without using the preview.
- If an application stops responding during calibration, choose "Wait".
- `scanpage` keeps the calibration indefinitely. If your application has an "Expiration time" setting, set it to `-1`.

## Calibration and troubleshooting

```bash
scanpage calibrate
```

This moves the saved calibration file aside so that the next scan performs a new calibration. Only do this if image quality has deteriorated, as a new calibration may fail.

If you get "Document feeder jammed" (the scanner has read black), switch off the scanner, disconnect the power and USB cables, wait two minutes, and try again.

To restore the previous calibration:

```bash
mv ~/.sane/plustek-opticbook-3600.cal.bak ~/.sane/plustek-opticbook-3600.cal
```

To display all settings supported by the driver: `scanimage -A`. If the motor knocks or squeaks, disconnect the power immediately.

## Uninstallation

```bash
sudo bash install-plustek.sh --uninstall
```

<span style="color:red">⚠️ Use at your own risk.</span>
