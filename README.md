<div align="center">

# 🛡️ VokaGuard

**Enterprise Multi-Tier Telemetry & Audit Service**

Deployment satu perintah · Keamanan berlapis · Pemulihan mandiri · Backup terenkripsi

![Ubuntu](https://img.shields.io/badge/Ubuntu-24.04_LTS-E95420?logo=ubuntu&logoColor=white)
![RHEL family](https://img.shields.io/badge/RHEL_family-script_support-EE0000?logo=redhat&logoColor=white)
![Bash](https://img.shields.io/badge/Bash-strict_mode-4EAA25?logo=gnubash&logoColor=white)
![Go](https://img.shields.io/badge/Go-1.22-00ADD8?logo=go&logoColor=white)
![Nginx](https://img.shields.io/badge/Nginx-1.24-009639?logo=nginx&logoColor=white)
![PostgreSQL](https://img.shields.io/badge/PostgreSQL-16-4169E1?logo=postgresql&logoColor=white)
![systemd](https://img.shields.io/badge/systemd-sandboxed-1A1A1A)
![License](https://img.shields.io/badge/License-MIT-blue)

[Ringkasan](#-ringkasan) · [Arsitektur](#-arsitektur) · [Quick Start](#-quick-start) · [Cara Kerja](#-cara-kerja-deployment) · [Keamanan](#-keamanan-berlapis) · [Pengujian](#-pengujian-dan-hasil) · [Struktur](#-struktur-repositori)

</div>

---

## 📌 Ringkasan

**VokaGuard** adalah layanan web tiga tingkat (*multi-tier*) yang memantau kondisi server (CPU, memori, disk) dan **mencatat setiap akses** ke dalam basis data sebagai jejak audit. Proyek ini dibuat untuk **Praktikum Sistem Operasi** (UK4 dan UK5, Pertemuan 12 sampai 15) dan menjadi portofolio yang menggabungkan:

- **Otomasi infrastruktur:** seluruh server dipasang dengan satu perintah Bash, tanpa pertanyaan interaktif, dan aman dijalankan berulang (*idempotent*)
- **Keamanan sistem operasi:** firewall, MAC (SELinux/AppArmor), SSH hardening, Fail2ban, sudoers minimal, CIS lockdown, dan File Integrity Monitoring
- **Ketahanan layanan:** pemulihan otomatis saat proses dimatikan paksa dan halaman 503 aman saat database mati
- **Operasional:** backup database terenkripsi, prosedur *disaster recovery*, dan Technical Runbook

### Masalah yang diselesaikan

| Masalah umum | Solusi di VokaGuard |
| :--- | :--- |
| Sistem hanya jalan di komputer pembuatnya | Zero-touch provisioning pada VM kosong, `.env` dibuat otomatis |
| Menjalankan skrip dua kali merusak konfigurasi | Setiap langkah memeriksa kondisi dulu (`grep -qxF`, `getent`, `IF NOT EXISTS`, `ln -sfn`) |
| Database terekspos ke internet | Database dan backend hanya mendengarkan di `127.0.0.1` |
| Layanan mati dan harus dihidupkan manual | systemd `Restart=always`, pulih dalam ≤ 2 detik |
| Error aplikasi membocorkan password atau stack trace | Halaman 503 khusus tanpa informasi internal |
| Password tertulis di kode | Rahasia hanya di `.env` (izin `0600`), repo hanya berisi `env.example` |

---

## 🏗️ Arsitektur

```mermaid
flowchart LR
    C([Klien]) -- "HTTP :80" --> N

    subgraph VM["Server Linux (satu VM)"]
        direction LR
        N["<b>Tier 1: Gateway</b><br/>Nginx<br/>0.0.0.0:80"]
        A["<b>Tier 2: Backend</b><br/>Go · vokaguard.service<br/>127.0.0.1:8000"]
        D[("<b>Tier 3: Database</b><br/>PostgreSQL 16<br/>127.0.0.1:5432")]
        N -- "reverse proxy<br/>X-Real-IP · X-Forwarded-*" --> A
        A -- "SCRAM-SHA-256" --> D
    end
```

| Tier | Komponen | Alamat | Peran |
| :--- | :--- | :--- | :--- |
| 1 | Nginx 1.24 | `0.0.0.0:80` | Satu-satunya pintu masuk publik. Menyembunyikan versi server, meneruskan IP klien asli, dan menampilkan halaman 503 khusus bila backend gagal |
| 2 | Aplikasi Go (`vokaguard.service`) | `127.0.0.1:8000` | Membaca metrik sistem, melayani dashboard, mencatat audit akses, dan mengekspor CSV |
| 3 | PostgreSQL 16 | `127.0.0.1:5432` | Menyimpan metrik (`system_metrics`) dan log akses (`access_audit_logs`) |

### Alur satu permintaan

```mermaid
sequenceDiagram
    participant K as Klien
    participant N as Nginx
    participant G as Backend Go
    participant Q as Antrean Audit
    participant P as PostgreSQL

    K->>N: GET /
    N->>G: proxy_pass + X-Real-IP, X-Forwarded-Proto
    G->>G: Baca cache telemetri (diperbarui tiap 1 detik)
    alt Database online
        G-->>Q: Dorong event audit (non-blocking)
        G-->>N: 200 OK (dashboard HTML)
        Q->>P: INSERT access_audit_logs (asinkron)
    else Database offline
        G-->>N: 503 (halaman aman, tanpa stack trace)
    end
    N-->>K: Respons
```

### Mengapa performanya tinggi

Dua keputusan desain membuat backend tetap cepat saat beban besar:

1. **Cache telemetri 1 detik.** CPU, memori, disk, dan status database dibaca satu kali per detik oleh *goroutine* latar belakang. Request hanya membaca cache, bukan menghitung ulang atau menyentuh database.
2. **Audit asinkron.** Setiap akses dimasukkan ke *channel* berkapasitas 4.096 dan ditulis ke database oleh *worker* terpisah. Jika antrean penuh saat serangan ekstrem, event dibuang dengan aman agar request tidak tertahan.

Pool koneksi database dibatasi **30 koneksi terbuka** dan **15 menganggur**, dengan umur koneksi maksimal 5 menit.

---

## 🚀 Quick Start

**Prasyarat:** VM bersih **Ubuntu 24.04 LTS** (teruji), akses `sudo`, dan koneksi internet. Skrip juga memuat cabang untuk keluarga RHEL (RHEL, Rocky, AlmaLinux, Fedora), tetapi cabang itu belum diuji eksekusi.

```bash
# 1. Ambil repositori
git clone https://github.com/ridhoalvero/vokaguard.git
cd vokaguard

# 2. Pastikan skrip bisa dieksekusi (diperlukan bila repo diunduh sebagai ZIP)
chmod +x deploy.sh scripts/*.sh tests/*.sh

# 3. Deploy penuh, tanpa prompt
sudo ./scripts/deploy_all.sh --env=production
echo "Exit code: $?"            # 0 = sukses

# 4. Verifikasi menyeluruh
./tests/verify_health.sh --full
```

Setelah selesai:

| Alamat | Isi |
| :--- | :--- |
| `http://localhost/` | Dashboard telemetri dan log audit |
| `http://localhost/healthz` | `{"db":"connected","status":"ok"}` |

> Berkas `.env` dibuat otomatis dari `env.example` dengan **password acak 20 karakter** (dari `/dev/urandom`) dan izin `0600`. Tidak ada kata sandi yang perlu diketik.

### Konfigurasi (`.env`)

| Variabel | Contoh | Fungsi |
| :--- | :--- | :--- |
| `APP_PORT` | `8000` | Port backend (loopback) |
| `DOMAIN_NAME` | `vokaguard.local` | `server_name` pada Nginx |
| `DB_HOST` / `DB_PORT` | `127.0.0.1` / `5432` | Alamat database |
| `DB_NAME` / `DB_USER` | `vokaguard_db` / `vokaguard_user` | Nama database dan role |
| `DB_PASS` | *(acak otomatis)* | Password role database |
| `BACKUP_PASSPHRASE` | *(acak otomatis)* | Passphrase enkripsi GPG untuk backup |
| `MGMT_SUBNET` | `192.168.10.0/24` | Subnet manajemen untuk aturan SSH di firewall |

---

## ⚙️ Cara Kerja Deployment

`scripts/deploy_all.sh` memanggil `deploy.sh`, yang membuat `.env` bila belum ada, memvalidasi variabel wajib, lalu menjalankan **enam tahap berurutan**:

```mermaid
flowchart LR
    S0["deploy_all.sh"] --> E[".env otomatis<br/>+ validasi variabel"]
    E --> S1["01<br/>User &<br/>direktori"]
    S1 --> S2["02<br/>Deteksi OS &<br/>paket"]
    S2 --> S3["03<br/>PostgreSQL<br/>terisolasi"]
    S3 --> S4["04<br/>Build Go,<br/>systemd, Nginx"]
    S4 --> S5["05<br/>Perimeter<br/>security"]
    S5 --> S6["06<br/>CIS, FIM,<br/>logrotate"]
    S6 --> OK(["✅ Selesai"])
```

| Tahap | Skrip | Yang dilakukan |
| :---: | :--- | :--- |
| 01 | `01_setup_users.sh` | Membuat user sistem `vokaguard` (shell `/sbin/nologin`), membuat direktori kerja dengan izin ketat, dan menyalin `.env` ke `/etc/vokaguard/vokaguard.env` (`root:vokaguard`, `0640`) |
| 02 | `02_install_deps.sh` | Mendeteksi distro dari `/etc/os-release`, lalu memasang Nginx, PostgreSQL, Go, Fail2ban, Lynis, ApacheBench, Nmap, GnuPG, dan logrotate secara non-interaktif (`apt-get` atau `dnf`) |
| 03 | `03_setup_postgres.sh` | Mengunci PostgreSQL ke loopback, membuat aturan `pg_hba` (satu database, satu user, satu alamat, SCRAM), membuat role dan database, lalu menerapkan skema |
| 04 | `04_build_and_service.sh` | Mengompilasi biner Go statis, memasang unit systemd, merender konfigurasi Nginx dari templat dengan `envsubst`, menguji `nginx -t`, lalu me-reload Nginx |
| 05 | `05_configure_sec.sh` | Sysctl tuning, MAC (SELinux/AppArmor), firewall, SSH hardening, Fail2ban, dan sudoers granular |
| 06 | `06_cis_fim_logrotate.sh` | CIS Level 1 lockdown, baseline SHA-256 beserta cron per jam, dan retensi log 30 hari |

### Prinsip skrip Bash

- **Strict mode:** `set -euo pipefail` dan `IFS=$'\n\t'` pada pustaka bersama `lib_common.sh`
- **Penanganan galat:** `trap ... ERR` melaporkan nama skrip, perintah, dan nomor baris penyebab, lalu membersihkan berkas sementara
- **Penanganan sinyal:** `trap ... INT TERM` keluar rapi dengan kode `130`
- **Idempoten:** setiap perubahan didahului pemeriksaan keadaan, sehingga eksekusi ulang tidak menduplikasi user, tabel, atau baris konfigurasi

---

## 🔐 Keamanan Berlapis

Pertahanan disusun dalam empat lapis (*defense-in-depth*). Bila satu lapis ditembus, lapis berikutnya tetap menahan.

| Lapis | Fokus | Implementasi |
| :---: | :--- | :--- |
| **1** | Perimeter jaringan | firewalld (zona `public` plus rich rules) atau UFW. Port `5432` dan `8000` ditutup dari luar. Nginx menyembunyikan versi (`server_tokens off`) |
| **2** | Akses dan autentikasi | OpenSSH hardening, Fail2ban, dan sudoers granular |
| **3** | Kernel dan sandbox | SELinux (booleans dan `fcontext`) atau AppArmor, serta sandboxing systemd |
| **4** | Integritas dan audit | File Integrity Monitoring SHA-256, logrotate 30 hari, dan audit Lynis |

<details>
<summary><b>Detail lapis 2: akses dan autentikasi</b></summary>

- **SSH** (`configs/50-hardening.conf`): `PermitRootLogin prohibit-password`, `PubkeyAuthentication yes`, `MaxAuthTries 3`, `X11Forwarding no`, `PermitEmptyPasswords no`, dan batas sesi tidak aktif sekitar 10 menit. `PasswordAuthentication no` hanya ditambahkan bila `authorized_keys` ditemukan (*safe mode*), supaya administrator tidak terkunci.
- **Fail2ban** (`configs/jail.local`): jail `sshd`, 5 kegagalan dalam 10 menit memblokir IP selama 1 jam. Bila firewalld aktif, pemblokiran memakai `firewallcmd-rich-rules`.
- **Sudoers** (`configs/sudoers-vokaguard`): grup `%vokaguard` hanya boleh menjalankan 5 perintah `systemctl` yang spesifik (restart, reload, status untuk Nginx dan restart, status untuk `vokaguard.service`). Tidak ada `NOPASSWD`, izin berkas `0440`, dan divalidasi dengan `visudo -cf`.

</details>

<details>
<summary><b>Detail lapis 3: systemd sandboxing</b></summary>

`systemd/vokaguard.service` menjalankan backend sebagai user non-root dengan batasan berikut:

| Kelompok | Direktif |
| :--- | :--- |
| Filesystem dan namespace | `ProtectSystem=strict`, `ProtectHome=true`, `PrivateTmp=true`, `PrivateDevices=true`, `ReadWritePaths=` hanya `/var/lib/vokaguard/exports` dan `/var/log/vokaguard` |
| Hak istimewa | `NoNewPrivileges=true`, `CapabilityBoundingSet=` dan `AmbientCapabilities=` dikosongkan |
| Kernel | `ProtectKernelTunables`, `ProtectKernelModules`, `ProtectKernelLogs`, `ProtectControlGroups` |
| Pembatasan lain | `RestrictNamespaces`, `LockPersonality`, `RestrictRealtime`, `RestrictSUIDSGID`, `SystemCallArchitectures=native`, `RestrictAddressFamilies=AF_INET AF_INET6 AF_UNIX` |

Skor `systemd-analyze security` saat ini **3.1 (OK)**.

</details>

<details>
<summary><b>Detail lapis 4: integritas, log, dan CIS</b></summary>

- **FIM:** `sha256sum` atas berkas kritis (`/etc/passwd`, `/etc/shadow`, `/etc/nginx/nginx.conf`, unit `vokaguard.service`, konfigurasi SSH, dan konfigurasi Nginx) disimpan di `/var/log/sys_baseline.sha256` (`0600`). Cron `/etc/cron.d/vokaguard-fim` memeriksanya **setiap jam** dan mencatat peringatan ke syslog bila ada perubahan.
- **Logrotate:** rotasi harian, simpan 30 salinan, kompresi, dan berkas baru berizin `0640`.
- **CIS Level 1:** menonaktifkan layanan lama (`telnet`, `rsh`, `rexec`, `tftp`, `avahi-daemon`), mengunci akun sistem tidak aktif, dan menegakkan izin `/etc/shadow` (`0600`) serta `/etc/sudoers` (`0440`).
- **Sysctl:** `vm.swappiness=10`, `net.core.somaxconn=2048`, `net.ipv4.tcp_syncookies=1`.

</details>

<details>
<summary><b>Detail PostgreSQL terisolasi</b></summary>

`configs/database.cnf` diterapkan sebagai `conf.d/99-vokaguard-hardening.conf`:

| Parameter | Nilai | Tujuan |
| :--- | :--- | :--- |
| `listen_addresses` | `127.0.0.1` | Tidak dapat dijangkau dari jaringan |
| `password_encryption` | `scram-sha-256` | Hash password modern |
| `max_connections` | `150` | Batas koneksi |
| `statement_timeout` | `15000` ms | Query lama dihentikan |
| `idle_in_transaction_session_timeout` | `30000` ms | Transaksi menggantung dihentikan |
| `log_connections` / `log_disconnections` | `on` | Jejak koneksi |

Aturan `pg_hba` hanya mengizinkan **satu database, satu user, satu alamat** (`127.0.0.1/32`) dengan SCRAM.

</details>

---

## 💪 Ketahanan dan Pemulihan

### Self-healing

`Restart=always` dengan `RestartSec=1s` membuat systemd menghidupkan ulang backend segera setelah dimatikan paksa (`kill -9`). Target MTTR kurang dari atau sama dengan 2 detik.

### Chaos testing (`tests/chaos_injection.sh`)

| Skenario | Tindakan | Hasil yang diharapkan |
| :--- | :--- | :--- |
| 1 | `kill -9` pada backend | PID baru muncul dalam ≤ 2 detik |
| 2 | Hentikan PostgreSQL | Halaman 503 khusus **tanpa** `password=`, `panic:`, atau `goroutine`. Setelah database hidup, layanan kembali HTTP 200 |
| 3 | Verifikasi FIM | Seluruh baseline SHA-256 cocok |

### Backup terenkripsi dan disaster recovery

```bash
sudo bash scripts/backup_restore_db.sh backup     # pg_dump + GPG AES-256
sudo bash scripts/backup_restore_db.sh restore    # pulihkan dari backup terbaru
```

Backup disimpan di `/var/backups/vokaguard/` (direktori `0700`, berkas `0600`) dengan *symlink* `pg_backup_latest.sql.gpg`. Urutan restore:

1. Hentikan Nginx supaya tidak ada tulisan baru saat data ditimpa
2. Dekripsi berkas GPG ke berkas sementara
3. Pulihkan dengan `psql`, lalu hapus berkas sementara
4. Nyalakan Nginx dan periksa `/healthz`

---

## 🧪 Pengujian dan Hasil

`./tests/verify_health.sh --full` menjalankan 9 pengujian:

| # | Pengujian | Yang diperiksa |
| :---: | :--- | :--- |
| 1 | Isolasi port | Hanya Nginx di `0.0.0.0:80`, lainnya di loopback |
| 2 | Status layanan | Nginx, backend, dan PostgreSQL aktif, serta swap di bawah 500 MB |
| 3 | Smoke test HTTP | `/healthz` dan dashboard melalui Nginx |
| 4 | Sandbox | Ekspor CSV ke `ReadWritePaths` berhasil |
| 5 | FIM | Verifikasi baseline SHA-256 |
| 6 | Stress test | ApacheBench 5.000 request, concurrency 100 |
| 7 | Self-healing | `kill -9` lalu PID baru |
| 8 | Backup GPG | Berkas `.sql.gpg` terbentuk |
| 9 | Audit systemd | `systemd-analyze security` |

Diukur pada **Ubuntu 24.04** (Nginx 1.24.0, PostgreSQL 16.15), 1 Desember 2026:

| Metrik | Hasil |
| :--- | :--- |
| Deployment berulang | 2 eksekusi penuh tanpa galat dan tanpa duplikasi |
| ApacheBench (5.000 req, c=100) | **0 gagal**, 9.596 sampai 10.040 req/s, rata-rata ±10 ms per request |
| Self-healing | PID berganti dalam ≤ 2 detik |
| Swap saat beban | 0 KB |
| `systemd-analyze security` | **3.1 (OK)** |
| Lynis Hardening Index | **83 / 100** (target ≥ 80) |

> Pengukuran dilakukan melalui *loopback* pada satu VM, sehingga angka throughput tidak mencerminkan performa jaringan sebenarnya.

Untuk audit silang antarkelompok: `bash tests/peer_audit_suite.sh <IP_TARGET>` menjalankan pemindaian Nmap, stress test ApacheBench, dan pemeriksaan header HTTP.

---

## 🌐 Endpoint

| Endpoint | Metode | Fungsi |
| :--- | :---: | :--- |
| `/` | GET | Dashboard (CPU load, memori, disk) dan 10 log audit terbaru. Mengembalikan 503 bila database offline |
| `/healthz` | GET | JSON status. `200` bila database terhubung, `503` bila tidak |
| `/health` | GET | Pemeriksaan kesehatan. Menampilkan halaman 503 khusus bila database offline |
| `/api/metrics` | GET | Metrik sistem dalam JSON |
| `/api/reports/export` | POST | Ekspor snapshot metrik ke CSV di `/var/lib/vokaguard/exports` |

---

## 📁 Struktur Repositori

```text
vokaguard/
├── deploy.sh                 # Orkestrator utama (idempoten)
├── env.example               # Template konfigurasi (tanpa rahasia)
├── RUNBOOK.md                # Technical Runbook 6 bab
├── app/
│   ├── main.go               # Backend Go (telemetri, audit asinkron, endpoint)
│   ├── go.mod
│   └── templates/            # Template dashboard
├── configs/
│   ├── nginx.conf.template   # Reverse proxy dan halaman 503
│   ├── database.cnf          # Hardening PostgreSQL
│   ├── schema.sql            # Skema tabel
│   ├── 50-hardening.conf     # SSH
│   ├── jail.local            # Fail2ban
│   ├── sudoers-vokaguard     # Sudoers minimal
│   └── logrotate-vokaguard   # Retensi log
├── scripts/
│   ├── deploy_all.sh         # Entrypoint satu perintah
│   ├── lib_common.sh         # Strict mode, trap, penanganan galat
│   ├── 01_setup_users.sh     # Tahap 01-06
│   ├── ...
│   ├── 06_cis_fim_logrotate.sh
│   ├── check_integrity.sh    # Pemeriksaan FIM
│   ├── backup_restore_db.sh  # Backup dan restore GPG
│   └── run_lynis_audit.sh    # Audit Lynis
├── systemd/
│   ├── vokaguard.service     # Unit ber-sandbox
│   └── vokaguard.socket      # Referensi socket activation (opsional)
├── tests/
│   ├── verify_health.sh      # Verifikasi 9 pengujian
│   ├── chaos_injection.sh    # Uji kegagalan
│   └── peer_audit_suite.sh   # Audit silang Nmap + ApacheBench
└── docs/                     # Dokumentasi pendukung
```

---

## 🛠️ Troubleshooting

| Gejala | Penyebab | Solusi |
| :--- | :--- | :--- |
| `Permission denied` saat menjalankan skrip | Izin eksekusi hilang (umum bila repo diunduh sebagai ZIP) | `chmod +x deploy.sh scripts/*.sh tests/*.sh` |
| `PROJECT_ROOT: unbound variable` | Skrip tahap 01 sampai 06 dijalankan satu per satu | Jalankan lewat `sudo ./scripts/deploy_all.sh --env=production`, atau `export PROJECT_ROOT="$PWD"` dan `source .env` lebih dulu |
| `vokaguard.service: Start request repeated too quickly` | `/etc/vokaguard/vokaguard.env` kosong atau tidak ada | Jalankan ulang deployment penuh, atau `sudo install -o root -g vokaguard -m 640 .env /etc/vokaguard/vokaguard.env` lalu `sudo systemctl restart vokaguard` |
| `ufw: command not found` | UFW tidak terpasang pada VM | Pasang UFW atau firewalld, lalu jalankan ulang tahap 05 |
| `/healthz` mengembalikan `503` | PostgreSQL mati atau kredensial tidak cocok | `systemctl status postgresql`, lalu periksa `DB_PASS` pada `.env` |
| Semua IP di log audit `127.0.0.1` | Dashboard diakses dari mesin yang sama | Wajar. Akses dari perangkat lain untuk melihat IP klien sebenarnya |

Prosedur lengkap tersedia di [`RUNBOOK.md`](./RUNBOOK.md).

---

## ⚠️ Batasan yang Diketahui

Dicatat secara terbuka agar dapat ditindaklanjuti:

- `UMask=` pada unit systemd belum diatur, sehingga skor eksposur masih 3.1. Menambahkan `UMask=0027` direkomendasikan.
- Lalu lintas masih **HTTP** (port 80). TLS/HTTPS belum diaktifkan, dan jalur UFW belum membuka port 443.
- Penerusan `X-Real-IP` baru teruji dari mesin yang sama. Perlu uji dari perangkat lain.
- Cabang instalasi untuk keluarga RHEL ditulis dalam skrip tetapi **belum diuji eksekusi**. Pengujian dilakukan pada Ubuntu 24.04.
- Uji FIM pada `verify_health.sh` tidak menampilkan hasil PASS atau FAIL pada lingkungan uji. Perlu diperiksa izin `check_integrity.sh`.
- Unit `vokaguard.socket` hanya disalin dan tidak diaktifkan, sehingga backend membuka socket sendiri.

## 🗺️ Rencana Pengembangan

- [ ] Aktifkan TLS/HTTPS dengan redirect otomatis dari HTTP
- [ ] Tambahkan `UMask=0027` dan `SystemCallFilter` pada unit systemd
- [ ] Uji penerusan `X-Real-IP` dari klien lain
- [ ] Uji cabang instalasi RHEL pada Rocky Linux atau AlmaLinux
- [ ] Integrasi `shellcheck` melalui GitHub Actions

---

## 👥 Tim

**Praktikum Sistem Operasi · Kelas C · Kelompok 5**
Program Studi D4 Teknologi Informasi dan Kecerdasan Artifisial, Sekolah Vokasi, Universitas Sebelas Maret

| Nama |
| :--- |
| Randhu Hutama Syachlin |
| Ratri Dyah Ayu Puspaningrum |
| Ridho Alvero |
| Riviana Arindah |
| Zuhrah Raasyidah Nugraheni |

Dosen pengampu: **Dr. Ovide Decroly Wisnu Ardhi, S.T., M.Eng.**

## 📄 Lisensi

Dirilis di bawah [Lisensi MIT](./LICENSE).
