"""
Uji Floating Point Multiplier di board DE1 lewat kabel serial (UART).
EL2002 Sistem Digital - Kelompok 29

Persiapan:   pip install pyserial
Cara pakai:
  python fpga_kali.py                 -> tampilkan daftar port COM yang terdeteksi
  python fpga_kali.py COM3            -> mode coba: ketik A dan B (angka desimal atau rumus)
  python fpga_kali.py COM3 --tes      -> tes otomatis (kasus khusus + 200 angka acak)

Format kirim : A (4 byte) lalu B (4 byte), MSB dulu   -> 8 byte
Format terima: hasil double 64 bit, MSB dulu          -> 8 byte
UART         : 115200 baud, 8 data bit, tanpa parity, 1 stop bit (8N1)

Di mode coba ditampilkan tanda [KIRIM] dan [TERIMA], tiga hasil, lalu [BERHASIL] atau [GAGAL]:
  keluaran FPGA          : 8 byte yang dikirim balik oleh board
  perkalian heksadesimal : A single x B single dihitung Python (kunci jawaban, harus SAMA dengan FPGA)
  perkalian biasa        : angka yang diketik dikalikan seperti kalkulator (desimal tepat),
                           tanpa diubah ke biner dulu -> boleh sedikit beda dari FPGA
"""
import ast
import decimal
import math
import operator
import random
import struct
import sys

try:
    import serial
    import serial.tools.list_ports
except ImportError:
    sys.exit("pyserial belum terpasang. Jalankan dulu:  pip install pyserial")

BAUD = 115200
NAN_C = 0x7FF8000000000000

KASUS_KHUSUS = [
    0x00000000,  # +0
    0x80000000,  # -0
    0x7F800000,  # +inf
    0xFF800000,  # -inf
    0x7FC00000,  # NaN
    0x00000001,  # denormal terkecil
    0x807FFFFF,  # denormal terbesar (negatif)
    0x00800000,  # normal terkecil
    0x3F800000,  # 1.0
    0xC0000000,  # -2.0
    0x41480000,  # 12.5
    0x7F7FFFFF,  # normal terbesar
]


# ---------------------------------------------------------------- konversi
def float_ke_bit32(x):
    """angka desimal -> 32 bit IEEE 754 single"""
    return struct.unpack(">I", struct.pack(">f", x))[0]


def bit32_ke_float(b):
    return struct.unpack(">f", b.to_bytes(4, "big"))[0]


def bit64_ke_float(b):
    return struct.unpack(">d", b.to_bytes(8, "big"))[0]


def hasil_benar(a, b):
    """Jawaban yang benar (dihitung Python) dalam bentuk 64 bit.
    float32 x float32 selalu tepat (tanpa pembulatan) di double."""
    p = bit32_ke_float(a) * bit32_ke_float(b)
    if math.isnan(p):
        return NAN_C
    return int.from_bytes(struct.pack(">d", p), "big")


# ---- rumus yang boleh diketik: + - * / ** ^ ( ), sqrt(), akar(), pi, e
_PI_50 = "3.14159265358979323846264338327950288419716939937510"
_OPERASI = {ast.Add: operator.add, ast.Sub: operator.sub, ast.Mult: operator.mul,
            ast.Div: operator.truediv, ast.Pow: operator.pow,
            ast.USub: operator.neg, ast.UAdd: operator.pos}


def hitung_rumus(teks, presisi_tinggi=False):
    """Hitung rumus sederhana seperti 'sqrt(2)', '2^0.5', '1/3', 'pi'.
    presisi_tinggi=False -> float biasa (untuk dikirim ke FPGA)
    presisi_tinggi=True  -> desimal 50 digit (untuk 'perkalian biasa')"""
    if presisi_tinggi:
        D = decimal.Decimal
        angka = lambda v: D(str(v))
        akar_d = lambda x: x.sqrt() if x >= 0 else D("NaN")   # akar negatif -> NaN (IEEE 754)
        fungsi = {"sqrt": akar_d, "akar": akar_d}
        konst = {"pi": D(_PI_50), "e": D(1).exp(), "inf": D("Infinity"), "nan": D("NaN")}
    else:
        angka = float
        akar_f = lambda x: math.sqrt(x) if x >= 0 else math.nan   # akar negatif -> NaN (IEEE 754)
        fungsi = {"sqrt": akar_f, "akar": akar_f}
        konst = {"pi": math.pi, "e": math.e, "inf": math.inf, "nan": math.nan}

    def ev(n):
        if isinstance(n, ast.Expression):
            return ev(n.body)
        if isinstance(n, ast.Constant) and isinstance(n.value, (int, float)):
            return angka(n.value)
        if isinstance(n, ast.Name) and n.id in konst:
            return konst[n.id]
        if isinstance(n, ast.BinOp) and type(n.op) in _OPERASI:
            return _OPERASI[type(n.op)](ev(n.left), ev(n.right))
        if isinstance(n, ast.UnaryOp) and type(n.op) in _OPERASI:
            return _OPERASI[type(n.op)](ev(n.operand))
        if (isinstance(n, ast.Call) and isinstance(n.func, ast.Name)
                and n.func.id in fungsi and len(n.args) == 1):
            return fungsi[n.func.id](ev(n.args[0]))
        raise ValueError("rumus tidak dikenali")

    teks = teks.replace("math.", "").replace("^", "**").replace("√", "sqrt")
    pohon = ast.parse(teks, mode="eval")
    if presisi_tinggi:
        with decimal.localcontext() as ctx:
            ctx.prec = 50
            return ev(pohon)
    return float(ev(pohon))


def baca_angka(teks):
    """Terima angka desimal '12.5', '-3e-5', 'inf', 'nan',
    atau rumus seperti 'sqrt(2)', '2^0.5', '1/3', 'pi'.
    Kembalikan (bit single 32 bit, nilai desimal tepat untuk perkalian biasa)."""
    teks = teks.strip().lower()
    if "0x" in teks:
        raise ValueError("input heksadesimal tidak dipakai")
    try:
        return float_ke_bit32(float(teks)), decimal.Decimal(teks)   # angka biasa
    except (ValueError, decimal.InvalidOperation):
        pass
    nilai = hitung_rumus(teks)                                        # rumus
    print(f"  {teks} = {nilai!r}")
    if math.isnan(nilai):
        print("  (hasilnya bukan bilangan real, jadi di IEEE 754 dikirim sebagai NaN)")
    return float_ke_bit32(nilai), hitung_rumus(teks, presisi_tinggi=True)


def kali_biasa(a, b):
    """Perkalian seperti kalkulator dari nilai desimal tepat: 0.1 x 3 = 0.3,
    sqrt(2) x sqrt(2) = 2. Ditampilkan sampai 17 angka penting."""
    with decimal.localcontext() as ctx:
        ctx.prec = 60
        ctx.traps[decimal.InvalidOperation] = False
        hasil = a * b
        if hasil.is_nan():
            return "nan"
        if hasil.is_infinite():
            return "-inf" if hasil < 0 else "inf"
        ctx.prec = 17
        hasil = (+hasil).normalize()
    if hasil == 0:
        return "-0" if hasil.is_signed() else "0"
    if abs(hasil.adjusted()) < 20:
        return format(hasil, "f")
    return str(hasil).replace("E", "e")


def rincian32(b):
    s, e, f = b >> 31, (b >> 23) & 0xFF, b & 0x7FFFFF
    return f"S={s} E={e:3d} F=0x{f:06X}"


# ---------------------------------------------------------------- komunikasi
def heks(byte_data):
    return " ".join(f"{x:02X}" for x in byte_data)


def kirim_terima(ser, a, b, tampil=False):
    """Kirim A, B (8 byte) ke FPGA lalu tunggu 8 byte balasan.
    tampil=True -> cetak tanda [KIRIM] dan [TERIMA]. Kembalikan 64 bit atau None."""
    data = a.to_bytes(4, "big") + b.to_bytes(4, "big")
    ser.reset_input_buffer()
    if tampil:
        print("  [KIRIM ] mengirim 8 byte ke FPGA ...")
        print(f"           A : {heks(data[:4])}")
        print(f"           B : {heks(data[4:])}")
    terkirim = ser.write(data)
    ser.flush()
    if tampil:
        print(f"  [KIRIM ] selesai, {terkirim} byte terkirim")
        print("  [TERIMA] menunggu balasan dari FPGA ...")
    balasan = ser.read(8)
    if len(balasan) != 8:
        if tampil:
            isi = f" ({heks(balasan)})" if balasan else ""
            print(f"  [TERIMA] hanya {len(balasan)} dari 8 byte diterima dalam 1 detik{isi}")
        return None
    if tampil:
        print(f"  [TERIMA] selesai, 8 byte diterima : {heks(balasan)}")
    return int.from_bytes(balasan, "big")


def kalikan(ser, a, b):
    return kirim_terima(ser, a, b, tampil=False)


def info_input(a, b):
    print(f"  A = {bit32_ke_float(a)!r:<22} 0x{a:08X}  ({rincian32(a)})")
    print(f"  B = {bit32_ke_float(b)!r:<22} 0x{b:08X}  ({rincian32(b)})")


def info_hasil(got, exp, a_biasa=None, b_biasa=None):
    print(f"  keluaran FPGA          = 0x{got:016X} = {bit64_ke_float(got)!r}")
    print(f"  perkalian heksadesimal = 0x{exp:016X} = {bit64_ke_float(exp)!r}")
    if a_biasa is not None:
        print(f"  perkalian biasa        = {kali_biasa(a_biasa, b_biasa)}")


def proses(ser, a, b, a_biasa, b_biasa):
    """Satu perkalian lengkap di mode coba, dengan tanda kirim/terima dan status."""
    info_input(a, b)
    got = kirim_terima(ser, a, b, tampil=True)
    if got is None:
        print("  [GAGAL   ] FPGA tidak membalas lengkap. Cek kabel, COM, program FPGA, atau tekan KEY0.")
        return False
    exp = hasil_benar(a, b)
    info_hasil(got, exp, a_biasa, b_biasa)
    if got == exp:
        print("  [BERHASIL] keluaran FPGA sama dengan perkalian heksadesimal")
        return True
    print("  [GAGAL   ] keluaran FPGA BERBEDA dari perkalian heksadesimal")
    return False


# ---------------------------------------------------------------- mode
def tanya(label):
    """Minta satu angka desimal. Kembalikan (bit, nilai desimal), atau None (keluar)."""
    while True:
        try:
            teks = input(f"{label} > ").strip()
        except (EOFError, KeyboardInterrupt):
            return None
        if teks.lower() in ("q", "quit", "keluar"):
            return None
        if not teks:
            continue
        try:
            return baca_angka(teks)
        except (ValueError, OverflowError, SyntaxError, TypeError,
                ZeroDivisionError, decimal.DecimalException):
            print("  angka/rumus tidak bisa dibaca, coba lagi")


def mode_coba(ser):
    print("Ketik A, Enter, lalu ketik B, Enter.")
    print("Contoh angka: 12.5   -7.25   0.1   1e-40   inf   -inf   nan")
    print("Contoh rumus: sqrt(2)   akar(3)   2^0.5   1/3   pi   e   sqrt(-1)")
    print("Ketik q untuk keluar.\n")
    berhasil = gagal = 0
    while True:
        a_in = tanya("A")
        if a_in is None:
            break
        b_in = tanya("B")
        if b_in is None:
            break
        (a, a_biasa), (b, b_biasa) = a_in, b_in
        if proses(ser, a, b, a_biasa, b_biasa):
            berhasil += 1
        else:
            gagal += 1
        print()
    print(f"Ringkasan: {berhasil} berhasil, {gagal} gagal")


def mode_tes(ser, n_acak=200):
    rnd = random.Random(29)
    kasus = [(x, y) for x in KASUS_KHUSUS for y in KASUS_KHUSUS]
    kasus += [(rnd.getrandbits(32), rnd.getrandbits(32)) for _ in range(n_acak)]
    print(f"[KIRIM/TERIMA] menguji {len(kasus)} perkalian ...")
    salah = tidak_dibalas = 0
    for i, (a, b) in enumerate(kasus, 1):
        got = kalikan(ser, a, b)
        if got is None:
            tidak_dibalas += 1
            print(f"\n[GAGAL] kasus ke-{i}: FPGA tidak membalas lengkap")
            if tidak_dibalas >= 3:
                print("Tiga kali tidak dibalas, tes dihentikan.")
                break
            continue
        exp = hasil_benar(a, b)
        if got != exp:
            salah += 1
            print(f"\n[GAGAL] kasus ke-{i}: hasil berbeda")
            info_input(a, b)
            info_hasil(got, exp)
        if i % 50 == 0:
            print(f"  ... {i}/{len(kasus)} kasus")
    print(f"\nSelesai: {len(kasus)} kasus, {salah} salah, {tidak_dibalas} tidak dibalas")
    if salah == 0 and tidak_dibalas == 0:
        print("[BERHASIL] semua keluaran FPGA sama dengan perkalian heksadesimal")
    else:
        print("[GAGAL] ada kasus yang salah atau tidak dibalas")


def main():
    if len(sys.argv) < 2:
        print("Port serial yang terdeteksi:")
        for p in serial.tools.list_ports.comports():
            print(f"  {p.device:<10} {p.description}")
        print("\nJalankan lagi dengan nama port, misalnya:  python fpga_kali.py COM3")
        return
    port = sys.argv[1]
    with serial.Serial(port, BAUD, bytesize=8, parity="N", stopbits=1, timeout=1) as ser:
        print(f"Terhubung ke {port} ({BAUD} baud, 8N1)\n")
        if "--tes" in sys.argv:
            mode_tes(ser)
        else:
            mode_coba(ser)


if __name__ == "__main__":
    main()
