#!/usr/bin/env python3
"""Offline trainer for the Dust and Steel bot.

Runs a headless 1-D duel simulator that uses the game's real numbers (attack timings, ranges,
damage, jump physics, block, grab, special) and lets the bot fight six scripted player styles.
The bot uses the same model as scripts/ai.gd:
  * a back-off n-gram predictor of the player's next action (orders 2/1/0, per distance bucket),
  * a Q-table Q[predicted action][response] learned from damage dealt minus damage taken.
Result: ai/brain.json (Q-table + an order-0 prior of what a "typical player" does).
The game loads it as the starting point and keeps learning online from the real player.

Usage:  python3 tools/train_bot.py [rounds_per_style]
"""
import json, math, os, random, sys

ACTS = ["p", "k", "b", "j", "s", "a", "r", "g"]
RESP = ["block", "back", "punch", "kick", "antiair", "special", "grab", "bait", "rush"]
ATK = {"p": dict(d=.26, a0=.07, a1=.13, r=80, dm=6, kb=150),
       "k": dict(d=.44, a0=.15, a1=.23, r=98, dm=10, kb=260),
       "s": dict(d=.62, a0=.14, a1=.40, r=86, dm=10, kb=480)}
DT = 1 / 30


def bucket(d):
    return "n" if d < 130 else ("m" if d < 260 else "f")


class Brain:
    def __init__(self):
        self.ng, self.hist = {}, "--"
        self.q = {a: {r: 0.0 for r in RESP} for a in ACTS}

    def _probs(self, t):
        tot = sum(t.values())
        if tot <= 0:
            return None, 0
        return {a: v / tot for a, v in t.items()}, tot

    def predict(self, dist):
        mix, wsum = {}, 0.0
        for key, w0 in ((self.hist + "|" + dist, 3.0), (self.hist[1:] + "|" + dist, 1.5), (dist, 0.7)):
            p, n = self._probs(self.ng.get(key, {}))
            if not p:
                continue
            w = w0 * n / (n + 3)
            wsum += w
            for a, v in p.items():
                mix[a] = mix.get(a, 0) + v * w
        if wsum < .2:
            return None
        for a in mix:
            mix[a] /= wsum
        best = max(mix, key=mix.get)
        return dict(p=mix, best=best, conf=mix[best])

    def learn(self, ev, dist):
        for key in (self.hist + "|" + dist, self.hist[1:] + "|" + dist, dist):
            t = self.ng.setdefault(key, {})
            t[ev] = t.get(ev, 0) + 1
        self.hist = self.hist[1:] + ev

    def choose(self, pr, eps, allowed):
        opts = [r for r in RESP if allowed(r)]
        if random.random() < eps:
            return random.choice(opts)
        return max(opts, key=lambda r: sum(pr["p"][a] * self.q[a][r] for a in pr["p"]) + random.random() * .05)

    def reward(self, p, resp, r, alpha):
        for a, w in p.items():
            if w >= .05:
                self.q[a][resp] += alpha * w * (r - self.q[a][resp])


class F:
    def __init__(self, x, face):
        self.x, self.y, self.vy, self.vx, self.face = x, 0.0, 0.0, 0.0, face
        self.hp, self.en, self.st, self.t, self.atk, self.A = 100.0, 0.0, "idle", 0.0, "", None
        self.hit_done, self.stun, self.block_t, self.mv, self.mv_t, self.grab_cd = False, 0.0, 0.0, 0, 0.0, 3.0

    def start(self, k):
        if self.st in ("hurt",) or self.atk:
            return False
        if k == "s":
            if self.en < 100:
                return False
            self.en = 0
        self.atk, self.A, self.t, self.hit_done, self.st = k, ATK[k], 0.0, False, "atk"
        return True


def hit(a, b):
    A = a.A
    dx = (b.x - a.x) * a.face
    if dx < -10 or dx > A["r"] + 26 or abs(a.y - b.y) > 90:
        return 0
    a.hit_done = True
    if b.st == "block":
        b.hp -= 1
        b.vx = a.face * A["kb"] * .45
        return 1
    counter = 1.3 if b.atk and b.t <= b.A["a1"] + .02 else 1.0
    dm = A["dm"] * counter
    b.hp -= dm
    b.atk, b.st, b.t = "", "hurt", 0.0
    b.stun = .24 if a.atk == "p" else (.4 if a.atk == "k" else .65)
    b.vx = a.face * A["kb"]
    a.en = min(100, a.en + 12)
    return dm


def physics(f, o):
    f.t += DT
    f.grab_cd -= DT
    if f.st == "hurt":
        if f.t > f.stun and f.y >= 0:
            f.st = "idle"
    elif f.atk:
        A = f.A
        if f.atk == "s" and A["a0"] < f.t < A["a1"]:
            f.vx = f.face * 560
        elif f.y >= 0:
            f.vx *= math.exp(-14 * DT)
        if not f.hit_done and A["a0"] <= f.t <= A["a1"]:
            hit(f, o)
        if f.t >= A["d"]:
            f.atk, f.st = "", "idle"
    elif f.block_t > 0:
        f.block_t -= DT
        f.st = "block"
        f.vx = 0
    else:
        f.st = "idle"
        if f.y >= 0:
            f.vx = f.mv * 220
        if f.mv_t > 0:
            f.mv_t -= DT
            if f.mv_t <= 0:
                f.mv = 0
    f.face = 1 if o.x > f.x else -1
    f.vy += 1900 * DT
    f.y += f.vy * DT
    if f.y >= 0:
        f.y, f.vy = 0.0, 0.0
    f.x += f.vx * DT
    if f.st == "hurt":
        f.vx *= math.exp(-7 * DT)
    f.x = max(50, min(910, f.x))


# ---- player styles: next-action weights given the previous action ----
STYLES = {
    "masher": {"*": dict(p=6, k=1, a=2, b=.5, j=.3)},
    "kicker": {"*": dict(k=5, p=1, a=2, r=1, j=.5)},
    "turtle": {"*": dict(b=5, p=2, k=1, r=1), "b": dict(p=4, b=2, k=1)},
    "jumper": {"*": dict(j=4, k=2, p=1, a=1), "j": dict(k=3, p=2, j=1)},
    "rusher": {"*": dict(a=4, p=3, k=2, g=1), "a": dict(p=4, g=2, k=2)},
    "mixed": {"*": dict(p=2, k=2, b=1.5, j=1, a=1.5, r=1, g=.5)},
}


def style_act(style, last, d, en):
    w = dict(STYLES[style].get(last, STYLES[style]["*"]))
    if d > 140:  # out of reach: mostly close in
        w["a"] = w.get("a", 0) + 5
    if en >= 100:
        w["s"] = 3
    acts, ws = zip(*w.items())
    return random.choices(acts, ws)[0]


def player_do(f, o, act):
    toward = 1 if o.x > f.x else -1
    d = abs(o.x - f.x)
    if act in ("p", "k", "s"):
        return f.start(act)
    if act == "b":
        f.block_t = .4
    elif act == "j" and f.y >= 0:
        f.vy, f.mv, f.mv_t = -660, toward, .7
    elif act == "a":
        f.mv, f.mv_t = toward, .3
    elif act == "r":
        f.mv, f.mv_t = -toward, .3
    elif act == "g" and d < 92 and f.grab_cd <= 0 and o.y >= 0:
        f.grab_cd = 14
        o.hp -= max(1, round(o.hp * .5)) * .5
        o.st, o.t, o.stun = "hurt", 0.0, 1.0
    return True


def fight(brain, style, eps, learn_q, iv=.24, seconds=45):
    p, b = F(300, 1), F(660, -1)
    brain.hist = "--"
    t, p_cd, b_cd, last = 0.0, 0.0, .5, "-"
    mode, mode_t, pend = "", 0.0, None
    dealt = taken = 0.0
    while t < seconds and p.hp > 0 and b.hp > 0:
        t += DT
        d = abs(p.x - b.x)
        # player
        p_cd -= DT
        if p_cd <= 0 and p.st not in ("hurt", "atk") and p.block_t <= 0:
            act = style_act(style, last, d, p.en)
            player_do(p, b, act)
            brain.learn(act, bucket(d))
            last = act
            p_cd = random.uniform(.18, .38)
        # bot
        b_cd -= DT
        mode_t -= DT
        tw = 1 if p.x > b.x else -1
        if pend:
            pend["t"] -= DT
            if pend["t"] <= 0:
                r = max(-2, min(2, ((pend["hp"] - p.hp) - (pend["hb"] - b.hp)) / 10))
                if learn_q:
                    brain.reward(pend["p"], pend["resp"], r, .1)
                pend = None
        if b.st not in ("hurt",) and not b.atk and b.block_t <= 0:
            if mode_t > 0:
                if mode == "antiair" and p.y < -20 and d < 140:
                    b.start("k"); mode_t = 0
                elif mode == "rush":
                    b.mv = tw
                    if d < 86:
                        b.start("p"); mode_t = 0
                elif mode == "bait":
                    b.mv = -tw
                    if mode_t < .15:
                        mode, mode_t = "punish", .45
                elif mode == "punish" and p.atk and p.t > p.A["a1"] and not p.hit_done:
                    b.start("p"); mode_t = 0
                elif mode == "grab":
                    b.mv = tw
                    if d < 86 and b.grab_cd <= 0 and p.y >= 0:
                        b.grab_cd = 14
                        p.hp -= max(1, round(p.hp * .5)) * .5
                        p.st, p.t, p.stun = "hurt", 0.0, 1.0
                        mode_t = 0
            if b_cd <= 0:
                b_cd = iv * random.uniform(.6, 1.4)
                pr = brain.predict(bucket(d)) if d < 320 else None
                if pr:
                    allowed = lambda r: not (r == "special" and b.en < 100) and not (r == "grab" and b.grab_cd > 0)
                    resp = brain.choose(pr, eps, allowed)
                    mode, mode_t = "", 0
                    if resp == "block": b.block_t = .38
                    elif resp == "back": b.mv, b.mv_t = -tw, .3
                    elif resp == "punch":
                        if d < 95: b.start("p")
                        else: mode, mode_t = "rush", .6
                    elif resp == "kick":
                        if d < 118: b.start("k")
                        else: b.mv, b.mv_t = tw, .3
                    elif resp == "special":
                        b.start("s") or b.start("k")
                    else:
                        mode, mode_t = resp, {"antiair": .7, "grab": .8, "bait": .4, "rush": .6}[resp]
                    if pend and learn_q:
                        r = max(-2, min(2, ((pend["hp"] - p.hp) - (pend["hb"] - b.hp)) / 10))
                        brain.reward(pend["p"], pend["resp"], r, .1)
                    pend = dict(p=pr["p"], resp=resp, t=.9, hp=p.hp, hb=b.hp)
                else:
                    if d > 100: b.mv, b.mv_t = tw, .3
                    else: b.start(random.choice("pk"))
        hp0, hb0 = p.hp, b.hp
        physics(p, b)
        physics(b, p)
        if abs(p.x - b.x) < 46:
            push = (46 - abs(p.x - b.x)) / 2 * (1 if b.x >= p.x else -1)
            p.x -= push; b.x += push
        dealt += max(0, hp0 - p.hp)
        taken += max(0, hb0 - b.hp)
    return dealt, taken, (b.hp > 0 and (p.hp <= 0 or b.hp >= p.hp))


def evaluate(brain, n=60):
    out = {}
    for s in STYLES:
        dd = tt = w = 0
        for _ in range(n):
            q_backup = json.loads(json.dumps(brain.q))
            brain.ng, brain.hist = {}, "--"
            d, t, win = fight(brain, s, .03, learn_q=False)
            brain.q = q_backup
            dd += d; tt += t; w += win
        out[s] = dict(ratio=round(dd / max(1, tt), 2), win=round(w / n, 2))
    return out


def main():
    random.seed(7)
    per_style = int(sys.argv[1]) if len(sys.argv) > 1 else 220
    brain = Brain()
    before = evaluate(brain)
    prior = {}
    rounds = 0
    for epoch in range(per_style):
        eps = max(.05, .4 * (1 - epoch / per_style))
        for s in STYLES:
            brain.ng, brain.hist = {}, "--"   # each "player" is new to the bot
            fight(brain, s, eps, learn_q=True)
            rounds += 1
            for dist in "nmf":
                for a, v in brain.ng.get(dist, {}).items():
                    prior.setdefault(dist, {})
                    prior[dist][a] = prior[dist].get(a, 0) + v
    after = evaluate(brain)
    # scale the prior down to a light weight (~12 observations per distance bucket)
    for dist, t in prior.items():
        tot = sum(t.values())
        prior[dist] = {a: round(v / tot * 12, 3) for a, v in t.items()}
    q = {a: {r: round(v, 4) for r, v in rs.items()} for a, rs in brain.q.items()}
    meta = dict(rounds=rounds, styles=list(STYLES), sim_dt=DT,
                eval_before=before, eval_after=after,
                note="ratio = damage dealt by bot / damage taken; win = bot win rate vs style")
    here = os.path.dirname(os.path.abspath(__file__))
    path = os.path.join(here, "..", "ai", "brain.json")
    with open(path, "w") as fh:
        json.dump(dict(version=1, q=q, prior=prior, meta=meta), fh, indent=1, ensure_ascii=False)
    print("rounds:", rounds)
    print("before:", before)
    print("after: ", after)
    for a in ACTS:
        top = sorted(RESP, key=lambda r: -q[a][r])[:3]
        print(f"  player {a} -> " + ", ".join(f"{r} {q[a][r]:+.2f}" for r in top))


if __name__ == "__main__":
    main()
