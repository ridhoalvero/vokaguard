# MAKALAH ARSITEKTUR MULTI-TIER DAN OTOMASI BASH: PENERAPAN PADA PROYEK VOKAGUARD

**Modul 13 Mata Kuliah Sistem Operasi — Proyek Kelompok VokaGuard**\
**Kelas C - Kelompok 5**\
**Program Studi Sarjana Terapan Teknologi Informasi dan Kecerdasan Artifisial**\
**Sekolah Vokasi — Universitas Sebelas Maret (2026)**

---

## Anggota Kelompok

| No | Nama | NIM |
| --- | --- | --- |
| 1 | Randhu Hutama Syachlin | 21116152620060 |
| 2 | Ratri Dyah Ayu Puspaningrum | 21116152610062 |
| 3 | Ridho Alvero | 21116152610067 |
| 4 | Riviana Arindah | 21116152610069 |
| 5 | Zuhrah Raasyidah Nugraheni | 21116152610082 |

**Dosen Pengampu:** Dr. Ovide Decroly Wisnu Ardhi, S.T., M.Eng.

---

## BAB I: PENDAHULUAN

### 1.1 Latar Belakang

Aplikasi web di server produksi umumnya disusun dalam arsitektur *multi-tier* (gerbang web, aplikasi *backend*, dan basis data) agar setiap tingkat memiliki tugas, hak akses, dan batas jaringan terpisah. Penyiapan arsitektur ini secara manual rawan kesalahan dan *configuration drift*.

Modul 13 (UK5 *Milestone* 2) menjawab persoalan ini dengan merancang arsitektur *multi-tier* terintegrasi, mengotomasi penyediaan lingkungan secara idempoten dengan *advanced Bash scripting* (*strict mode* dan *signal trapping*), serta mengemas aplikasi menjadi unit layanan `systemd` ber-*sandbox*. Pada proyek VokaGuard, rancangan ini diwujudkan melalui Nginx sebagai *gateway*, layanan *backend* berbahasa Go, dan PostgreSQL sebagai basis data terisolasi.

### 1.2 Rumusan Masalah

1. Bagaimana rancangan arsitektur *multi-tier* dan prinsip desainnya (isolasi layanan, *least privilege*, dan idempotensi) pada Modul 13?
2. Bagaimana *Bash strict mode*, penjebakan sinyal (*signal trapping*), dan pola idempoten digunakan agar skrip otomasi tangguh dan aman dijalankan berulang?
3. Bagaimana deteksi distribusi, pengelolaan variabel lingkungan, dan *templating* konfigurasi dilakukan secara otomatis dan tanpa interaksi?
4. Bagaimana unit layanan `systemd` disusun, diperkuat dengan *sandboxing*, dan diaudit dengan `systemd-analyze security`?
5. Bagaimana Nginx dikonfigurasi sebagai *reverse proxy* yang meneruskan identitas klien ke aplikasi?
6. Bagaimana penerapan konsep tersebut pada VokaGuard, dan seberapa kuat bukti yang tersedia?

### 1.3 Tujuan Penulisan

1. Menjelaskan konsep arsitektur *multi-tier*, idempotensi, *Bash scripting* tangguh, dan `systemd` sebagaimana disajikan pada Modul 13.
2. Menguraikan pola skrip dan konfigurasi yang diajarkan modul beserta fungsi tiap barisnya.
3. Menganalisis cuplikan skrip, unit layanan, dan keluaran pengujian dari proyek VokaGuard yang relevan dengan Modul 13.
4. Memetakan bukti yang tersedia terhadap rubrik *deliverables* UK5.
5. Menyampaikan secara jujur keterbatasan bukti serta bagian yang masih perlu dilengkapi.

---

## BAB II: LANDASAN TEORI

### 2.1 Arsitektur Multi-Tier

Klien publik mengakses **Tier 1** (Nginx *reverse proxy* pada port $80$/$443$), Nginx meneruskan permintaan ke **Tier 2** (aplikasi *backend* via *loopback* port $8000$), dan aplikasi mengakses **Tier 3** (basis data pada *loopback*). Tiga prinsip desain utamanya adalah:

* **Isolasi layanan:** Basis data tidak terekspos ke IP publik.
* **Least privilege:** Proses berjalan di bawah *dedicated system user* tanpa *shell* (`/sbin/nologin`).
* **Idempotensi:** Skrip dapat dijalankan berulang kali tanpa merusak konfigurasi yang sudah ada.

### 2.2 Idempotensi dan Infrastruktur Idempoten

Skrip idempoten selalu menghasilkan keadaan akhir yang sama baik dijalankan sekali maupun berkali-kali, mencegah duplikasi entri konfigurasi dan *configuration drift* dengan selalu memeriksa kondisi sistem sebelum mengeksekusi perubahan.

### 2.3 Bash Scripting yang Tangguh

*Strict mode* menggunakan `set -euo pipefail`: `-e` (*errexit*), `-u` (*nounset*), dan `-o pipefail`. Dilengkapi dengan perintah `trap` untuk menangkap sinyal `ERR` (melaporkan baris dan perintah gagal) serta `INT`/`TERM` (membersihkan berkas sementara dan keluar dengan kode `130`).

### 2.4 Manajemen Konfigurasi dan Secret

Menerapkan standar *zero hardcoded credentials*: nilai sensitif disimpan dalam berkas `.env` berizin `0600`, divalidasi dengan `${VAR:?pesan}`, dan dirender ke konfigurasi layanan menggunakan `envsubst`.

### 2.5 Dukungan Multi-Distro dan Instalasi Non-Interaktif

Identitas distribusi dideteksi melalui `/etc/os-release` (variabel `ID`), lalu diarahkan ke `dnf install -y` (keluarga RHEL) atau `apt-get` dengan `DEBIAN_FRONTEND=noninteractive` (keluarga Debian/Ubuntu).

### 2.6 Unit Layanan Systemd

Unit file terdiri dari `[Unit]`, `[Service]`, dan `[Install]`. Direktif `User` dan `Group` menjalankan layanan sebagai akun non-root, sementara `Restart=always` memberikan kemampuan *self-healing*.

### 2.7 Sandboxing dan Audit Keamanan Unit

Direktif seperti `ProtectSystem=strict`, `PrivateTmp=true`, dan `NoNewPrivileges=true` mengurung proses pada level kernel. Skor paparan diukur dengan `systemd-analyze security` ($0.0$–$10.0$), dengan kategori `OK` pada rentang $0.0$–$3.5$.

### 2.8 Dependensi Layanan dan Socket Activation

`After=` mengatur urutan *startup*, `Requires=` adalah dependensi keras, dan `Wants=` adalah dependensi lunak. *Socket activation* memungkinkan `systemd` membuka soket lebih awal dan menyerahkannya kepada layanan saat diperlukan.

### 2.9 Nginx sebagai Reverse Proxy

Nginx meneruskan identitas klien asli melalui *header* `Host`, `X-Real-IP`, `X-Forwarded-For`, dan `X-Forwarded-Proto`, disertai pengaturan `proxy_connect_timeout` dan `proxy_read_timeout`.

### 2.10 Tata Kelola Repositori dan Kolaborasi Git

Skrip dipecah menjadi modul tahapan bernomor urut, divalidasi dengan `shellcheck`, bebas *hardcoded credentials*, dan memiliki distribusi *commit* Git yang seimbang antaranggota.

---

## BAB III: PEMBAHASAN

### 3.1 Penjelasan Materi Modul 13

**Tabel 1. Target *deliverables Milestone* 2 menurut Modul 13**

| Deliverable | Kriteria pada modul | Poin |
| :--- | :--- | :--- |
| **Master Installer (`deploy.sh`)** | Eksekusi *zero-intervention*, *strict mode*, multi-distro, dan terbukti idempoten pada dua kali eksekusi | 35 |
| **Custom Systemd Unit** | Pengguna sistem non-root, *auto-restart* (`Restart=always`), dan *kernel sandboxing* | 25 |
| **Konfigurasi Nginx Gateway** | *Reverse proxy loopback*, penerusan *header* IP klien, dan penanganan *timeout* | 20 |
| **Repositori Git dan dokumentasi** | Struktur rapi, *commit* seimbang antaranggota, dan `README` dengan diagram arsitektur | 20 |

### 3.2 Tahapan Pengerjaan

1. Rancang *blueprint* tiga tingkat dan struktur repositori.
2. Tulis pustaka bersama berisi *strict mode* dan `trap`.
3. Sediakan pengguna sistem khusus, direktori kerja, dan muat *secret* dari `.env`.
4. Deteksi distribusi dan pasang paket dependensi secara non-interaktif.
5. Konfigurasikan basis data terisolasi dan kemas aplikasi menjadi unit `systemd` ber-*sandbox*.
6. Render konfigurasi Nginx dari templat, uji sintaksis (`nginx -t`), lalu muat ulang.
7. Validasi hasil dengan `systemctl status`, uji *self-healing*, dan `systemd-analyze security`.

### 3.3 Blueprint Arsitektur dan Struktur Repositori

```text
project-root/
├── README.md               # Arsitektur & Quick Start
├── deploy.sh               # Master Idempotent Installer
├── env.example             # Template Environment Variable
├── systemd/
│   └── webapp.service      # Custom Systemd Unit
├── configs/
│   ├── nginx.conf          # Nginx Reverse Proxy Config
│   └── database.cnf        # Database Hardening Config
├── scripts/
│   ├── 01_setup_users.sh   # Provisioning User & Group
│   ├── 02_install_deps.sh  # Package Manager Automation
│   └── 03_configure_sec.sh # Firewall & SELinux Setup
└── tests/
    └── health_check.sh     # Automated Smoke & Load Test
```

### 3.4 Bash Strict Mode dan Signal Trapping

```bash
#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'

error_handler() {
    local line_no=$1
    local last_command=$2
    echo "[CRITICAL ERROR] Perintah '$last_command' gagal di baris $line_no!" >&2
    exit 1
}

trap 'error_handler $LINENO "$BASH_COMMAND"' ERR
trap 'echo "[INFO] Skrip dibatalkan oleh pengguna."; exit 130' INT TERM
```

### 3.5 Idempotensi dan Penyediaan User

```bash
[ -d /var/www/webapp ] || sudo mkdir -p /var/www/webapp
grep -qxF 'vm.swappiness = 10' /etc/sysctl.conf || echo 'vm.swappiness = 10' | sudo tee -a /etc/sysctl.conf
sudo ln -sfn /etc/nginx/sites-available/app /etc/nginx/sites-enabled/

getent group webapp >/dev/null || sudo groupadd -r webapp
if ! id -u webapp >/dev/null 2>&1; then
    sudo useradd -r -g webapp -s /sbin/nologin -d /var/www/webapp -m -c "Web Application Daemon" webapp
fi
```

### 3.6 Multi-Distro dan Konfigurasi Dinamis

```bash
if [ -f /etc/os-release ]; then
    . /etc/os-release
    OS_ID=$ID
else
    echo "OS tidak dikenali!" >&2 && exit 1
fi

case "$OS_ID" in
    rhel|rocky|almalinux|fedora)
        sudo dnf install -y nginx mariadb-server python3-pip ;;
    ubuntu|debian)
        export DEBIAN_FRONTEND=noninteractive
        sudo apt-get update -y
        sudo apt-get install -y nginx mariadb-server python3-pip ;;
    *)
        echo "Distro $OS_ID belum didukung!" >&2 && exit 1 ;;
esac
```

### 3.7 Unit Systemd Kustom dan Sandboxing

```ini
[Unit]
Description=Enterprise Multi-Tier Backend Application Service
After=network.target mariadb.service
Wants=mariadb.service

[Service]
Type=simple
User=webapp
Group=webapp
WorkingDirectory=/var/www/webapp
ExecStart=/usr/bin/python3 /var/www/webapp/app.py
Restart=always
RestartSec=5s

ProtectSystem=strict
ProtectHome=true
PrivateTmp=true
NoNewPrivileges=true
ReadWritePaths=/var/www/webapp/data /var/log/webapp

[Install]
WantedBy=multi-user.target
```

### 3.8 Audit Keamanan, Dependensi, dan Socket Activation

```bash
systemd-analyze security webapp.service
systemctl list-dependencies webapp.service
```

### 3.9 Siklus Hidup Layanan dan Uji Self-Healing

```bash
sudo systemctl daemon-reload
sudo systemctl enable --now webapp.service
MAIN_PID=$(systemctl show --property MainPID --value webapp.service)
sudo kill -9 $MAIN_PID
sleep 6
systemctl status webapp.service | grep "Active: active (running)"
```

### 3.10 Nginx sebagai Reverse Proxy

```nginx
server {
    listen 80;
    server_name _;

    location / {
        proxy_pass http://127.0.0.1:8000;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_connect_timeout 5s;
        proxy_read_timeout 60s;
    }
}
```

---

## BAB IV: HASIL DAN ANALISIS

### 4.1 Ruang Lingkup dan Keterbatasan Bukti

**Tabel 2. Pemetaan *deliverables* Modul 13 terhadap bukti yang tersedia**

| Deliverable | Bukti yang tersedia |
| :--- | :--- |
| **Master Installer** | Skrip tahap 01 sampai 04, *strict mode* dan `trap`, deteksi distro, keluaran eksekusi `deploy_all.sh` |
| **Custom Systemd Unit** | Unit file `vokaguard.service` dan `.socket`, status layanan, uji *self-healing*, dan skor keamanan (`3.1 OK`) |
| **Nginx Gateway** | Pemrosesan templat dan `nginx -t`, *header* pada aplikasi Go, tampilan *dashboard* |
| **Repositori Git dan dokumentasi** | `README` proyek |

### 4.2 Analisis Penyediaan User, Direktori, dan Secret

Tahap 01 (`scripts/01_setup_users.sh`) membuat grup dan pengguna sistem `vokaguard` dengan `/sbin/nologin`, menyiapkan direktori kerja berizin `0750` (dan `0700` untuk `/var/backups/vokaguard`), serta menyalin `.env` ke `/etc/vokaguard/vokaguard.env` (`root:vokaguard`, izin `0640`). Aplikasi Go membacanya melalui `os.Getenv()` untuk membentuk *connection string* PostgreSQL.

### 4.3 Analisis Strict Mode dan Signal Trapping

Pustaka bersama `lib_common.sh` menerapkan `set -euo pipefail`, `IFS=$'\n\t'`, fungsi `error_handler` yang mencantumkan nama skrip pemanggil (`BASH_SOURCE[1]`), baris, serta perintah gagal, dan pembersihan berkas sementara saat menerima sinyal `ERR`, `INT`, maupun `TERM`.

### 4.4 Analisis Deteksi Distro dan Instalasi Non-Interaktif

Tahap 02 (`scripts/02_install_deps.sh`) mendeteksi `ubuntu|debian` maupun `rhel|rocky|almalinux|fedora` dari `/etc/os-release` dan memasang `nginx`, `postgresql`, serta `golang` tanpa interaksi pengguna.

### 4.5 Analisis Konfigurasi PostgreSQL Terisolasi

Tahap 03 (`scripts/03_setup_postgres.sh`) mengonfigurasi `conf.d/99-vokaguard-hardening.conf` (`0600`), menambahkan aturan `pg_hba.conf` khusus untuk `127.0.0.1/32` dengan metode `scram-sha-256`, membuat *role* secara idempoten melalui blok SQL `DO`, dan menerapkan skema tabel dengan `ON_ERROR_STOP=1`.

### 4.6 Analisis Kompilasi, Unit Systemd, dan Nginx

Tahap 04 (`scripts/04_build_and_service.sh`) mengompilasi biner statis Go (`CGO_ENABLED=0 go build -ldflags="-s -w"`), memasang unit `systemd`, merender templat Nginx menggunakan `envsubst '${APP_PORT} ${DOMAIN_NAME}'`, menghapus situs `default`, dan memvalidasi sintaksis dengan `nginx -t`.

### 4.7 Analisis Unit Layanan dan Sandboxing

Unit `vokaguard.service` berjalan sebagai pengguna non-root `vokaguard` dengan `Restart=always`, `RestartSec=1s`, serta pengamanan kernel komprehensif (`ProtectSystem=strict`, `ProtectHome=true`, `PrivateTmp=true`, `PrivateDevices=true`, `NoNewPrivileges=true`, `CapabilityBoundingSet=`, `AmbientCapabilities=`, `SystemCallArchitectures=native`, dan `RestrictAddressFamilies=AF_INET AF_INET6 AF_UNIX`). Unit `vokaguard.socket` turut disediakan untuk mendukung *socket activation* pada FD 3.

### 4.8 Analisis Verifikasi Runtime

1. **Isolasi Port (`TEST 1`):** PostgreSQL hanya mendengarkan pada `127.0.0.1:5432`, aplikasi Go pada `127.0.0.1:8000`, dan Nginx pada `0.0.0.0:80`.
2. **Integrasi End-to-End (`TEST 3` & `4`):** `/healthz` mengembalikan `{"db":"connected","status":"ok"}` dan ekspor CSV ke `/var/lib/vokaguard/exports` berhasil di dalam *sandbox*.
3. **Self-Healing (`TEST 7`):** Setelah `SIGKILL`, PID berganti dari `12000` ke `12716` dalam waktu pemulihan terukur di bawah target $2$ detik.
4. **Audit Keamanan Systemd (`TEST 9`):** `systemd-analyze security vokaguard.service` menghasilkan **Overall exposure level: 3.1 OK** (satu temuan pada `UMask=` yang belum diketatkan).

### 4.9 Fungsi dan Manfaat Mekanisme Modul 13

**Tabel 3. Ringkasan fungsi dan manfaat mekanisme Modul 13 pada VokaGuard**

| Mekanisme | Fungsi | Manfaat |
| :--- | :--- | :--- |
| *Strict mode* dan `trap` | Menghentikan skrip saat galat, melaporkan baris penyebab, dan membersihkan berkas sementara | Mencegah keadaan sistem setengah jadi dan mempercepat pelacakan kesalahan |
| Pola idempoten | Memeriksa keadaan sebelum membuat atau mengubah | Skrip aman dijalankan ulang tanpa duplikasi atau galat |
| Deteksi distro | Memilih *package manager* dari `/etc/os-release` | Satu skrip untuk keluarga Debian dan RHEL |
| Berkas lingkungan dan `envsubst` | Memisahkan *secret* dan nilai konfigurasi dari kode | Tidak ada *credential* di repositori |
| Pengguna non-root | Menjalankan layanan sebagai `vokaguard` tanpa *shell* | Membatasi dampak bila layanan disusupi |
| *Sandboxing* `systemd` | Mengurung sistem berkas, *namespace*, dan *capability* | Skor paparan rendah (`3.1 OK`) |
| `Restart=always` | Menghidupkan ulang proses yang mati | *Self-healing* tanpa campur tangan manual |
| Nginx *reverse proxy* | Menjadi satu-satunya pintu masuk dan meneruskan *header* | *Backend* dan basis data tidak terekspos publik |

### 4.10 Keterkaitan dengan Modul 12 dan Proyek VokaGuard

Modul 13 membangun arsitektur aplikasi tiga tingkat yang terotomasi di atas fondasi prinsip *least privilege* dan segmentasi jaringan dari Modul 12.

---

## BAB V: PENUTUP

### 5.1 Kesimpulan

1. Arsitektur *multi-tier* VokaGuard memisahkan Nginx (`0.0.0.0:80`), aplikasi Go (`127.0.0.1:8000`), dan PostgreSQL (`127.0.0.1:5432`) secara terisolasi.
2. *Strict mode*, `trap`, dan pola idempoten memungkinkan `deploy_all.sh` dijalankan ulang tanpa galat dan tanpa interaksi.
3. Unit `systemd` berjalan di bawah pengguna non-root dengan *self-healing* otomatis dan skor paparan kernel `3.1 OK`.
4. *Header* `X-Real-IP` dan `X-Forwarded-Proto` diteruskan oleh Nginx dan dicatat ke basis data oleh aplikasi.

### 5.2 Saran

1. Lengkapi bukti eksekusi pertama pada lingkungan bersih, hasil `shellcheck`, isi `nginx.conf.template`, serta riwayat *commit* Git antaranggota.
2. Tambahkan `UMask=0077` dan `SystemCallFilter` pada `vokaguard.service` untuk menekan skor paparan di bawah $2.0$.
3. Periksa kembali titik pengukuran waktu pemulihan *self-healing* agar konsisten dengan nilai `RestartSec=1s`.
4. Ubah kepemilikan `/etc/vokaguard/vokaguard.env` menjadi `root:root` berizin `0600` dan gunakan `mktemp` untuk biner sementara hasil kompilasi.
5. Lakukan pengujian penerusan *header* dari perangkat lain pada jaringan untuk memvalidasi pencatatan alamat IP klien selain `127.0.0.1`.

---

## DAFTAR PUSTAKA

1. Ardhi, O. D. W. (2026). *Sistem Operasi Pertemuan 13: Team-Based Project Milestone 2, Arsitektur Multi-Tier dan Otomasi Bash* \[Modul perkuliahan\]. Program Studi Sarjana Terapan Teknologi Informasi dan Kecerdasan Artifisial, Sekolah Vokasi, Universitas Sebelas Maret.
2. Nemeth, E., Snyder, G., Hein, T. R., Whaley, B., & Mackin, D. (2017). *UNIX and Linux System Administration Handbook* (5th ed.). Addison-Wesley.
3. Shotts, W. (2019). *The Linux Command Line: A Complete Introduction* (2nd ed.). No Starch Press.
4. Silberschatz, A., Galvin, P. B., & Gagne, G. (2018). *Operating System Concepts* (10th ed.). John Wiley & Sons.
5. Tanenbaum, A. S., & Bos, H. (2015). *Modern Operating Systems* (4th ed.). Pearson.