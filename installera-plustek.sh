#!/usr/bin/env bash
# Plustek OpticBook 3600 (USB 07b3:0900) på Ubuntu, via SANE:s genesys-drivrutin.
# Skriptet hämtar Ubuntus källkod för sane-backends, rättar den och bygger drivrutinen.
# Provad på en enda skanner (Ubuntu 26.04). Används på egen risk: dra ur strömmen om
# motorn slår i. Misslyckas kalibreringen ("Document feeder jammed"): stäng av, dra ur
# ström och USB, vänta och försök igen.
#
#   sudo bash installera-plustek.sh                  installera
#   sudo bash installera-plustek.sh --avinstallera   återställ Ubuntus original
set -euo pipefail

say() { printf '\n\033[1;32m==> %s\033[0m\n' "$*"; }
die() { printf '\n\033[1;31mFEL: %s\033[0m\n' "$*" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || die "Kör med: sudo bash $0"
export DEBIAN_FRONTEND=noninteractive
UDEV=/etc/udev/rules.d/61-plustek-3600.rules
SRCLIST=/etc/apt/sources.list.d/zz-plustek-src.sources

genesys_lib() {
    local ma; ma=$(gcc -print-multiarch 2>/dev/null || echo x86_64-linux-gnu)
    readlink -f "/usr/lib/$ma/sane/libsane-genesys.so.1"
}

if [ "${1:-}" = "--avinstallera" ]; then
    LIB=$(genesys_lib)
    if [ -f "$LIB.distrib" ]; then
        rm -f "$LIB"
        dpkg-divert --local --rename --remove "$LIB"
    fi
    rm -f "$UDEV" /usr/local/bin/skanna /usr/local/bin/skannabok
    say "Återställt."
    exit 0
fi

. /etc/os-release
CODENAME=${UBUNTU_CODENAME:-${VERSION_CODENAME:-}}
[ -n "$CODENAME" ] || die "Kan inte avgöra Ubuntu-versionen."

say "Installerar program"
apt-get update
apt-get install -y sane-utils simple-scan xsane imagemagick img2pdf usbutils \
    dpkg-dev build-essential python3
apt-get install -y libsane1 || apt-get install -y libsane

lsusb -d 07b3:0900 >/dev/null || die "Hittar ingen skanner med ID 07b3:0900. Anslut och slå på den, kör sedan igen."

PKG=libsane1
dpkg-query -W "$PKG" >/dev/null 2>&1 || PKG=libsane
VER=$(dpkg-query -W -f='${source:Version}\n' "$PKG" | head -n1)
say "Bygger rättad genesys-drivrutin från sane-backends $VER"

WORK=$(mktemp -d /var/tmp/plustek.XXXXXX)
chmod 755 "$WORK"
ADDED_SRC=0
cleanup() {
    rm -rf "$WORK"
    if [ "$ADDED_SRC" -eq 1 ]; then rm -f "$SRCLIST"; apt-get update -qq || true; fi
}
trap cleanup EXIT

if ! apt-get source --print-uris "sane-backends=$VER" >/dev/null 2>&1; then
    cat > "$SRCLIST" <<EOF
Types: deb-src
URIs: http://archive.ubuntu.com/ubuntu
Suites: $CODENAME $CODENAME-updates $CODENAME-security
Components: main universe
Signed-By: /usr/share/keyrings/ubuntu-archive-keyring.gpg
EOF
    ADDED_SRC=1
    apt-get update
fi

apt-get build-dep -y "sane-backends=$VER"
cd "$WORK"
apt-get source "sane-backends=$VER"
cd "$(find "$WORK" -maxdepth 1 -type d -name 'sane-backends-*' | head -n1)"

# Rättar felet som ger "stack smashing detected / Aborted" på OpticBook 3600:
# mörkvärdena summeras med pixelindex (i) i stället för färgkanal (j).
USER_HOME=$(getent passwd "${SUDO_USER:-root}" | cut -d: -f6)
export DUMP="$USER_HOME/Downloads/plustek-sensor.txt"
[ -d "$USER_HOME/Downloads" ] || export DUMP="$USER_HOME/plustek-sensor.txt"
python3 - <<'PY'
import pathlib, re, sys
fixed = already = False
for p in pathlib.Path("backend/genesys").glob("*.cpp"):
    s = p.read_text(errors="surrogateescape")
    start = s.find("compute_shifted_coefficients")
    if start < 0:
        continue
    new, n = re.subn(r"\bdk_tmp\s*\[\s*i\s*\](\s*\+=)", r"dk_tmp[j]\1", s)
    if n:
        p.write_text(new, errors="surrogateescape")
        print(f"Rättade {n} rad(er) i {p}")
        fixed = True
    elif re.search(r"\bdk_tmp\s*\[\s*j\s*\]\s*\+=", s):
        already = True
if not (fixed or already):
    sys.exit("Koden ser annorlunda ut än väntat; inget har installerats.")
if already and not fixed:
    print("Felet är redan rättat i den här versionen.")

# Rättar "invalid line count": modellen ger 0 kalibreringsrader på OpticBook 3600.
# Kräv minst 24 rader (ungefär 1 mm vid 600 dpi).
p = pathlib.Path("backend/genesys/gl841.cpp")
s = p.read_text(errors="surrogateescape")
m = re.search(r"void\s+CommandSetGl841::init_regs_for_shading\s*\(", s)
if not m:
    sys.exit("Hittar inte init_regs_for_shading; inget har installerats.")
i = s.index("{", m.end())
depth, j = 0, i
while j < len(s):
    depth += {"{": 1, "}": -1}.get(s[j], 0)
    if depth == 0:
        break
    j += 1
body = s[i:j+1]
new, n = re.subn(r"(session\.params\.lines\s*=\s*)([^;]+);", r"\1((\2) < 24u ? 24u : (\2));", body)
if n != 1:
    print(body)
    sys.exit("Koden ser annorlunda ut; klistra in texten ovan i chatten. Inget har installerats.")
p.write_text(s[:i] + new + s[j+1:], errors="surrogateescape")
print("Rättade antalet kalibreringsrader i", p)

# Sparar skannerns tabellvärden för felsökning.
import os
dump = ""
for name in ("tables_sensor.cpp", "tables_model.cpp"):
    t = pathlib.Path("backend/genesys", name)
    if t.exists():
        src = t.read_text(errors="surrogateescape")
        k = src.find("PLUSTEK_OPTICPRO_3600")
        if k >= 0:
            dump += f"===== {name}\n" + src[max(0, k - 500):k + 6000] + "\n"
pathlib.Path(os.environ["DUMP"]).write_text(dump, errors="surrogateescape")

def patch(path, pattern, repl, what):
    p = pathlib.Path(path)
    s = p.read_text(errors="surrogateescape")
    new, n = re.subn(pattern, repl, s)
    if n != 1:
        sys.exit(f"Kunde inte rätta {what}; inget har installerats.")
    p.write_text(new, errors="surrogateescape")
    print("Rättade", what)

# Skannern skalar inte ned raderna (t.ex. 300 dpi), så halvorna hamnar på varannan rad.
patch("backend/genesys/gl841.cpp",
      r"reg->set16\(REG_DPISET,\s*sensor\.register_dpiset\);",
      """unsigned dpiset = sensor.register_dpiset;
    if (dev->model->sensor_id == SensorId::CCD_PLUSTEK_OPTICPRO_3600 &&
        session.output_resolution <= 600)
    {
        dpiset = session.output_resolution;
    }
    reg->set16(REG_DPISET, dpiset);""",
      "radbredden")

# Lampan måste hinna bli ljus innan kalibreringen läser.
patch("backend/genesys/gl841.cpp",
      r"dev->interface->write_registers\(local_reg\);(\s*dev->advance_head_pos_by_session)",
      r"""if (dev->model->sensor_id == SensorId::CCD_PLUSTEK_OPTICPRO_3600 &&
        has_flag(dev->session.params.flags, ScanFlag::DISABLE_SHADING) &&
        (reg->get8(0x03) & REG_0x03_LAMPPWR))
    {
        dev->interface->write_register(0x03, reg->get8(0x03));
        dev->interface->sleep_ms(10000);
    }

    dev->interface->write_registers(local_reg);\1""",
      "lampans uppvärmning")

# Efter ett avbrutet försök läser skannern svart: återställ chippet vid varje start.
patch("backend/genesys/gl841.cpp",
      r"if \(cold\) \{(\s*dev->interface->write_register\(0x0e, 0x01\);)",
      r"if (cold || dev->model->sensor_id == SensorId::CCD_PLUSTEK_OPTICPRO_3600) {\1",
      "återställning vid start")
PY

autoreconf -fi
MA=$(dpkg-architecture -qDEB_HOST_MULTIARCH)
./configure --prefix=/usr --sysconfdir=/etc --localstatedir=/var \
    --libdir="/usr/lib/$MA" BACKENDS=genesys
make -j"$(nproc)"

NEW=$(find backend/.libs -maxdepth 1 -type f -name 'libsane-genesys.so.1*' | head -n1)
[ -n "$NEW" ] || die "Bygget gav ingen drivrutin."

say "Installerar drivrutinen (originalet sparas som .distrib)"
LIB=$(genesys_lib)
[ -n "$LIB" ] || die "Hittar inte Ubuntus genesys-drivrutin."
dpkg-divert --local --rename --divert "$LIB.distrib" --add "$LIB"
install -m 644 "$NEW" "$LIB"

say "Behörigheter"
cat > "$UDEV" <<'EOF'
ACTION!="remove", SUBSYSTEM=="usb", ATTR{idVendor}=="07b3", ATTR{idProduct}=="0900", GROUP="scanner", MODE="0664", TAG+="uaccess", ENV{libsane_matched}="yes"
EOF
getent group scanner >/dev/null || groupadd --system scanner
[ -n "${SUDO_USER:-}" ] && usermod -aG scanner "$SUDO_USER"
udevadm control --reload-rules
udevadm trigger --subsystem-match=usb

grep -qx 'genesys' /etc/sane.d/dll.conf || echo genesys >> /etc/sane.d/dll.conf

say "Skapar kommandot 'skanna'"
cat > /usr/local/bin/skanna <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
usage() {
    echo "Användning: skanna [farg|gra|svartvit] [75|100|150|200|300|600|1200] [fil.png|.jpg|.tif|.pdf] [a4|a5|a6|BREDDxHÖJD i mm] [vanster|mitten|hoger|X,Y i mm]"
    echo "            skanna kalibrera   (glömmer sparad kalibrering)"
    exit 1
}
if [ "${1:-}" = "kalibrera" ]; then
    for f in "$HOME"/.sane/*3600*.cal; do
        [ -f "$f" ] && mv "$f" "$f.bak"
    done
    echo "Kalibreringen undanlagd (.cal.bak). Nästa skanning kalibrerar om."
    exit 0
fi
MODE=${1:-farg}
DPI=${2:-300}
OUT=${3:-skanning-$(date +%Y%m%d-%H%M%S).png}
case $MODE in
    farg|färg) SMODE=Color ;;
    gra|grå|svartvit) SMODE=Gray ;;
    *) usage ;;
esac
AREA=()
case ${4:-} in
    "") ;;
    a4) AREA=(-x 210 -y 297) ;;
    a5) AREA=(-x 148 -y 210) ;;
    a6) AREA=(-x 105 -y 148) ;;
    *) [[ $4 =~ ^([0-9]+)x([0-9]+)$ ]] || usage
       AREA=(-x "${BASH_REMATCH[1]}" -y "${BASH_REMATCH[2]}") ;;
esac
# Placering i sidled räknas på glasets bredd, cirka 216 mm.
if [ -n "${5:-}" ]; then
    [ "${#AREA[@]}" -gt 0 ] || { echo "Ange även en storlek, t.ex. a5."; exit 1; }
    W=${AREA[1]}
    case $5 in
        vanster|vänster) AREA+=(-l 0) ;;
        mitten) AREA+=(-l $(( W < 216 ? (216 - W) / 2 : 0 ))) ;;
        hoger|höger) AREA+=(-l $(( W < 216 ? 216 - W : 0 ))) ;;
        *) [[ $5 =~ ^([0-9]+),([0-9]+)$ ]] || usage
           AREA+=(-l "${BASH_REMATCH[1]}" -t "${BASH_REMATCH[2]}") ;;
    esac
fi
case $DPI in 75|100|150|200|300|600|1200) ;; *) usage ;; esac
case $OUT in *.png|*.jpg|*.jpeg|*.tif|*.tiff|*.pdf) ;; *) usage ;; esac

DEV=$(scanimage -f '%d%n' | grep '^genesys:' | head -n1 || true)
[ -n "$DEV" ] || { echo "Hittar ingen skanner. Kontrollera kabel och ström."; exit 1; }

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
echo "Skannar ($MODE, $DPI dpi)..."
scanimage -d "$DEV" --mode "$SMODE" --resolution "$DPI" --expiration-time=-1 "${AREA[@]}" --format=tiff --progress > "$TMP/s.tif"

EXTRA=()
[ "$MODE" = svartvit ] && EXTRA=(-threshold 50% -type bilevel)
if [[ $OUT == *.pdf ]]; then
    if [ "$MODE" = svartvit ]; then
        convert "$TMP/s.tif" "${EXTRA[@]}" -units PixelsPerInch -density "$DPI" -compress Group4 "$TMP/p.tif"
    else
        convert "$TMP/s.tif" -units PixelsPerInch -density "$DPI" -depth 8 -compress lzw "$TMP/p.tif"
    fi
    img2pdf "$TMP/p.tif" -o "$OUT"
else
    convert "$TMP/s.tif" "${EXTRA[@]}" -units PixelsPerInch -density "$DPI" "$OUT"
fi
echo "Sparad: $OUT"
EOF
chmod 755 /usr/local/bin/skanna
cat > /usr/local/bin/skannabok <<'EOF'
#!/usr/bin/env bash
# skannabok [dpi] [sekunders paus] [a4|a5|a6|BREDDxHÖJD] [vanster|mitten|hoger|X,Y]
DPI=${1:-300}
PAUS=${2:-5}
YTA=${3:-}
PLATS=${4:-}
DIR=$HOME/bok-$(date +%Y%m%d-%H%M%S)
mkdir -p "$DIR" && cd "$DIR" || exit 1
N=1
while skanna farg "$DPI" "$(printf 'sida_%03d.jpg' "$N")" "$YTA" "$PLATS"; do
    echo "Vänd blad. Skriv q + Enter för att avsluta."
    if read -r -t "$PAUS" SVAR && [ "$SVAR" = q ]; then break; fi
    N=$((N+1))
done
ls sida_*.jpg >/dev/null 2>&1 && img2pdf sida_*.jpg -o bok.pdf && echo "Klar: $DIR/bok.pdf"
EOF
chmod 755 /usr/local/bin/skannabok

say "Kontrollerar"
FOUND=$(scanimage -f '%d%n' | grep '^genesys:' | head -n1 || true)
[ -n "$FOUND" ] || die "Drivrutinen installerad men skannern syns inte. Dra ur USB-kabeln, sätt i igen och kör 'scanimage -L'."
echo "Hittad: $FOUND"
scanimage -d "$FOUND" -A | grep -E -- '--(mode|resolution|depth)' || true

say "Klart! Starta om datorn (eller logga ut och in), prova sedan:  skanna farg 300 test.png"
