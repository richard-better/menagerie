//! menagerie-agent: reports this machine's health and configuration
//! revision over HTTP, and what it knows of the owner's other machines.
//! Read-only: it changes nothing on request, and the only work a request
//! starts is a scan of the disk, one at a time. An iPhone paired with the Mac
//! app here also reads the fleet file from it.
//!
//!     menagerie-agent [--listen ADDR]   serve /status, /network, /readings, /metrics and /disk
//!     menagerie-agent --once            print one /status as JSON and exit
//!     menagerie-agent --check-plugin FOLDER [SETTING=VALUE...]
//!                                       run a plugin once, check what it says and exit
//!     menagerie-agent --check-choices   check what a plugin's list printed, on stdin
//!     menagerie-agent --plugins         list this machine's plugins as JSON and exit
//!     menagerie-agent --turn-on-plugin NAME [FINGERPRINT]
//!     menagerie-agent --turn-off-plugin NAME
//!                                       let a plugin run with the files it has, or stop it
//!     menagerie-agent --set-plugin NAME SETTING [VALUE]
//!                                       change what a plugin lets you set
//!
//! ADDR defaults to 127.0.0.1:9184 (or $MENAGERIE_AGENT_LISTEN). Publish it
//! with `tailscale serve`, which says who is asking; see `access`.

mod access;
mod approvals;
mod choice_part;
mod disk;
mod document;
mod fleet_copy;
mod metrics;
mod network;
mod plugins;
mod probes;
mod readings;
mod revision;
mod settings;
mod snapshot;
mod state;
mod sync_part;
mod tailnet;

use std::net::SocketAddr;
use std::time::Duration;

use anyhow::Context;
use axum::Router;
use axum::extract::State;
use axum::http::{HeaderMap, StatusCode, header};
use axum::middleware::from_fn_with_state;
use axum::response::{IntoResponse, Json};
use axum::routing::{get, post};

use tokio::signal::unix::{SignalKind, signal};

use disk::Disk;
use plugins::Plugins;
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
            "--check-plugin" => {
                let folder = args.next().context("--check-plugin needs a folder")?;
                let given: Vec<String> = args.collect();
                return plugins::check(folder.as_ref(), &given);
            }
            "--check-choices" => return choice_part::check_stdin(),
            // The agent's own plugin, run by the agent itself.
            "--plugin" => match args.next().as_deref() {
                Some("commit") => return revision::run_as_plugin(),
                other => anyhow::bail!("no such plugin: {other:?}"),
            },
            "--plugins" => return plugins::print_list(&plugins::folder(), &approvals::file()),
            "--turn-on-plugin" => {
                let id = args.next().context("--turn-on-plugin needs a name")?;
                let (seen, folder) = (args.next(), plugins::folder());
                return plugins::turn_on(&id, seen.as_deref(), &folder, &approvals::file());
            }
            "--set-plugin" => {
                let id = args.next().context("--set-plugin needs a name")?;
                let name = args.next().context("--set-plugin needs a setting")?;
                let (value, folder) = (args.next(), plugins::folder());
                return plugins::set(&id, &name, value.as_deref(), &folder, &approvals::file());
            }
            "--turn-off-plugin" => {
                let id = args.next().context("--turn-off-plugin needs a name")?;
                return plugins::turn_off(&id, &approvals::file());
            }
            "--version" => {
                println!("menagerie-agent {}", env!("CARGO_PKG_VERSION"));
                return Ok(());
            }
            "-h" | "--help" => {
                println!(
                    "usage: menagerie-agent [--listen ADDR] [--once] [--check-plugin FOLDER] [--check-choices] [--plugins] [--turn-on-plugin NAME [FINGERPRINT]] [--turn-off-plugin NAME] [--set-plugin NAME SETTING [VALUE]]"
                );
                return Ok(());
            }
            other => anyhow::bail!("unknown argument {other:?}; see --help"),
        }
    }

    let shared = Shared::new();
    let mut prober = Prober::new(shared.clone());
    // Fill the cache before the first request, so nothing reads empty.
    prober.run_all();
    if once {
        // Without the plugins, which this would start only to end them.
        shared.set_revision(revision::probe());
        println!("{}", serde_json::to_string_pretty(&shared.status())?);
        return Ok(());
    }

    let running = Plugins::start(plugins::folder(), approvals::file(), shared.clone())?;
    let plugins = running.plugins.clone();
    plugins.settle(Duration::from_secs(10));

    std::thread::Builder::new()
        .name("probes".into())
        .spawn(move || prober.run_forever())?;

    let addr: SocketAddr = listen
        .as_deref()
        .unwrap_or(DEFAULT_LISTEN)
        .parse()
        .context("--listen must be an address such as 127.0.0.1:9184")?;
    let network = network::Shared::default();
    network.look();
    let watcher = network.clone();
    std::thread::Builder::new()
        .name("network".into())
        .spawn(move || watcher.run_forever(addr.port()))?;

    let app = app(shared, network, plugins);

    tokio::runtime::Builder::new_current_thread()
        .enable_all()
        .build()?
        .block_on(async move {
            let listener = tokio::net::TcpListener::bind(addr)
                .await
                .with_context(|| format!("listen on {addr}"))?;
            eprintln!("menagerie-agent listening on http://{addr}");
            let served = axum::serve(
                listener,
                app.into_make_service_with_connect_info::<SocketAddr>(),
            );
            let mut ended = signal(SignalKind::terminate())?;
            // Not waiting for the connections that apps keep open, only for the
            // plugins, which would otherwise go on without the agent.
            tokio::select! {
                result = served.into_future() => result?,
                _ = ended.recv() => {}
                _ = tokio::signal::ctrl_c() => {}
            }
            anyhow::Ok(())
        })?;
    running.end();
    Ok(())
}

fn app(shared: Shared, network: network::Shared, plugins: Plugins) -> Router {
    let owner_only = Router::new()
        .route("/network", get(network_report))
        .route_layer(from_fn_with_state(network.clone(), access::owner_only))
        .with_state(network.clone())
        .merge(
            Router::new()
                .route("/fleet/{phone}", get(fleet_copy::answer))
                .route_layer(from_fn_with_state(network.clone(), access::owner_only))
                .with_state(fleet_copy::phones_file()),
        )
        .merge(
            Router::new()
                .route("/plugins/{phone}", get(fleet_copy::plugins))
                .route_layer(from_fn_with_state(network.clone(), access::owner_only))
                .with_state(fleet_copy::Sources {
                    phones: fleet_copy::phones_file(),
                    plugins: plugins::folder(),
                    approvals: approvals::file(),
                }),
        )
        .merge(
            Router::new()
                .route("/readings", get(readings::answer))
                .route_layer(from_fn_with_state(network.clone(), access::owner_only))
                .with_state(plugins),
        );
    Router::new()
        .route("/", get(index))
        .route("/status", get(status))
        .route("/metrics", get(metrics_text))
        .with_state(shared)
        .merge(
            Router::new()
                .route("/disk", get(disk_report))
                .route("/disk/scan", post(disk_scan))
                .with_state(Disk::default()),
        )
        .merge(owner_only)
        .layer(from_fn_with_state(network, access::not_a_stranger))
}

async fn index() -> &'static str {
    "menagerie-agent: GET /status, /network or /readings (JSON), /metrics (Prometheus), or /disk (JSON; POST /disk/scan to scan)\n"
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

async fn network_report(State(network): State<network::Shared>) -> impl IntoResponse {
    Json(network.report())
}

async fn metrics_text(State(shared): State<Shared>) -> impl IntoResponse {
    (
        [(header::CONTENT_TYPE, "text/plain; version=0.0.4")],
        metrics::render(&shared.status()),
    )
}

#[cfg(test)]
mod tests {
    use super::*;

    /// What the server answers a connection from `caller`, and the same
    /// caller through `tailscale serve`.
    async fn answers(network: &network::Shared, caller: &str, path: &str) -> [StatusCode; 2] {
        let served = ask(network, "127.0.0.1", Some(caller), path).await;
        [ask(network, caller, None, path).await, served]
    }

    async fn ask(
        network: &network::Shared,
        caller: &str,
        forwarded: Option<&str>,
        path: &str,
    ) -> StatusCode {
        use axum::body::Body;
        use axum::extract::ConnectInfo;
        use tower::ServiceExt;

        let mut request = axum::http::Request::get(path);
        if let Some(address) = forwarded {
            request = request.header("x-forwarded-for", address);
        }
        let mut request = request.body(Body::empty()).unwrap();
        let caller = SocketAddr::new(caller.parse().unwrap(), 1);
        request.extensions_mut().insert(ConnectInfo(caller));
        app(Shared::new(), network.clone(), Plugins::default())
            .oneshot(request)
            .await
            .unwrap()
            .status()
    }

    #[tokio::test]
    async fn each_caller_reads_only_what_it_may() {
        const OK: StatusCode = StatusCode::OK;
        const NO: StatusCode = StatusCode::FORBIDDEN;
        let agent = &network::tests::shared();
        assert_eq!(ask(agent, "127.0.0.1", None, "/network").await, OK);
        for (caller, status, network) in [
            // The owner's phone, a tagged device, and another person's Mac.
            ("100.64.0.3", OK, OK),
            ("100.64.0.4", OK, NO),
            ("100.64.0.5", NO, NO),
            // A home network.
            ("192.168.1.4", OK, NO),
        ] {
            assert_eq!(
                answers(agent, caller, "/status").await,
                [status; 2],
                "{caller}"
            );
            assert_eq!(
                answers(agent, caller, "/disk").await,
                [status; 2],
                "{caller}"
            );
            assert_eq!(
                answers(agent, caller, "/network").await,
                [network; 2],
                "{caller}"
            );
            assert_eq!(
                answers(agent, caller, "/readings").await,
                [network; 2],
                "{caller}"
            );
            let fleet = if network == OK {
                StatusCode::NOT_FOUND
            } else {
                NO
            };
            let path = "/fleet/nobody?nonce=1";
            assert_eq!(answers(agent, caller, path).await, [fleet; 2], "{caller}");
        }
    }

    #[tokio::test]
    async fn a_tagged_machine_still_answers_its_owner() {
        const OK: StatusCode = StatusCode::OK;
        const NO: StatusCode = StatusCode::FORBIDDEN;
        let agent = &network::tests::tagged();
        // The owner's phone, a device it cannot tell from it, and one that has
        // just joined.
        for caller in ["100.64.0.3", "100.64.0.5", "100.64.0.99"] {
            for (path, answer) in [
                ("/status", OK),
                ("/metrics", OK),
                ("/disk", OK),
                ("/network", NO),
                ("/readings", NO),
                ("/fleet/nobody?nonce=1", NO),
            ] {
                let got = answers(agent, caller, path).await;
                assert_eq!(got, [answer; 2], "{caller} {path}");
            }
        }
    }
}
