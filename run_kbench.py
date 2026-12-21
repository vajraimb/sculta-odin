import subprocess, sys, csv, statistics as st, os
os.chdir("/workspace/scult-odin")
KB = {
 "rust-forma": ["kbench/target/release/kbench", "forma"],
 "rust-port": ["kbench/target/release/kbench", "port"],
 "odin-speed": ["kbench-odin/kbench-odin-speed", "odin"],
 "odin-aggressive": ["kbench-odin/kbench-odin-aggressive", "odin"],
}
extra = sys.argv[1:]  # e.g. varied
rounds = 10
rows = []
names = list(KB)
for test in ["geometry", "memory", "file"]:
    samples = {n: [] for n in names}
    for rnd in range(rounds + 1):  # first pass = warm-up
        order = names[rnd % len(names):] + names[:rnd % len(names)]
        for n in order:
            exe, var = KB[n]
            out = subprocess.check_output([exe, "bench", var, test, "1", *extra], text=True)
            for line in out.strip().splitlines():
                f = line.split(",")
                if rnd > 0:
                    samples[n].append(float(f[4]))
                    rows.append([test, n, rnd, f[3], f[4], f[5], " ".join(extra)])
    print(f"== test={test} {' '.join(extra)}")
    base_port = st.median(samples["rust-port"]); base_forma = st.median(samples["rust-forma"])
    for n in names:
        v = samples[n]
        med = st.median(v)
        print(f"{n:16s} median {med:9.3f} ms  min {min(v):9.3f}  avg {st.mean(v):9.3f}  max {max(v):9.3f}   vs rust-port {base_port/med:6.2f}x   vs forma {base_forma/med:6.2f}x")
with open("results-kbench%s.csv" % ("-"+"-".join(extra) if extra else ""), "w", newline="") as fh:
    w = csv.writer(fh); w.writerow(["test","variant","round","objects","ms","bytes","opts"]); w.writerows(rows)
