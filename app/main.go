package main

import (
	"context"
	"database/sql"
	"embed"
	"encoding/csv"
	"encoding/json"
	"fmt"
	"html/template"
	"log"
	"net"
	"net/http"
	"os"
	"os/signal"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"syscall"
	"time"

	_ "github.com/lib/pq"
)

//go:embed templates/dashboard.html
var tplFS embed.FS

type AuditRow struct {
	Time  string
	IP    string
	Proto string
	Path  string
}

type AuditEvent struct {
	IP, Proto, Path, UA string
}

type TelemetryCache struct {
	mu       sync.RWMutex
	CPU      float64
	MemPct   float64
	DiskPct  float64
	Recent   []AuditRow
	DBOnline bool
}

var (
	db        *sql.DB
	exportDir = "/var/lib/vokaguard/exports"
	logFile   = "/var/log/vokaguard/audit.log"
	cache     = &TelemetryCache{DBOnline: true}
	auditChan = make(chan AuditEvent, 4096)
)

const custom503HTML = `<!DOCTYPE html>
<html lang="id">
<head><meta charset="UTF-8"><title>503 Database Service Unavailable</title>
<style>body{font-family:system-ui,sans-serif;background:#0f172a;color:#f8fafc;display:flex;align-items:center;justify-content:center;height:100vh;margin:0}
.card{background:#1e293b;padding:2rem;border-radius:10px;border:1px solid #f59e0b;max-width:480px;text-align:center}
h1{color:#fbbf24;margin-top:0;font-size:1.4rem}p{color:#cbd5e1;font-size:0.95rem}</style></head>
<body><div class="card"><h1>503 Service Degraded (Database Offline)</h1>
<p>Lapisan penyimpanan data sedang dalam pemulihan otomatis (Failure Containment Active). Tidak ada informasi kredensial atau stack-trace internal yang diekspos.</p></div></body></html>`

func readTelemetry() (cpuLoad, memPct, diskPct float64) {
	if data, err := os.ReadFile("/proc/loadavg"); err == nil {
		fields := strings.Fields(string(data))
		if len(fields) > 0 {
			cpuLoad, _ = strconv.ParseFloat(fields[0], 64)
		}
	}
	if data, err := os.ReadFile("/proc/meminfo"); err == nil {
		var total, avail float64
		for _, line := range strings.Split(string(data), "\n") {
			if strings.HasPrefix(line, "MemTotal:") {
				_, _ = fmt.Sscanf(line, "MemTotal: %f kB", &total)
			} else if strings.HasPrefix(line, "MemAvailable:") {
				_, _ = fmt.Sscanf(line, "MemAvailable: %f kB", &avail)
			}
		}
		if total > 0 {
			memPct = ((total - avail) / total) * 100.0
		}
	}
	var stat syscall.Statfs_t
	if err := syscall.Statfs("/", &stat); err == nil && stat.Blocks > 0 {
		used := stat.Blocks - stat.Bfree
		diskPct = (float64(used) / float64(stat.Blocks)) * 100.0
	}
	return
}

func startBackgroundWorkers(ctx context.Context) {
	// 1. Periodic Telemetry Sampler & DB Health Monitor (1s cache prevents DB bottleneck under 5,000 req load)
	refresh := func() {
		cpu, mem, disk := readTelemetry()
		pingCtx, cancel := context.WithTimeout(ctx, 800*time.Millisecond)
		err := db.PingContext(pingCtx)
		cancel()

		dbUp := (err == nil)
		var logs []AuditRow
		if dbUp {
			_, _ = db.ExecContext(ctx, `INSERT INTO system_metrics (cpu_load_1m, mem_used_pct, disk_used_pct) VALUES ($1, $2, $3)`, cpu, mem, disk)
			rows, qErr := db.QueryContext(ctx, `SELECT accessed_at, client_ip, forwarded_proto, endpoint FROM access_audit_logs ORDER BY id DESC LIMIT 10`)
			if qErr == nil {
				for rows.Next() {
					var t time.Time
					var row AuditRow
					if rows.Scan(&t, &row.IP, &row.Proto, &row.Path) == nil {
						row.Time = t.Format("15:04:05 02-Jan-2006")
						logs = append(logs, row)
					}
				}
				rows.Close()
			}
		}

		cache.mu.Lock()
		cache.CPU = cpu
		cache.MemPct = mem
		cache.DiskPct = disk
		cache.DBOnline = dbUp
		if dbUp && len(logs) > 0 {
			cache.Recent = logs
		}
		cache.mu.Unlock()
	}
	refresh()

	go func() {
		ticker := time.NewTicker(1 * time.Second)
		defer ticker.Stop()
		for {
			select {
			case <-ctx.Done():
				return
			case <-ticker.C:
				refresh()
			}
		}
	}()

	// 2. Async Audit Trail Writer (absorbs burst traffic seamlessly)
	go func() {
		for {
			select {
			case <-ctx.Done():
				return
			case ev := <-auditChan:
				_, _ = db.Exec(
					`INSERT INTO access_audit_logs (client_ip, forwarded_proto, endpoint, user_agent) VALUES ($1, $2, $3, $4)`,
					ev.IP, ev.Proto, ev.Path, ev.UA,
				)
				if f, err := os.OpenFile(logFile, os.O_APPEND|os.O_CREATE|os.O_WRONLY, 0640); err == nil {
					_, _ = fmt.Fprintf(f, "%s | IP=%s | Proto=%s | Path=%s\n", time.Now().Format(time.RFC3339), ev.IP, ev.Proto, ev.Path)
					_ = f.Close()
				}
			}
		}
	}()
}

func getListener(addr string) (net.Listener, error) {
	if os.Getenv("LISTEN_PID") == strconv.Itoa(os.Getpid()) && os.Getenv("LISTEN_FDS") == "1" {
		f := os.NewFile(3, "systemd-socket")
		if f != nil {
			defer f.Close()
			if ln, err := net.FileListener(f); err == nil {
				log.Println("Activated via Systemd Socket Activation (FD 3)")
				return ln, nil
			}
		}
	}
	return net.Listen("tcp", addr)
}

func main() {
	dsn := fmt.Sprintf(
		"host=%s port=%s user=%s password=%s dbname=%s sslmode=disable",
		os.Getenv("DB_HOST"),
		os.Getenv("DB_PORT"),
		os.Getenv("DB_USER"),
		os.Getenv("DB_PASS"),
		os.Getenv("DB_NAME"),
	)

	var err error
	db, err = sql.Open("postgres", dsn)
	if err != nil {
		log.Fatalf("Failed to initialize DB handle: %v", err)
	}
	defer db.Close()

	db.SetMaxOpenConns(30)
	db.SetMaxIdleConns(15)
	db.SetConnMaxLifetime(5 * time.Minute)

	bgCtx, bgCancel := context.WithCancel(context.Background())
	defer bgCancel()
	startBackgroundWorkers(bgCtx)

	tmpl := template.Must(template.ParseFS(tplFS, "templates/dashboard.html"))
	mux := http.NewServeMux()

	mux.HandleFunc("/healthz", func(w http.ResponseWriter, r *http.Request) {
		ctx, cancel := context.WithTimeout(r.Context(), 1*time.Second)
		defer cancel()
		w.Header().Set("Content-Type", "application/json")
		if err := db.PingContext(ctx); err != nil {
			w.WriteHeader(http.StatusServiceUnavailable)
			_ = json.NewEncoder(w).Encode(map[string]string{"status": "degraded", "db": "unreachable"})
			return
		}
		_ = json.NewEncoder(w).Encode(map[string]string{"status": "ok", "db": "connected"})
	})

	mux.HandleFunc("/health", func(w http.ResponseWriter, r *http.Request) {
		ctx, cancel := context.WithTimeout(r.Context(), 1*time.Second)
		defer cancel()
		if err := db.PingContext(ctx); err != nil {
			w.Header().Set("Content-Type", "text/html; charset=utf-8")
			w.WriteHeader(http.StatusServiceUnavailable)
			_, _ = w.Write([]byte(custom503HTML))
			return
		}
		w.Header().Set("Content-Type", "application/json")
		_ = json.NewEncoder(w).Encode(map[string]string{"status": "ok"})
	})

	mux.HandleFunc("/api/metrics", func(w http.ResponseWriter, r *http.Request) {
		cache.mu.RLock()
		cpu, mem, disk, dbUp := cache.CPU, cache.MemPct, cache.DiskPct, cache.DBOnline
		cache.mu.RUnlock()

		w.Header().Set("Content-Type", "application/json")
		if !dbUp {
			w.WriteHeader(http.StatusServiceUnavailable)
			_ = json.NewEncoder(w).Encode(map[string]string{"status": "error", "message": "Database layer temporarily unavailable"})
			return
		}
		_ = json.NewEncoder(w).Encode(map[string]any{
			"cpu_load_1m":   cpu,
			"mem_used_pct":  mem,
			"disk_used_pct": disk,
			"timestamp":     time.Now().Format(time.RFC3339),
		})
	})

	mux.HandleFunc("/api/reports/export", func(w http.ResponseWriter, r *http.Request) {
		if r.Method != http.MethodPost {
			http.Error(w, "Method Not Allowed", http.StatusMethodNotAllowed)
			return
		}
		ctx, cancel := context.WithTimeout(r.Context(), 2*time.Second)
		defer cancel()
		if err := db.PingContext(ctx); err != nil {
			w.Header().Set("Content-Type", "text/html; charset=utf-8")
			w.WriteHeader(http.StatusServiceUnavailable)
			_, _ = w.Write([]byte(custom503HTML))
			return
		}

		filename := filepath.Join(exportDir, fmt.Sprintf("metrics_%d.csv", time.Now().UnixNano()))
		f, err := os.OpenFile(filename, os.O_CREATE|os.O_WRONLY|os.O_TRUNC, 0640)
		if err != nil {
			http.Error(w, "Sandbox Write Error", http.StatusInternalServerError)
			return
		}
		defer f.Close()

		writer := csv.NewWriter(f)
		_ = writer.Write([]string{"recorded_at", "cpu_load_1m", "mem_used_pct", "disk_used_pct"})

		rows, err := db.QueryContext(ctx, `SELECT recorded_at, cpu_load_1m, mem_used_pct, disk_used_pct FROM system_metrics ORDER BY id DESC LIMIT 100`)
		if err == nil {
			defer rows.Close()
			for rows.Next() {
				var t time.Time
				var c, m, d float64
				if rows.Scan(&t, &c, &m, &d) == nil {
					_ = writer.Write([]string{
						t.Format(time.RFC3339),
						fmt.Sprintf("%.2f", c),
						fmt.Sprintf("%.2f", m),
						fmt.Sprintf("%.2f", d),
					})
				}
			}
		}
		writer.Flush()

		w.Header().Set("Content-Type", "application/json")
		_ = json.NewEncoder(w).Encode(map[string]string{"status": "exported", "file": filename})
	})

	mux.HandleFunc("/", func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != "/" {
			http.NotFound(w, r)
			return
		}
		ip := r.Header.Get("X-Real-IP")
		if ip == "" {
			ip = r.RemoteAddr
		}
		proto := r.Header.Get("X-Forwarded-Proto")
		if proto == "" {
			proto = "http"
		}

		cache.mu.RLock()
		cpu, mem, disk, logs, dbUp := cache.CPU, cache.MemPct, cache.DiskPct, cache.Recent, cache.DBOnline
		cache.mu.RUnlock()

		// Chaos Failure Containment (P14): Return friendly 503 if DB is killed, never expose stack trace
		if !dbUp {
			w.Header().Set("Content-Type", "text/html; charset=utf-8")
			w.WriteHeader(http.StatusServiceUnavailable)
			_, _ = w.Write([]byte(custom503HTML))
			return
		}

		// Non-blocking audit push (drops gracefully only if queue > 4096 during extreme DoS)
		select {
		case auditChan <- AuditEvent{IP: ip, Proto: proto, Path: r.URL.Path, UA: r.UserAgent()}:
		default:
		}

		w.Header().Set("Content-Type", "text/html; charset=utf-8")
		_ = tmpl.Execute(w, map[string]any{
			"ClientIP": ip,
			"Proto":    proto,
			"CPU":      cpu,
			"MemPct":   mem,
			"DiskPct":  disk,
			"Logs":     logs,
		})
	})

	port := os.Getenv("APP_PORT")
	if port == "" {
		port = "8000"
	}

	addr := "127.0.0.1:" + port
	ln, err := getListener(addr)
	if err != nil {
		log.Fatalf("Failed to bind listener on %s: %v", addr, err)
	}

	srv := &http.Server{
		Addr:         addr,
		Handler:      mux,
		ReadTimeout:  10 * time.Second,
		WriteTimeout: 10 * time.Second,
	}

	go func() {
		log.Printf("VokaGuard listening on http://%s", addr)
		if err := srv.Serve(ln); err != nil && err != http.ErrServerClosed {
			log.Fatalf("HTTP server error: %v", err)
		}
	}()

	stop := make(chan os.Signal, 1)
	signal.Notify(stop, syscall.SIGINT, syscall.SIGTERM)
	<-stop

	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	_ = srv.Shutdown(ctx)
}
