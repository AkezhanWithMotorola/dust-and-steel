"""godot/audio/head.amir from the SDK's sadie_h12.amir (SADIE II database, University of York, Apache-2.0):
only the directions a side-view arena uses (the front half at ear height) and the part of each response that holds
sound (99 % of the energy), 4.4 MB -> under 100 KB.   python3 make_head.py sadie_h12.amir ../godot/audio/head.amir"""
import struct, sys
import numpy as np
d = open(sys.argv[1], 'rb').read()
tag, ver, rate, L, V, I = struct.unpack('<4sHIIII', d[:22])
v = np.frombuffer(d, '<f4', V * (5 + 2 * L), 22 + 4 * I).reshape(V, 5 + 2 * L)
u = v[:, :3] / np.linalg.norm(v[:, :3], axis=1, keepdims=True)
v = v[(np.abs(u[:, 2]) < .05) & (u[:, 0] > -.15)]
A, N = 86, 136
fade = np.ones(N, '<f4'); fade[:6] = np.linspace(0, 1, 6); fade[-24:] = np.linspace(1, 0, 24)
out = struct.pack('<4sHIIII', tag, ver, rate, N, len(v), 3) + struct.pack('<3I', 0, 1, 2)
for r in v:
    out += np.concatenate([r[:3], r[3 + A:3 + A + N] * fade, r[3 + L + A:3 + L + A + N] * fade, r[-2:]]).astype('<f4').tobytes()
open(sys.argv[2], 'wb').write(out)
print(len(v), 'directions,', len(out), 'bytes')
