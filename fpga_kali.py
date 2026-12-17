"""
Uji Floating Point Multiplier di board DE1 lewat kabel serial (UART).
EL2002 Sistem Digital - Kelompok 29

Persiapan:   pip install pyserial
Cara pakai:
  python fpga_kali.py                 -> tampilkan daftar port COM yang terdeteksi
  python fpga_kali.py COM3            -> mode coba: ketik dua angka, lihat hasilnya
  python fpga_kali.py COM3 --tes      -> tes otomatis (kasus khusus + 200 angka acak)

Format kirim : A (4 byte) lalu B (4 byte), MSB dulu   -> 8 byte
Format terima: hasil double 64 bit, MSB dulu          -> 8 byte
UART         : 115200 baud, 8 data bit, tanpa parity, 1 stop bit (8N1)

Di mode coba ditampilkan tiga hasil:
  keluaran FPGA          : 8 byte yang dikirim balik oleh board
  perkalian heksadesimal : A single x B single dihitung Python (kunci jawaban, harus SAMA dengan FPGA)
  perkalian biasa        : angka yang diketik dikalikan seperti kalkulator (desimal tepat),
                           tanpa diubah ke biner dulu -> boleh sedikit beda dari FPGA
"""
import decimal
import math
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


def baca_angka(teks):
    """Terima '12.5', '-3e-5', 'inf', 'nan', atau bit hex '0x41480000'.
    Kembalikan (bit single 32 bit, angka seperti yang diketik)."""
    teks = teks.strip().lower()
    if teks.startswith("0x"):
        bit = int(teks, 16) & 0xFFFFFFFF
        return bit, repr(bit32_ke_float(bit))
    return float_ke_bit32(float(teks)), teks


def kali_biasa(a_teks, b_teks):
    """Perkalian seperti kalkulator, langsung dari angka yang diketik
    (desimal tepat, tanpa diubah ke biner dulu): 0.1 x 3 = 0.3"""
    with decimal.localcontext() as ctx:
        ctx.prec = 60
        ctx.traps[decimal.InvalidOperation] = False
        hasil = decimal.Decimal(a_teks) * decimal.Decimal(b_teks)
    if hasil.is_nan():
        return "nan"
    if hasil.is_infinite():
        return "-inf" if hasil < 0 else "inf"
    teks = format(hasil.normalize(), "f") if abs(hasil.adjusted()) < 20 else str(hasil.normalize()).replace("E", "e")
    return teks


def rincian32(b):
    s, e, f = b >> 31, (b >> 23) & 0xFF, b & 0x7FFFFF
    return f"S={s} E={e:3d} F=0x{f:06X}"


# ---------------------------------------------------------------- komunikasi
def kalikan(ser, a, b):
    """Kirim A, B ke FPGA, kembalikan 64 bit balasan (atau None kalau tidak ada)."""
    ser.reset_input_buffer()
    ser.write(a.to_bytes(4, "big") + b.to_bytes(4, "big"))
    balasan = ser.read(8)
    if len(balasan) != 8:
        print(f"  !! hanya menerima {len(balasan)} byte dari 8 (lihat bagian 'kalau tidak ada balasan')")
        return None
    return int.from_bytes(balasan, "big")


def tampilkan(a, b, got, a_ketik=None, b_ketik=None):
    exp = hasil_benar(a, b)
    print(f"  A = {bit32_ke_float(a)!r:<16} 0x{a:08X}  ({rincian32(a)})")
    print(f"  B = {bit32_ke_float(b)!r:<16} 0x{b:08X}  ({rincian32(b)})")
    print(f"  dikirim A : {' '.join(f'{x:02X}' for x in a.to_bytes(4, 'big'))}")
    print(f"  dikirim B : {' '.join(f'{x:02X}' for x in b.to_bytes(4, 'big'))}")
    if got is None:
        return False
    print(f"  diterima  : {' '.join(f'{x:02X}' for x in got.to_bytes(8, 'big'))}")
    print(f"  keluaran FPGA          = 0x{got:016X} = {bit64_ke_float(got)!r}")
    print(f"  perkalian heksadesimal = 0x{exp:016X} = {bit64_ke_float(exp)!r}")
    if a_ketik is not None:
        print(f"  perkalian biasa        = {kali_biasa(a_ketik, b_ketik)}")
    return got == exp


# ---------------------------------------------------------------- mode
def tanya(label):
    """Minta satu angka. Kembalikan (bit, angka diketik), atau None kalau user keluar."""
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
        except (ValueError, OverflowError):
            print("  angka tidak bisa dibaca, coba lagi")


def mode_coba(ser):
    print("Ketik A, Enter, lalu ketik B, Enter. Contoh: 12.5 / 0 / inf / nan / 0x41480000")
    print("Ketik q untuk keluar.\n")
    while True:
        a_in = tanya("A")
        if a_in is None:
            break
        b_in = tanya("B")
        if b_in is None:
            break
        (a, a_ketik), (b, b_ketik) = a_in, b_in
        tampilkan(a, b, kalikan(ser, a, b), a_ketik, b_ketik)
        print()


def mode_tes(ser, n_acak=200):
    rnd = random.Random(29)
    kasus = [(x, y) for x in KASUS_KHUSUS for y in KASUS_KHUSUS]
    kasus += [(rnd.getrandbits(32), rnd.getrandbits(32)) for _ in range(n_acak)]
    salah = tidak_dibalas = 0
    for i, (a, b) in enumerate(kasus, 1):
        got = kalikan(ser, a, b)
        if got is None:
            tidak_dibalas += 1
            if tidak_dibalas >= 3:
                print("Tiga kali tidak dibalas, tes dihentikan.")
                break
            continue
        if got != hasil_benar(a, b):
            salah += 1
            print(f"\nSALAH pada kasus ke-{i}:")
            tampilkan(a, b, got)
        if i % 50 == 0:
            print(f"  ... {i}/{len(kasus)} kasus")
    print(f"\nSelesai: {len(kasus)} kasus, {salah} salah, {tidak_dibalas} tidak dibalas")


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
