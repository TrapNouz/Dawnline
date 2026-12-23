"""Writes Core/ZonePlaces.swift: where each time zone's city is, from the public domain tz database."""
import re, pathlib
folder = pathlib.Path('/usr/share/zoneinfo')
def degrees(text):
    sign = -1 if text[0] == '-' else 1
    digits = text[1:]
    size = 3 if len(digits) in (5, 7) else 2
    return sign * (int(digits[:size]) + int(digits[size:size + 2]) / 60)
places = {}
for line in (folder / 'zone.tab').read_text().splitlines():
    if line.startswith('#'): continue
    _, where, name = line.split('\t')[:3]
    lat, lon = re.match(r'([+-]\d+)([+-]\d+)', where).groups()
    # Latitudes have 4 or 6 digits, longitudes 5 or 7.
    places[name] = (degrees(lat), degrees(lon))
links = [line.split()[1:3] for line in (folder / 'tzdata.zi').read_text().splitlines() if line.startswith('L ')]
# iOS still uses some older names, such as Asia/Calcutta.
for _ in range(3):
    for target, link in links:
        if target in places: places.setdefault(link, places[target])
        elif link in places: places.setdefault(target, places[link])
rows = [f'{name} {lat:.1f} {lon:.1f}' for name, (lat, lon) in sorted(places.items())]
out = pathlib.Path(__file__).parent.parent / 'Core/ZonePlaces.swift'
out.write_text('// Written by Tools/make_zones.py. Do not edit by hand.\n\nenum ZonePlaces {\n    /// Name, latitude, longitude.\n    static let table = """\n'
               + ''.join('    ' + row + '\n' for row in rows) + '    """\n}\n')
print(len(rows))
