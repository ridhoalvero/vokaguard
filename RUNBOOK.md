# TECHNICAL RUNBOOK — VokaGuard Enterprise Multi-Tier Infrastructure

**Dokumen Operasional Standar Industri (UK5 Final Handover — Pertemuan 15)**  
**Program Studi:** Sarjana Terapan Teknologi Informasi & Kecerdasan Artifisial, Sekolah Vokasi UNS  
**Versi Rilis:** `v1.0.0-final`

---

## Bab 1: Ikhtisar Arsitektur & Model Pertahanan Berlapis

### 1.1 Topologi Layanan Multi-Tier
```mermaid
flowchart LR
    Internet["Public Network"] -- "TCP :80 / :443" --> FW["Layer 1: Firewalld / UFW
(Zone: Public + Rich Rules)"]
    FW --> Nginx["Tier 1: Nginx Gateway
(Reverse Proxy & Custom 503)"]
    Nginx -- "Loopback HTTP
127.0.0.1:8000" --> App["Tier 2: VokaGuard Go Daemon
(vokaguard.service - Sandboxed)"]
    App -- "Loopback TCP
127.0.0.1:5432" --> DB[("Tier 3: PostgreSQL
(scram-sha-256 + database.cnf)")]
```

### 1.2 Matriks Alokasi Port & Isolasi Zona
| Komponen | Alamat Ikatan (Bind) | Port | Zona Firewalld | Hak Akses User |
| :--- | :--- | :--- | :--- | :--- |
| OpenSSH Server | `0.0.0.0` (Rich Rule Subnet) | `22/tcp` | `public` (Restricted) | `root` / Key-Only |
| Nginx Gateway | `0.0.0.0` | `80/tcp` | `public` | `www-data` / `nginx` |
| VokaGuard Go App | `127.0.0.1` (Loopback) | `8000/tcp` | Internal Loopback | `vokaguard` (`/sbin/nologin`) |
| PostgreSQL Server | `127.0.0.1` (Loopback) | `5432/tcp` | Internal Loopback | `postgres` |

### 1.3 Arsitektur Defense-in-Depth (4 Layer)
1. **Layer 1 (Perimeter):** Packet filtering berbasis `firewalld` / `ufw` yang menutup rapat port `8000` dan `5432` dari akses eksternal.
2. **Layer 2 (Access & Auth):** Hardening OpenSSH (`MaxAuthTries 3`, `PermitRootLogin prohibit-password`), proteksi brute-force `Fail2ban`, serta hak akses administratif terbatas pada `/etc/sudoers.d/vokaguard-admin` (`0440`).
3. **Layer 3 (Kernel MAC & Systemd Sandboxing):** Kebijakan SELinux (`httpd_sys_content_t` & booleans) / AppArmor yang dikombinasikan dengan direktif `ProtectSystem=strict`, `PrivateTmp=true`, `NoNewPrivileges=true`, dan pencabutan penuh `CapabilityBoundingSet=`.
4. **Layer 4 (Integrity & Audit):** Pemantauan integritas berkas kritis setiap jam via SHA-256 (`/usr/local/bin/check_integrity.sh`), rotasi log 30 hari, serta kepatuhan CIS Benchmark via `Lynis`.

---

## Bab 2: Prasyarat Sistem (Hardware, Storage, & OS)

### 2.1 Spesifikasi Minimum Clean VM
* **vCPU:** Minimal 2 Core x86_64 / ARM64
* **Memori (RAM):** Minimal 2 GB RAM (Swap `< 500 MB` penggunaan aktif)
* **Rekomendasi Skema Partisi LVM:**
  * `/` (Root Filesystem): `10 GB` (`ext4` / `xfs`)
  * `/var/lib/pgsql` atau `/var/lib/postgresql`: `5 GB` terpisah (mencegah disk penuh melumpuhkan OS)
  * `/var/log`: `5 GB` terpisah (isolasi lonjakan log audit)

### 2.2 Distribusi Sistem Operasi yang Didukung
* **Keluarga Enterprise Linux (RHEL):** RHEL 9/10, Rocky Linux 9, AlmaLinux 9, Fedora Server.
* **Keluarga Debian:** Ubuntu Server 22.04 LTS / 24.04 LTS, Debian 12.

---

## Bab 3: Prosedur Deployment (Zero-Touch SOP)

### 3.1 Replikasi Satu Baris Perintah pada Clean VM
Jalankan rangkaian perintah deterministik berikut pada instalasi OS murni (*fresh install*):
```bash
git clone <URL_REPO_TIM> /tmp/tbp-deploy
cd /tmp/tbp-deploy
sudo ./scripts/deploy_all.sh --env=production
./tests/verify_health.sh --full
```
> **Catatan Zero-Touch:** Apabila berkas `.env` belum tersedia, skrip secara otomatis menghasilkan berkas `.env` berizin `0600` menggunakan generator sandi kriptografis `/dev/urandom` tanpa menghentikan instalasi untuk meminta input pengguna.

### 3.2 Verifikasi Idempotensi
Eksekusi ulang perintah instalasi untuk memastikan *Zero Configuration Drift* dan kode keluar `0`:
```bash
sudo ./scripts/deploy_all.sh --env=production
echo "Exit Code: $?"
```

---

## Bab 4: SOP Pemeliharaan Berkala

### 4.1 Jadwal Backup Database Otomatis Terenkripsi (GPG AES-256)
* **Eksekusi Manual / Terjadwal:**
  ```bash
  sudo bash /tmp/tbp-deploy/scripts/backup_restore_db.sh backup
  ```
* Arsip terenkripsi disimpan otomatis di `/var/backups/vokaguard/pg_backup_<TIMESTAMP>.sql.gpg` dengan izin `0600` serta tautan simbolik mutakhir di `pg_backup_latest.sql.gpg`.

### 4.2 Kebijakan Retensi Log (`Logrotate`) & Integritas Berkas (`FIM`)
* Berkas log `/var/log/vokaguard/*.log` dan `/var/log/nginx/*.log` dirotasi harian selama **30 hari** dengan kompresi `gzip` (`/etc/logrotate.d/vokaguard`).
* Pemeriksaan integritas SHA-256 dieksekusi otomatis setiap jam melalui `/etc/cron.d/vokaguard-fim`. Apabila Anda melakukan perubahan sah pada konfigurasi Nginx atau Systemd, perbarui *baseline* dengan menjalankan ulang `sudo ./scripts/06_cis_fim_logrotate.sh`.

### 4.3 Audit Kepatuhan Keamanan Berkala (Lynis)
```bash
sudo bash scripts/run_lynis_audit.sh
sudo cat /var/log/vokaguard/lynis_evidence_summary.txt
```

---

## Bab 5: Playbook Troubleshooting & Disaster Recovery

### 5.1 Insiden 1: Korupsi / Kehilangan Data Database (Prosedur Restore Darurat)
* **Pra-kondisi:** Tersedia arsip cadangan valid di `/var/backups/vokaguard/pg_backup_latest.sql.gpg`.
* **Langkah Eksekusi:**
  ```bash
  sudo bash scripts/backup_restore_db.sh restore /var/backups/vokaguard/pg_backup_latest.sql.gpg
  ```
* **Langkah Verifikasi:** Pastikan respons `curl -s http://127.0.0.1/healthz` mengembalikan `{"db":"connected","status":"ok"}`.

### 5.2 Insiden 2: Aplikasi Mengembalikan HTTP `502` atau `503`
1. Periksa status daemon backend dan database:
   ```bash
   systemctl status vokaguard.service postgresql --no-pager
   ```
2. Periksa log kegagalan 50 baris terakhir di `journald`:
   ```bash
   sudo journalctl -u vokaguard.service -n 50 --no-pager
   ```
3. Pada sistem RHEL/Rocky, periksa apakah terjadi penolakan kebijakan SELinux (AVC Denial):
   ```bash
   sudo ausearch -m avc -ts recent | audit2why
   ```

### 5.3 Insiden 3: Penyimpanan Disk `/var/log` Penuh (100% Disk Full)
1. Bersihkan arsip jurnal sistem yang melebihi batas ukuran 100 MB:
   ```bash
   sudo journalctl --vacuum-size=100M
   ```
2. Paksa rotasi dan kompresi log aplikasi seketika:
   ```bash
   sudo logrotate -f /etc/logrotate.d/vokaguard
   ```
3. Verifikasi ruang kosong dengan `df -h /var/log`.

---

## Bab 6: Lampiran & Bukti Audit (Evidence Checklist)

Sebelum melakukan penandaan rilis akhir (`git tag -a v1.0.0-final -m "Final UK5 Handover"`), lampirkan hasil tangkapan layar atau keluaran berkas berikut pada pengumpulan portofolio:
1. **Skor Systemd Kernel Sandboxing:** Keluaran `systemd-analyze security vokaguard.service` (Target `< 2.0 OK`).
2. **Skor Hardening OS Lynis:** Isi berkas `/var/log/vokaguard/lynis_evidence_summary.txt` (Target `>= 80`).
3. **Bukti Zero-Trust Nmap Scan:** Keluaran `/tmp/peer_audit_evidence_*/nmap_scan.txt` (Hanya port `22` dan `80` terbuka).
4. **Grafik / Log Uji Beban ApacheBench:** Keluaran `ab -n 5000 -c 100` dengan `Failed requests: 0` dan `RPS > 500`.
5. **Log Pemulihan Chaos:** Keluaran eksekusi `bash tests/chaos_injection.sh` yang membuktikan MTTR `<= 2 detik` dan *Custom 503 Failure Containment*.
