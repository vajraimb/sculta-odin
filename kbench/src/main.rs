// Reconstructed box-kernel benchmark, modelled on the method described in
// sculta-rattle README ("Box benchmarks"): the original Forma make_box (variant "forma")
// vs Sculta Rattle's solid/corners writing 8 vertices + 6 faces into fixed arrays (variant "port").
// Tests: geometry = 500k boxes into arrays; memory = format 30k OBJ records in memory;
// file = format + write 30k OBJ records to one file (64 KiB buffer, flush, no fsync).
use std::hint::black_box;
use std::io::{BufWriter, Write};
use std::time::Instant;

#[derive(Clone, Copy)]
struct Point { x: f64, y: f64, z: f64 }

// Fixed-size array layout shared by both variants.
#[derive(Clone, Copy)]
struct BoxArrays {
    v: [[f64; 3]; 8],
    f: [[u32; 4]; 6],
}
const GROUPS: [&str; 6] = ["top", "bottom", "front", "back", "left", "right"];

// ---- port: Sculta Rattle src/main.rt corners/solid, adapted to arrays ----
fn corners(width: f64, depth: f64, z: f64) -> [Point; 4] {
    let x = width * 0.5;
    let y = depth * 0.5;
    [
        Point { x: -x, y: -y, z },
        Point { x, y: -y, z },
        Point { x, y, z },
        Point { x: -x, y, z },
    ]
}

fn port_box(w: f64, d: f64, h: f64) -> BoxArrays {
    let bottom = corners(w, d, -h * 0.5);
    let top = corners(w, d, h * 0.5);
    let mut b = BoxArrays { v: [[0.0; 3]; 8], f: [[0; 4]; 6] };
    let mut i = 0;
    for ring in [bottom, top] {
        for p in ring {
            b.v[i] = [p.x, p.y, p.z];
            i += 1;
        }
    }
    b.f = [[5, 6, 7, 8], [1, 4, 3, 2], [1, 2, 6, 5], [3, 4, 8, 7], [4, 1, 5, 8], [2, 3, 7, 6]];
    b
}

// ---- forma: original make_box builds a PolyMesh; convert it to the same arrays ----
fn forma_box(w: f64, d: f64, h: f64) -> BoxArrays {
    let m = forma_core::primitives::make_box(w, d, h, 1);
    let mut b = BoxArrays { v: [[0.0; 3]; 8], f: [[0; 4]; 6] };
    for (i, p) in m.verts.iter().enumerate() {
        b.v[i] = [p.x, p.y, p.z];
    }
    for (i, f) in m.faces.iter().enumerate() {
        for (j, &vi) in f.verts.iter().enumerate() {
            b.f[i][j] = vi as u32 + 1;
        }
    }
    b
}



// OBJ record exactly as the Sculta Rattle CLI writes it (groups + shortest float text).
fn write_record<W: Write>(out: &mut W, b: &BoxArrays, base: u32) {
    for p in &b.v {
        writeln!(out, "v {} {} {}", p[0], p[1], p[2]).unwrap();
    }
    for (g, f) in b.f.iter().enumerate() {
        writeln!(out, "g {}", GROUPS[g]).unwrap();
        writeln!(out, "f {} {} {} {}", f[0] + base, f[1] + base, f[2] + base, f[3] + base).unwrap();
    }
}

fn dims(i: usize, varied: bool) -> (f64, f64, f64) {
    if !varied { return (40.0, 24.0, 12.0); }
    let k = (i % 1000) as f64;
    (40.0 + k * 0.125, 24.0 + (k * 7.0) % 50.0 * 0.25, 12.0 + (k * 3.0) % 30.0 * 0.5)
}

fn run<const FORMA: bool>(variant: &str, test: &str, rounds: usize, varied: bool, local: bool) -> (Vec<f64>, usize) {
    let mut times = Vec::new();
    let mut size = 0usize;
    let n = if test == "geometry" { 500_000 } else { 30_000 };
    for r in 0..=rounds {
        let start = Instant::now();
        match test {
            "geometry" => {
                let mut ring = [BoxArrays { v: [[0.0; 3]; 8], f: [[0; 4]; 6] }; 16];
                let mut chk = 0.0f64;
                for i in 0..n {
                    let (w, d, h) = dims(i, varied);
                    let b = if FORMA { forma_box(black_box(w), black_box(d), black_box(h)) } else { port_box(black_box(w), black_box(d), black_box(h)) };
                    chk += b.v[6][0] + b.v[0][2] + b.f[3][2] as f64;
                    let slot = black_box(i & 15);
                    ring[slot] = b;
                }
                black_box(&ring);
                black_box(chk);
                size = 0;
            }
            "memory" => {
                let mut out: Vec<u8> = Vec::new();
                for i in 0..n {
                    let (w, d, h) = dims(i, varied);
                    let b = if FORMA { forma_box(black_box(w), black_box(d), black_box(h)) } else { port_box(black_box(w), black_box(d), black_box(h)) };
                    let base = if local { 0 } else { (8 * i) as u32 };
                    write_record(&mut out, &b, base);
                }
                size = out.len();
                black_box(&out);
            }
            "file" => {
                let path = format!("/tmp/kbench-{}-{}.obj", variant, std::process::id());
                let f = std::fs::File::create(&path).unwrap();
                let mut out = BufWriter::with_capacity(65536, f);
                for i in 0..n {
                    let (w, d, h) = dims(i, varied);
                    let b = if FORMA { forma_box(black_box(w), black_box(d), black_box(h)) } else { port_box(black_box(w), black_box(d), black_box(h)) };
                    let base = if local { 0 } else { (8 * i) as u32 };
                    write_record(&mut out, &b, base);
                }
                out.flush().unwrap();
                size = std::fs::metadata(&path).unwrap().len() as usize;
            }
            _ => panic!("unknown test"),
        }
        let ms = start.elapsed().as_secs_f64() * 1e3;
        if r > 0 { times.push(ms); }
    }
    (times, size)
}

fn main() {
    let a: Vec<String> = std::env::args().collect();
    if a.len() >= 4 && a[1] == "dump" {
        // dump <variant> <geometry|memory|file> [varied]
        let varied = a.get(4).map(|s| s == "varied").unwrap_or(false);
        let n = if a[3] == "geometry" { 500_000 } else { 30_000 };
        let mut out: Vec<u8> = Vec::new();
        let mut sum = 0.0f64;
        for i in 0..n {
            let (w, d, h) = dims(i, varied);
            let b = if a[2] == "forma" { forma_box(w, d, h) } else { port_box(w, d, h) };
            if a[3] == "geometry" {
                for p in &b.v { for c in p { sum += c; } }
                for f in &b.f { for c in f { sum += *c as f64; } }
            } else {
                write_record(&mut out, &b, (8 * i) as u32);
            }
        }
        if a[3] == "geometry" { println!("checksum {}", sum); } else { std::io::stdout().write_all(&out).unwrap(); }
        return;
    }
    // bench <variant> <test> <rounds> [varied] [local]
    let variant = a[2].clone();
    let test = a[3].clone();
    let rounds: usize = a[4].parse().expect(&format!("bad rounds {:?}", a));
    let varied = a.iter().any(|s| s == "varied");
    let local = a.iter().any(|s| s == "local");
    let n = if test == "geometry" { 500_000 } else { 30_000 };
    let (times, size) = if variant == "forma" {
        run::<true>(&variant, &test, rounds, varied, local)
    } else {
        run::<false>(&variant, &test, rounds, varied, local)
    };
    for (i, t) in times.iter().enumerate() {
        println!("{},{},{},{},{:.6},{}", test, variant, i + 1, n, t, size);
    }
}
