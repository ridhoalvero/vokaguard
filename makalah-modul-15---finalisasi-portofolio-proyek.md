# LAPORAN RESMI PRAKTIKUM SISTEM OPERASI

## Pertemuan 15: Finalisasi Portofolio Proyek, Clean VM Replication, dan Live Demo (UK5)

**Program Studi D4 Teknologi Informasi dan Kecerdasan Artifisial**\
**Sekolah Vokasi — Universitas Sebelas Maret, Surakarta (2026)**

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

## A. TUJUAN PRAKTIKUM

1. Memvalidasi bahwa *deployment* sistem bisa berjalan di komputer virtual (VM) yang masih kosong tanpa kegagalan dan tanpa campur tangan manual.
2. Menyusun dokumen *Technical Runbook* dengan struktur 6 bab seperti standar dunia kerja.
3. Mempresentasikan hasil proyek secara langsung (*live demo*) selama 15 menit, termasuk *stress test* dan *chaos test*.
4. Melakukan serah terima (*handover*) proyek secara rapi: memberi tag rilis Git, membersihkan data rahasia, dan menyerahkan *Runbook*.
5. Mempertahankan keputusan rancangan sistem (arsitektur, *trade-off*, dan angka performa) di hadapan penguji.

---

## B. DASAR TEORI

### 2.1 Clean Slate VM dan Zero-Touch Provisioning

*Clean slate VM* adalah mesin virtual yang baru selesai diinstal sistem operasinya (RHEL 10 atau Ubuntu 24.04 LTS) tanpa konfigurasi atau paket tambahan. *Zero-touch provisioning* berarti seluruh pemasangan layanan berjalan otomatis lewat satu perintah tanpa pertanyaan interaktif.

### 2.2 Kriteria Replikasi yang Baik

Replikasi berhasil jika: (a) tidak meminta input (*zero prompt*), (b) mengembalikan *exit code* `0` (`echo $?`), dan (c) selesai kurang dari $5$ menit.

### 2.3 Idempotensi dan Strict Mode pada Bash

Skrip idempoten memberikan hasil akhir yang sama walau dijalankan berkali-kali. Keamanan skrip dijaga dengan `set -euo pipefail` dan `trap` untuk menangkap galat serta membersihkan berkas sementara.

### 2.4 Arsitektur Multi-Tier VokaGuard

| Tier | Komponen | Alamat | Fungsi |
| :--- | :--- | :--- | :--- |
| **1 (Gateway)** | Nginx *reverse proxy* | `0.0.0.0:80` | Satu-satunya pintu masuk dari luar |
| **2 (Backend)** | Aplikasi Go (`vokaguard.service`) | `127.0.0.1:8000` | Membaca metrik, mencatat audit, ekspor CSV |
| **3 (Database)** | PostgreSQL | `127.0.0.1:5432` | Menyimpan metrik dan log akses |

### 2.5 Backup Terenkripsi dan Disaster Recovery (DR)

Backup database dibuat dengan `pg_dump`, lalu dienkripsi dengan GPG memakai AES-256. Saat prosedur *restore*, Nginx dihentikan sementara agar tidak ada penulisan data baru ketika basis data sedang dipulihkan.

### 2.6 Chaos Engineering dan MTTR

*Chaos engineering* menguji ketahanan sistem melalui injeksi kegagalan sengaja (seperti `kill -9`). *Mean Time to Recovery* (MTTR) ditargetkan kurang dari $2$ detik melalui `Restart=always` dan `RestartSec=1s` pada `systemd`.

### 2.7 Technical Runbook

Panduan operasional standar 6 bab: (1) Ikhtisar Arsitektur, (2) Prasyarat Sistem, (3) Prosedur Deployment, (4) SOP Pemeliharaan Berkala, (5) Playbook Troubleshooting, serta (6) Lampiran dan Audit Trail.

### 2.8 Handover Proyek

Mencakup pemberian tag rilis Git (`v1.0.0-final`), sanitasi berkas sensitif (`.env` dikecualikan dari Git, hanya `env.example` yang disertakan), serta penyerahan `RUNBOOK.md` dan versi PDF-nya.

---

## C. ALAT DAN BAHAN

* 1 VM bersih (RHEL 10 atau Ubuntu 24.04 LTS) dengan akses `sudo` dan koneksi internet.
* Repositori proyek VokaGuard (`deploy.sh`, folder `scripts/`, `tests/`, `configs/`, `systemd/`, `app/`).
* Paket pendukung yang dipasang otomatis: Nginx, PostgreSQL, Go, GPG, ApacheBench (`ab`), Nmap.
* Terminal/SSH, Git, dan utilitas tangkapan layar.

---

## D. LANGKAH KERJA

### Percobaan 1: Replikasi Clean VM (One-Liner)

```bash
git clone <URL-repositori-kelompok> /tmp/tbp-deploy
cd /tmp/tbp-deploy
sudo ./scripts/deploy_all.sh --env=production
echo "Exit Code: $?"
```

Dijalankan dua kali berturut-turut untuk membuktikan idempotensi. Jika `.env` belum ada, skrip otomatis membuatnya dari `env.example` dengan kata sandi acak dari `/dev/urandom` dan izin `0600`.

### Percobaan 2: Verifikasi Kesehatan Sistem

```bash
systemctl status nginx vokaguard.service postgresql --no-pager
sudo ss -tulpn | grep -E ':(80|8000|5432)\b'
curl -i http://127.0.0.1/healthz
./tests/verify_health.sh --full
```

### Percobaan 3: Backup dan Restore Database Terenkripsi

```bash
sudo bash scripts/backup_restore_db.sh backup
sudo ls -lh /var/backups/vokaguard/
sudo bash scripts/backup_restore_db.sh restore
```

### Percobaan 4: Stress Test dan Chaos Injection

```bash
bash tests/peer_audit_suite.sh 127.0.0.1
bash tests/chaos_injection.sh

MAIN_PID=$(systemctl show --property MainPID --value vokaguard.service)
sudo kill -9 "$MAIN_PID" && sleep 2 && systemctl status vokaguard.service --no-pager | grep Active
```

### Percobaan 5: Penyusunan Technical Runbook

Menyusun `RUNBOOK.md` di root repositori dengan struktur 6 bab dan mengekspornya ke format PDF.

### Percobaan 6: Sanitasi dan Rilis Git

```bash
git ls-files | grep -E '\.env$|\.gpg$|\.log$'
git tag -a v1.0.0-final -m "Rilis final VokaGuard"
git push origin v1.0.0-final
```

---

## E. HASIL DAN PEMBAHASAN

Praktikum dijalankan pada Ubuntu 24.04 (Nginx 1.24.0, PostgreSQL 16.15) tanggal 1 Desember 2026 pukul 00:45–01:22 WIB menggunakan akun `anomali`.

### 5.1 Kronologi Pengerjaan dan Kendala

| Waktu (WIB) | Kegiatan | Hasil |
| :--- | :--- | :--- |
| **00:45** | `01_setup_users.sh` dijalankan sendiri | User `vokaguard` terbentuk, tetapi berhenti dengan error `PROJECT_ROOT: unbound variable` (baris 26). |
| **00:46** | `02_install_deps.sh` | Nginx, PostgreSQL 16, Fail2ban, `apache2-utils`, dan paket lain terpasang tanpa *prompt*. |
| **Setelahnya** | `03_setup_postgres.sh` | Error variabel yang sama. Setelah `export PROJECT_ROOT="$PWD"` dan `source .env`, skrip dijalankan ulang dengan `sudo -E` dan berhasil. |
| **00:51** | `04_build_and_service.sh` | Go berhasil dikompilasi, tetapi `vokaguard.service` gagal (`Start request repeated too quickly`). |
| **00:55** | `.env` dipasang ke `/etc/vokaguard/vokaguard.env` (`root:vokaguard`, `0640`), lalu *service* di-*restart* | Service `active (running)`, PID `7295`, mendengarkan di `127.0.0.1:8000`. |
| **01:01** | `05_configure_sec.sh` | Fail2ban aktif dengan *jail* `sshd`. |
| **01:04** | `06_cis_fim_logrotate.sh` | Baseline `/var/log/sys_baseline.sha256` (`0600`) dan cron `/etc/cron.d/vokaguard-fim` terbentuk. `logrotate -d` berjalan tanpa error. |
| **01:15** | `deploy_all.sh --env=production` utuh | Selesai dengan pesan sukses, service PID `10057`. |
| **01:19** | `deploy_all.sh` kedua | Selesai lagi tanpa error (bukti idempotensi). |
| **01:21** | `verify_health.sh --full` | Seluruh pengujian terpadu dijalankan (rincian pada Subbab 5.3). |

**Pembahasan:** Dua kendala awal berasal dari satu akar masalah: skrip tahap `01` hingga `06` bergantung pada variabel `PROJECT_ROOT` yang diekspor oleh `deploy.sh`. Saat dijalankan terpisah tanpa variabel tersebut, *strict mode* (`set -u`) menghentikan skrip sebelum `.env` disalin ke `/etc/vokaguard/`, sehingga `EnvironmentFile` pada unit `systemd` kosong. Mekanisme ini membuktikan bahwa `set -u` bekerja mencegah konfigurasi setengah jadi.

### 5.2 Hasil Replikasi dan Idempotensi

Eksekusi utuh pertama (`01:15`) dan kedua (`01:19`) selesai dengan pesan `[SUCCESS] Deployment Selesai 100% Secara Idempoten!`. Pada eksekusi ulang, log menampilkan `System user 'vokaguard' sudah tersedia` serta `NOTICE: relation "system_metrics" already exists, skipping` dan `relation "access_audit_logs" already exists, skipping`, membuktikan tidak ada duplikasi entitas.

### 5.3 Hasil Verifikasi Kesehatan (`verify_health.sh --full`)

| Uji | Hasil yang terlihat |
| :--- | :--- |
| **TEST 1: Isolasi port** | PostgreSQL di `127.0.0.1:5432`, backend di `127.0.0.1:8000`, hanya Nginx di `0.0.0.0:80`. |
| **TEST 2: Status service** | `PASS` untuk Nginx, VokaGuard, PostgreSQL. Swap `0 KB` ($< 500\text{ MB}$). |
| **TEST 3: Smoke test** | `/healthz` membalas `{"db":"connected","status":"ok"}`. `PASS` *end-to-end* Nginx $\rightarrow$ Go $\rightarrow$ PostgreSQL. |
| **TEST 4: Sandbox** | Ekspor CSV ke `/var/lib/vokaguard/exports` `PASS`. |
| **TEST 5: FIM** | Tidak ada baris `PASS` maupun `FAIL` yang tampil (terkait izin eksekusi `0750` pada skrip FIM). |
| **TEST 6: Beban** | Uji cepat $200/200$ HTTP 200 dalam $256\text{ ms}$. ApacheBench $5.000$ *request*, *concurrency* $100$: `Failed requests: 0`, $10.039,92\text{ req/s}$ (rata-rata $9,960\text{ ms}$) pada *run* pertama dan $9.596,76\text{ req/s}$ ($10,428\text{ ms}$) pada *run* kedua. |
| **TEST 7: Self-healing** | `PASS`. PID `12716` menjadi `12775` pada *run* pertama, PID `11153` menjadi `11214` pada *run* kedua. |
| **TEST 8: Backup** | Berkas `pg_backup_20261201_011627.sql.gpg` terbentuk di `/var/backups/vokaguard/`. |
| **TEST 9: Skor systemd** | *Overall exposure level* `vokaguard.service`: `3.1 OK`. Satu poin gagal: `UMask=`. |

### 5.4 Dashboard dan Audit Log

Halaman `http://localhost` menampilkan *dashboard* VokaGuard (*CPU load average* $0.15$ dan $0.07$ pada dua pengambilan, memori $16.4\%$, *root filesystem* $0.3\%$) serta tabel *audit log* dari PostgreSQL yang mencatat IP klien (`127.0.0.1`), protokol (`http`), dan *endpoint* (`/`). Pengujian dari perangkat klien terpisah diperlukan untuk memvalidasi penerusan IP non-lokal melalui `X-Real-IP`.

### 5.5 Hasil Keamanan Berlapis

* **Fail2ban:** `active (running)` dengan 1 *jail* aktif (`sshd`).
* **FIM:** Baseline SHA-256 `/var/log/sys_baseline.sha256` (`0600`) dan *cron* per jam `/etc/cron.d/vokaguard-fim` aktif.
* **Logrotate:** Konfigurasi rotasi harian (`rotate 30`, `compress`, `create 0640 vokaguard vokaguard`) lolos uji `logrotate -d`.
* **AppArmor & Firewall:** Pada lingkungan pengujian ini, `ufw` tidak terpasang sementara `firewalld` dan `ssh` berstatus `inactive`, sehingga lapisan firewall belum sepenuhnya aktif.

### 5.6 Technical Runbook

`RUNBOOK.md` versi `v1.0.0-final` telah disusun di *root* repositori dengan 6 bab lengkap: Ikhtisar Arsitektur (diagram Mermaid), Prasyarat Sistem (minimal 2 vCPU, 2 GB RAM, rekomendasi partisi LVM), Prosedur Deployment *Zero-Touch*, SOP Pemeliharaan Berkala, Playbook Troubleshooting & *Disaster Recovery* (3 skenario insiden beserta prakondisi, eksekusi, dan verifikasi), serta Lampiran dan *Evidence Checklist*.

---

## F. KESIMPULAN

1. *Deployment* VokaGuard pada Ubuntu 24.04 berhasil dan terbukti idempoten pada eksekusi berulang (`01:15` dan `01:19` WIB) tanpa menggandakan pengguna maupun tabel basis data.
2. Tiga tingkat arsitektur terisolasi sesuai rancangan: PostgreSQL pada `127.0.0.1:5432`, *backend* Go pada `127.0.0.1:8000`, dan hanya Nginx pada `0.0.0.0:80` dengan respons `/healthz` sehat (`db: connected`).
3. Uji ketahanan ApacheBench ($5.000$ *request*, *concurrency* $100$) mencatat $0$ kegagalan dengan *throughput* $9.596$–$10.039\text{ req/s}$, *self-healing* memulihkan layanan dalam $\le 2$ detik, dan *backup* terenkripsi GPG AES-256 berhasil dibuat.
4. Temuan evaluasi seperti uji FIM yang terlewat pada `verify_health.sh`, layanan `firewalld` yang belum aktif pada VM uji, serta pengaturan `UMask=` pada unit `systemd` telah diidentifikasi untuk perbaikan lanjutan.
5. Validasi infrastruktur sistem operasi menuntut ketelitian dalam memeriksa jejak log audit secara menyeluruh dan tidak hanya mengandalkan indikator status visual.

---

## G. DAFTAR PUSTAKA

1. Silberschatz, A., Galvin, P. B., & Gagne, G. (2018). *Operating System Concepts* (10th ed.). John Wiley & Sons.
2. Tanenbaum, A. S., & Bos, H. (2015). *Modern Operating Systems* (4th ed.). Pearson.
3. Nemeth, E., Snyder, G., Hein, T. R., Whaley, B., & Mackin, D. (2017). *UNIX and Linux System Administration Handbook* (5th ed.). Addison-Wesley.
4. Shotts, W. (2019). *The Linux Command Line: A Complete Introduction* (2nd ed.). No Starch Press.
5. Ardhi, O. D. W. (2026). *Pertemuan 15: Finalisasi Portofolio Proyek, Clean VM Replication, & Live Demo* \[Slide kuliah\]. Sekolah Vokasi UNS.
6. *Panduan Lengkap Proyek VokaGuard (Pertemuan 12 sampai 15)*. Praktikum Sistem Operasi, Sekolah Vokasi UNS.