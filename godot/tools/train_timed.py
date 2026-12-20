"""Run the game's trainer for a budget of active training time. Linux, Python 3.10+, Godot 4.8."""
import argparse
import fcntl
import hashlib
import json
import math
import os
from pathlib import Path
import subprocess
import tempfile
import time

PROJECT = Path(__file__).resolve().parents[1]
NET = PROJECT / 'ai/net.json'
WORKERS = 2
ENGINE = os.environ.get('GODOT', 'godot')
RUN = [ENGINE, '--headless', '--fixed-fps', '60', '-s', 'tools/train_nn.gd', '--']
SHAPE = [40, 32, 16, 14]


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def publish(path, data):
    tmp = path.with_suffix('.tmp')
    tmp.write_text(json.dumps(data, allow_nan=False, separators=(',', ':')) + '\n')
    tmp.replace(path)


def read(path):
    data = json.loads(path.read_text())
    net = data['net']
    if net['sizes'] != SHAPE or data['meta']['level'] != 'ai':
        raise ValueError('Not the AI checkpoint')
    for key in ('w', 'b'):
        if len(net[key]) != len(SHAPE) - 1:
            raise ValueError('Bad layer count')
        for a, b, row in zip(SHAPE, SHAPE[1:], net[key]):
            if len(row) != (a * b if key == 'w' else b) or any(not math.isfinite(v) or abs(v) > 8 for v in row):
                raise ValueError('Invalid weights')
    return data


def run_batch(dest, checkpoint, count, prev, index):
    rate = .002 / math.sqrt(1 + prev / 50000)
    with tempfile.TemporaryDirectory(dir=dest) as work:
        common = RUN + [f'rounds={count}', f'workers={WORKERS}', f'sync={work}', 'sync_every=100',
                        'diff=2', 'train_diff=1', 'vary', 'fast', 'level=ai', f'start_from={checkpoint}',
                        f'prev_rounds={prev}', f'seed={819127 + index * 104729}', f'lr={rate:.10f}']
        procs, logs = [], []
        active = 0.
        try:
            for k in range(WORKERS):
                env = dict(os.environ, XDG_DATA_HOME=str(dest / f'profiles/{k}'))
                logs.append(dest / f'worker-{k}.log')
                with logs[k].open('w') as stream:
                    args = common + [f'worker={k}', f'out={work}/out{k}.json']
                    procs.append(subprocess.Popen(args, env=env, stdout=stream, stderr=subprocess.STDOUT, cwd=PROJECT))
            created = last = time.monotonic()
            started = False
            while any(p.poll() is None for p in procs):
                if any(p.poll() not in (None, 0) for p in procs):
                    raise RuntimeError('Trainer exited early')
                now = time.monotonic()
                if started:
                    # Long host suspensions and downtime between processes are not training.
                    if now - last < 2:
                        active += now - last
                else:
                    started = all('TRAIN BEGIN' in log.read_text() for log in logs)
                if active > max(180, count * 1.25) or (not started and now - created > 30):
                    raise RuntimeError('Trainer stalled')
                last = now
                time.sleep(.1)
            for k, (p, log) in enumerate(zip(procs, logs)):
                txt = log.read_text()
                marker = 'TRAIN DONE' if k == 0 else f'WORKER {k} DONE'
                if p.returncode or 'ERROR:' in txt or marker not in txt:
                    raise RuntimeError(f'Check {log}')
            result = read(Path(work) / 'out0.json')
            if result['meta']['rounds'] != prev + count or active <= 0:
                raise RuntimeError('Invalid round or time accounting')
            return result, active
        finally:
            for p in procs:
                if p.poll() is None:
                    p.terminate()
                    try:
                        p.wait(timeout=4)
                    except subprocess.TimeoutExpired:
                        p.kill()
                        p.wait()


def train(dest, hours, base):
    dest.mkdir(parents=True, exist_ok=True)
    mutex = (dest / 'train.lock').open('a')
    fcntl.flock(mutex, fcntl.LOCK_EX | fcntl.LOCK_NB)
    checkpoint = dest / 'latest.json'
    if base in (checkpoint, dest / 'final.json'):
        raise ValueError('The baseline must be separate from the output files')
    source = checkpoint if checkpoint.exists() else base
    model = read(source)
    m = model['meta']
    origin = read(base)['meta']['rounds']
    base_hash = sha(base)
    stats = m.get('timed', {}) if checkpoint.exists() else {}
    if checkpoint.exists() and (not stats or stats['source_sha256'] != base_hash
                                or stats['target_seconds'] != hours * 3600):
        raise ValueError('Wrong source model or time target for resume')
    active, index = stats.get('active_seconds', 0.), stats.get('batches', 0)
    started = stats.get('started_utc', time.strftime('%FT%TZ', time.gmtime()))
    print('Resume', m['rounds'], active, started, flush=True)
    while active < hours * 3600:
        if (dest / 'STOP').exists():
            return
        prev = m['rounds']
        left = hours * 3600 - active
        speed = (prev - origin) / active if active else 5.
        count = min(1200 if index else 200, max(2, 2 * int(left * speed * .97 / 2)))
        model, duration = run_batch(dest, source, count, prev, index)
        if model['net']['samples'] <= m['samples']:
            raise RuntimeError('No training samples')
        m = model['meta']
        active += duration
        index += 1
        m.update(prev_rounds=origin, trained_rounds=prev + count - origin,
                 timed=dict(source_sha256=base_hash, target_seconds=hours * 3600, active_seconds=active,
                            batches=index, started_utc=started, saved_utc=time.strftime('%FT%TZ', time.gmtime())))
        publish(checkpoint, model)
        source = checkpoint
        if index == 1 or int(active // 1800) > int((active - duration)//1800):
            publish(dest / f'net-{index:04d}.json', model)
        row = dict(batch=index, seconds=round(active, 3), rounds=m['rounds'], added=m['trained_rounds'],
                   samples=m['samples'], saved=m['timed']['saved_utc'], checkpoint_sha256=sha(checkpoint))
        with (dest / 'progress.jsonl').open('a') as fp:
            print(json.dumps(row), file=fp)
        print(row, flush=True)
    publish(dest / 'final.json', read(checkpoint))
    print('TRAINING COMPLETE', m['rounds'], active, flush=True)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('dir', type=Path)
    parser.add_argument('--base', type=Path, default=NET, help='AI checkpoint to train from')
    parser.add_argument('--hours', type=float, default=8)
    args = parser.parse_args()
    if not math.isfinite(args.hours) or args.hours <= 0:
        parser.error('Positive duration required')
    train(args.dir.resolve(), args.hours, args.base.resolve())
