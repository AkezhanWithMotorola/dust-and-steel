"""From godot/: python3 tools/train_ppo.py [--evaluate]. Requires NumPy and Godot 4.3."""
import argparse
import hashlib
import json
import os
import subprocess
import tempfile
import time
from contextlib import contextmanager
from pathlib import Path

import numpy as np

BASE = Path("tools/base_5000.json")
OUT = Path("ai/net.json")
SEED, TEST_SEED = 240001, 600001
TEMP, GAMMA, LAMBDA, CLIP = .38, .97, .93, .2
BATCH, EPOCHS, N_ACTIONS = 60, 4, 9


@contextmanager
def environments(count):
    """Workers keep their own game instances. Jobs and results are published atomically."""
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        procs = []
        try:
            for i in range(count):
                env = dict(os.environ, XDG_DATA_HOME=str(root / f"user{i}"))
                cmd = ["godot", "--headless", "--fixed-fps", "60", "-s", "tools/ppo_worker.gd",
                       "--", f"dir={tmp}", f"worker={i}"]
                procs.append(subprocess.Popen(cmd, env=env))

            def collect(actor, ids, evaluate=False, ppo=False):
                pending = {}
                for i in range(count):
                    job = dict(ids=ids[i::count], w=actor[:, :-1].ravel().tolist(),
                               b=actor[:, -1].tolist(), seed=TEST_SEED if evaluate else SEED,
                               hz=60 if evaluate else 30, eval=evaluate,
                               ppo=ppo)
                    path = root / f"{i}.new"
                    path.write_text(json.dumps(job))
                    path.rename(root / f"{i}.job")
                    pending[i] = root / f"{i}.done"
                end = time.monotonic() + 240
                rounds = []
                while pending:
                    for i, path in list(pending.items()):
                        if procs[i].poll() is not None or time.monotonic() > end:
                            raise RuntimeError(f"Worker {i} failed or timed out")
                        if path.exists():
                            rounds.extend(json.loads(path.read_text()))
                            path.unlink()
                            del pending[i]
                    if pending:
                        time.sleep(.02)
                rounds.sort()
                assert [row[0] for row in rounds] == ids
                return rounds

            yield collect
        finally:
            for i, proc in enumerate(procs):
                (root / f"{i}.new").write_text('{"stop":true}')
                (root / f"{i}.new").replace(root / f"{i}.job")
                try:
                    proc.wait(timeout=4)
                except subprocess.TimeoutExpired:
                    proc.terminate()
                    proc.wait()


def head(model):
    net = model["net"]
    return np.column_stack((np.reshape(net["w"][-1], (14, 16)), net["b"][-1]))


def softmax(h, actor, offset):
    z = (h @ actor.T + offset) / TEMP
    z = np.exp(z - z.max(axis=1, keepdims=True))
    return z / z.sum(axis=1, keepdims=True)


class Adam:
    def __init__(self):
        self.m = self.v = self.t = 0

    def step(self, params, grad, rate):
        self.t += 1
        self.m = .9 * self.m + .1 * grad
        self.v = .999 * self.v + .001 * grad ** 2
        params += rate * (self.m / (1 - .9 ** self.t)) / (np.sqrt(self.v / (1 - .999 ** self.t)) + 1e-8)


def advantages(episodes, critic):
    """GAE on changes in relative HP, with a terminal bonus. Never bootstrap across rounds."""
    rows = []
    for _, _, winner, _, score, trace in episodes:
        gae = future = 0.
        score += 1 if winner == 1 else -1 if winner == 0 else 0
        for state, bias, action, previous in reversed(trace):
            x = np.array(state + [1.])
            value = x @ critic
            delta = score - previous + GAMMA * future - value
            gae = delta + GAMMA * LAMBDA * gae
            rows.append((x, bias, action, gae, value + gae))
            score, future = previous, value
    h, offsets, actions, adv, returns = map(np.asarray, zip(*rows))
    return h, offsets, actions, (adv - adv.mean()) / (adv.std() + 1e-8), returns


def update(batch, actor, critic, optimizers, rng):
    h, bias, actions, adv, target = advantages(batch, critic)
    actor_opt, critic_opt = optimizers
    # Only the nine response rows are trainable. Keep the encoder and tactic head.
    policy = actor[:N_ACTIONS]
    n = len(h)
    old = softmax(h, policy, bias)[np.arange(n), actions]
    selected = np.eye(N_ACTIONS)[actions]
    clipped = 0
    for _ in range(EPOCHS):
        order = rng.permutation(n)
        for start in range(0, n, 128):
            j = order[start:start + 128]
            p = softmax(h[j], policy, bias[j])
            ratio = p[np.arange(len(j)), actions[j]] / old[j]
            # Gradient of min(r*A, clip(r)*A) vanishes on the saturated side.
            mask = ((ratio > 1 + CLIP) & (adv[j] > 0)) | ((ratio < 1 - CLIP) & (adv[j] < 0))
            clipped += int(mask.sum())
            scale = np.where(mask, 0., adv[j] * ratio)
            grad = (selected[j] - p) * scale[:, None]
            actor_opt.step(policy, grad.T @ h[j] / (TEMP * len(j)), .00065)
            critic_opt.step(critic, (target[j] - h[j] @ critic) @ h[j] / len(j), .004)
    assert np.isfinite(actor).all() and np.max(np.abs(actor)) <= 8
    return n, clipped


def summary(batch):
    outcomes = [r[2] for r in batch]
    return dict(wins=outcomes.count(1), losses=outcomes.count(0), draws=outcomes.count(-1),
                steps=sum(r[3] for r in batch))


def train(count, workers, out):
    model = json.loads(BASE.read_text())
    actor = head(model)
    critic = np.zeros(17)
    optimizers = Adam(), Adam()
    rng = np.random.default_rng(SEED)
    history = []
    decisions = saturated = 0
    with environments(workers) as collect:
        for start in range(0, count, BATCH):
            ids = list(range(start, min(start + BATCH, count)))
            batch = collect(actor, ids)
            n, clips = update(batch, actor, critic, optimizers, rng)
            decisions += n
            saturated += clips
            history.append(summary(batch))
            print(ids[-1] + 1, history[-1], "decisions", decisions, "clipped", saturated, flush=True)
    model["net"]["w"][-1] = actor[:, :-1].ravel().round(7).tolist()
    model["net"]["b"][-1] = actor[:, -1].round(7).tolist()
    model["net"]["samples"] += decisions * EPOCHS
    meta = model["meta"]
    model["meta"] = {k: meta[k] for k in ("level", "layers", "params", "diff", "opponents")}
    totals = {k: sum(r[k] for r in history) for k in history[0]}
    model["meta"].update(rounds=meta["rounds"] + count, trained_rounds=meta["rounds"] + count,
                         samples=model["net"]["samples"], base_rounds=meta["rounds"],
                         base_sha256=hashlib.sha256(BASE.read_bytes()).hexdigest(),
                         ppo=dict(rounds=count, hz=30, seed=SEED, decisions=decisions, epochs=EPOCHS,
                                  batch=BATCH, temperature=TEMP, gamma=GAMMA, gae_lambda=LAMBDA,
                                  clip=CLIP, clipped=saturated, **totals))
    print("PPO complete", model["meta"]["ppo"], flush=True)
    tmp = out.with_suffix(".tmp")
    tmp.write_text(json.dumps(model, separators=(",", ":")) + "\n")
    tmp.replace(out)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--rounds", type=int, default=6000)
    parser.add_argument("--workers", type=int, default=2)
    parser.add_argument("--out", type=Path, default=OUT)
    parser.add_argument("--evaluate", action="store_true")
    args = parser.parse_args()
    if args.workers < 1 or args.rounds < 1:
        parser.error("workers and rounds must be positive")
    if args.out.resolve() == BASE.resolve():
        parser.error("the output cannot replace the archived training baseline")
    if args.evaluate:
        for path in [BASE, args.out]:
            with environments(args.workers) as collect:
                model = json.loads(path.read_text())
                results = collect(head(model), list(range(240)), evaluate=True, ppo="ppo" in model["meta"])
                print(path, summary(results), flush=True)
    else:
        train(args.rounds, args.workers, args.out)
