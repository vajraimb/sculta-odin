package main

// Odin port of Sculta Rattle 0.1.0 src/main.rt (GPL-3.0-or-later, ShuaixinHuang).
// Box geometry adapted from Forma's make_box; see upstream NOTICE.md.

import "core:fmt"
import "core:math"
import "core:os"
import "core:strconv"
import "core:strings"

Point :: struct { x, y, z: f64 }
RZ :: struct { r, z: f64 }
XYZ :: struct { x, y, z: f64 }
SC :: struct { s, c: f64 }

corners :: proc(width, depth, z: f64) -> [4]Point {
	x := width * 0.5
	y := depth * 0.5
	return [4]Point{{-x, -y, z}, {x, -y, z}, {x, y, z}, {-x, y, z}}
}

// Buffered stdout writer (64 KiB, like Rust's BufWriter::with_capacity(65536, stdout)).
Mesh :: struct {
	buf:  [65536]u8,
	len:  int,
	next: int,
}

mesh_init :: proc(m: ^Mesh) {
	m.len = 0
	m.next = 1
}

flush :: proc(m: ^Mesh) {
	if m.len > 0 {
		os.write(os.stdout, m.buf[:m.len])
		m.len = 0
	}
}

put :: proc(m: ^Mesh, s: string) {
	if m.len + len(s) > len(m.buf) {
		flush(m)
		if len(s) >= len(m.buf) {
			os.write_string(os.stdout, s)
			return
		}
	}
	copy(m.buf[m.len:], s)
	m.len += len(s)
}

put_int :: proc(m: ^Mesh, v: int) {
	b: [24]u8
	put(m, strconv.write_int(b[:], i64(v), 10))
}

// Rust's Display for f64: shortest round-trip decimal, never exponent notation.
put_f64 :: proc(m: ^Mesh, v: f64) {
	b: [400]u8
	put(m, strconv.write_float(b[:], v, 'f', -1, 64, {}))
}

vertex :: proc(m: ^Mesh, x, y, z: f64) {
	put(m, "v ")
	put_f64(m, x)
	put(m, " ")
	put_f64(m, y)
	put(m, " ")
	put_f64(m, z)
	put(m, "\n")
	m.next += 1
}

group :: proc(m: ^Mesh, name: string) {
	put(m, "g ")
	put(m, name)
	put(m, "\n")
}

quad :: proc(m: ^Mesh, a, b, c, d: int) {
	put(m, "f ")
	put_int(m, a)
	put(m, " ")
	put_int(m, b)
	put(m, " ")
	put_int(m, c)
	put(m, " ")
	put_int(m, d)
	put(m, "\n")
}

tri :: proc(m: ^Mesh, a, b, c: int) {
	put(m, "f ")
	put_int(m, a)
	put(m, " ")
	put_int(m, b)
	put(m, " ")
	put_int(m, c)
	put(m, "\n")
}

bridge :: proc(m: ^Mesh, a, b, n: int, lower_pole, upper_pole: bool) {
	for i in 0 ..< n {
		q := (i + 1) % n
		if lower_pole {
			tri(m, a, b + q, b + i)
		} else if upper_pole {
			tri(m, a + i, a + q, b)
		} else {
			quad(m, a + i, a + q, b + q, b + i)
		}
	}
}

usage :: proc() -> ! {
	fmt.eprintln("Usage: sculta-rattle box WIDTH DEPTH HEIGHT")
	fmt.eprintln("       sculta-rattle frustum BASE_X BASE_Y TOP_X TOP_Y HEIGHT")
	fmt.eprintln("       cyl R H N | cone BASE_R TOP_R H N | pipe OUTER INNER H N")
	fmt.eprintln("       sphere R U V | torus MAJOR MINOR U V | revolve N R0 Z0 R1 Z1 ...")
	fmt.eprintln("       extrude H X Y ... | sweep X Y ... -- DX DY Z ...")
	fmt.eprintln("       Use @tolerance for arc segments")
	fmt.eprintln("Dimensions must be finite numbers greater than 1e-9.")
	os.exit(2)
}

budget :: proc(rings, n: int) {
	if rings > 8_388_608 / n { usage() }
}

solid :: proc(bottom_x, bottom_y, top_x, top_y, height: f64) {
	mesh: Mesh
	mesh_init(&mesh)
	bottom := corners(bottom_x, bottom_y, -height * 0.5)
	top := corners(top_x, top_y, height * 0.5)
	for ring in ([2][4]Point{bottom, top}) {
		for point in ring {
			vertex(&mesh, point.x, point.y, point.z)
		}
	}
	Face :: struct { name: string, a, b, c, d: int }
	faces := [6]Face {
		{"top", 5, 6, 7, 8},
		{"bottom", 1, 4, 3, 2},
		{"front", 1, 2, 6, 5},
		{"back", 3, 4, 8, 7},
		{"left", 4, 1, 5, 8},
		{"right", 2, 3, 7, 6},
	}
	for f in faces {
		group(&mesh, f.name)
		quad(&mesh, f.a, f.b, f.c, f.d)
	}
	flush(&mesh)
}

spin :: proc(profile: []RZ, n: int, closed: bool) {
	budget(len(profile), n)
	mesh: Mesh
	mesh_init(&mesh)
	starts := make([dynamic]int, 0, len(profile))
	defer delete(starts)
	circle := make([dynamic]SC, 0, n)
	defer delete(circle)
	for i in 0 ..< n {
		a := math.TAU * f64(i) / f64(n)
		append(&circle, SC{math.sin(a), math.cos(a)})
	}
	for p in profile {
		append(&starts, mesh.next)
		if p.r == 0.0 {
			vertex(&mesh, 0.0, 0.0, p.z)
		} else {
			for sc in circle {
				vertex(&mesh, p.r * sc.c, p.r * sc.s, p.z)
			}
		}
	}
	count := len(profile)
	for k in 0 ..< count {
		j := (k + 1) % count
		if j == 0 && !closed { break }
		a, b := starts[k], starts[j]
		r, z := profile[k].r, profile[k].z
		t, h := profile[j].r, profile[j].z
		g: string
		if z == h {
			g = "top" if r > t else "bottom"
		} else if closed && count == 4 && z > h && r == t {
			g = "inner"
		} else {
			g = "side"
		}
		group(&mesh, g)
		bridge(&mesh, a, b, n, r == 0.0, t == 0.0)
	}
	flush(&mesh)
}

// Rust's str::parse::<f64> grammar: [+-]? (digits [. digits?] | . digits) [e [+-]? digits]
// plus inf/infinity/nan (case-insensitive). Underscores are not allowed.
rust_float_syntax_ok :: proc(s: string) -> bool {
	if len(s) == 0 { return false }
	i := 0
	if s[i] == '+' || s[i] == '-' { i += 1 }
	rest := s[i:]
	low := strings.to_lower(rest, context.temp_allocator)
	if low == "inf" || low == "infinity" || low == "nan" { return true }
	digits := 0
	for i < len(s) && s[i] >= '0' && s[i] <= '9' { i += 1; digits += 1 }
	if i < len(s) && s[i] == '.' {
		i += 1
		for i < len(s) && s[i] >= '0' && s[i] <= '9' { i += 1; digits += 1 }
	}
	if digits == 0 { return false }
	if i < len(s) && (s[i] == 'e' || s[i] == 'E') {
		i += 1
		if i < len(s) && (s[i] == '+' || s[i] == '-') { i += 1 }
		ed := 0
		for i < len(s) && s[i] >= '0' && s[i] <= '9' { i += 1; ed += 1 }
		if ed == 0 { return false }
	}
	return i == len(s)
}

number :: proc(s: string) -> f64 {
	if !rust_float_syntax_ok(s) { usage() }
	v, ok := strconv.parse_f64(s)
	if !ok || math.is_nan(v) || math.is_inf(v) { usage() }
	return v
}

positive :: proc(s: string) -> f64 {
	v := number(s)
	if v <= 1e-9 { usage() }
	return v
}

// Rust usize parse: optional '+', then decimal digits only.
parse_usize :: proc(s: string) -> (int, bool) {
	t := s
	if len(t) > 0 && t[0] == '+' { t = t[1:] }
	if len(t) == 0 { return 0, false }
	v := 0
	for k in 0 ..< len(t) {
		c := t[k]
		if c < '0' || c > '9' { return 0, false }
		d := int(c - '0')
		if v > (max(int) - d) / 10 { return 0, false }
		v = v * 10 + d
	}
	return v, true
}

clamp :: proc(v, lo, hi: int) -> int {
	return min(max(v, lo), hi)
}

segments :: proc(s: string, min_n: int, radius: f64, half: bool) -> int {
	max_n := 2048 if half else 4096
	if strings.has_prefix(s, "@") {
		tolerance := number(s[1:])
		if tolerance <= 0.0 { usage() }
		angle := math.asin(math.sqrt(min(0.5 * (tolerance / radius), 1.0)))
		span := math.PI if half else math.TAU
		required := int(math.ceil(span / (4.0 * angle)))
		if required > max_n {
			fmt.eprintf("Chord tolerance requires more than %d segments\n", max_n)
			usage()
		}
		return max(required, min_n)
	}
	v, ok := parse_usize(s)
	if !ok { usage() }
	return clamp(v, min_n, max_n)
}

curved :: proc(args: []string) {
	p := make([dynamic]RZ)
	defer delete(p)
	cmd := args[1]
	switch cmd {
	case "cyl", "cylinder", "cone":
		cone := cmd == "cone"
		k := 4 if cone else 3
		if len(args) != k + 2 { usage() }
		a := number(args[2])
		b := number(args[3]) if cone else a
		z := positive(args[k]) * 0.5
		if a < 0.0 || b < 0.0 || max(a, b) <= 1e-9 { usage() }
		append(&p, RZ{0.0, -z})
		if a > 1e-9 { append(&p, RZ{a, -z}) }
		if b > 1e-9 { append(&p, RZ{b, z}) }
		append(&p, RZ{0.0, z})
		spin(p[:], segments(args[k + 1], 3, max(a, b), false), false)
	case "pipe":
		if len(args) != 6 { usage() }
		a := positive(args[2])
		b := positive(args[3])
		z := positive(args[4]) * 0.5
		if b <= 1e-6 || b >= a - 1e-6 || z <= 5e-7 { usage() }
		prof := [4]RZ{{a, -z}, {a, z}, {b, z}, {b, -z}}
		spin(prof[:], segments(args[5], 6, a, false), true)
	case "sphere":
		if len(args) != 5 { usage() }
		r := positive(args[2])
		m := segments(args[4], 3, r, true)
		append(&p, RZ{0.0, -r})
		for i in 1 ..< m {
			a := math.PI * f64(i) / f64(m)
			append(&p, RZ{r * math.sin(a), -r * math.cos(a)})
		}
		append(&p, RZ{0.0, r})
		spin(p[:], segments(args[3], 4, r, false), false)
	case "torus":
		if len(args) != 6 { usage() }
		a := positive(args[2])
		b := positive(args[3])
		if a <= b || math.is_nan(a + b) || math.is_inf(a + b) || a + b == a { usage() }
		m := segments(args[5], 4, b, false)
		for i in 0 ..< m {
			angle := math.TAU * f64(i) / f64(m)
			append(&p, RZ{a + b * math.cos(angle), b * math.sin(angle)})
		}
		spin(p[:], segments(args[4], 6, a + b, false), true)
	case "revolve":
		if len(args) < 7 || len(args) % 2 == 0 { usage() }
		radius := 0.0
		last := number(args[4])
		append(&p, RZ{0.0, last})
		rest := args[3:]
		for k := 0; k + 1 < len(rest); k += 2 {
			r := positive(rest[k])
			radius = max(radius, r)
			z := number(rest[k + 1])
			if len(p) > 1 && z <= last { usage() }
			append(&p, RZ{r, z})
			last = z
		}
		append(&p, RZ{0.0, last})
		spin(p[:], segments(args[2], 6, radius, false), false)
	case:
		usage()
	}
}

sweep :: proc(args: []string) {
	path := make([dynamic]XYZ)
	defer delete(path)
	section: []string
	if args[1] == "extrude" {
		if len(args) < 9 { usage() }
		h := positive(args[2])
		append(&path, XYZ{0.0, 0.0, 0.0})
		append(&path, XYZ{0.0, 0.0, h})
		section = args[3:]
	} else {
		split := -1
		for a, i in args {
			if a == "--" { split = i; break }
		}
		if split < 0 { usage() }
		stations := args[split + 1:]
		if len(stations) < 6 || len(stations) % 3 != 0 { usage() }
		last := math.inf_f64(-1)
		for k := 0; k + 2 < len(stations); k += 3 {
			z := number(stations[k + 2])
			if z <= last { usage() }
			append(&path, XYZ{number(stations[k]), number(stations[k + 1]), z})
			last = z
		}
		section = args[2:split]
	}
	n := len(section) / 2
	if len(section) % 2 != 0 || n < 3 || n > 4096 { usage() }
	budget(len(path), n)
	XY :: struct { x, y: f64 }
	points := make([dynamic]XY, 0, n)
	defer delete(points)
	for k := 0; k + 1 < len(section); k += 2 {
		append(&points, XY{number(section[k]), number(section[k + 1])})
	}
	signum :: proc(v: f64) -> f64 {
		if math.is_nan(v) { return v }
		if v > 0 { return 1 }
		if v < 0 { return -1 }
		// Rust signum: returns +-1 based on sign bit for zeros
		return math.copy_sign(1.0, v)
	}
	finite :: proc(v: f64) -> bool { return !math.is_nan(v) && !math.is_inf(v) }
	winding := 0.0
	for i in 0 ..< n {
		x, y := points[i].x, points[i].y
		j := (i + 1) % n
		u, v := points[j].x, points[j].y
		for q in 0 ..< n {
			if q == i || q == j { continue }
			a, b := points[q].x, points[q].y
			cr := (u - x) * (b - y) - (v - y) * (a - x)
			if !finite(cr) || cr == 0.0 { usage() }
			if winding == 0.0 { winding = signum(cr) }
			if signum(cr) != winding { usage() }
		}
	}
	if winding < 0.0 {
		for i in 0 ..< n / 2 {
			points[i], points[n - 1 - i] = points[n - 1 - i], points[i]
		}
	}
	for st in path {
		for i in 0 ..< n {
			p0 := points[i % n]
			p1 := points[(i + 1) % n]
			p2 := points[(i + 2) % n]
			x, y := p0.x + st.x, p0.y + st.y
			u, v := p1.x + st.x, p1.y + st.y
			a, b := p2.x + st.x, p2.y + st.y
			turn := (u - x) * (b - y) - (v - y) * (a - x)
			if !finite(turn) || turn <= 0.0 { usage() }
		}
	}
	mesh: Mesh
	mesh_init(&mesh)
	for st in path {
		for pt in points { vertex(&mesh, pt.x + st.x, pt.y + st.y, st.z) }
	}
	top := (len(path) - 1) * n + 1
	group(&mesh, "bottom")
	for i in 1 ..< n - 1 { tri(&mesh, 1, i + 2, i + 1) }
	group(&mesh, "side")
	for a := 1; a < top; a += n { bridge(&mesh, a, a + n, n, false, false) }
	group(&mesh, "top")
	for i in 1 ..< n - 1 { tri(&mesh, top, top + i, top + i + 1) }
	flush(&mesh)
}

main :: proc() {
	args := os.args
	if len(args) == 2 && args[1] == "--version" {
		fmt.println("sculta-rattle 0.1.0")
		return
	}
	if len(args) > 1 && (args[1] == "extrude" || args[1] == "sweep") { sweep(args); return }
	if len(args) > 1 && args[1] != "box" && args[1] != "frustum" { curved(args); return }
	is_box := len(args) == 5 && args[1] == "box"
	if !is_box && !(len(args) == 7 && args[1] == "frustum") { usage() }
	dims: [5]f64
	for i in 2 ..< len(args) {
		// main parses directly: finite and > 1e-9
		v: f64
		if !rust_float_syntax_ok(args[i]) { usage() }
		p, ok := strconv.parse_f64(args[i])
		if !ok || math.is_nan(p) || math.is_inf(p) || !(p > 1e-9) { usage() }
		v = p
		dims[i - 2] = v
	}
	if is_box {
		solid(dims[0], dims[1], dims[0], dims[1], dims[2])
	} else {
		solid(dims[0], dims[1], dims[2], dims[3], dims[4])
	}
}
