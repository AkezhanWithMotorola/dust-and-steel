"""Trains the bot's spacing model (scripts/spacing.gd, ai/spacing.json) on fights recorded in the game.

  godot --headless --path godot -s tools/train_nn.gd -- rounds=500 fast vary spacing=0 seed=1 log=/tmp/f1.bin out=user://x.json start_from=res://ai/net.json
  python3 godot/tools/train_spacing.py /tmp/f1.bin [/tmp/f2.bin ...] --out godot/ai/spacing.json [--secs 60]

needs numpy, jax and optax. The picture and the labels are described in spacing.gd. The last file's fights are never
trained on: they are the test. Printed next to the network: a plain rule (the reach of the strike in progress, and
standing next to an opponent who is open now) and the average answer for each place."""
import argparse, json, time
import numpy as np, jax, jax.numpy as jnp, optax

CELLS, CELL, BEHIND, TIMES, STEP, LAYERS, C, E = 16, 28.0, 6, 8, 3, 4, 6, 12
AHEAD, LO, HI = 24, 50.0, 910.0        # 0.4 s ahead
MID = (np.arange(CELLS) - BEHIND + .5) * CELL

def load(path):
    a = np.fromfile(path, '<f4')
    return a[:a.size // 26 * 26].reshape(-1, 26)

def splat(g, layer, row, rel, v):
    c = rel / CELL + BEHIND - .5
    i = np.floor(c).astype(int)
    n = np.arange(len(rel))
    for k in (i, i + 1):
        ok = (k >= 0) & (k < CELLS)
        val = v * (1 - np.abs(c - k))
        g[n[ok], layer, row, k[ok]] = np.maximum(g[n[ok], layer, row, k[ok]], val[ok])

def strike(o):   # striking, and the strike has not passed
    return (o[:, 4] > 0) & (o[:, 5] <= o[:, 7])

def make(a, t, me):
    """Pictures and labels for ticks t seen by fighter me."""
    of, mf = 2 + 9 * (1 - me), 2 + 9 * me
    x = a[t, mf]
    s = np.where(a[t, of] >= x, 1.0, -1.0)
    g = np.zeros((len(t), LAYERS, TIMES, CELLS), np.float32)
    wx = x[:, None] + MID * s[:, None]
    for r in range(TIMES):
        q = a[t - r * STEP]
        o = q[:, of:of + 9]
        rel = (o[:, 0] - x) * s
        splat(g, 0, r, rel, 1 - np.clip(-o[:, 1] / 220, 0, .8))
        frm = (MID - rel[:, None]) * (o[:, 2] * s)[:, None]
        v = .4 + .6 * np.clip(o[:, 5] / np.maximum(.01, o[:, 6]), 0, 1)
        g[:, 1, r] = np.where(strike(o)[:, None] & (frm > -10) & (frm < o[:, 8:9] + 14), v[:, None], 0)
        for k in range(3):
            fx, own = q[:, 20 + 2 * k], q[:, 21 + 2 * k]
            splat(g, 2, r, np.where(own == 1 - me, (fx - x) * s, 1e6), np.full(len(t), .7))
        splat(g, 3, r, rel, (o[:, 3] > 0).astype(float))
    g[:, 2] = np.where(((wx < LO) | (wx > HI))[:, None], 1.0, g[:, 2])
    danger = np.zeros((len(t), CELLS), bool)
    opening = np.zeros((len(t), CELLS), bool)
    for d in range(1, AHEAD + 1):
        q = a[t + d]
        o = q[:, of:of + 9]
        frm = (wx - o[:, 0:1]) * o[:, 2:3]
        live = (o[:, 4] > 0) & (o[:, 5] >= o[:, 6]) & (o[:, 5] <= o[:, 7])
        danger |= live[:, None] & (frm > -10) & (frm < o[:, 8:9] + 14)
        for k in range(3):
            danger |= (q[:, 21 + 2 * k] == 1 - me)[:, None] & (np.abs(wx - q[:, 20 + 2 * k, None]) < 25)
        if d >= 4:   # the bot's own strike needs that long
            opening |= (o[:, 3] > 0)[:, None] & (np.abs(wx - o[:, 0:1]) < 85)
    o = a[t][:, of:of + 9]
    frm = (wx - o[:, 0:1]) * o[:, 2:3]
    rule = np.stack([strike(o)[:, None] & (frm > -10) & (frm < o[:, 8:9] + 14), (o[:, 3] > 0)[:, None] & (np.abs(wx - o[:, 0:1]) < 85)], 1)
    return g, np.stack([danger, opening], 1).astype(np.float32), rule.astype(np.float32)

def windows(a, rng, share):
    """Ticks with a whole past and future in the same fight."""
    k = np.arange((TIMES - 1) * STEP, len(a) - AHEAD)
    ok = a[k + AHEAD, 1] - a[k - (TIMES - 1) * STEP, 1] == AHEAD + (TIMES - 1) * STEP
    k = k[ok & (a[k + AHEAD, 0] == a[k - (TIMES - 1) * STEP, 0])]
    return k[rng.random(len(k)) < share]

def init(key):
    sh = dict(stem=(LAYERS * 9, C), f1=(C * 9, E), f2=(E, C), m1=(C, E), dw=(9, E), se1=(E, 3), se2=(3, E), m2=(E, C), head=(C * 4, 4))
    shape = dict(stem=(C, LAYERS, 3, 3), f1=(E, C, 3, 3), f2=(C, E, 1, 1), m1=(E, C, 1, 1), dw=(E, 1, 3, 3), se1=(3, E, 1, 1), se2=(E, 3, 1, 1), m2=(C, E, 1, 1), head=(4, C, 4, 1))
    p = {}
    for (n, (fan, out)), k in zip(sh.items(), jax.random.split(key, len(sh))):
        p[n] = jax.random.normal(k, shape[n]) / np.sqrt(fan) * (.3 if n in ('f2', 'm2') else 1.0)
        p[n + '_b'] = jnp.zeros(out) + (1.0 if n == 'se2' else -2.0 if n == 'head' else 0.0)
    return p

def conv(x, p, n, stride=1, groups=1):
    pad = [(1, 1), (1, 1)] if p[n].shape[2] == 3 else [(0, 0), (0, 0)]
    return jax.lax.conv_general_dilated(x, p[n], (stride, stride), pad, feature_group_count=groups) + p[n + '_b'][None, :, None, None]

def net(p, g):
    act = jax.nn.silu
    x = act(conv(g, p, 'stem', 2))
    x = x + conv(act(conv(x, p, 'f1')), p, 'f2')                              # Fused-MBConv
    y = act(conv(act(conv(x, p, 'm1')), p, 'dw', groups=E))                    # MBConv
    y = y * jax.nn.sigmoid(conv(act(conv(y.mean((2, 3), keepdims=True), p, 'se1')), p, 'se2'))
    x = x + conv(y, p, 'm2')
    o = conv(x, p, 'head')[:, :, 0]                                           # 4 x 8: danger, danger, opening, opening
    return o.reshape(-1, 2, 2, 8).transpose(0, 1, 3, 2).reshape(-1, 2, CELLS)

def ap(y, s):
    """Average precision: 1 is perfect, the share of positives is a coin."""
    i = np.argsort(-s.ravel(), kind='stable'); y = y.ravel()[i]
    tp = np.cumsum(y)
    return float((tp / np.arange(1, len(y) + 1) * y).sum() / y.sum())

def main():
    q = argparse.ArgumentParser(); q.add_argument('logs', nargs='+'); q.add_argument('--out', required=True); q.add_argument('--secs', type=float, default=60)
    q.add_argument('--fixture'); q = q.parse_args()
    rng = np.random.default_rng(1)
    def data(paths, share):
        parts = []
        for path in paths:
            a = load(path)
            for me in (0, 1): parts.append(make(a, windows(a, rng, share), me))
        return [np.concatenate(z) for z in zip(*parts)]
    share = .25
    X, Y, _ = data(q.logs[:-1], share)
    Xt, Yt, Rt = data(q.logs[-1:], .06)
    print(f'{len(X)} pictures to train on, {len(Xt)} to test on; dangerous places {Y[:, 0].mean():.1%}, openings {Y[:, 1].mean():.1%}', flush=True)
    p = init(jax.random.PRNGKey(0))
    n = sum(v.size for v in p.values())
    B = 512
    def loss(p, g, y): return optax.sigmoid_binary_cross_entropy(net(p, g), y).mean()
    # how many steps fit in the time given
    opt = optax.adam(1e-3); st = opt.init(p)
    def step_with(opt):
        @jax.jit
        def f(p, st, g, y):
            l, gr = jax.value_and_grad(loss)(p, g, y)
            u, st = opt.update(gr, st, p)
            return optax.apply_updates(p, u), st, l
        return f
    f = step_with(opt); f(p, st, X[:B], Y[:B])
    t = time.time()
    for _ in range(20): _, _, l = f(p, st, X[:B], Y[:B])
    l.block_until_ready()
    steps = int(q.secs / ((time.time() - t) / 20) * .8)
    opt = optax.adamw(optax.cosine_onecycle_schedule(steps, 6e-3), weight_decay=1e-4); st = opt.init(p)
    f = step_with(opt); lo = 0.0; t = time.time()
    for i in range(steps):
        k = rng.integers(0, len(X), B)
        p, st, l = f(p, st, X[k], Y[k]); lo += float(l) if i % 20 == 0 else 0
        if (i + 1) % (steps // 6) == 0:
            print(f'step {i + 1}/{steps}  loss {lo / (steps // 6 / 20):.4f}  {time.time() - t:.0f}s', flush=True); lo = 0.0
    p = {k: jnp.round(v, 4) for k, v in p.items()}
    S = np.concatenate([np.asarray(jax.jit(net)(p, Xt[i:i + 4096])) for i in range(0, len(Xt), 4096)])
    rep = {}
    for j, name in enumerate(('danger', 'opening')):
        rep[name] = dict(net=round(ap(Yt[:, j], S[:, j]), 3), rule=round(ap(Yt[:, j], Rt[:, j]), 3),
            average_place=round(ap(Yt[:, j], np.broadcast_to(Y[:, j].mean(0), Yt[:, j].shape)), 3), chance=round(float(Yt[:, j].mean()), 3))
    print(f'{n} weights, {steps} steps; average precision on fights never trained on:', json.dumps(rep))
    w = {k: [round(float(z), 4) for z in np.asarray(v).ravel()] for k, v in p.items()}
    json.dump(dict(about='spacing model, see scripts/spacing.gd', weights=n, pictures=len(X), steps=steps, test=rep, w=w), open(q.out, 'w'), separators=(',', ':'))
    if q.fixture:   # the game must see the same picture and give the same answer
        a = load(q.logs[-1]); cases = []
        for me in (0, 1):
            for t in rng.permutation(windows(a, rng, .02))[:12]:
                g = make(a, np.array([t]), me)[0]
                cases.append(dict(me=me, rows=a[t - np.arange(TIMES) * STEP].round(3).tolist(), grid=g.ravel().round(4).tolist(),
                    out=np.asarray(jax.nn.sigmoid(net(p, g))).ravel().round(4).tolist()))
        json.dump(cases, open(q.fixture, 'w'), separators=(',', ':'))

main()
