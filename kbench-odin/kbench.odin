package main

// Odin version of the reconstructed box-kernel benchmark (see ../kbench/src/main.rs).
// variant "odin": Sculta Rattle's corners/solid algorithm writing into fixed arrays.
// usage: kbench bench odin <geometry|memory|file> <rounds> [varied] [local]
//        kbench dump odin <geometry|memory|file> [varied]

import "core:fmt"
import "core:os"
import "core:strconv"
import "core:time"
import "core:slice"

Point :: struct { x, y, z: f64 }

BoxArrays :: struct {
	v: [8][3]f64,
	f: [6][4]u32,
}

GROUPS := [6]string{"top", "bottom", "front", "back", "left", "right"}

corners :: proc(width, depth, z: f64) -> [4]Point {
	x := width * 0.5
	y := depth * 0.5
	return [4]Point{{-x, -y, z}, {x, -y, z}, {x, y, z}, {-x, y, z}}
}

odin_box :: proc(w, d, h: f64) -> BoxArrays {
	bottom := corners(w, d, -h * 0.5)
	top := corners(w, d, h * 0.5)
	b: BoxArrays
	i := 0
	for ring in ([2][4]Point{bottom, top}) {
		for p in ring {
			b.v[i] = {p.x, p.y, p.z}
			i += 1
		}
	}
	b.f = {{5, 6, 7, 8}, {1, 4, 3, 2}, {1, 2, 6, 5}, {3, 4, 8, 7}, {4, 1, 5, 8}, {2, 3, 7, 6}}
	return b
}

// Output sink: memory buffer or 64 KiB buffered file.
Sink :: struct {
	buf:  [dynamic]u8,
	file: ^os.File,
	flen: int,
	fbuf: [65536]u8,
	to_file: bool,
}

sink_put :: proc(s: ^Sink, data: []u8) {
	if !s.to_file {
		append(&s.buf, ..data)
		return
	}
	if s.flen + len(data) > len(s.fbuf) {
		sink_flush(s)
		if len(data) >= len(s.fbuf) {
			os.write(s.file, data)
			return
		}
	}
	copy(s.fbuf[s.flen:], data)
	s.flen += len(data)
}

sink_flush :: proc(s: ^Sink) {
	if s.to_file && s.flen > 0 {
		os.write(s.file, s.fbuf[:s.flen])
		s.flen = 0
	}
}

put_str :: proc(s: ^Sink, str: string) { sink_put(s, transmute([]u8)str) }

put_f64 :: proc(s: ^Sink, v: f64) {
	b: [400]u8
	put_str(s, strconv.write_float(b[:], v, 'f', -1, 64, {}))
}

put_u32 :: proc(s: ^Sink, v: u32) {
	b: [16]u8
	put_str(s, strconv.write_uint(b[:], u64(v), 10))
}

write_record :: proc(s: ^Sink, b: ^BoxArrays, base: u32) {
	for p in b.v {
		put_str(s, "v ")
		put_f64(s, p[0]); put_str(s, " ")
		put_f64(s, p[1]); put_str(s, " ")
		put_f64(s, p[2]); put_str(s, "\n")
	}
	for f, g in b.f {
		put_str(s, "g "); put_str(s, GROUPS[g]); put_str(s, "\n")
		put_str(s, "f ")
		put_u32(s, f[0] + base); put_str(s, " ")
		put_u32(s, f[1] + base); put_str(s, " ")
		put_u32(s, f[2] + base); put_str(s, " ")
		put_u32(s, f[3] + base); put_str(s, "\n")
	}
}

dims :: proc(i: int, varied: bool) -> (f64, f64, f64) {
	if !varied { return 40.0, 24.0, 12.0 }
	k := f64(i % 1000)
	return 40.0 + k * 0.125, 24.0 + math_mod(k * 7.0, 50.0) * 0.25, 12.0 + math_mod(k * 3.0, 30.0) * 0.5
}

math_mod :: proc(a, b: f64) -> f64 {
	// Rust f64 % (truncated remainder)
	return a - b * f64(i64(a / b))
}

has :: proc(args: []string, s: string) -> bool {
	return slice.contains(args, s)
}

main :: proc() {
	args := os.args
	if len(args) < 4 { fmt.eprintln("usage"); os.exit(1) }
	dump := args[1] == "dump"
	test := args[3]
	varied := has(args, "varied")
	local := has(args, "local")
	n := 500_000 if test == "geometry" else 30_000

	if dump {
		s: Sink
		sum := 0.0
		for i in 0 ..< n {
			w, d, h := dims(i, varied)
			b := odin_box(black_box(w), black_box(d), black_box(h))
			if test == "geometry" {
				for p in b.v { for c in p { sum += c } }
				for f in b.f { for c in f { sum += f64(c) } }
			} else {
				write_record(&s, &b, u32(8 * i))
			}
		}
		if test == "geometry" {
			fmt.printfln("checksum %.0f", sum)
		} else {
			os.write(os.stdout, s.buf[:])
		}
		return
	}

	rounds, _ := strconv.parse_int(args[4])
	for r in 0 ..= rounds {
		start := time.tick_now()
		size := 0
		switch test {
		case "geometry":
			ring: [16]BoxArrays
			chk := 0.0
			for i in 0 ..< n {
				w, d, h := dims(i, varied)
				b := odin_box(black_box(w), black_box(d), black_box(h))
				chk += b.v[6][0] + b.v[0][2] + f64(b.f[3][2])
				slot := black_box_int(i & 15)
				ring[slot] = b
			}
			black_box_ptr(&ring)
			black_box(chk)
			if os.get_env("SHOW", context.allocator) != "" { fmt.eprintln("chk", chk, ring[0].v[6][0]) }
		case "memory", "file":
			s: Sink
			path := ""
			if test == "file" {
				s.to_file = true
				path = fmt.tprintf("/tmp/kbench-odin-%d.obj", os.get_pid())
				f, err := os.open(path, os.O_WRONLY | os.O_CREATE | os.O_TRUNC)
				if err != nil { fmt.eprintln("open failed"); os.exit(1) }
				s.file = f
			} else {
				s.buf = make([dynamic]u8, 0, 64)
			}
			for i in 0 ..< n {
				w, d, h := dims(i, varied)
				b := odin_box(black_box(w), black_box(d), black_box(h))
				base := u32(0) if local else u32(8 * i)
				write_record(&s, &b, base)
			}
			if test == "file" {
				sink_flush(&s)
				os.close(s.file)
			}
			if test == "memory" {
				size = len(s.buf)
				black_box_ptr(&s)
			} else {
				sz, _ := os.file_size(s.file)
				size = int(sz)
			}
			delete(s.buf)
		}
		ms := time.duration_milliseconds(time.tick_since(start))
		if r > 0 {
			fmt.printfln("%s,odin,%d,%d,%.6f,%d", test, r, n, ms, size)
		}
	}
}

black_box :: #force_inline proc "contextless" (x: f64) -> f64 {
	y := x
	intrinsics.volatile_store(&y, x)
	return intrinsics.volatile_load(&y)
}

black_box_ptr :: #force_inline proc "contextless" (p: ^$T) {
	q := p
	intrinsics.volatile_store(&q, p)
}

import "base:intrinsics"

black_box_int :: #force_inline proc "contextless" (x: int) -> int {
	y := x
	intrinsics.volatile_store(&y, x)
	return intrinsics.volatile_load(&y)
}
