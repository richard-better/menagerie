//! Who may read what. Tailscale says whose device is asking, and its
//! encryption makes the address one that cannot be borrowed.
//!
//! `tailscale serve` connects from this machine and names the caller in
//! `X-Forwarded-For`, replacing whatever the caller sent there.

use std::net::{IpAddr, SocketAddr};

use axum::extract::{ConnectInfo, Request, State};
use axum::http::{HeaderMap, StatusCode};
use axum::middleware::Next;
use axum::response::{IntoResponse, Response};

use crate::disk;
use crate::network::Shared;
use crate::tailnet::Owner;

/// Refuses devices on the tailnet that belong to someone else. A caller from
/// outside the tailnet, such as on a home network, is let through, and so is
/// any device on it when this machine is tagged and cannot tell whose it is.
pub async fn not_a_stranger(
    State(network): State<Shared>,
    ConnectInfo(caller): ConnectInfo<SocketAddr>,
    request: Request,
    next: Next,
) -> Response {
    if let Caller::Remote(address) = Caller::of(caller.ip(), request.headers())
        && network.owner(address) == Some(Owner::Other)
    {
        return refuse("not a device of this machine's owner\n");
    }
    next.run(request).await
}

/// Lets through only this machine and the owner's other devices.
pub async fn owner_only(
    State(network): State<Shared>,
    ConnectInfo(caller): ConnectInfo<SocketAddr>,
    request: Request,
    next: Next,
) -> Response {
    let headers = request.headers();
    if disk::from_browser(headers) || !disk::private_host(headers) {
        return refuse("not from a web page\n");
    }
    let allowed = match Caller::of(caller.ip(), headers) {
        Caller::Local => true,
        Caller::Remote(address) => network.owner(address) == Some(Owner::Mine),
        Caller::Hidden => false,
    };
    if !allowed {
        return refuse("only for this machine's owner, over Tailscale\n");
    }
    next.run(request).await
}

#[derive(Debug, PartialEq)]
enum Caller {
    /// Something running on this machine.
    Local,
    Remote(IpAddr),
    /// A proxy on this machine did not say whom it asks for.
    Hidden,
}

impl Caller {
    fn of(connection: IpAddr, headers: &HeaderMap) -> Self {
        let connection = connection.to_canonical();
        if !connection.is_loopback() {
            return Self::Remote(connection);
        }
        let forwarded = headers.get_all("x-forwarded-for").iter().next_back();
        if let Some(value) = forwarded {
            // Each proxy adds the address it saw: only the last is this one's.
            let address = value.to_str().ok().and_then(|list| {
                let last = list.rsplit(',').next()?;
                last.trim().parse::<IpAddr>().ok()
            });
            return address.map_or(Self::Hidden, |a| Self::Remote(a.to_canonical()));
        }
        if ["forwarded", "x-forwarded-host", "tailscale-user-login"]
            .iter()
            .any(|name| headers.contains_key(*name))
        {
            return Self::Hidden;
        }
        Self::Local
    }
}

fn refuse(why: &'static str) -> Response {
    (StatusCode::FORBIDDEN, why).into_response()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn caller(connection: &str, headers: &[(&'static str, &'static str)]) -> Caller {
        let mut map = HeaderMap::new();
        for (name, value) in headers {
            map.append(*name, value.parse().unwrap());
        }
        Caller::of(connection.parse().unwrap(), &map)
    }

    fn remote(address: &str) -> Caller {
        Caller::Remote(address.parse().unwrap())
    }

    #[test]
    fn a_proxy_on_this_machine_names_the_caller() {
        let forwarded = "x-forwarded-for";
        assert_eq!(caller("127.0.0.1", &[]), Caller::Local);
        assert_eq!(caller("::ffff:127.0.0.1", &[]), Caller::Local);
        assert_eq!(
            caller("127.0.0.1", &[(forwarded, "100.64.0.5")]),
            remote("100.64.0.5")
        );
        assert_eq!(
            caller("127.0.0.1", &[(forwarded, "100.64.0.3, 100.64.0.5")]),
            remote("100.64.0.5"),
            "what the caller claimed comes first"
        );
        assert_eq!(
            caller("127.0.0.1", &[(forwarded, "someone")]),
            Caller::Hidden
        );
        assert_eq!(
            caller("127.0.0.1", &[("x-forwarded-host", "home")]),
            Caller::Hidden
        );
    }

    #[test]
    fn a_remote_caller_cannot_name_another() {
        assert_eq!(
            caller("100.64.0.5", &[("x-forwarded-for", "100.64.0.3")]),
            remote("100.64.0.5")
        );
    }
}
