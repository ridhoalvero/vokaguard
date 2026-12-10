# LAPORAN PRAKTIKUM SISTEM OPERASI

## Pertemuan Ke-14 — Network Isolation & Peer Testing (Proyek Kelompok VokaGuard)

**Kelas C - Kelompok 5**\
**Program Studi Sarjana Terapan Teknologi Informasi dan Kecerdasan Artifisial**\
**Sekolah Vokasi — Universitas Sebelas Maret (2026)**

---

## Anggota Kelompok

| No | Nama | NIM |
| --- | --- | --- |
| 1 | Randhu Hutama Syachlin | 21116152610060 |
| 2 | Ratri Dyah Ayu Puspaningrum | 21116152610062 |
| 3 | Ridho Alvero | 21116152610067 |
| 4 | Riviana Arindah | 21116152610069 |
| 5 | Zuhrah Raasyidah Nugraheni | 21116152610082 |

**Dosen Pengampu:** Dr. Ovide Decroly Wisnu Ardhi, S.T., M.Eng.

---

## BAGIAN 1: IDENTITAS PENGUJIAN & ARSITEKTUR SISTEM TERUJI

Validasi keamanan (*hardening*), ketahanan layanan (*resilience*), dan audit silang infrastruktur pada proyek terpadu **VokaGuard Integrated Enterprise Multi-Tier OS Portfolio** sesuai ketentuan Pertemuan 14 (UK5 *Milestone* 3).

| Parameter Audit | Spesifikasi & Hasil Verifikasi Empiris |
| :--- | :--- |
| **Nama Sistem / Repositori** | VokaGuard Enterprise Multi-Tier Telemetry & Audit Service (`~/vokaguard`) |
| **Host & Sistem Operasi Target** | `VIKIALEKSANDRO` (User: `anomali`) — Ubuntu 24.04.1 LTS (Kernel Linux, Systemd Init) |
| **Stack Teknologi Multi-Tier** | Tier 1: Nginx 1.24.0 (Gateway/Reverse Proxy) \| Tier 2: Golang 1.22.2 Daemon \| Tier 3: PostgreSQL 16.15 |
| **Waktu Pelaksanaan Audit** | Selasa, 1 Desember 2026 (Pukul 00:45 – 01:27 WIB) |
| **Cakupan Pengujian (P14)** | 1) Replikasi Otomatis & Idempotensi; 2) CIS Level 1 Lockdown, FIM SHA-256 & Logrotate; 3) Isolasi Port & Perimeter Hardening; 4) Stress Test ApacheBench ($5.000$ req, $c=100$); 5) Chaos Fault Injection & Self-Healing; 6) Backup Terenkripsi GPG AES-256 |
| **Status Keputusan Akhir** | **LULUS PENUH (PASS)** — Seluruh Layanan Aktif, Port Internal Terisolasi, $0\%$ Error pada $5.000$ Req, MTTR $\le 2$ Detik |

### 1.1 Topologi Layanan Multi-Tier & Model Pertahanan Berlapis (Defense-in-Depth)

```mermaid
flowchart LR
    Internet["Public Network"] -- "TCP :80 / :443" --> FW["Layer 1: Firewalld / UFW (Zone: Public + Rich Rules)"]
    FW --> Nginx["Tier 1: Nginx Gateway (Reverse Proxy & Custom 503)"]
    Nginx -- "Loopback HTTP 127.0.0.1:8000" --> App["Tier 2: VokaGuard Go Daemon (vokaguard.service - Sandboxed)"]
    App -- "Loopback TCP 127.0.0.1:5432" --> DB[("Tier 3: PostgreSQL (scram-sha-256 + database.cnf)")]
```

* **Layer 1 Perimeter Network Filtering:** Pembatasan akses masuk menggunakan `firewalld`/`ufw` sehingga hanya port `80/tcp` (HTTP Gateway) dan `22/tcp` (SSH terbatas) yang terbuka ke luar, sementara port `8000/tcp` dan `5432/tcp` diblokir dari zona publik.
* **Layer 2 Access & Authentication Hardening:** Penguatan OpenSSH (`/etc/ssh/sshd_config.d/50-hardening.conf`), pencegahan *brute-force* menggunakan Fail2ban (*jail* `sshd` aktif), serta hak akses administratif granular melalui `/etc/sudoers.d/vokaguard-admin` (izin `0440`).
* **Layer 3 Kernel MAC & Systemd Sandboxing:** Verifikasi profil AppArmor serta isolasi daemon `vokaguard.service` menggunakan user sistem non-interaktif `vokaguard` (`/sbin/nologin`) dengan pembatasan kapabilitas kernel (skor eksposur `systemd-analyze security`: `3.1 OK`).
* **Layer 4 File Integrity Monitoring (FIM) & Log Retention:** Pemantauan integritas berkas konfigurasi kritis setiap jam menggunakan baseline kriptografis SHA-256 (`/var/log/sys_baseline.sha256`) serta rotasi log otomatis selama 30 hari via `logrotate`.

---

## BAGIAN 2: HASIL UJI REPLIKASI OTOMATIS, CIS LOCKDOWN, FIM SHA-256, & LOGROTATE

### 2.1 Evaluasi Replikasi Otomatis & Idempotensi (Zero-Touch Provisioning)

Seluruh proses instalasi dependensi, inisialisasi database PostgreSQL, kompilasi biner Golang, konfigurasi Nginx Reverse Proxy, hingga penegakan keamanan CIS Benchmark dijalankan melalui satu titik masuk deterministik: `sudo ./scripts/deploy_all.sh --env=production`.

| Tahapan Eksekusi | Aktivitas Otomatisasi & Validasi Idempotensi | Interaksi | Status |
| :--- | :--- | :--- | :--- |
| **`[01/06]` Setup User & Direktori** | Membuat system user `vokaguard` (`/sbin/nologin`) serta direktori `/opt/vokaguard`, `/var/lib/vokaguard/exports`, `/var/log/vokaguard`, dan `/var/backups/vokaguard`. | 0 Prompt | **LULUS (Idempoten)** |
| **`[02/06]` Deteksi OS & Dependensi** | Mendeteksi keluarga Debian/Ubuntu via `/etc/os-release` dan memasang paket `nginx`, `postgresql`, `golang-go`, `fail2ban`, `lynis`, `apache2-utils`, `nmap`, `gnupg2`, `logrotate` secara non-interaktif. | 0 Prompt | **LULUS** |
| **`[03/06]` Isolasi PostgreSQL** | Menerapkan `configs/database.cnf` (`listen 127.0.0.1`, `scram-sha-256`) & skema tabel; pada *run* ulang terdeteksi `NOTICE: relation already exists, skipping`. | 0 Prompt | **LULUS (Idempoten)** |
| **`[04/06]` Build Go & Nginx Proxy** | Mengompilasi biner statis Golang ke `/opt/vokaguard/bin/vokaguard`, memasang `systemd` unit, dan memvalidasi sintaks `nginx -t` (`syntax is ok`). | 0 Prompt | **LULUS** |
| **`[05/06]` Perimeter Security** | Menerapkan `sysctl` tuning, verifikasi AppArmor, aturan firewall, OpenSSH hardening, Fail2ban *jail* `sshd`, serta `sudoers` granular (`0440`). | 0 Prompt | **LULUS** |
| **`[06/06]` CIS, FIM, & Logrotate** | Menonaktifkan *legacy services*, mengamankan izin `/etc/shadow` (`0600`), membuat baseline SHA-256, memasang cron FIM per jam & `logrotate` 30 hari. | 0 Prompt | **LULUS** |

### 2.2 Penegakan CIS Level 1 Lockdown, File Integrity Monitoring (FIM), & Logrotate

Skrip `scripts/06_cis_fim_logrotate.sh` bersama daemon `scripts/check_integrity.sh` menegakkan tiga pilar pertahanan operasional:

1. **CIS Benchmark Level 1 Lockdown:** Menghentikan dan menonaktifkan layanan jaringan warisan yang rentan (`telnet.socket`, `rsh.socket`, `rexec.socket`, `tftp.socket`, `avahi-daemon`), mengunci akun sistem non-aktif (`passwd -l`), serta menegakkan izin ketat pada berkas autentikasi (`/etc/shadow` `0600`, `/etc/passwd` & `/etc/group` `0644`, `/etc/sudoers` `0440`).
2. **File Integrity Monitoring (FIM SHA-256 + Hourly Cron):** Menghitung hash `sha256sum` terhadap berkas kritis (`/etc/passwd`, `/etc/shadow`, `/etc/nginx/nginx.conf`, `/etc/systemd/system/vokaguard.service`, `/etc/ssh/sshd_config`, `/etc/nginx/sites-available/vokaguard.conf`) dan menyimpannya pada `/var/log/sys_baseline.sha256` (`chmod 0600`). Pemeriksaan dijalankan otomatis setiap jam melalui `/etc/cron.d/vokaguard-fim` dan mencatat peringatan ke `syslog` (`auth.alert`) serta `/var/log/vokaguard/fim_alerts.log` bila terjadi modifikasi ilegal (*tampering*).
3. **Kebijakan Retensi Log 30 Hari (Logrotate):** Konfigurasi `/etc/logrotate.d/vokaguard` mengelola rotasi harian (`daily`) untuk `/var/log/vokaguard/*.log` dan `/var/log/nginx/*.log` selama 30 siklus (`rotate 30`) dengan kompresi gzip (`compress`, `delaycompress`) dan izin berkas baru `0640 vokaguard vokaguard`.

---

## BAGIAN 3: MATRIKS ISOLASI PORT & VALIDASI KEAMANAN PERIMETER

Pengujian isolasi jaringan dilakukan dengan memverifikasi *binding* alamat soket TCP aktif melalui perintah `ss -tulpn` (`[TEST 1] Verifikasi Isolasi Port Jaringan Loopback vs Public`):

| Port / Proto | Layanan / Proses | Bind Address | Status Eksposur | Keterangan Kontrol Keamanan |
| :--- | :--- | :--- | :--- | :--- |
| **`22/tcp`** | OpenSSH Server (`sshd`) | `0.0.0.0` (Restricted) | **OPEN (Terbatas)** | Dilindungi Fail2ban (*jail* `sshd`, `bantime 1h`, `maxretry 5`) & `50-hardening.conf` |
| **`80/tcp`** | Nginx Reverse Proxy | `0.0.0.0:80` | **OPEN (Gateway)** | Satu-satunya port aplikasi publik, `server_tokens off;`, meneruskan `X-Real-IP` |
| **`8000/tcp`** | Daemon VokaGuard Go | `127.0.0.1:8000` | **TERISOLASI (Loopback)** | Tidak dapat diakses dari luar VM, diblokir firewall & hanya melayani Nginx lokal |
| **`5432/tcp`** | PostgreSQL 16 RDBMS | `127.0.0.1:5432` | **TERISOLASI (Loopback)** | `listen_addresses = '127.0.0.1'` pada `database.cnf`; autentikasi `scram-sha-256` |
| **`9090/tcp`** | Cockpit Web Console | Tidak Aktif / Closed | **CLOSED (Aman)** | Tidak terpasang/tidak me-*listen*, permukaan serangan manajemen web dieliminasi |

---

## BAGIAN 4: HASIL UJI BEBAN KONKURENSI & SIMULASI KEGAGALAN (CHAOS TESTING)

### 4.1 Evaluasi Performa Uji Beban Konkurensi (ApacheBench 5.000 Requests, Concurrency 100)

Pengujian ketahanan beban trafik tinggi dijalankan melalui skrip `bash tests/verify_health.sh --full` menggunakan ApacheBench (`ab`) sebanyak $5.000$ permintaan HTTP dengan $100$ koneksi konkuren simultan:

| Metrik Pengujian Kinerja & Resilience | Ambang Batas Target | Hasil Aktual Terukur | Status Evaluasi |
| :--- | :--- | :--- | :--- |
| **Total Permintaan (Completed Requests)** | $5.000\text{ requests}$ | $5.000 / 5.000\text{ selesai}$ | **LULUS** |
| **Permintaan Gagal (Failed Requests)** | $0\text{ requests}$ ($0\%$) | $0\text{ requests}$ ($0,00\%$) | **LULUS** |
| **Throughput (Requests per Second / RPS)** | $> 500\text{ req/sec}$ | $10.039,92\text{ req/sec}$ (mean) | **LULUS ($>20\times$ Target)** |
| **Mean Time per Request (per Koneksi)** | $< 50\text{ ms}$ | $9,960\text{ ms}$ | **LULUS** |
| **Mean Time per Request (Concurrent)** | $< 1\text{ ms}$ | $0,100\text{ ms}$ | **LULUS** |
| **Penggunaan Swap Memory Saat Beban Puncak** | $< 500\text{ MB}$ | $0\text{ KB}$ ($0\text{ MB}$) | **LULUS** |
| **Pemulihan Proses (Self-Healing MTTR)** | $\le 2\text{ detik}$ (Target P14: $<5\text{s}$) | $\le 2\text{ detik}$ (PID `12716` $\rightarrow$ `12775`) | **LULUS** |
| **Enkripsi Backup Database (GPG AES-256)** | Terenkripsi & Tersimpan | `/var/backups/vokaguard/pg_backup_20261201_012137.sql.gpg` | **LULUS** |

### 4.2 Analisis Simulasi Kegagalan (Chaos Engineering / Fault Injection)

* **Skenario 1 — Terminasi Paksa Proses Backend (`kill -9` / `SIGKILL`):** Pada `[TEST 7] Uji Self-Healing Systemd`, proses utama `vokaguard.service` dihentikan secara paksa. Berkat konfigurasi `Restart=always`, daemon dipulihkan otomatis dari PID `12716` menjadi PID `12775` (serta PID `12000` menjadi PID `12716` pada pengujian tahap awal) dalam waktu $\le 2$ detik tanpa intervensi manual.
* **Skenario 2 — Kegagalan Upstream / Database (Custom 503 Failure Containment):** Pada `configs/nginx.conf.template`, kode kesalahan `502`, `503`, dan `504` dialihkan ke `/503_custom.html` yang menyajikan respons HTTP 503 terstruktur tanpa kebocoran *stack trace*, jalur berkas, maupun struktur basis data (*Zero Stack-Trace Leak*).
* **Stabilitas Sumber Daya Tanpa OOM Killer:** Selama dan sesudah pengujian $5.000$ permintaan konkuren, CPU Load Average terjaga pada $0.07$–$0.15$, memori stabil di $16.4\%$, disk root di $0.3\%$, dan penggunaan Swap tetap $0\text{ KB}$.

---

## BAGIAN 5: MATRIKS EVALUASI KEPATUHAN & REKOMENDASI PERBAIKAN

| No | Aspek Audit Pertemuan 14 | Temuan Empiris | Tindak Lanjut / Rekomendasi (Menuju P15) |
| :--- | :--- | :--- | :--- |
| 1 | **Replikasi Otomatis & Idempotensi** | Selesai $100\%$ *re-run* aman (*skipping existing tables*). | Pertahankan mekanisme *Zero-Touch* `.env` generator untuk pengujian *Clean VM*. |
| 2 | **Isolasi Port & Perimeter Network** | Port `5432` & `8000` terikat pada `127.0.0.1`; hanya port `80` & `22` terbuka. | Lengkapi bukti pemindaian Nmap lintas-VM ke `/tmp/peer_audit_evidence_*/nmap_scan.txt`. |
| 3 | **CIS Lockdown, FIM SHA-256, & Logrotate** | Baseline SHA-256 (`0600`), cron FIM per jam, & rotasi log 30 hari aktif. | Jalankan `scripts/run_lynis_audit.sh` dan lampirkan skor Lynis ($\ge 80$) pada Runbook Bab 6. |
| 4 | **ApacheBench Stress Test & Chaos MTTR** | $5.000$ req ($c=100$): $0$ failed, $10.039,92$ RPS, $9,960\text{ ms}$; MTTR $\le 2$ detik. | Arsipkan hasil *benchmark* bersama tangkapan layar *dashboard* telemetri. |
| 5 | **Systemd Kernel Sandboxing Score** | Skor eksposur `vokaguard.service` saat ini `3.1 OK` (`UMask=` belum diketatkan). | Tambahkan `UMask=0027`, `ProtectKernelTunables=true`, & `ProtectControlGroups=true` agar skor $< 2.0$ OK. |
| 6 | **Enkripsi Transport Layer (HTTPS/TLS)** | Dashboard & audit log berjalan pada HTTP (`80/tcp`, `X-Forwarded-Proto: http`). | Aktifkan TLS/HTTPS (port `443/tcp`) pada Nginx dengan *redirect* otomatis dari HTTP. |

---

## KESIMPULAN AKHIR AUDIT SILANG (UK5 MILESTONE 3 - PERTEMUAN 14)

Infrastruktur *multi-tier* VokaGuard (Nginx Reverse Proxy + Golang Async Engine + PostgreSQL 16) telah tervalidasi memenuhi seluruh kriteria ketahanan, keamanan perimeter, integritas berkas (FIM SHA-256), retensi log (`logrotate` 30 hari), isolasi port *loopback*, serta pemulihan otomatis (*Self-Healing* MTTR $\le 2$ detik). Dengan kinerja puncak mencapai $10.039,92\text{ req/sec}$ tanpa kegagalan ($0$ *failed requests* dari $5.000$ permintaan konkuren) dan cadangan basis data terenkripsi GPG AES-256 yang terverifikasi, sistem dinyatakan **LULUS** untuk melanjutkan tahap penyempurnaan skor *sandboxing* `systemd` ($< 2.0$ OK) dan enkripsi TLS untuk *Final Handover* pada Pertemuan 15.