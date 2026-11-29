# SEINPEDIA
## Instalasi
1. Buat project Supabase baru.
2. Buka SQL Editor, jalankan seluruh `supabase.sql`.
3. Salin `config.example.js` menjadi `config.js`.
4. Isi Project URL dan anon/public key dari Supabase Project Settings > API.
5. Jalankan dengan Live Server (VS Code) atau `python -m http.server 8000`.
6. Daftar akun melalui website dan verifikasi email bila diminta.
7. Jadikan akun admin pertama melalui SQL Editor:
   `update public.profiles set role='admin' where id=(select id from auth.users where email='EMAIL_ADMIN_KAMU');`
8. Login menggunakan email, username, dan password. Role admin akan diarahkan otomatis ke dashboard admin.

## Keamanan dan catatan
- Jangan pernah memasukkan `service_role` key di frontend.
- Saldo hanya berubah melalui fungsi database `review_deposit` dan `place_order`.
- Harga contoh hanya placeholder; admin harus mengatur harga layanan yang sebenarnya.
- Ini adalah sistem katalog/pencatatan order dan saldo. Belum terhubung ke penyedia/API pemrosesan layanan sosial media. Integrasi supplier/API harus dibuat terpisah.
- Untuk penggunaan publik, aktifkan verifikasi email, atur URL redirect Auth, gunakan HTTPS, dan uji RLS di project uji sebelum menerima pembayaran.
- Username dan email login dicek bersama. Supabase Auth tetap mengautentikasi email + password; username diverifikasi sesudahnya.

## Update fitur terbaru
- Navigasi pengguna sekarang terdiri dari 6 menu: Menu, Produk, Deposit, Notifikasi, Pesanan, dan Profile.
- Pengguna dapat melihat riwayat pesanan sendiri pada menu Pesanan.
- Admin memiliki menu Pembayaran untuk menambah, mengedit, menonaktifkan, dan menghapus metode pembayaran.
- Metode pembayaran aktif akan muncul otomatis pada pilihan metode di halaman Deposit beserta detail penerima dan petunjuknya.
- Setelah mengganti file website, jalankan ulang `supabase.sql` di SQL Editor. Penambahan tabel `payment_methods` menggunakan `create table if not exists` dan policy yang di-drop lalu dibuat ulang, sehingga aman dijalankan ulang untuk penambahan fitur ini.


## Alur katalog publik (update)
- Pengunjung yang belum login langsung melihat halaman katalog publik.
- Katalog menampilkan produk aktif, kategori, deskripsi, dan harga.
- Tombol Beli mengarahkan pengunjung ke halaman Daftar; tab Login tetap tersedia.
- Pembelian, deposit, profil, notifikasi, dan pesanan hanya tersedia setelah login.
- Jalankan pembaruan `supabase.sql` di Supabase SQL Editor agar kebijakan baca katalog mengizinkan pengunjung publik (`anon`) melihat produk aktif.
- Setelah itu unggah ulang seluruh isi folder `SEINPEDIA` ke Netlify (termasuk `index.html`, `app.js`, `style.css`, `supabase.sql`, dan `config.js` milikmu). Jangan mengganti `config.js` dengan file contoh jika sudah berisi kredensial proyek.

## Pembaruan pemesanan menggunakan dompet akun
- Pembayaran pesanan hanya menggunakan saldo dompet akun dari deposit yang sudah disetujui admin.
- Tidak ada pilihan QRIS/transfer pada checkout pesanan. Metode pembayaran yang admin atur hanya dipakai untuk proses deposit.
- Form pesanan menampilkan platform/layanan, jumlah, target (tautan atau username), dan ringkasan total.
- Saat pesanan berhasil, saldo user otomatis dipotong di database. Jika saldo kurang, pesanan ditolak dengan pesan: `Saldo tidak cukup, mohon isi ulang.`
- Untuk database yang sudah terpasang, jalankan file `update_wallet_order.sql` di Supabase SQL Editor. Jangan jalankan ulang seluruh `supabase.sql` jika instalasi sebelumnya sudah berjalan.


## Konfigurasi 3 project Supabase
- `config.js` sudah menyediakan tiga slot: `project1`, `project2`, dan `project3`.
- Setiap slot memerlukan **Project URL** (contoh format `https://xxxx.supabase.co`) dan **anon/public key** dari Supabase > Project Settings > API.
- Pilih satu slot pada `ACTIVE_PROJECT`. Ketiga project merupakan database terpisah, bukan tiga URL yang otomatis digabung.
- Supabase tidak menyediakan credential terpisah bernama "URL key". Yang dibutuhkan frontend adalah Project URL + anon/public key.
- Jangan gunakan `service_role` atau secret key pada `config.js`, karena file ini dapat dibaca pengunjung website.
- File ZIP ini menggunakan nilai contoh/placeholder. Ganti dengan URL dan public key asli milik project Anda sebelum deploy.


## Fitur Undang Teman (Referral)
- Setiap akun mendapatkan kode undangan otomatis.
- Pengguna dapat menyalin link `?ref=KODE` dari menu Undang.
- Saat teman mendaftar melalui link tersebut, relasi undangan disimpan oleh trigger database.
- Pengundang otomatis menerima bonus Rp500 satu kali setelah pendaftaran teman berhasil dibuat di Supabase Auth.
- Pengundang menerima bonus Rp1.000 setiap kali deposit teman disetujui admin (bukan saat deposit masih pending).
- Bonus masuk ke saldo dompet pengundang dan tercatat pada `referral_rewards`; indeks unik mencegah bonus ganda untuk pendaftaran/deposit yang sama.
- Pengguna hanya dapat membaca catatan undangan dan bonus miliknya sendiri; bonus hanya dibuat oleh fungsi database.
- Jalankan ulang `supabase.sql` versi terbaru pada project aktif untuk memasang tabel bonus, trigger, fungsi deposit, dan kebijakan RLS.


## Update tampilan dan deploy ke Vercel
- Fitur lama tetap dipertahankan; update ini menambahkan foto profil pengguna dan banner layanan.
- Admin membuka menu **Banner** di navigasi admin untuk mengunggah, mengaktifkan/menonaktifkan, dan menghapus banner.
- Banner tampil di katalog publik dan halaman Menu setelah login.
- Pengguna mengatur foto melalui menu **Profile**. File foto dan banner disimpan di Supabase Storage bucket `site-media`.
- Jika database sudah pernah dipasang, jalankan file `update_profile_banner.sql` di Supabase SQL Editor. Jika memasang dari awal, `supabase.sql` sudah mencakup perubahan tersebut.
- Pastikan akun yang digunakan sebagai admin sudah memiliki `profiles.role = 'admin'`.
- Untuk Vercel: impor folder proyek ini sebagai static site; Framework Preset pilih **Other**, Build Command dan Output Directory dikosongkan (root proyek berisi `index.html`). Jangan mengunggah `config.example.js` sebagai pengganti `config.js`.
- `config.js` tetap harus berisi Project URL dan anon/public key milik Supabase yang digunakan. Jangan pernah memasukkan service_role/secret key ke frontend.
- Setelah deploy, tambahkan domain Vercel ke Supabase Authentication > URL Configuration > Site URL dan Redirect URLs.


## Upload gambar QRIS
Untuk website yang sudah berjalan, buka Supabase → SQL Editor, jalankan `update_qris_upload.sql`, lalu deploy ulang folder ini ke Vercel. Di panel admin → Pembayaran, pilih/edit metode QRIS dan unggah gambar JPG/PNG/WebP maksimal 5 MB. Gambar QRIS hanya ditampilkan setelah pengguna memilih metode tersebut di halaman Deposit. Pastikan akun yang mengunggah memiliki role `admin`.

\n\n## Statistik halaman utama\n\nLanding page menampilkan jumlah pengguna terdaftar, total pesanan, dan layanan aktif dari database. Jika database Supabase kamu sudah dibuat sebelum update ini, jalankan isi file `update_public_stats.sql` satu kali di Supabase Dashboard → SQL Editor → Run. File `supabase.sql` juga sudah memuat fungsi tersebut untuk instalasi baru.\n\nBanner halaman utama tetap dikelola dari Panel Admin → Banner; banner aktif akan tampil di bagian paling atas halaman publik.\n