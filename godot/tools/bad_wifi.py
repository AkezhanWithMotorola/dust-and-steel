#!/usr/bin/env python3
"""UDP relay that makes the loopback behave like a home Wi-Fi: python3 tools/bad_wifi.py LISTEN TARGET PROFILE
Profiles: good (3 ms, little jitter), wifi (12 ms, jitter 15 ms, 1 % loss, a 60-140 ms stall every 2 s or so),
bad (35 ms, jitter 40 ms, 6 % loss, stalls every second). Delays are one way. Used by tools/net_bench.gd."""
import heapq, random, select, socket, sys, time
listen, target, prof = int(sys.argv[1]), int(sys.argv[2]), sys.argv[3]
DELAY, JIT, LOSS, STALL = {"good": (.003, .002, 0, 0), "wifi": (.012, .015, .01, 2.0), "bad": (.035, .04, .06, 1.0)}[prof]
random.seed(7)
a = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); a.bind(("127.0.0.1", listen))
b = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); b.bind(("127.0.0.1", 0))
guest, q, n = None, [], 0
last = [0.0, 0.0]
until = [0.0, 0.0]                       # a stalled direction holds its packets and then releases them in a burst
nxt = [time.time() + 1, time.time() + 1.5]
while True:
    now = time.time()
    while q and q[0][0] <= now:
        _, _, s, data, to = heapq.heappop(q)
        try: s.sendto(data, to)
        except OSError: pass
    r, _, _ = select.select([a, b], [], [], max(0, min(.05, q[0][0] - now)) if q else .05)
    now = time.time()
    for s in r:
        try: data, src = s.recvfrom(65536)
        except OSError: continue
        d = 0 if s is a else 1
        if s is a: guest = src
        elif guest is None: continue
        if STALL and now > nxt[d]:
            until[d] = now + random.uniform(.06, .14); nxt[d] = now + random.expovariate(1 / STALL) + .3
        if random.random() < LOSS: continue
        at = last[d] = max(now + DELAY + random.random() * JIT, until[d], last[d])   # Wi-Fi keeps the order
        n += 1
        heapq.heappush(q, (at, n, b if s is a else a, data, ("127.0.0.1", target) if s is a else guest))
