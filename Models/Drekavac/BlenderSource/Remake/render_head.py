"""Render the head bust with cameras matched pixel-for-pixel to plates 01 and 02.
blender -b concepts/_tmp/head_wip.blend --python render_head.py -- [tag]
"""
import os, sys, runpy
HERE = os.path.dirname(os.path.abspath(__file__))
tag = sys.argv[sys.argv.index('--') + 1] if '--' in sys.argv and len(sys.argv) > sys.argv.index('--') + 1 else 'v'
sys.argv = [sys.argv[0], '--', 'none']
g = runpy.run_path(os.path.join(HERE, 'render_concepts.py'))
aim, render, compose, tmp = g['aim'], g['render'], g['compose'], g['tmp']
S = 0.00042
ORTHO = 1254 * S
E0 = (0.0, -0.595, 2.335)
zf = E0[2] + (515 - 627) * S
aim((0, -10, zf), (0, 0, zf))
compose('01_Drekavac_Head_Front.png', render(os.path.join(tmp, 'hb_front.png'), 1254, 1254, ortho=ORTHO),
        'head_front_%s.png' % tag)
ys, zs = E0[1] + (627 - 265) * S - 0.04, E0[2] + (545 - 627) * S
aim((10, ys, zs), (0, ys, zs))
compose('02_Drekavac_Head_Left_Profile.png', render(os.path.join(tmp, 'hb_side.png'), 1254, 1254, ortho=ORTHO),
        'head_left_%s.png' % tag)
