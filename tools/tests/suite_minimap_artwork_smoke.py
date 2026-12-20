"""Check the shipped masks' format and visible geometry independently."""
from pathlib import Path
import struct
import sys

root = Path(sys.argv[1]) / 'MSUF_Suite_Modules/Media/Minimap'
for shape in ('Square', 'Circle', 'Wide'):
    data = (root / (shape + '.tga')).read_bytes()
    width, height = struct.unpack_from('<HH', data, 12)
    assert data[:3] == bytes((0, 0, 2))
    assert (width, height, data[16], data[17]) == (128, 128, 32, 0x28)
    assert len(data) == 18 + width * height * 4
    def alpha(x, y):
        return data[18 + (y * width + x) * 4 + 3]
    assert alpha(64, 64) == 255
    if shape == 'Square':
        assert all(alpha(x, y) == 255 for x, y in ((0, 0), (127, 0), (0, 127), (127, 127)))
    else:
        assert alpha(0, 0) == alpha(127, 127) == 0
    if shape == 'Circle':
        assert alpha(64, 16) == 255 and alpha(16, 16) == 0
    if shape == 'Wide':
        assert alpha(64, 16) == 0 and alpha(0, 64) == 255
        assert 84 <= sum(alpha(64, y) > 127 for y in range(height)) <= 86
print('Minimap mask geometry and TGA format passed')

for name in ('Rounded6', 'Rounded8', 'Rounded16', 'Rounded20', 'Rounded24',
             'Slant1_8', 'Slant1_12', 'Slant1_16', 'Slant1_20', 'Slant1_24',
             'Slant2_8', 'Slant2_12', 'Slant2_16', 'Slant2_20', 'Slant2_24'):
    data = (root / (name + '.tga')).read_bytes()
    width, height = struct.unpack_from('<HH', data, 12)
    assert data[:3] == bytes((0, 0, 2)), name
    assert (width, height, data[16], data[17]) == (128, 128, 32, 0x28), name
    assert len(data) == 18 + width * height * 4, name
    def alpha(x, y):
        return data[18 + (y * width + x) * 4 + 3]
    assert alpha(64, 64) == 255, name
    assert alpha(0, 0) < 128 or alpha(127, 0) < 128, name
    rim = (root / (name + 'Rim.tga')).read_bytes()
    assert rim[:18] == data[:18] and len(rim) == len(data), name
    assert rim[21 + 4 * (64 * width + 64)] == 0 and rim[21 + 4 * 64] > 127, name
    assert all(r <= m + 20 for r, m in zip(rim[21::4], data[21::4])), name
print('Minimap rounded/slanted step masks TGA format passed')

for name in ('ArcaneRing', 'EmberRing', 'AstralRing', 'SteelFrame', 'Halo'):
    data = (root / (name + '.tga')).read_bytes()
    width, height = struct.unpack_from('<HH', data, 12)
    assert data[:3] == bytes((0, 0, 2))
    assert (width, height, data[16], data[17]) == (256, 256, 32, 0x28)
    assert len(data) == 18 + width * height * 4
    alpha = data[21::4]
    assert alpha[128 * width + 128] == 0  # artwork leaves the map visible
    assert max(alpha) > 100 and sum(value > 0 for value in alpha) > 100
print('Minimap ornament TGA format and alpha geometry passed')

data = (root / 'AntiqueScrollFrame.tga').read_bytes()
width, height = struct.unpack_from('<HH', data, 12)
assert data[:3] == bytes((0, 0, 2))
assert (width, height, data[16], data[17]) == (512, 512, 32, 0x28)
assert len(data) == 18 + width * height * 4
alpha = data[21::4]
assert alpha[256 * width + 256] == 0  # live terrain remains visible
assert max(alpha) == 255 and sum(value > 0 for value in alpha) > 10000
assert alpha[256 * width + 460] > 200  # the rolled parchment on the right
assert alpha[256 * width + 128] == 0  # no painted terrain in the opening
assert alpha[460 * width + 256] > 200  # lower torn paper edge
print('Antique Map scroll TGA format and transparent opening passed')

weather_root = Path(sys.argv[1]) / 'MSUF_Suite/Media/Weather'
for name in ('Clear', 'Rain', 'Snow', 'Sandstorm'):
    data = (weather_root / (name + '.tga')).read_bytes()
    width, height = struct.unpack_from('<HH', data, 12)
    assert data[:3] == bytes((0, 0, 2))
    assert (width, height, data[16], data[17]) == (128, 128, 32, 0x28)
    assert len(data) == 18 + width * height * 4
    alpha = data[21::4]
    assert alpha[0] == alpha[127] == alpha[-128] == alpha[-1] == 0
    assert max(alpha) == 255 and 1000 < sum(value > 127 for value in alpha) < 12000
print('Forever weather artwork: WoW texture dimensions, format and transparency passed')

suite_media = Path(sys.argv[1]) / 'MSUF_Suite/Media'
for style in ('Forever', 'Modern', 'Dark'):
    data = (suite_media / f'SuiteIcon{style}.tga').read_bytes()
    width, height = struct.unpack_from('<HH', data, 12)
    assert data[:3] == bytes((0, 0, 2))
    assert (width, height, data[16], data[17]) == (64, 64, 32, 0x28)
    assert len(data) == 18 + width * height * 4
    alpha = data[21::4]
    assert all(alpha[y * width + x] == 0 for x in (8, 55) for y in (8, 55)), style
    assert alpha[32 * width + 32] == 255
    assert all(alpha[y * width + x] > 127 for x, y in ((5, 32), (58, 32), (32, 5), (32, 58))), style
    assert 2370 <= sum(value > 127 for value in alpha) <= 2550, style
print('Addon drawer icons: round artwork and transparent corners passed')
# The day/night dial's sky (tools/generate-suite-minimap-sky.py, MSUF_Suite/Core/MinimapSky.lua).
# Scrolling layers repeat after half their long side, or their loop jumps.
sizes = {'SkyMoon': (64, 64), 'SkyStars': (128, 128), 'SkyClouds': (128, 64), 'SkyRain': (64, 128),
         'SkySnow': (64, 128), 'SkySand': (128, 64), 'SkyHaze': (128, 64)}
for name, (width, height) in sizes.items():
    data = (root / (name + '.tga')).read_bytes()
    assert data[:3] == bytes((0, 0, 2)), name
    assert struct.unpack_from('<HHBB', data, 12) == (width, height, 32, 0x28), name
    assert len(data) == 18 + width * height * 4, name
    pixels = data[18:]
    alpha = pixels[3::4]
    assert max(alpha) > 150 and sum(value > 0 for value in alpha) > 400, name
    row = width * 4
    if name in ('SkyRain', 'SkySnow'):
        half = height // 2 * row
        assert pixels[:half] == pixels[half:], name + ' does not repeat vertically'
    if name in ('SkySand', 'SkyHaze'):
        assert all(pixels[y * row:y * row + row // 2] == pixels[y * row + row // 2:(y + 1) * row]
                   for y in range(height)), name + ' does not repeat horizontally'
moon = (root / 'SkyMoon.tga').read_bytes()
def moon_alpha(x, y):
    return moon[18 + (y * 64 + x) * 4 + 3]
assert moon_alpha(47, 32) == 255 and moon_alpha(20, 32) == 0  # a crescent lit on the right
print('Minimap day/night sky TGA format and seamless tiles passed')
