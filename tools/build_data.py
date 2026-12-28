#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Rebuilds the offline data in Sources/SolarCore/Resources. Only needed to refresh it; the results are checked in.

Sources:
  climate.bin    NASA POWER climatology 2001-2025 (CERES SYN1deg irradiance, MERRA-2 temperature), no restrictions on use.
  countries.bin  Natural Earth 1:50m admin 0 (public domain), rasterised to 0.25 degrees.
  regions.json   Voltage, frequency and plug types as listed in the IEC World Plugs guide, read through Wikipedia's
                 "Mains electricity by country"; wiring rules added in RULES below.
Usage: build_data.py CACHE_DIR   (needs numpy, pillow, numcodecs, zarr<3)
"""
import concurrent.futures, json, pathlib, re, sys, time, urllib.request
import numpy as np
from numcodecs import blosc
from PIL import Image, ImageDraw

cache = pathlib.Path(sys.argv[1]); out = pathlib.Path(__file__).resolve().parent.parent / "Sources/SolarCore/Resources"
S3 = "https://nasa-power.s3.us-west-2.amazonaws.com/"

def get(url, name):
    f = cache / name
    if not f.exists():
        for attempt in range(6):
            try:
                data = urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"}), timeout=60).read()
                f.write_bytes(data); break
            except OSError:
                if attempt == 5: raise
                time.sleep(2 ** attempt)
    return f.read_bytes()

def grid(store, var, nlat, nlon, chunk):
    a = np.full((13, nlat, nlon), np.nan, "f4")
    names = [(i, j) for i in range(-(-nlat // chunk)) for j in range(-(-nlon // chunk))]
    with concurrent.futures.ThreadPoolExecutor(12) as pool:
        list(pool.map(lambda n: get(f"{S3}{store}/{var}/0.{n[0]}.{n[1]}", f"{var}.{n[0]}.{n[1]}"), names))
    for i in range(-(-nlat // chunk)):
        for j in range(-(-nlon // chunk)):
            raw = np.frombuffer(blosc.decompress(get(f"{S3}{store}/{var}/0.{i}.{j}", f"{var}.{i}.{j}")), "<f4").reshape(13, chunk, chunk)
            part = a[:, i * chunk:(i + 1) * chunk, j * chunk:(j + 1) * chunk]
            part[:] = raw[:, :part.shape[1], :part.shape[2]] / 100 + 1000  # undoes the store's fixedscaleoffset filter
    return a

ghi = grid("syn1deg/temporal/power_syn1deg_climatology_temporal_lst.zarr", "ALLSKY_SFC_SW_DWN", 180, 360, 45)[:12] * 0.024  # W/m2 -> kWh/m2/day
M = "merra2/temporal/power_merra2_climatology_temporal_lst.zarr"
tmin = grid(M, "T2M_MIN", 361, 576, 30)[12]; tmax = grid(M, "T2M_MAX", 361, 576, 30)[12]
def cells(a, f):  # coldest or hottest MERRA-2 point inside or on the edge of each 1 degree cell
    r = np.zeros((180, 360), "f4"); lon = -180 + np.arange(576) * 0.625
    for y in range(180):
        rows = a[y * 2:y * 2 + 3]
        for x in range(360):
            r[y, x] = f(rows[:, (lon >= -180 + x - .01) & (lon <= -179 + x + .01)])
    return r
lo, hi = cells(tmin, np.nanmin), cells(tmax, np.nanmax)
print("NaN", np.isnan(ghi).sum(), "GHI max", np.nanmax(ghi), "T", lo.min(), hi.max())
cell = np.zeros((180, 360, 14), "u1")
cell[..., :12] = np.clip(np.round(np.moveaxis(np.nan_to_num(ghi), 0, 2) * 20), 0, 255)
cell[..., 12] = np.clip(np.floor(lo), -100, 100).astype("i1").view("u1")
cell[..., 13] = np.clip(np.ceil(hi), -100, 100).astype("i1").view("u1")
(out / "climate.bin").write_bytes(cell.tobytes())
a = cell[127, 203]; print("Athens", a[:12] / 20, a[12:].view("i1"))

# ---- countries
wiki = get("https://en.wikipedia.org/w/index.php?title=Mains_electricity_by_country&action=raw", "mains.wiki").decode()
table = wiki.split("== Table of mains voltages")[1].split("\n|}")[0]
rows = {}
for block in re.split(r"\n\|-[^\n]*", table)[2:]:
    m = re.search(r"\{\{flag(?:country|icon)?\|([^}|]+)", block)
    iec = re.search(r"\((types? [^)]*)\)", block.split("\n| ")[1] if "\n| " in block else block)
    name = m.group(1).strip() if m else None
    if not name: print("no flag:", block[:90].replace("\n", " ")); continue
    clean = re.sub(r"<ref[^>/]*/>|<ref.*?</ref>|\{\{sfn[^}]*\}\}|\{\{efn[^}]*\}\}", "", block, flags=re.S).replace("&nbsp;", " ")
    cols = [c.strip() for c in re.split(r"\n\|(?!\-)", clean)][1:]
    volts = [int(v) for v in re.findall(r"\b(1\d\d|2\d\d)\b(?=[/ ,\d–-]*V)", cols[3] if len(cols) > 3 else "")]
    hz = [int(h) for h in re.findall(r"\b(50|60)\b", cols[4] if len(cols) > 4 else "")]
    r = rows.setdefault(name, dict(volts=[], hz=[], plugs=[], iec=iec.group(1) if iec else ""))
    r["volts"] += volts; r["hz"] += hz; r["plugs"] += re.findall(r"\b[A-O]\b", re.sub(r"\[\[|\]\]", "", cols[1]) if len(cols) > 1 else "")
if "--dump" in sys.argv:
    for k, v in rows.items(): print(k, "|", v["iec"], "|", v["volts"], v["hz"], "".join(dict.fromkeys(v["plugs"])))
(cache / "rows.json").write_text(json.dumps(rows))

IEC = "IEC 60364 family (check the national edition)"
RULES = {  # ISO code: (family, standard)
    **{c: ("BS7671", "BS 7671 (IET Wiring Regulations)") for c in "GB IM JE GG GI FK SH".split()},
    "IE": ("IEC", "I.S. 10101"),
    **{c: ("NEC", "NEC (NFPA 70)") for c in "US PR GU VI AS MP".split()},
    "CA": ("NEC", "Canadian Electrical Code (CSA C22.1)"), "MX": ("NEC", "NOM-001-SEDE (based on the NEC)"),
    "CO": ("NEC", "NTC 2050 and RETIE (based on the NEC)"), "PH": ("NEC", "Philippine Electrical Code"),
    **{c: ("NEC", "National rules based on the NEC") for c in "CR EC PA VE DO GT HN SV NI BS BM KY TC VG HT PW FM MH".split()},
    "AU": ("ASNZS", "AS/NZS 3000, 4509 and 5033"), "NZ": ("ASNZS", "AS/NZS 3000, 4509 and 5033"),
    **{c: ("ASNZS", "AS/NZS 3000 (check local rules)") for c in "FJ PG SB VU WS TO TV KI NR CK NU".split()},
    "JP": ("JIS", "Electrical equipment technical standards, JIS C 0364"),
    "DE": ("IEC", "DIN VDE 0100"), "FR": ("IEC", "NF C 15-100"), "ES": ("IEC", "REBT"), "IT": ("IEC", "CEI 64-8"),
    "GR": ("IEC", "ELOT HD 60364"), "PT": ("IEC", "RTIEBT"), "NL": ("IEC", "NEN 1010"), "BE": ("IEC", "AREI / RGIE"),
    "AT": ("IEC", "OVE E 8101"), "CH": ("IEC", "NIN (SN 411000)"), "DK": ("IEC", "DS/HD 60364"), "SE": ("IEC", "SS 436 40 00"),
    "NO": ("IEC", "NEK 400"), "FI": ("IEC", "SFS 6000"), "PL": ("IEC", "PN-HD 60364"), "ZA": ("IEC", "SANS 10142-1"),
    "IN": ("IEC", "IS 732 and the National Electrical Code of India"), "BR": ("IEC", "ABNT NBR 5410"), "SG": ("IEC", "SS 638"),
    "KR": ("IEC", "Korea Electro-technical Code"), "AR": ("IEC", "AEA 90364"),
}
ALIAS = {"Bahamas": "BS", "Bolivia": "BO", "Brunei": "BN", "Cape Verde": "CV", "Congo, Republic of the": "CG", "Congo, Democratic Republic of the": "CD",
    "Czech Republic": "CZ", "Eswatini": "SZ", "Gambia": "GM", "Hong Kong": "HK", "Ivory Coast": "CI", "Macau": "MO", "Federated States of Micronesia": "FM",
    "Palestine": "PS", "US Virgin Islands": "VI", "Saint Helena, Ascension and Tristan da Cunha": "SH", "Bonaire": "BQ", "Saba": None, "Sint Eustatius": None,
    "French Guiana": "GF", "Guadeloupe": "GP", "Martinique": "MQ", "Réunion": "RE", "Gibraltar": "GI", "Tuvalu": "TV", "Turkey": "TR", "Serbia": "RS", "Tanzania": "TZ",
    "Kosovo": "XK", "Vietnam": "VN", "Laos": "LA", "Russia": "RU", "Saint Martin": "MF", "Saint Barthélemy": "BL", "São Tomé and Príncipe": "ST", "Syria": "SY",
    "North Korea": "KP", "South Korea": "KR", "United States": "US", "Timor-Leste": "TL", "North Macedonia": "MK", "Iran": "IR", "Moldova": "MD", "Pitcairn Islands": "PN", "Norway": "NO", "France": "FR"}
world = json.loads((cache / "ne50.geojson").read_text() if (cache / "ne50.geojson").exists() else get(
    "https://raw.githubusercontent.com/nvkelso/natural-earth-vector/master/geojson/ne_50m_admin_0_countries.geojson", "ne50.geojson"))["features"]
names = {}
for f in world:
    p = f["properties"]; iso = p["ISO_A2_EH"] if p["ISO_A2_EH"] != "-99" else {"Kosovo": "XK", "N. Cyprus": "CY", "Somaliland": "SO"}.get(p["NAME"])
    f["iso"] = iso
    for k in ("NAME", "NAME_LONG", "ADMIN", "NAME_EN", "FORMAL_EN"): names.setdefault(p[k], iso)
regions = []
for name, r in rows.items():
    iso = ALIAS[name] if name in ALIAS else names.get(name)
    if not iso:
        if name not in ALIAS: print("unmatched country:", name)
        continue
    v = r["volts"]; low = v[0]
    first = re.search(r"(\d{3})\b[\d, ]* V", r["iec"])  # the IEC guide's outlet voltage wins over the table's service voltages
    if first and int(first.group(1)) in v: low = int(first.group(1))
    hz = sorted(set(r["hz"]), reverse=r["hz"][0] == 60) or [50]
    high = (220 if low == 127 else next((x for x in v if x == low * 2), None)) if low <= 127 else None
    if low <= 127 and high is None: high = next((x for x in v if x > 180), None)
    fam, std = RULES.get(iso, ("IEC", IEC))
    plugs = "".join(sorted(set(r["plugs"]))) if iso != "GB" else "G"
    regions.append(dict(iso=iso, name=name, volts=low, highVolts=high, hz=hz, plugs=plugs, family=fam, standard=std))
regions.sort(key=lambda r: r["name"])
regions.append(dict(iso="", name="Other or not listed", volts=230, highVolts=None, hz=[50], plugs="", family="IEC", standard=IEC))
(out / "regions.json").write_text(json.dumps(regions, ensure_ascii=False, indent=0) + "\n")

index = {r["iso"]: n + 1 for n, r in enumerate(regions) if r["iso"]}
S = 4; img = Image.new("L", (1440 * S, 720 * S), 0); d = ImageDraw.Draw(img); tiny = []
px = lambda pts: [((x + 180) * 4 * S, (90 - y) * 4 * S) for x, y in pts]
for f in sorted(world, key=lambda f: -f["properties"]["POP_EST"] if False else 0):
    n = index.get(f["iso"], 0)
    if not n: continue
    g = f["geometry"]; polys = [g["coordinates"]] if g["type"] == "Polygon" else g["coordinates"]
    for poly in polys:
        d.polygon(px(poly[0]), fill=n, outline=n); tiny.append((n, poly[0]))
        for hole in poly[1:]: d.polygon(px(hole), fill=0)
for f in world:  # countries inside holes (Lesotho, San Marino, Vatican) were cleared, so draw the small ones again
    n = index.get(f["iso"], 0)
    if n and f["properties"]["NAME"] in ("Lesotho", "San Marino", "Eswatini", "eSwatini", "Monaco", "Liechtenstein", "Andorra", "Gambia"):
        for poly in ([f["geometry"]["coordinates"]] if f["geometry"]["type"] == "Polygon" else f["geometry"]["coordinates"]): d.polygon(px(poly[0]), fill=n, outline=n)
big = np.array(img).reshape(720, S, 1440, S).transpose(0, 2, 1, 3).reshape(720, 1440, S * S)
grid25 = np.zeros((720, 1440), "u1")
for y, x in zip(*np.nonzero(big.any(2))):
    v = np.bincount(big[y, x]); v[0] = 0; grid25[y, x] = v.argmax()
for n, ring in tiny:  # every island keeps at least one cell
    xs, ys = zip(*ring); y, x = int((90 - sum(ys) / len(ys)) * 4), int((sum(xs) / len(xs) + 180) * 4) % 1440
    if grid25[y, x] == 0: grid25[y, x] = n
(out / "countries.bin").write_bytes(grid25.tobytes())
def at(lat, lon): return regions[grid25[int((90 - lat) * 4), int((lon + 180) * 4)] - 1]["iso"] if grid25[int((90 - lat) * 4), int((lon + 180) * 4)] else None
for c, la, lo_ in [("GR", 37.98, 23.73), ("GB", 51.5, -.12), ("US", 37.77, -122.41), ("JP", 35.68, 139.69), ("AU", -33.86, 151.2), ("CY", 34.9, 33.6), ("MT", 35.9, 14.4), ("LS", -29.6, 28.2), ("FR", 48.85, 2.35), ("NO", 59.9, 10.7), ("NZ", -36.85, 174.76)]:
    print(c, at(la, lo_))
print(len(regions), "regions"); assert len(regions) < 256
