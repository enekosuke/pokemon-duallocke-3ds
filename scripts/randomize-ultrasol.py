# Randomizador para "PKM UltraSol Nexus" (USUM Expanded, 1025 Pokemon). UPR FVX no puede con su RomFS de >4 GB.
# Lee SIEMPRE los datos originales de la ROM y escribe en "<rom>.romfs" (Azahar lo usa en lugar del RomFS interno),
# asi que la ROM no se toca y se puede repetir con otra semilla:  python scripts\randomize-ultrasol.py [semilla] [--rom ruta]
import struct, glob, os, sys, random, collections
P = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ARGS = [a for a in sys.argv[1:]]
ROM = None
if "--rom" in ARGS:
    i = ARGS.index("--rom"); ROM = os.path.abspath(ARGS[i+1]); del ARGS[i:i+2]
else:
    found = glob.glob(os.path.join(P, "juegos", "*.3ds"))
    if len(found) == 1: ROM = found[0]
if not ROM or not os.path.isfile(ROM):
    sys.exit('No encuentro el juego. Uso: python randomize-ultrasol.py [semilla] --rom "ruta\\al\\juego.3ds"')
OUT = ROM + ".romfs"

def _layout():
    with open(ROM, "rb") as f:
        f.seek(0x100)
        if f.read(4) != b"NCSD": sys.exit("No es una ROM .3ds desencriptada (falta NCSD)")
        f.seek(0x120); p0 = struct.unpack("<I", f.read(4))[0] * 0x200
        f.seek(p0); h = f.read(0x200)
    if struct.unpack_from("<Q", h, 0x118)[0] != 0x00040000001B5000: sys.exit("El juego no es Ultra Sol (titulo distinto)")
    if not h[0x18F] & 4: sys.exit("La ROM esta encriptada")
    ro, rs = struct.unpack_from("<II", h, 0x1B0)
    if rs * 0x200 != 4656340992: sys.exit("Otra version del hack: este script es para UltraSol Nexus v0.93F4")
    return p0 + ro * 0x200 + 0x1000, rs * 0x200 - 0x1000

L3, L3_SIZE = _layout()
u16 = lambda d, o: struct.unpack_from("<H", d, o)[0]
u32 = lambda d, o: struct.unpack_from("<I", d, o)[0]

def files():
    f = open(ROM, "rb"); f.seek(L3); h = struct.unpack("<10I", f.read(40))
    f.seek(L3 + h[3]); dm = f.read(h[4]); f.seek(L3 + h[7]); fm = f.read(h[8])
    out = {}
    def walk(d, path):
        fe = u32(dm, d + 12)
        while fe != 0xFFFFFFFF:
            nl = u32(fm, fe + 28); name = fm[fe + 32:fe + 32 + nl].decode("utf-16le")
            off, sz = struct.unpack_from("<QQ", fm, fe + 8)
            out[path + name] = (h[9] + off, sz)      # relativo al nivel 3
            fe = u32(fm, fe + 4)
        c = u32(dm, d + 8)
        while c != 0xFFFFFFFF:
            nl = u32(dm, c + 20); name = dm[c + 24:c + 24 + nl].decode("utf-16le")
            walk(c, path + name + "/")
            c = u32(dm, c + 4)
    walk(0, "")
    return out

def ensure_romfs():
    f = open(ROM, "rb")
    size = L3_SIZE
    if os.path.exists(OUT) and os.path.getsize(OUT) == size: return
    print("Extrayendo RomFS (%.1f GB)..." % (size / 1e9))
    f.seek(L3); left = size
    with open(OUT, "wb") as o:
        while left:
            b = f.read(min(1 << 24, left)); o.write(b); left -= len(b)

ensure_romfs()
FILES = files()

def read(name):
    off, sz = FILES[name]
    f = open(ROM, "rb"); f.seek(L3 + off); return f.read(sz)

def garc_index(d):
    """lista de (offset, longitud) de cada subarchivo dentro del GARC"""
    hl = u32(d, 4); doff = u32(d, 0x10); flen = u32(d, hl + 4); cnt = u16(d, hl + 8); fb = hl + flen
    out = []
    for i in range(cnt):
        p = fb + 12 + u32(d, hl + 12 + i * 4)
        mask = u32(d, p); q = p + 4; subs = []
        for b in range(32):
            if mask >> b & 1:
                s, e, ln = struct.unpack_from("<III", d, q); q += 12
                subs.append((doff + s, ln))
        out.append(subs[0] if subs else (0, 0))
    return out

def garc(name):
    d = read(name)
    return d, garc_index(d)

def text(b):
    """archivo de texto Gen 7"""
    n = u16(b, 2); so = u32(b, 12); res = []; key = 0x7C89
    for i in range(n):
        off = u32(b, so + 4 + i * 8); ln = u16(b, so + 8 + i * 8); s = so + off; k = key; t = ""
        for j in range(ln):
            c = u16(b, s + j * 2) ^ k; k = ((k << 3) | (k >> 13)) & 0xFFFF
            if c == 0: break
            if c < 0xE000 and c != 0x10: t += chr(c)
        res.append(t); key = (key + 0x2983) & 0xFFFF
    return res

def write(name, data):
    off, sz = FILES[name]
    assert len(data) == sz
    with open(OUT, "r+b") as f:
        f.seek(off); f.write(data)

def dec(d, limit=None):
    assert d[0] == 0x11
    size = d[1] | d[2] << 8 | d[3] << 16; p = 4
    if size == 0: size = int.from_bytes(d[4:8], 'little'); p = 8
    out = bytearray(); want = size if limit is None else min(size, limit)
    while len(out) < want:
        flags = d[p]; p += 1
        for bit in range(8):
            if len(out) >= want: break
            if not flags & (0x80 >> bit):
                out.append(d[p]); p += 1; continue
            a = d[p]; ind = a >> 4
            if ind == 0:
                n = (((a & 0xF) << 4) | (d[p+1] >> 4)) + 0x11; disp = ((d[p+1] & 0xF) << 8 | d[p+2]) + 1; p += 3
            elif ind == 1:
                n = (((a & 0xF) << 12) | (d[p+1] << 4) | (d[p+2] >> 4)) + 0x111; disp = ((d[p+2] & 0xF) << 8 | d[p+3]) + 1; p += 4
            else:
                n = ind + 1; disp = ((a & 0xF) << 8 | d[p+1]) + 1; p += 2
            for _ in range(n): out.append(out[-disp])
    return bytes(out)

def comp(data):
    """LZ11 con particion optima (nunca peor que un compresor voraz)"""
    n = len(data); last = {}; longest = [0]*n; disp = [0]*n
    for i in range(n):
        key = data[i:i+3]
        if len(key) == 3:
            chain = last.setdefault(key, [])
            best = 0; bd = 0
            for j in reversed(chain[-96:]):
                if i - j > 0x1000: break
                l = 3; m = n - i
                while l < m and data[j+l] == data[i+l]: l += 1
                if l > best: best, bd = l, i - j
                if l >= 0x1000 or l == m: break
            longest[i] = min(best, 0x10000); disp[i] = bd
            chain.append(i)
    # coste en bits
    cost = [0]*(n+1); pick = [1]*n
    for i in range(n-1, -1, -1):
        c = cost[i+1] + 9; p = 1
        L = longest[i]
        if L >= 3:
            cand = set(range(3, min(L, 40)+1)); cand.update(x for x in (L, L-1, 0x10, 0x11, 0x110, 0x111) if 3 <= x <= L)
            for l in cand:
                bits = 17 if l <= 0x10 else (25 if l <= 0x110 else 33)
                if cost[i+l] + bits < c: c = cost[i+l] + bits; p = l
        cost[i] = c; pick[i] = p
    out = bytearray([0x11, n & 255, n >> 8 & 255, n >> 16 & 255]); i = 0
    while i < n:
        fp = len(out); out.append(0); flags = 0
        for bit in range(8):
            if i >= n: break
            l = pick[i]
            if l == 1: out.append(data[i]); i += 1; continue
            flags |= 0x80 >> bit; dd = disp[i] - 1
            if l <= 0x10:
                out += bytes([((l-1) << 4) | (dd >> 8), dd & 255])
            elif l <= 0x110:
                v = l - 0x11; out += bytes([v >> 4, ((v & 15) << 4) | (dd >> 8), dd & 255])
            else:
                v = l - 0x111; out += bytes([0x10 | (v >> 12), (v >> 4) & 255, ((v & 15) << 4) | (dd >> 8), dd & 255])
            i += l
        out[fp] = flags
    return bytes(out)


SEED = int(ARGS[0]) if ARGS else random.randrange(1, 10**8)
while not ARGS and SEED == 20261220: SEED = random.randrange(1, 10**8)
R = random.Random(SEED)
print("Semilla:", SEED)

N = 1025
LEGEND = set([144,145,146,150,151,243,244,245,249,250,251,888,889,890,891,892,893,894,895,896,897,898,905,1001,1002,1003,1004,
              1007,1008,1009,1010,1014,1015,1016,1017,1020,1021,1022,1023,1024,1025])
for a, b in ((377,386),(480,494),(638,649),(716,721),(772,773),(785,809)): LEGEND.update(range(a, b+1))

def garc_entries(name):
    d, idx = garc(name)
    return bytearray(d), idx

# ---------------- fichas ----------------
pers, pix = garc_entries("a/0/1/7")
def ficha(i): o, l = pix[i]; return pers[o:o+l]
BST = {s: sum(ficha(s)[0:6]) for s in range(1, N+1)}

# ---------------- evoluciones (intercambio -> nivel) ----------------
evo, eix = garc_entries("a/0/1/4")
ITEM_LV = {95:30,123:30,137:30,349:30,682:30,684:30,366:30,61:37,117:45,233:45,356:45,125:45,126:45,112:50}
TRADE_ITEMS = {221,226,227,233,235,252,321,322,323,324,325,537,646,647}
ntrade = 0
evolves, evolved_from = collections.defaultdict(set), set()
for i, (o, l) in enumerate(eix):
    for k in range(l // 8):
        p = o + 8*k; m, arg, sp = struct.unpack_from("<HHH", evo, p)
        if not m: continue
        if 1 <= i <= N: evolves[i].add(sp); evolved_from.add(sp)
        if m in (5, 6, 7, 22) or (m in (19, 20) and arg in TRADE_ITEMS):
            lv = 30 if m in (7, 22) else ITEM_LV.get(i, 36)
            struct.pack_into("<HH", evo, p, 4, 0); evo[p+7] = lv; ntrade += 1
write("a/0/1/4", bytes(evo))
print("Evoluciones por intercambio -> nivel:", ntrade)

# ---------------- habilidades ----------------
# no se reparten ni se quitan: Superguarda y las que cambian de forma
FIXED = {25,59,121,122,161,176,197,208,209,210,211,213,225,241,248,258}
pool_ab = set()
for i in range(1, len(pix)-1):
    pool_ab.update(ficha(i)[0x18:0x1B])
pool_ab = sorted(pool_ab - FIXED - {0})
combined_o, combined_l = pix[-1]
assert combined_l == 84*(len(pix)-1)
for i in range(1, len(pix)-1):
    o, l = pix[i]
    if FIXED & set(pers[o+0x18:o+0x1B]): continue
    new = bytes(R.sample(pool_ab, 3))
    pers[o+0x18:o+0x1B] = new
    pers[combined_o+84*i+0x18:combined_o+84*i+0x1B] = new
write("a/0/1/7", bytes(pers))
print("Habilidades aleatorias (%d posibles)" % len(pool_ab))

# ---------------- ataques por nivel ----------------
mv, mix = garc("a/0/1/1"); o, l = mix[0]; md = mv[o:o+l]
def move(i):
    a = struct.unpack_from("<I", md, 4+4*i)[0]; return md[a:a+4]
lrn, lix = garc_entries("a/0/1/3")
pool_mv = set()
for o, l in lix:
    for k in range(l // 4):
        m = struct.unpack_from("<H", lrn, o+4*k)[0]
        if m != 0xFFFF: pool_mv.add(m)
pool_mv = sorted(pool_mv - {0, 165})
damaging = [m for m in pool_mv if move(m)[2] in (1,2) and move(m)[3] >= 30]
good = [m for m in damaging if 60 <= move(m)[3] <= 120]
early = [m for m in damaging if move(m)[3] <= 60]
learn = {}
for i, (o, l) in enumerate(lix):
    cnt = sum(1 for k in range(l // 4) if struct.unpack_from("<H", lrn, o+4*k)[0] != 0xFFFF)
    if not cnt: continue
    chosen = []
    for k in range(cnt):
        lv = struct.unpack_from("<H", lrn, o+4*k+2)[0]
        src = early if len(chosen) < 2 else (good if R.random() < 0.6 else pool_mv)
        m = R.choice(src)
        while m in chosen and len(chosen) < len(src): m = R.choice(src)
        chosen.append(m); struct.pack_into("<H", lrn, o+4*k, m)
    learn[i] = [(struct.unpack_from("<H", lrn, o+4*k+2)[0], chosen[k]) for k in range(cnt)]
write("a/0/1/3", bytes(lrn))
print("Ataques por nivel aleatorios (%d ataques)" % len(pool_mv))

# ---------------- sustitucion de especies ----------------
normal = sorted((s for s in range(1, N+1) if s not in LEGEND), key=lambda s: BST[s])
def similar(sp):
    b = BST.get(sp, 400)
    for tol in (0.10, 0.18, 0.30, 1.0):
        c = [s for s in normal if abs(BST[s]-b) <= b*tol]
        if len(c) >= 25: return R.choice(c)

# ---------------- entrenadores ----------------
tp, tix = garc_entries("a/1/0/7")
ntr = 0
for o, l in tix:
    for k in range(l // 32):
        p = o + 32*k; sp = struct.unpack_from("<H", tp, p+0x10)[0]
        if not 1 <= sp <= N: continue
        lv = tp[p+0x0E]; new = similar(sp)
        struct.pack_into("<HH", tp, p+0x10, new, 0)
        tp[p] &= 0xF0      # genero segun la especie
        known = [m for l_, m in learn.get(new, []) if l_ <= lv] or [m for _, m in learn.get(new, [])[:4]]
        moves = list(dict.fromkeys(reversed(known)))[:4]
        if not any(m in damaging for m in moves): moves = [R.choice(early if lv < 20 else good)] + moves[:3]
        struct.pack_into("<4H", tp, p+0x18, *(moves + [0,0,0,0])[:4]); ntr += 1
write("a/1/0/7", bytes(tp))
print("Pokemon de entrenadores:", ntr)

# ---------------- iniciales ----------------
gf, gix = garc_entries("a/1/5/9")
basics = [s for s in range(1, N+1) if s not in LEGEND and s not in evolved_from and 250 <= BST[s] <= 340
          and any(evolves.get(x) for x in evolves.get(s, ()))]
starters = R.sample(basics, 3)
o, l = gix[0]
for k, sp in enumerate(starters):
    struct.pack_into("<HB", gf, o+20*k, sp, 0)
write("a/1/5/9", bytes(gf))

# ---------------- salvajes ----------------
off, size = FILES["a/0/8/2"]
rf = open(ROM, "rb"); base = L3 + off
def rd(o, n): rf.seek(base+o); return rf.read(n)
h = rd(0, 0x20); hl = u32(h, 4); doff = u32(h, 0x10); meta = rd(hl, 12); flen = u32(meta, 4); cnt = u16(meta, 8)
fb = hl + flen; fato = rd(hl+12, cnt*4)
nea = skipped = 0; used = set()
for i in range(9, cnt, 11):
    b = rd(fb+12+u32(fato, i*4), 16); start, ln = doff+u32(b, 4), u32(b, 12)
    if ln < 8: continue
    raw = rd(start, ln)
    if raw[0] != 0x11 or dec(raw, 2) != b"EA": continue
    d = bytearray(dec(raw)); n = u16(d, 2); offs = [u32(d, 4+4*k) for k in range(n+1)]
    for attempt in range(4):
        e = bytearray(d); mp = {}
        for k in range(n):
            if offs[k+1]-offs[k] < 0x2CC: continue
            for T in (4, 0x168):
                for q in range(offs[k]+T+0x0C, offs[k]+T+0x164, 4):
                    v = u32(e, q); sp = v & 0x7FF
                    if not 1 <= sp <= N: continue
                    if sp not in mp: mp[sp] = similar(sp)
                    struct.pack_into("<I", e, q, mp[sp])
        c = comp(bytes(e))
        if len(c) <= ln: break
    if len(c) > ln: skipped += 1; continue
    assert dec(c) == bytes(e)
    with open(OUT, "r+b") as out:
        out.seek(off+start); out.write(c + bytes(ln-len(c)))
    used.update(mp.values()); nea += 1
print("Zonas salvajes: %d (sin cambiar: %d), especies distintas: %d" % (nea, skipped, len(used)))

# ---------------- caramelos raros en las tiendas (ya valen 10) ----------------
shop = bytearray(read("Shop.cro")); nc = 0
for p in range(0x50BA, 0x51C0, 2):
    if u16(shop, p) == 20: struct.pack_into("<H", shop, p, 50); nc += 1      # Antihielo -> Caramelo Raro
write("Shop.cro", bytes(shop))
print("Tiendas con Caramelo Raro:", nc)

names, ti = garc("a/0/3/6"); o, l = ti[60]; SP = text(names[o:o+l])
info = "Semilla: %d\nIniciales: %s\n" % (SEED, ", ".join(SP[s] for s in starters))
print(info)
open(os.path.join(os.path.dirname(ROM), "ULTRASOL-SEMILLA.txt"), "w", encoding="utf-8").write(info)
