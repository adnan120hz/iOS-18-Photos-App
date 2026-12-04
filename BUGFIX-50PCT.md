# BUGFIX — Photos iOS 18: laporan "mirip 50%, full bug"

Satu baris per bug: yang dilihat user → penyebab → perbaikan.

## Sudah diperbaiki di V2 (commit `3150d4d`, sudah di-push)

- Header "Photos" mengambang di tengah layar menutupi kartu Trips saat scroll → header dulu overlay tetap di atas ScrollView (ZStack) → header sekarang di dalam ScrollView, ikut scroll; ada compact header putih sticky begitu masuk Collections.
- Judul/Memories ketutup status bar (jam 7:13 menimpa "Oakland") → safe area tidak dihormati → safe area sekarang dihormati.
- Kartu People & Pets (dan kartu lain) ditekan tidak bereaksi → pakai `.onTapGesture` yang ketutup overlay, dan tap cuma set asset tanpa buka detail → semua tap sekarang `Button` + `openDetail()`.
- Urutan Collections salah → ikut spek lama → urutan dibetulkan ikut DESIGN-SPEC-V2.md (Recent Days, Albums, People & Pets, Memories, Trips, Shared Albums, Pinned Collections, Featured Photos, Media Types, Utilities, Wallpaper Suggestions).
- Utilities tampil list vertikal, Media Types cuma sedikit → Utilities sekarang baris kartu horizontal (13 jenis), Media Types 12 jenis.
- Toolbar detail salah urutan → jadi Share | Favorite | Info | Edit | Delete, ikon putih polos tanpa lingkaran abu.
- Belum ada Library fullscreen → tambah Library view (Years/Months/All + toolbar bawah pil kecil).
- Belum ada Search → tambah Search (Recently Searched + chips).
- App tidak punya ikon → AppIcon Photos pinwheel dibuat (11 ukuran).
- Warna hardcode putih/hitam → pakai warna semantic (aman Dark Mode).

## Saya perbaiki (PhotoDetailView.swift, sudah edit lokal, belum commit)

- Lokasi di panel Info tampil koordinat mentah "37.7749, -122.4194" → tidak ada reverse-geocode → tambah `CLGeocoder`, tampil nama tempat ("San Francisco, California"); kalau gagal/offline kembali ke koordinat.
- Tombol X di detail terlalu ke bawah → padding top 54 double-count safe area (safe area sudah clears status bar) → jadi 8.
- Toolbar bawah detail terlalu tinggi → padding bottom 34 double-count safe area home indicator → jadi 8.

## BELUM diperbaiki — blocker, JANGAN push dulu

- ContentView.swift sedang ditulis ulang agent lain (V3, belum selesai): `SearchView` dipakai di baris 115 tapi struct-nya tidak ada di file mana pun → **file tidak bisa compile**. Harus kembalikan SearchView (ada di V2, commit `3150d4d`) atau hapus sheet search-nya, sebelum push/build.
- Header utama (`headerBar`) masih padding top 54 → kemungkinan judul masih ~54pt terlalu rendah (nempel di baris foto ke-2/3, bukan ke-1). Perlu cek di HP; kalau benar, ubah ke 8. Sama untuk judul "Library" di LibraryView (juga 54).
- V3 menghilangkan sticky header putih yang ada di V2 → bertentangan dengan DESIGN-SPEC-V2.md (perkiraan: ada bar putih sticky saat scroll Collections). Perlu diputuskan: kembalikan compact header V2, atau terima header yang hilang total saat scroll.

## Sengaja TIDAK diperbaiki

- Pil abu-abu besar mengambang di screenshot → bukan dari kode app. Halaman utama tidak punya toolbar mengambang sama sekali; toolbar Sort & Filter cuma ada di Library view, bentuk pil kecil di bawah (sudah benar). Kemungkinan elemen sistem di HP user (mis. AssistiveTouch). Tidak ada fix kode untuk ini.
- Nama placeholder ("Oakland", "Amit", "Maya", Map San Francisco) → data asli (nama orang, judul Memories, lokasi) cuma ada di HP Apple; tidak bisa dibuat dari kode.
- Kartu album kosong "CapCut 0" → album itu memang kosong di library user.
- Label "I / 3" di Shared Albums → penyebab tidak bisa dipastikan dari screenshot (kemungkinan judul album memang 1 karakter).
- Detail foto: tanggal + lokasi tidak lagi tampil permanen di kiri atas (V2 memindah metadata ke panel Info, diketuk lewat tombol Info / swipe up) — sesuai spek V2.
