# MAKALAH KEAMANAN SERVER TINGKAT LANJUT: FIREWALLD, SELINUX, DAN SECURITY AUDIT

**Modul 12 Mata Kuliah Sistem Operasi — Proyek Kelompok VokaGuard**\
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

Server yang terhubung ke jaringan menjadi sasaran serangan sejak pertama kali diaktifkan. Pemindaian port, percobaan masuk dengan menebak kata sandi, hingga eksploitasi layanan yang salah konfigurasi adalah ancaman yang lazim dihadapi server Linux. Karena itu, administrator tidak cukup hanya memasang sistem operasi dan menjalankan layanan. Sistem perlu dikeraskan (*hardening*) agar permukaan serangannya sekecil mungkin.

Modul 12 mata kuliah Praktikum Sistem Operasi membahas persoalan tersebut dengan pendekatan *defense in depth*, yaitu pertahanan berlapis yang tidak bergantung pada satu mekanisme saja. Materinya mencakup penyaringan paket dengan `firewalld` dan `nftables`, *Mandatory Access Control* (MAC) melalui SELinux dan AppArmor, pengamanan SSH, pencegahan serangan *brute force* dengan Fail2ban, pembatasan hak istimewa melalui `sudoers`, serta audit kepatuhan dengan Lynis. Seluruh materi itu bermuara pada studi kasus UK4 tentang pengamanan arsitektur *multi-tier* berprinsip *zero-trust* dengan zona DMZ.

Kelompok kami mengerjakan proyek **VokaGuard**, yaitu portofolio sistem operasi yang dikembangkan bertahap dari Modul 12 sampai Modul 15. Pengerjaan program utama dimulai pada Modul 13, sedangkan Modul 12 lebih berfokus pada konfigurasi awal dan pemahaman keamanan sistem operasi. Oleh karena itu, makalah ini dibatasi pada Modul 12. Berkas konfigurasi VokaGuard yang berkaitan langsung dengan materi Modul 12 dipakai sebagai cuplikan untuk menunjukkan bagaimana konsep diterjemahkan menjadi konfigurasi nyata.

Perlu ditegaskan bahwa bukti yang tersedia berupa tangkapan layar isi berkas konfigurasi dan skrip, bukan keluaran eksekusi penuh pada server. Makalah ini karenanya menjelaskan apa yang dikonfigurasi dan mengapa konfigurasi itu penting, tanpa mengklaim bahwa seluruh konfigurasi telah teruji berhasil secara langsung.

### 1.2 Rumusan Masalah

1. Bagaimana konsep *defense in depth* membentuk pertahanan berlapis pada server Linux *enterprise*?
2. Bagaimana `firewalld`, termasuk zona dan *rich rules*, membatasi lalu lintas jaringan?
3. Bagaimana *Mandatory Access Control* melalui SELinux dan AppArmor membatasi proses meskipun izin berkas (DAC) longgar?
4. Bagaimana *SSH hardening*, Fail2ban, dan `sudoers` granular mengurangi risiko akses administratif yang tidak sah?
5. Bagaimana Lynis digunakan untuk mengukur postur keamanan, dan bagaimana seluruh mekanisme tersebut disatukan dalam studi kasus UK4 *Zero-Trust Multi-Tier DMZ*?
6. Konfigurasi apa pada proyek VokaGuard yang berkaitan dengan materi Modul 12, dan seberapa kuat bukti yang tersedia?

### 1.3 Tujuan Penulisan

1. Menjelaskan konsep dan lapisan *defense in depth* pada keamanan sistem operasi.
2. Menguraikan fungsi, cara kerja, dan perintah dasar `firewalld`, SELinux, AppArmor, *SSH hardening*, Fail2ban, `sudoers`, dan Lynis sebagaimana disajikan pada Modul 12.
3. Menjelaskan rancangan *Zero-Trust Multi-Tier DMZ* pada studi kasus UK4.
4. Menganalisis cuplikan konfigurasi proyek VokaGuard yang relevan dengan Modul 12.
5. Menyampaikan secara jujur batas bukti praktik yang tersedia serta bagian yang masih perlu dilengkapi.

---

## BAB II: LANDASAN TEORI

### 2.1 Konsep Keamanan Sistem Operasi

Keamanan sistem operasi berkaitan dengan upaya menjaga tiga sifat informasi, yaitu kerahasiaan (*confidentiality*), integritas (*integrity*), dan ketersediaan (*availability*). Sistem operasi berada di posisi strategis karena seluruh pengelolaan proses, berkas, jaringan, dan pengguna berlangsung di dalamnya (Silberschatz dkk., 2018). Praktik utama untuk mengurangi risiko adalah *hardening* yang berlandaskan prinsip *least privilege*: setiap pengguna dan proses hanya diberi hak yang benar-benar dibutuhkan untuk menjalankan tugasnya (Nemeth dkk., 2017).

### 2.2 Defense in Depth

*Defense in depth* adalah strategi pertahanan berlapis: bila satu lapisan berhasil ditembus, lapisan berikutnya masih menahan serangan. Modul 12 membagi pertahanan server Linux *enterprise* menjadi empat lapisan:

**Tabel 1. Lapisan *defense in depth* menurut Modul 12**

| Lapisan | Fokus | Mekanisme pada modul |
| :--- | :--- | :--- |
| **Layer 1** | Perimeter dan jaringan | Penyaringan paket dengan `firewalld` atau `nftables` untuk membatasi lalu lintas masuk dan keluar |
| **Layer 2** | Kontrol akses dan otentikasi | SSH berbasis kunci, batas PAM, `sudoers` granular, dan pembatasan percobaan oleh Fail2ban |
| **Layer 3** | MAC pada kernel | SELinux atau AppArmor yang mengunci proses agar tidak mengakses berkas di luar domainnya |
| **Layer 4** | Integritas dan audit | `auditd`, AIDE, dan audit kepatuhan dengan Lynis |

### 2.3 Firewall

Firewall memeriksa paket jaringan (alamat sumber, tujuan, port, protokol) dan mencocokkannya dengan aturan. Pada Linux, penyaringan dilakukan oleh kernel melalui kerangka `netfilter` yang kini dikendalikan menggunakan `nftables`. Modul 12 menempatkan `firewalld` sebagai pengelola tingkat tinggi pada RHEL 10, sementara Ubuntu 24.04 menyediakan `ufw`, `nftables`, atau `firewalld`.

`firewalld` mengelompokkan antarmuka ke dalam zona (`drop`/`block`, `public`, `dmz`, `internal`, `trusted`). Untuk aturan yang lebih rinci tersedia *rich rules* yang menggabungkan alamat sumber, layanan/port, pencatatan log, dan aksi (`accept`, `drop`, `reject`).

### 2.4 Mandatory Access Control (MAC)

Izin berkas Linux konvensional bersifat *Discretionary Access Control* (DAC). Pada MAC, kebijakan ditegakkan langsung oleh kernel dan tidak dapat diubah oleh pemilik berkas. Contohnya: proses bertipe `httpd_t` dilarang membaca `/etc/shadow` meskipun izin berkasnya dibuat `777`.

### 2.5 SELinux dan AppArmor

SELinux memberi setiap proses dan objek konteks keamanan berformat `user:role:type:level`. Keputusan akses terutama ditentukan oleh `type`. SELinux memiliki tiga mode: `Enforcing`, `Permissive`, dan `Disabled`. Fitur layanan dapat diatur tanpa mematikan SELinux melalui *boolean*. AppArmor (pada Ubuntu) menggunakan pendekatan *path-based profiling* di `/etc/apparmor.d/` dengan mode `enforce` atau `complain`.

**Tabel 2. Perbandingan keamanan RHEL 10 dan Ubuntu 24.04 LTS menurut Modul 12**

| Domain keamanan | Red Hat Enterprise Linux 10 | Ubuntu 24.04 LTS |
| :--- | :--- | :--- |
| **Firewall bawaan** | `firewalld` (backend `nftables`) | `ufw` / `nftables` / `firewalld` |
| **MAC** | SELinux (*Type Enforcement*) | AppArmor (*path-based profiles*) |
| **Audit framework** | `auditd` terintegrasi dengan AVC denials | `auditd` (opsional) dan log `systemd` |
| **Kebijakan kriptografi** | `update-crypto-policies --set DEFAULT` | Konfigurasi OpenSSL modular |
| **Kepatuhan otomatis** | OpenSCAP (`oscap`) dan Lynis | Canonical Livepatch dan Lynis |

### 2.6 SSH Hardening

Hardening SSH dilakukan dengan menonaktifkan login root melalui kata sandi, mewajibkan otentikasi kunci publik, membatasi jumlah percobaan gagal (`MaxAuthTries`), membatasi waktu sesi tidak aktif (`ClientAliveInterval` dan `ClientAliveCountMax`), serta membatasi akses grup (`AllowGroups`) pada berkas drop-in `/etc/ssh/sshd_config.d/50-hardening.conf`.

### 2.7 Fail2ban

Fail2ban membaca log layanan, mendeteksi pola kegagalan otentikasi, lalu memblokir IP pelaku secara otomatis melalui *jail* dengan parameter `maxretry`, `findtime`, `bantime`, dan `banaction = firewallcmd-rich-rules`.

### 2.8 Lynis Security Audit

Lynis adalah alat audit keamanan *open-source* untuk mengevaluasi kepatuhan sistem terhadap CIS Benchmark dan ISO 27001, menghasilkan *Hardening Index* ($0$–$100$) dengan target minimal $80$.

### 2.9 Sudoers dan Least Privilege

Pembatasan perintah `sudo` ditulis secara modular pada `/etc/sudoers.d/` dengan izin `0440` dan selalu divalidasi menggunakan `visudo` untuk mencegah kesalahan sintaks yang dapat mengunci akses administratif.

### 2.10 Zero-Trust Multi-Tier DMZ

Prinsip *zero-trust* mewajibkan setiap koneksi dibatasi secara eksplisit. Lapisan web ditempatkan di zona DMZ publik, sedangkan basis data berada di jaringan internal privat yang hanya menerima koneksi dari IP server web.

---

## BAB III: PEMBAHASAN

### 3.1 Penjelasan Materi Modul 12

Modul 12 terbagi menjadi empat bagian utama: arsitektur *defense in depth* dan `firewalld`, MAC (SELinux & AppArmor), *SSH hardening* beserta Fail2ban/Lynis/`sudoers`, serta studi kasus UK4 (bobot 20% nilai akhir). Daftar periksa *hardening* dibagi menjadi dua fase:

* **Fase 1 (Perimeter & Akses):** Nonaktifkan login root dengan kata sandi, buka hanya port 80, 443, dan SSH pada `firewalld`, aktifkan Fail2ban, serta terapkan `sudoers` granular tanpa `NOPASSWD` berlebih.
* **Fase 2 (Kernel & Integritas):** SELinux mode `Enforcing` tanpa AVC denials, atribut *append-only* (`chattr +a`) pada log audit, proteksi kata sandi PBKDF2 pada GRUB2, dan skor *Hardening Index* Lynis minimal $80$.

### 3.2 Tahapan Konfigurasi Keamanan Server

1. **Perimeter:** Aktifkan `firewalld`, buka layanan yang diperlukan, dan tambahkan *rich rules*.
2. **Kernel MAC:** Aktifkan SELinux/AppArmor, atur *boolean*, serta tetapkan konteks berkas (`semanage fcontext` dan `restorecon`).
3. **Akses administratif:** Terapkan konfigurasi SSH drop-in, uji sintaksis (`sshd -t`), lalu muat ulang layanan.
4. **Pencegahan intrusi:** Pasang Fail2ban dengan *jail* `sshd`.
5. **Pembatasan hak:** Tulis `sudoers` granular di `/etc/sudoers.d/` dan validasi dengan `visudo -cf`.
6. **Audit:** Jalankan Lynis dan perbaiki temuan *warning* maupun *suggestion*.

### 3.3 Konfigurasi Firewall

```bash
# Cek zona aktif dan daftar service yang terbuka
sudo firewall-cmd --get-active-zones
sudo firewall-cmd --zone=public --list-all

# Buka service HTTP dan HTTPS secara permanen
sudo firewall-cmd --permanent --add-service=http
sudo firewall-cmd --permanent --add-service=https
sudo firewall-cmd --reload

# Rich rules untuk membatasi SSH dan memblokir IP penyerang dengan logging
sudo firewall-cmd --permanent --zone=public \
  --add-rich-rule='rule family="ipv4" source address="192.168.10.0/24" service name="ssh" accept'

sudo firewall-cmd --permanent --zone=public \
  --add-rich-rule='rule family="ipv4" source address="203.0.113.45" log prefix="BLOCKED_ATTACKER: " level="warning" drop'

sudo firewall-cmd --reload
```

### 3.4 Penerapan Mandatory Access Control

#### 3.4.1 Memeriksa konteks SELinux

```bash
# Konteks proses web server (subjek)
ps -eZ | grep nginx

# Konteks berkas dokumen web (objek)
ls -lZ /var/www/html/index.html
```

#### 3.4.2 Diagnosis penolakan dan perbaikan konteks berkas

```bash
sudo ausearch -m avc -ts recent | audit2why
sudo sealert -a /var/log/audit/audit.log

# Penetapan konteks permanen untuk direktori kustom
sudo semanage fcontext -a -t httpd_sys_content_t "/srv/web(/.*)?"
sudo restorecon -Rv /srv/web/
```

#### 3.4.3 Mengatur SELinux boolean

```bash
getsebool -a | grep httpd_can
sudo setsebool -P httpd_can_network_connect_db on
sudo setsebool -P httpd_can_sendmail on
getsebool httpd_can_network_connect_db
```

#### 3.4.4 AppArmor pada Ubuntu

```bash
sudo aa-status
sudo aa-enforce /etc/apparmor.d/usr.sbin.mysqld
```

### 3.5 Pengamanan Akses SSH

Konfigurasi drop-in pada `/etc/ssh/sshd_config.d/50-hardening.conf`:

```ini
PermitRootLogin prohibit-password
PasswordAuthentication no
PubkeyAuthentication yes
MaxAuthTries 3
ClientAliveInterval 300
ClientAliveCountMax 2
AllowGroups sysadmin wheel
```

Validasi dan restart layanan:

```bash
sudo sshd -t
sudo systemctl restart sshd
```

### 3.6 Penerapan Fail2ban

Konfigurasi pada `/etc/fail2ban/jail.local`:

```ini
[DEFAULT]
bantime = 1h
findtime = 10m
maxretry = 5
banaction = firewallcmd-rich-rules

[sshd]
enabled = true
port = ssh
filter = sshd
logpath = %(sshd_log)s
backend = systemd
```

Pengelolaan status dan *unban*:

```bash
sudo fail2ban-client status sshd
sudo fail2ban-client set sshd unbanip 192.168.1.50
```

### 3.7 Audit Keamanan Menggunakan Lynis

```bash
sudo dnf install lynis       # RHEL 10
sudo apt install lynis       # Ubuntu 24.04
sudo lynis audit system --quick

grep "hardening_index" /var/log/lynis-report.dat
grep "warning\[\]" /var/log/lynis-report.dat
grep "suggestion\[\]" /var/log/lynis-report.dat
```

### 3.8 Penerapan Prinsip Least Privilege

Konfigurasi pada `/etc/sudoers.d/web-admin`:

```sudoers
Cmnd_Alias WEB_SERVICES = /usr/bin/systemctl restart nginx, \
                          /usr/bin/systemctl reload nginx, \
                          /usr/bin/systemctl status nginx

operator ALL=(ALL) WEB_SERVICES
```

Validasi:

```bash
sudo visudo -cf /etc/sudoers.d/web-admin
```

### 3.9 Konsep Zero-Trust Multi-Tier DMZ

**Tabel 3. Tugas studi kasus UK4 menurut Modul 12 (total 100 poin)**

| No. | Tugas | Poin |
| :--- | :--- | :--- |
| 1 | Konfigurasi *rich rules* `firewalld` agar port basis data (`3306`) hanya menerima lalu lintas dari IP web server | 25 |
| 2 | Terapkan SELinux `Enforcing` dan perbaiki *document root* web kustom (`/srv/app`) dengan `semanage fcontext` dan `restorecon` | 25 |
| 3 | Konfigurasi *SSH hardening* (hanya kunci, `MaxAuthTries 3`) dan integrasikan Fail2ban | 25 |
| 4 | Jalankan `lynis audit system`, capai *Hardening Index* minimal $80$, dan lampirkan laporan *evidence* audit | 25 |

Contoh adaptasi *rich rule* untuk isolasi basis data:

```bash
sudo firewall-cmd --permanent --zone=public \
  --add-rich-rule='rule family="ipv4" source address="<IP_WEB_SERVER>" port port="3306" protocol="tcp" accept'
sudo firewall-cmd --reload
```

---

## BAB IV: HASIL DAN ANALISIS

### 4.1 Ruang Lingkup dan Keterbatasan Bukti

Bukti yang dianalisis berupa tujuh tangkapan layar yang memperlihatkan isi berkas konfigurasi dan skrip pada repositori VokaGuard.

**Tabel 4. Pemetaan tugas UK4 terhadap bukti yang tersedia**

| Tugas UK4 | Yang terlihat pada cuplikan | Status bukti |
| :--- | :--- | :--- |
| 1\. *Rich rule* port basis data `3306` hanya dari IP web server | *Rich rule* SSH dan pemblokiran IP, serta penutupan port `5432` dan `8000`. Belum terlihat *rich rule* port basis data dengan sumber IP web server. | Sebagian. Aturan khusus port basis data dan keluaran verifikasi belum ada. |
| 2\. SELinux `Enforcing` dan `fcontext` `/srv/app` | `semanage fcontext` dan `restorecon` untuk `/opt/vokaguard`. | Teknik sama, direktori berbeda. Keluaran `getenforce` dan `ls -lZ` belum ada. |
| 3\. *SSH hardening* dan Fail2ban | Berkas konfigurasi SSH dan *jail*, serta skrip penerapannya. | Konfigurasi ada. Keluaran `sshd -t` dan `fail2ban-client status` belum ada. |
| 4\. Lynis, *Hardening Index* $\ge 80$ | Skrip yang merangkum skor, *warning*, dan *suggestion*. | Skrip ada. Skor aktual dan laporan *evidence* belum ada. |

### 4.2 Analisis Konfigurasi Firewall

Skrip VokaGuard memeriksa keberadaan `firewalld` dan beralih ke `ufw` bila tidak tersedia:

```bash
# 3. Network Packet Filtering & Rich Rules (Firewalld / UFW)
MGMT_NET="${MGMT_SUBNET:-192.168.10.0/24}"
if command -v firewall-cmd >/dev/null 2>&1 && sudo systemctl is-active --quiet firewalld; then
    echo "[INFO] Menerapkan kebijakan zona & Rich Rules pada firewalld..."
    sudo firewall-cmd --permanent --zone=public --add-service=http >/dev/null
    sudo firewall-cmd --permanent --zone=public --add-service=https >/dev/null
    sudo firewall-cmd --permanent --zone=public --add-service=ssh >/dev/null

    # Rich Rule: Whitelist manajemen subnet & contoh blokir IP penyerang dengan logging
    sudo firewall-cmd --permanent --zone=public --add-rich-rule="rule family=\"ipv4\" source address=\"${MGMT_NET}\" service name=\"ssh\" accept" >/dev/null
    sudo firewall-cmd --permanent --zone=public --add-rich-rule='rule family="ipv4" source address="203.0.113.45" log prefix="BLOCKED_ATTACKER: " level="warning" drop' >/dev/null

    # Pastikan port database 5432 & backend 8000 TIDAK terbuka ke zona publik
    sudo firewall-cmd --permanent --zone=public --remove-port=5432/tcp >/dev/null 2>&1 || true
    sudo firewall-cmd --permanent --zone=public --remove-port=8000/tcp >/dev/null 2>&1 || true
    sudo firewall-cmd --reload >/dev/null
elif command -v ufw >/dev/null 2>&1; then
    if sudo ufw status | grep -q "Status: active"; then
        sudo ufw allow 22/tcp >/dev/null
        sudo ufw allow 80/tcp >/dev/null
        sudo ufw deny 5432/tcp >/dev/null
        sudo ufw deny 8000/tcp >/dev/null
    fi
fi
```

**Catatan Analitis:**

1. Layanan `ssh` umum ditambahkan ke zona `public` tanpa batasan sumber, sehingga *rich rule* *whitelist* subnet manajemen belum membatasi akses SSH secara penuh.
2. Jalur `ufw` hanya membuka port `22` dan `80`, belum membuka port `443` (HTTPS).
3. Port basis data PostgreSQL (`5432`) ditutup dari zona publik, selaras dengan prinsip *default deny*, namun aturan sumber IP spesifik seperti pada UK4 nomor 1 belum diimplementasikan.

### 4.3 Analisis Penerapan MAC

```bash
# 2. Mandatory Access Control (SELinux pada RHEL/Rocky atau AppArmor pada Ubuntu)
if command -v getenforce >/dev/null 2>&1; then
    SELINUX_MODE="$(getenforce || true)"
    if [ "${SELINUX_MODE}" != "Disabled" ]; then
        echo "[INFO] Mengonfigurasi SELinux Booleans & File Context (/opt/vokaguard)..."
        sudo setsebool -P httpd_can_network_connect on || true
        sudo setsebool -P httpd_can_network_connect_db on || true
        if command -v semanage >/dev/null 2>&1; then
            sudo semanage fcontext -a -t httpd_sys_content_t "/opt/vokaguard(/.*)?" 2>/dev/null || sudo semanage fcontext -m -t httpd_sys_content_t "/opt/vokaguard(/.*)?" 2>/dev/null || true
            sudo restorecon -Rv /opt/vokaguard >/dev/null 2>&1 || true
        fi
    fi
elif command -v aa-status >/dev/null 2>&1; then
    echo "[INFO] Memverifikasi status profil AppArmor pada Debian/Ubuntu..."
    sudo aa-status --enabled 2>/dev/null || true
fi
```

**Catatan Analitis:** Skrip hanya mengecek `SELINUX_MODE != "Disabled"`, sehingga mode `Permissive` juga lolos. Selain itu, penggunaan `httpd_can_network_connect` memiliki cakupan lebih luas daripada `httpd_can_network_connect_db`.

### 4.4 Analisis Pengamanan Akses SSH

Isi `configs/50-hardening.conf`:

```ini
# OpenSSH Server Enterprise Hardening (Pertemuan 12 - UK4 Compliance)
# Installed into /etc/ssh/sshd_config.d/50-hardening.conf

PermitRootLogin prohibit-password
PubkeyAuthentication yes
MaxAuthTries 3
ClientAliveInterval 300
ClientAliveCountMax 2
X11Forwarding no
PermitEmptyPasswords no
```

Pada skrip instalasi, `PasswordAuthentication no` diterapkan dalam *Safe Mode*: baris tersebut hanya disisipkan jika berkas `authorized_keys` sudah terdeteksi untuk mencegah administrator terkunci keluar dari VM.

### 4.5 Analisis Penerapan Fail2ban

Isi `configs/jail.local`:

```ini
# Fail2ban Intrusion Prevention Configuration (Pertemuan 12 Compliance)
[DEFAULT]
bantime = 1h
findtime = 10m
maxretry = 5

[sshd]
enabled = true
port = ssh
logpath = %(sshd_log)s
backend = systemd
```

Skrip secara otomatis menyisipkan `banaction = firewallcmd-rich-rules` jika `firewalld` aktif, sehingga pemblokiran IP terintegrasi langsung ke *rich rules*.

### 4.6 Analisis Penerapan Least Privilege

Isi `configs/sudoers-vokaguard`:

```sudoers
# Principle of Least Privilege - Granular Sudoers (Pertemuan 12 Slide 15)
Cmnd_Alias VOKAGUARD_OPS = /usr/bin/systemctl restart nginx, \
                           /usr/bin/systemctl reload nginx, \
                           /usr/bin/systemctl status nginx, \
                           /usr/bin/systemctl restart vokaguard.service, \
                           /usr/bin/systemctl status vokaguard.service

%vokaguard ALL=(ALL) VOKAGUARD_OPS
```

Berkas disalin ke `/etc/sudoers.d/vokaguard-admin`, diberi izin `0440`, dan divalidasi dengan `visudo -cf`. Sebaiknya validasi dilakukan pada berkas sumber sebelum disalin ke direktori tujuan.

### 4.7 Analisis Audit Lynis

Skrip `scripts/run_lynis_audit.sh` mengotomatiskan eksekusi `lynis audit system --quick --quiet`, mengekstrak `hardening_index`, menghitung `warning[]` dan `suggestion[]`, serta menyimpannya ke `/var/log/vokaguard/lynis_evidence_summary.txt` dengan izin `0640`.

### 4.8 Fungsi dan Manfaat Setiap Mekanisme

**Tabel 5. Ringkasan fungsi dan manfaat mekanisme keamanan Modul 12**

| Mekanisme | Fungsi | Ancaman yang dikurangi | Lapisan |
| :--- | :--- | :--- | :--- |
| `firewalld` / `ufw` | Membatasi port dan alamat sumber yang dapat terhubung | Pemindaian port dan akses ke layanan yang tidak seharusnya terbuka | Layer 1 |
| *SSH hardening* | Otentikasi kunci, batas percobaan, dan batas sesi | Tebakan kata sandi dan login root langsung | Layer 2 |
| Fail2ban | Memblokir otomatis IP yang gagal login berulang | *Brute force* yang berkelanjutan | Layer 2 |
| `sudoers` granular | Membatasi perintah berhak istimewa | Penyalahgunaan hak root oleh operator | Layer 2 |
| SELinux / AppArmor | Mengunci proses pada domain dan konteksnya | Eskalasi akses setelah layanan disusupi | Layer 3 |
| Lynis | Mengukur kepatuhan dan memberi saran perbaikan | Konfigurasi lemah yang tidak disadari | Layer 4 |

### 4.9 Keterkaitan Modul 12 dengan Proyek VokaGuard

Materi Modul 12 menjadi fondasi keamanan bagi pengembangan aplikasi VokaGuard pada modul-modul berikutnya, di mana perintah manual pada modul dibungkus menjadi skrip idempoten lintas distribusi.

---

## BAB V: PENUTUP

### 5.1 Kesimpulan

1. *Defense in depth* membagi pertahanan server menjadi empat lapisan (perimeter, kontrol akses, MAC kernel, serta integritas dan audit).
2. `firewalld` membatasi lalu lintas jaringan melalui zona dan *rich rules*, sementara SELinux dan AppArmor mengurung proses pada tingkat kernel.
3. *SSH hardening*, Fail2ban, dan `sudoers` granular mengamankan jalur administratif, dan Lynis memberikan metrik terukur untuk audit keamanan.
4. Seluruh konsep Modul 12 telah diimplementasikan ke dalam skrip dan berkas konfigurasi VokaGuard secara konsisten, meski bukti eksekusi penuh perlu dilengkapi.

### 5.2 Saran

1. Lengkapi dokumentasi dengan tangkapan layar keluaran perintah verifikasi (`firewall-cmd --list-all`, `getenforce`, `sshd -t`, `fail2ban-client status sshd`, dan ringkasan Lynis).
2. Tambahkan *rich rule* spesifik untuk port basis data dari IP web server dan hapus layanan `ssh` umum dari zona `public` agar *whitelist* manajemen efektif.
3. Pastikan SELinux berada pada mode `Enforcing` secara eksplisit.
4. Validasi berkas `sudoers` sebelum disalin ke `/etc/sudoers.d/` serta tambahkan `AllowGroups` pada konfigurasi SSH.
5. Tambahkan pengecekan ambang skor ($\ge 80$) pada skrip `run_lynis_audit.sh` agar skor di bawah target ditandai gagal.

---

## DAFTAR PUSTAKA

1. Ardhi, O. D. W. (2026). *Sistem Operasi Pertemuan 12: Keamanan Server Tingkat Lanjut, Firewalld, SELinux, dan Security Audit* \[Modul perkuliahan\]. Program Studi Sarjana Terapan Teknologi Informasi dan Kecerdasan Artifisial, Sekolah Vokasi, Universitas Sebelas Maret.
2. Nemeth, E., Snyder, G., Hein, T. R., Whaley, B., & Mackin, D. (2017). *UNIX and Linux System Administration Handbook* (5th ed.). Addison-Wesley.
3. Shotts, W. (2019). *The Linux Command Line: A Complete Introduction* (2nd ed.). No Starch Press.
4. Silberschatz, A., Galvin, P. B., & Gagne, G. (2018). *Operating System Concepts* (10th ed.). John Wiley & Sons.
5. Tanenbaum, A. S., & Bos, H. (2015). *Modern Operating Systems* (4th ed.). Pearson.