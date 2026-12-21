import subprocess, sys, time, statistics as st, os, csv
os.chdir("/workspace/scult-odin")
B = {
 "rust-O(default make)": "sculta-rattle/build/sculta-rattle",
 "rust-O3": "sculta-rattle/build/sculta-rattle-o3",
 "rust-O3-native": "sculta-rattle/build/sculta-rattle-o3-native",
 "odin-speed": "odin-cli/sculta-odin-speed",
 "odin-aggressive": "odin-cli/sculta-odin-aggressive",
}
CASES = [
    ("box", ["box", "40", "24", "12"]),
    ("frustum", ["frustum", "40", "30", "16", "10", "20"]),
    ("cyl", ["cyl", "5", "10", "64"]),
    ("pipe", ["pipe", "12", "9", "30", "96"]),
    ("sphere", ["sphere", "5", "64", "32"]),
    ("torus", ["torus", "8", "2", "64", "32"]),
    ("sphere-big", ["sphere", "5", "1024", "512"]),
    ("torus-big", ["torus", "8", "2", "2048", "1024"]),
]
rounds = int(sys.argv[1]) if len(sys.argv) > 1 else 100
names = list(B)
rows = []
for cname, args in CASES:
    ref = subprocess.check_output([B[names[0]], *args])
    for n in names:
        assert subprocess.check_output([B[n], *args]) == ref, (cname, n)
    samples = {n: [] for n in names}
    for i in range(rounds + 1):
        order = names[i % len(names):] + names[:i % len(names)]
        if (i // len(names)) % 2: order = order[::-1]
        for n in order:
            t0 = time.perf_counter_ns()
            out = subprocess.check_output([B[n], *args])
            ms = (time.perf_counter_ns() - t0) / 1e6
            assert out == ref
            if i: samples[n].append(ms); rows.append([cname, n, i, ms, len(out)])
    print(f"== {cname} ({len(ref)} bytes stdout, identical across all builds), {rounds} rounds, end-to-end ms incl. process startup")
    base = st.median(samples[names[0]])
    for n in names:
        v = samples[n]
        print(f"{n:20s} median {st.median(v):8.4f}  min {min(v):8.4f}  avg {st.mean(v):8.4f}   speedup vs rust-O {base/st.median(v):5.2f}x")
with open("results-cli.csv", "w", newline="") as fh:
    w = csv.writer(fh); w.writerow(["case","variant","round","ms","bytes"]); w.writerows(rows)
