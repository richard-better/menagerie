//! menagerie-agent: reports this machine's health and configuration
//! revision over HTTP. Read-only: it changes nothing on request, and the only
//! work a request starts is a scan of the disk, one at a time.
//!
//!     menagerie-agent [--listen ADDR]   serve /status, /metrics and /disk
//!     menagerie-agent --once            print one /status as JSON and exit
//!
//! ADDR defaults to 127.0.0.1:9184 (or $MENAGERIE_AGENT_LISTEN). Publish it
//! with `tailscale serve`, or listen on the machine's Tailscale address.

mod disk;
mod metrics;
mod probes;
mod revision;
mod snapshot;

use std::net::SocketAddr;

use anyhow::Context;
use axum::Router;
use axum::extract::State;
use axum::http::{HeaderMap, StatusCode, header};
use axum::response::{IntoResponse, Json};
use axum::routing::{get, post};

use disk::Disk;
use snapshot::{Prober, Shared};

const DEFAULT_LISTEN: &str = "127.0.0.1:9184";

fn main() -> anyhow::Result<()> {
    let mut args = std::env::args().skip(1);
    let mut listen = std::env::var("MENAGERIE_AGENT_LISTEN").ok();
    let mut once = false;
    while let Some(arg) = args.next() {
        match arg.as_str() {
            "--listen" => listen = Some(args.next().context("--listen needs an address")?),
            "--once" => once = true,
            // A scan of the disk for `/disk`, run by the agent itself.
            "--scan-disk" => return disk::scan_in_this_process(),
            "--version" => {
                println!("menagerie-agent {}", env!("CARGO_PKG_VERSION"));
                return Ok(());
            }
            "-h" | "--help" => {
                println!("usage: menagerie-agent [--listen ADDR] [--once]");
                return Ok(());
            }
            other => anyhow::bail!("unknown argument {other:?}; see --help"),
        }
    }

    let shared = Shared::new();
    let mut prober = Prober::new(shared.clone(), revision::Roots::system());
    // Fill the cache before the first request, so nothing reads empty.
    prober.run_all();

    if once {
        println!("{}", serde_json::to_string_pretty(&shared.status())?);
        return Ok(());
    }

    std::thread::Builder::new()
        .name("probes".into())
        .spawn(move || prober.run_forever())?;

    let addr: SocketAddr = listen
        .as_deref()
        .unwrap_or(DEFAULT_LISTEN)
        .parse()
        .context("--listen must be an address such as 127.0.0.1:9184")?;
    let app = Router::new()
        .route("/", get(index))
        .route("/status", get(status))
        .route("/metrics", get(metrics_text))
        .with_state(shared)
        .merge(
            Router::new()
                .route("/disk", get(disk_report))
                .route("/disk/scan", post(disk_scan))
                .with_state(Disk::default()),
        );

    tokio::runtime::Builder::new_current_thread()
        .enable_all()
        .build()?
        .block_on(async move {
            let listener = tokio::net::TcpListener::bind(addr)
                .await
                .with_context(|| format!("listen on {addr}"))?;
            eprintln!("menagerie-agent listening on http://{addr}");
            axum::serve(listener, app)
                .with_graceful_shutdown(async {
                    let _ = tokio::signal::ctrl_c().await;
                })
                .await?;
            anyhow::Ok(())
        })
}

async fn index() -> &'static str {
    "menagerie-agent: GET /status (JSON), /metrics (Prometheus), or /disk (JSON; POST /disk/scan to scan)\n"
}

async fn disk_report(State(disk): State<Disk>, headers: HeaderMap) -> axum::response::Response {
    if disk::from_browser(&headers) || !disk::private_host(&headers) {
        return refuse();
    }
    Json(disk.report()).into_response()
}

async fn disk_scan(State(disk): State<Disk>, headers: HeaderMap) -> axum::response::Response {
    // A header of our own: a page in a browser can only send it after a
    // CORS preflight, which the agent never answers.
    if disk::from_browser(&headers)
        || !disk::private_host(&headers)
        || !headers.contains_key(disk::SCAN_HEADER)
    {
        return refuse();
    }
    Json(disk.scan()).into_response()
}

/// What fills the disk names files, so `/disk` does not answer a web page.
fn refuse() -> axum::response::Response {
    (StatusCode::FORBIDDEN, "not from a web page\n").into_response()
}

async fn status(State(shared): State<Shared>) -> impl IntoResponse {
    Json(shared.status())
}

async fn metrics_text(State(shared): State<Shared>) -> impl IntoResponse {
    (
        [(header::CONTENT_TYPE, "text/plain; version=0.0.4")],
        metrics::render(&shared.status()),
    )
}
