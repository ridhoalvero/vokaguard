# VokaGuard — Integrated Enterprise Multi-Tier OS Portfolio (P12 – P15 Complete)

Proyek Terpadu **UK4 & UK5 (Milestone 1–3 & Final Handover)** Mata Kuliah Praktikum Sistem Operasi — Program Studi Sarjana Terapan Teknologi Informasi dan Kecerdasan Artifisial, Sekolah Vokasi Universitas Sebelas Maret (UNS).

Repositori ini mengintegrasikan secara utuh seluruh capaian rekayasa sistem operasi *enterprise* dari **Pertemuan 12 hingga Pertemuan 15**:
* **Pertemuan 12 (Security Perimeter & MAC):** Firewalld Rich Rules / UFW, SELinux (`fcontext` & booleans) / AppArmor, OpenSSH Hardening, Fail2ban, Sudoers granular (`0440`), dan otomasi audit **Lynis**.
* **Pertemuan 13 (Multi-Tier & Idempotent Bash):** Nginx Reverse Proxy + **Golang High-RPS Static Daemon** + Isolated PostgreSQL (`scram-sha-256`), *Bash Strict Mode & Signal Trapping*, serta **Systemd Kernel Sandboxing** (`< 2.0 OK`).
* **Pertemuan 14 (Resilience, FIM & Peer Testing):** CIS Level 1 Lockdown, File Integrity Monitoring (`sha256sum` + *cron*), `logrotate` 30 hari, suite uji silang **Nmap + ApacheBench (5.000 req)**, serta **Chaos Fault Injection** (*Custom 503 Failure Containment*).
* **Pertemuan 15 (Zero-Touch Clean VM & Technical Runbook):** Eksekusi satu baris perintah tanpa prompt pada Clean VM (`deploy_all.sh --env=production`), pemulihan bencana database terenkripsi **GPG AES-256**, dan dokumen operasional **6 Bab (`RUNBOOK.md`)**.

---

## Quick Start (Standar Penguji Clean Slate VM)

```bash
# 1. Kloning atau ekstrak repositori
cd vokaguard

# 2. Eksekusi Zero-Touch Provisioning (Otomatis membuat .env aman bila belum ada)
sudo ./scripts/deploy_all.sh --env=production

# 3. Jalankan verifikasi menyeluruh (Port, Smoke Test, FIM, ApacheBench 5000, Self-Healing, & GPG Backup)
./tests/verify_health.sh --full
```

---

## Peta Modul & Dokumentasi Lengkap

* **Dokumen Operasional 6 Bab:** Lihat [`RUNBOOK.md`](./RUNBOOK.md)
* **Panduan Pembagian Tugas 4 Anggota & Live Demo 15 Menit:** Lihat [`docs/PANDUAN_TIM_DAN_DEMO_15_MENIT.md`](./docs/PANDUAN_TIM_DAN_DEMO_15_MENIT.md)
* **Template Laporan Audit Kelompok Lawan (P14):** Lihat [`docs/PEER_REVIEW_REPORT_TEMPLATE.md`](./docs/PEER_REVIEW_REPORT_TEMPLATE.md)

### Daftar Skrip Operasional & Pengujian
| Perintah Eksekusi | Fungsi Utama | Modul |
| :--- | :--- | :--- |
| `sudo ./scripts/deploy_all.sh --env=production` | Master installer idempoten (Zero-Touch Clean VM) | P13 & P15 |
| `sudo bash scripts/run_lynis_audit.sh` | Eksekusi benchmark keamanan CIS/ISO via Lynis | P12 (Anggota A) |
| `bash tests/peer_audit_suite.sh <IP_TARGET>` | Pemindaian Nmap & Stress Test `ab -n 5000 -c 100` | P14 (Anggota C) |
| `bash tests/chaos_injection.sh` | Uji `kill -9` (<2s MTTR), uji DB mati (Custom 503), & FIM | P14 & P15 (Anggota C) |
| `sudo bash scripts/backup_restore_db.sh backup` | Backup PostgreSQL terenkripsi GPG AES-256 | P15 (Anggota D) |
| `sudo bash scripts/backup_restore_db.sh restore` | SOP Disaster Recovery restore database darurat | P15 (Anggota D) |
