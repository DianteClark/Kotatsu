# Makes the small .aseprite files the tests read (run: python3 tests/make_ase_fixtures.py).
# Written from the Aseprite file spec, so the tests don't need Aseprite installed.
import struct, zlib, os

def chunk(ctype, data):
    return struct.pack('<IH', 6 + len(data), ctype) + data

def string(s):
    b = s.encode(); return struct.pack('<H', len(b)) + b

def layer(name, visible=True, ltype=0, level=0):
    return chunk(0x2004, struct.pack('<HHHHHHB3x', 1 if visible else 0, ltype, level, 0, 0, 0, 255) + string(name))

def cel(layer_i, x, y, w, h, pixels, kind=0):
    head = struct.pack('<HhhBHh5x', layer_i, x, y, 255, kind, 0)
    if kind == 0:
        return chunk(0x2005, head + struct.pack('<HH', w, h) + pixels)
    return chunk(0x2005, head + struct.pack('<HH', w, h) + zlib.compress(pixels))

def linked(layer_i, frame_i):
    return chunk(0x2005, struct.pack('<HhhBHh5x', layer_i, 0, 0, 255, 1, 0) + struct.pack('<H', frame_i))

def tags(items):
    body = struct.pack('<H8x', len(items))
    for name, a, b in items:
        body += struct.pack('<HHBH6x3sx', a, b, 0, 0, b'\0\0\0') + string(name)
    return chunk(0x2018, body)

def palette(cols):
    body = struct.pack('<III8x', len(cols), 0, len(cols) - 1)
    for c in cols:
        body += struct.pack('<HBBBB', 0, *c)
    return chunk(0x2019, body)

def frame(chunks, ms=100):
    data = b''.join(chunks)
    return struct.pack('<IHHH2xI', 16 + len(data), 0xF1FA, len(chunks), ms, len(chunks)) + data

def file(w, h, depth, frames, transparent=0, ncolors=32):
    body = b''.join(frames)
    head = struct.pack('<IHHHHHIH8xB3xHBBhhHH84x', 128 + len(body), 0xA5E0, len(frames), w, h, depth, 1, 100,
                       transparent, ncolors, 1, 1, 0, 0, 16, 16)
    assert len(head) == 128, len(head)
    return head + body

def rgba(w, h, f):
    return b''.join(struct.pack('BBBB', *f(x, y)) for y in range(h) for x in range(w))

here = os.path.join(os.path.dirname(__file__), 'fixtures')

# hero.aseprite: 16x16 RGBA, 3 frames, a walk tag.
#  layer 0 "body"  : red square, moves 1 px right each frame
#  layer 1 "secret": hidden layer, white everywhere (must NOT show)
#  layer 2 "fx"    : hidden group
#  layer 3 "glow"  : inside the hidden group (must NOT show)
#  frame 1 = raw cel, frame 2 = compressed cel, frame 3 = linked to frame 1
red = rgba(4, 4, lambda x, y: (255, 0, 77, 255))       # PICO-8 red (#ff004d)
white = rgba(16, 16, lambda x, y: (255, 255, 255, 255))
layers = [layer('body'), layer('secret', visible=False), layer('fx', visible=False, ltype=1), layer('glow', level=1)]
f1 = frame(layers + [cel(0, 2, 2, 4, 4, red), cel(1, 0, 0, 16, 16, white), cel(3, 0, 0, 16, 16, white),
                     tags([('walk', 0, 2)])], ms=100)
f2 = frame([cel(0, 3, 2, 4, 4, red, kind=2)], ms=200)
f3 = frame([linked(0, 0)], ms=100)
open(os.path.join(here, 'hero.aseprite'), 'wb').write(file(16, 16, 32, [f1, f2, f3]))

# big.aseprite: 32x16 indexed colours, 1 frame. index 0 = see-through, 1 = blue, 2 = green
cols = [(0, 0, 0, 0), (41, 173, 255, 255), (0, 228, 54, 255)]
px = bytes((1 if x < 16 else 2) if y < 8 else 0 for y in range(16) for x in range(32))
f = frame([layer('bg'), palette(cols), cel(0, 0, 0, 32, 16, px)])
open(os.path.join(here, 'big.aseprite'), 'wb').write(file(32, 16, 8, [f], transparent=0, ncolors=3))
print('ok')
